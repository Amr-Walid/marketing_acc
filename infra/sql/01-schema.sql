-- =============================================================================
--  01-schema.sql — مخطط الحوكمة الكامل
--  PostgreSQL 16
-- =============================================================================
--  مبدأ التصميم: هذه القاعدة "مصدر الحقيقة" للملكية والصلاحيات.
--  Mixpost يعرف كيف ينشر؛ هذه القاعدة تعرف مَن يملك وماذا ولماذا.
--  كل الحقول المعلّمة بـ 🔴 هي التي تنكشف فيها الكوارث عمليًا.
-- =============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "citext";

CREATE SCHEMA IF NOT EXISTS governance;
SET search_path TO governance, public;

-- -----------------------------------------------------------------------------
-- أنواع محكومة (ENUM) — تمنع البيانات القذرة من الأساس
-- -----------------------------------------------------------------------------
CREATE TYPE platform_t AS ENUM (
  'facebook','instagram','linkedin','tiktok','youtube','x','threads','pinterest','snapchat','other'
);

CREATE TYPE account_status_t AS ENUM (
  'active','dormant','suspended','recovery_pending','archived','lost'
);

CREATE TYPE email_type_t AS ENUM ('corporate','group_alias','personal','unknown');

CREATE TYPE employment_status_t AS ENUM ('active','notice_period','departed','contractor','agency');

CREATE TYPE role_t AS ENUM (
  'owner',            -- المالك القانوني (الشركة/الوحدة)
  'admin',            -- صلاحية كاملة على الحساب
  'editor',           -- ينشر ويعدّل
  'moderator',        -- يردّ على التعليقات والرسائل
  'analyst',          -- قراءة التحليلات فقط
  'agency',           -- طرف خارجي
  'finance'           -- إعلانات مدفوعة/فواتير
);

CREATE TYPE grant_status_t AS ENUM ('active','pending','revoked','expired');

-- -----------------------------------------------------------------------------
-- 1. business_units — الوحدات/العلامات التجارية
-- -----------------------------------------------------------------------------
CREATE TABLE business_units (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code          text NOT NULL UNIQUE,          -- ABC, XYZ ...
  name_ar       text NOT NULL,
  name_en       text NOT NULL,
  legal_entity  text,                          -- الكيان القانوني المالك فعلًا
  is_active     boolean NOT NULL DEFAULT true,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT bu_code_fmt CHECK (code ~ '^[A-Z0-9]{2,10}$')
);

-- -----------------------------------------------------------------------------
-- 2. people — الأشخاص (داخليون وخارجيون)
-- -----------------------------------------------------------------------------
CREATE TABLE people (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  employee_code      text UNIQUE,
  full_name          text NOT NULL,
  email              citext NOT NULL UNIQUE,
  phone              text,
  business_unit_id   uuid REFERENCES business_units(id) ON DELETE SET NULL,
  job_title          text,
  employment_status  employment_status_t NOT NULL DEFAULT 'active',
  is_external        boolean NOT NULL DEFAULT false,
  hired_on           date,
  -- 🔴 يُملأ لحظة استلام الاستقالة، لا يوم آخر يوم عمل.
  --    الفارق بينهما هو نافذة الاستعداد الوحيدة المتاحة.
  notice_started_on  date,
  departed_on        date,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT people_departure_logic CHECK (
    (employment_status <> 'departed') OR (departed_on IS NOT NULL)
  )
);

CREATE INDEX idx_people_status    ON people(employment_status)
  WHERE employment_status IN ('notice_period','departed');
CREATE INDEX idx_people_bu        ON people(business_unit_id);

-- -----------------------------------------------------------------------------
-- 3. accounts — سجل الأصول الرقمية  ⭐ الجدول المحوري
-- -----------------------------------------------------------------------------
CREATE TABLE accounts (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  -- معرّف داخلي ثابت لا يتغيّر أبدًا: ABC-MFG-IG-01
  asset_id              text NOT NULL UNIQUE,

  business_unit_id      uuid NOT NULL REFERENCES business_units(id) ON DELETE RESTRICT,
  platform              platform_t NOT NULL,

  -- الاسم الظاهر (handle) — يتغيّر، ولا يُعتمد عليه للربط
  handle                text NOT NULL,
  display_name          text,
  profile_url           text,

  -- 🔴 المعرّف الرقمي من المنصة. هذا هو المفتاح الحقيقي.
  --    الـ handle يتغيّر؛ هذا لا يتغيّر. من غيره تفقد الحساب عند إعادة التسمية.
  platform_internal_id  text,

  -- 🔴 أخطر حقل في النظام كله.
  --    false = الحساب مسجّل باسم شخص، وقانونيًا ليس ملك الشركة.
  is_owned_by_company   boolean NOT NULL DEFAULT false,

  -- 🔴 نوع البريد المرتبط. 'personal' = خطر وجودي على الأصل.
  email_type            email_type_t NOT NULL DEFAULT 'unknown',
  linked_email          citext,

  -- المسؤولون
  owner_primary_id      uuid REFERENCES people(id) ON DELETE SET NULL,
  -- 🔴 ليس اختياريًا في الواقع. غيابه = نقطة فشل واحدة.
  owner_backup_id       uuid REFERENCES people(id) ON DELETE SET NULL,

  -- الأمن
  mfa_enabled           boolean NOT NULL DEFAULT false,
  mfa_method            text,                  -- totp | sms | hardware_key
  -- 🔴 أكواد الاسترجاع محفوظة في Vaultwarden؟ (لا تُحفظ هنا أبدًا)
  recovery_codes_vaulted boolean NOT NULL DEFAULT false,
  vaultwarden_item_id   text,                  -- مرجع فقط، لا سر

  -- حالة وتشغيل
  status                account_status_t NOT NULL DEFAULT 'active',
  followers_count       integer,
  last_post_at          timestamptz,
  last_audited_at       timestamptz,

  -- ربط بـ Mixpost (يُملأ بواسطة n8n عند المزامنة)
  mixpost_account_uuid  text,
  is_api_connected      boolean NOT NULL DEFAULT false,
  token_expires_at      timestamptz,

  notes                 text,
  created_at            timestamptz NOT NULL DEFAULT now(),
  updated_at            timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT acc_asset_fmt CHECK (asset_id ~ '^[A-Z0-9]{2,10}(-[A-Z0-9]{2,10}){1,3}$'),
  -- المالك الاحتياطي لا يكون نفس المالك الأساسي
  CONSTRAINT acc_owners_differ CHECK (
    owner_backup_id IS NULL OR owner_backup_id <> owner_primary_id
  ),
  CONSTRAINT acc_mfa_method CHECK (
    (mfa_enabled = false) OR (mfa_method IS NOT NULL)
  )
);

CREATE UNIQUE INDEX idx_acc_platform_internal
  ON accounts(platform, platform_internal_id)
  WHERE platform_internal_id IS NOT NULL;

CREATE INDEX idx_acc_bu        ON accounts(business_unit_id);
CREATE INDEX idx_acc_status    ON accounts(status);
CREATE INDEX idx_acc_owner_p   ON accounts(owner_primary_id);
CREATE INDEX idx_acc_owner_b   ON accounts(owner_backup_id);
-- فهرس جزئي للحسابات الخطرة — الاستعلام الأكثر تكرارًا
CREATE INDEX idx_acc_risky ON accounts(id)
  WHERE is_owned_by_company = false
     OR email_type = 'personal'
     OR mfa_enabled = false
     OR owner_backup_id IS NULL;
-- تتبّع التوكنات التي على وشك الانتهاء
CREATE INDEX idx_acc_token_exp ON accounts(token_expires_at)
  WHERE is_api_connected = true;

-- -----------------------------------------------------------------------------
-- 4. access_grants — من يملك صلاحية على ماذا (سجل الصلاحيات)
-- -----------------------------------------------------------------------------
CREATE TABLE access_grants (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id    uuid NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  person_id     uuid NOT NULL REFERENCES people(id)   ON DELETE CASCADE,
  role          role_t NOT NULL,
  status        grant_status_t NOT NULL DEFAULT 'active',

  granted_at    timestamptz NOT NULL DEFAULT now(),
  granted_by    uuid REFERENCES people(id) ON DELETE SET NULL,

  -- 🔴 للأطراف الخارجية (الوكالات) هذا الحقل إلزامي منطقيًا.
  --    صلاحية بلا تاريخ انتهاء = صلاحية أبدية = ثقب أمني.
  expires_at    timestamptz,

  revoked_at    timestamptz,
  revoked_by    uuid REFERENCES people(id) ON DELETE SET NULL,
  revoke_reason text,

  -- 🔴🔴 أهم حقل في هذا الجدول، والدرس الذي كشفه اختبار T9.
  --   سحب الصلاحية في قاعدة البيانات ≠ سحبها فعليًا على فيسبوك/لينكدإن.
  --   بدون هذا الحقل، السجل يقول "تم السحب" بينما الشخص المغادر لا يزال
  --   أدمن فعلي على الصفحة — وهو أخطر إنذار كاذب ممكن في النظام كله.
  --   القاعدة: status='revoked' تعني "قرّرنا السحب".
  --            platform_revoked_at IS NOT NULL تعني "نُفِّذ على المنصة".
  platform_revoked_at timestamptz,
  platform_revoked_by uuid REFERENCES people(id) ON DELETE SET NULL,
  -- إثبات التنفيذ (لقطة شاشة / رقم تذكرة) — مطلوب للتدقيق
  platform_revoke_evidence text,

  CONSTRAINT grant_revoke_logic CHECK (
    (status <> 'revoked') OR (revoked_at IS NOT NULL)
  ),
  -- لا يمكن تسجيل تنفيذ على المنصة قبل قرار السحب
  CONSTRAINT grant_platform_after_decision CHECK (
    platform_revoked_at IS NULL OR revoked_at IS NOT NULL
  ),
  CONSTRAINT grant_dates CHECK (revoked_at IS NULL OR revoked_at >= granted_at)
);

-- شخص واحد لا يحمل نفس الدور النشط مرتين على نفس الحساب
CREATE UNIQUE INDEX idx_grant_unique_active
  ON access_grants(account_id, person_id, role)
  WHERE status = 'active';

CREATE INDEX idx_grant_account ON access_grants(account_id);
CREATE INDEX idx_grant_person  ON access_grants(person_id);
CREATE INDEX idx_grant_open    ON access_grants(person_id, account_id)
  WHERE status = 'active';
CREATE INDEX idx_grant_expiring ON access_grants(expires_at)
  WHERE status = 'active' AND expires_at IS NOT NULL;
-- 🔴 الفهرس الأهم: صلاحيات "مسحوبة في السجل" لكن لم تُنفَّذ على المنصة
CREATE INDEX idx_grant_pending_platform ON access_grants(revoked_at)
  WHERE status = 'revoked' AND platform_revoked_at IS NULL;

-- -----------------------------------------------------------------------------
-- 5. audit_log — سجل تدقيق غير قابل للتعديل
-- -----------------------------------------------------------------------------
CREATE TABLE audit_log (
  id           bigserial PRIMARY KEY,
  occurred_at  timestamptz NOT NULL DEFAULT now(),
  table_name   text NOT NULL,
  record_id    text NOT NULL,
  action       text NOT NULL,      -- INSERT | UPDATE | DELETE
  actor        text NOT NULL DEFAULT current_user,
  changed_cols text[],
  old_values   jsonb,
  new_values   jsonb
);

CREATE INDEX idx_audit_record ON audit_log(table_name, record_id, occurred_at DESC);
CREATE INDEX idx_audit_time   ON audit_log(occurred_at DESC);
-- فهرس للتغييرات على الحقول الحرجة
CREATE INDEX idx_audit_critical ON audit_log(occurred_at DESC)
  WHERE changed_cols && ARRAY['is_owned_by_company','mfa_enabled','email_type','owner_primary_id'];

-- منع التعديل والحذف على سجل التدقيق (append-only)
CREATE OR REPLACE FUNCTION governance.deny_audit_mutation()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'audit_log is append-only (attempted %)', TG_OP;
END $$;

CREATE TRIGGER trg_audit_no_update BEFORE UPDATE ON audit_log
  FOR EACH ROW EXECUTE FUNCTION governance.deny_audit_mutation();
CREATE TRIGGER trg_audit_no_delete BEFORE DELETE ON audit_log
  FOR EACH ROW EXECUTE FUNCTION governance.deny_audit_mutation();

-- -----------------------------------------------------------------------------
-- 6. alert_log — يمنع n8n من إرسال نفس التنبيه كل 15 دقيقة
-- -----------------------------------------------------------------------------
CREATE TABLE alert_log (
  id            bigserial PRIMARY KEY,
  alert_key     text NOT NULL,       -- مثال: no_mfa:<account_uuid>
  alert_type    text NOT NULL,
  severity      text NOT NULL,       -- critical | high | medium | low
  entity_id     text,
  payload       jsonb,
  sent_at       timestamptz NOT NULL DEFAULT now(),
  acknowledged_at timestamptz,
  acknowledged_by text,
  resolved_at   timestamptz
);

CREATE INDEX idx_alert_key  ON alert_log(alert_key, sent_at DESC);
CREATE INDEX idx_alert_open ON alert_log(alert_type, sent_at DESC)
  WHERE resolved_at IS NULL;

-- -----------------------------------------------------------------------------
-- 7. platform_apps — تتبّع تطبيقات المطوّرين وحالة المراجعات
-- -----------------------------------------------------------------------------
CREATE TABLE platform_apps (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  platform            platform_t NOT NULL,
  app_name            text NOT NULL,
  app_external_id     text,               -- Meta App ID / LinkedIn Client ID ...
  review_status        text NOT NULL DEFAULT 'not_submitted',
    -- not_submitted | in_development | submitted | in_review | approved | rejected
  requested_scopes    text[],
  approved_scopes     text[],
  submitted_at        timestamptz,
  decided_at          timestamptz,
  rejection_reason    text,
  rejection_count     integer NOT NULL DEFAULT 0,
  screencast_url      text,
  business_verified   boolean NOT NULL DEFAULT false,
  -- حدود المنصة كما هي فعليًا (لا افتراضات)
  rate_limit_notes    text,
  next_action         text,
  owner_id            uuid REFERENCES people(id) ON DELETE SET NULL,
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_papps_status ON platform_apps(review_status);

COMMIT;
