-- =============================================================================
--  03-views.sql — منطق Health Score و Offboarding والمخاطر
-- =============================================================================
--  هذه الـ Views هي "العقل" في النظام. Metabase يقرأ منها،
--  و n8n يستعلمها للتنبيهات. لا تُكرَّر المنطق في أي مكان آخر.
-- =============================================================================

BEGIN;
SET search_path TO governance, public;

-- -----------------------------------------------------------------------------
-- v_account_health — درجة صحّة الأصل (0–100)
-- -----------------------------------------------------------------------------
--  التوزيع مبني على: "ما الذي يمنع فقدان الأصل فعلًا؟"
--    الملكية القانونية   30 — بدونها لا يوجد أصل من الأساس
--    MFA                 20 — الحاجز الوحيد ضد الاختراق
--    بريد مؤسسي          15 — يحدد من يستطيع استرجاع كلمة السر
--    مالك احتياطي        15 — يمنع نقطة الفشل الواحدة
--    أكواد استرجاع محفوظة 10 — طوق النجاة عند فقدان جهاز الـ MFA
--    مالك أساسي معيَّن     5
--    مُدقَّق آخر 90 يومًا    5
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_account_health AS
SELECT
  a.id,
  a.asset_id,
  bu.code                       AS bu_code,
  bu.name_ar                    AS bu_name,
  a.platform,
  a.handle,
  a.status,
  a.is_owned_by_company,
  a.email_type,
  a.mfa_enabled,
  a.recovery_codes_vaulted,
  op.full_name                  AS owner_primary,
  ob.full_name                  AS owner_backup,
  a.last_audited_at,
  a.last_post_at,

  (
      CASE WHEN a.is_owned_by_company                        THEN 30 ELSE 0 END
    + CASE WHEN a.mfa_enabled                                THEN 20 ELSE 0 END
    + CASE WHEN a.email_type IN ('corporate','group_alias')  THEN 15 ELSE 0 END
    + CASE WHEN a.owner_backup_id IS NOT NULL                THEN 15 ELSE 0 END
    + CASE WHEN a.recovery_codes_vaulted                     THEN 10 ELSE 0 END
    + CASE WHEN a.owner_primary_id IS NOT NULL               THEN  5 ELSE 0 END
    + CASE WHEN a.last_audited_at > now() - interval '90 days' THEN 5 ELSE 0 END
  )::int                        AS health_score,

  -- تصنيف تشغيلي
  CASE
    WHEN (CASE WHEN a.is_owned_by_company THEN 30 ELSE 0 END
        + CASE WHEN a.mfa_enabled THEN 20 ELSE 0 END
        + CASE WHEN a.email_type IN ('corporate','group_alias') THEN 15 ELSE 0 END
        + CASE WHEN a.owner_backup_id IS NOT NULL THEN 15 ELSE 0 END
        + CASE WHEN a.recovery_codes_vaulted THEN 10 ELSE 0 END
        + CASE WHEN a.owner_primary_id IS NOT NULL THEN 5 ELSE 0 END
        + CASE WHEN a.last_audited_at > now() - interval '90 days' THEN 5 ELSE 0 END) >= 85
      THEN 'healthy'
    WHEN (CASE WHEN a.is_owned_by_company THEN 30 ELSE 0 END
        + CASE WHEN a.mfa_enabled THEN 20 ELSE 0 END
        + CASE WHEN a.email_type IN ('corporate','group_alias') THEN 15 ELSE 0 END
        + CASE WHEN a.owner_backup_id IS NOT NULL THEN 15 ELSE 0 END
        + CASE WHEN a.recovery_codes_vaulted THEN 10 ELSE 0 END
        + CASE WHEN a.owner_primary_id IS NOT NULL THEN 5 ELSE 0 END
        + CASE WHEN a.last_audited_at > now() - interval '90 days' THEN 5 ELSE 0 END) >= 60
      THEN 'at_risk'
    ELSE 'critical'
  END                           AS health_band,

  -- أعلام قابلة للتصفية في Metabase
  ARRAY_REMOVE(ARRAY[
    CASE WHEN NOT a.is_owned_by_company        THEN 'not_company_owned' END,
    CASE WHEN a.email_type = 'personal'        THEN 'personal_email'    END,
    CASE WHEN a.email_type = 'unknown'         THEN 'email_unknown'     END,
    CASE WHEN NOT a.mfa_enabled                THEN 'no_mfa'            END,
    CASE WHEN a.owner_backup_id IS NULL        THEN 'no_backup_owner'   END,
    CASE WHEN a.owner_primary_id IS NULL       THEN 'no_owner'          END,
    CASE WHEN NOT a.recovery_codes_vaulted     THEN 'no_recovery_codes' END,
    CASE WHEN a.last_audited_at IS NULL
           OR a.last_audited_at < now() - interval '90 days'
                                               THEN 'audit_overdue'     END,
    CASE WHEN a.last_post_at IS NULL
           OR a.last_post_at < now() - interval '60 days'
                                               THEN 'dormant_content'   END,
    CASE WHEN a.platform_internal_id IS NULL   THEN 'no_platform_id'    END,
    CASE WHEN a.is_api_connected
          AND a.token_expires_at IS NOT NULL
          AND a.token_expires_at < now() + interval '14 days'
                                               THEN 'token_expiring'    END
  ], NULL)                      AS compliance_flags

FROM accounts a
JOIN business_units bu ON bu.id = a.business_unit_id
LEFT JOIN people op    ON op.id = a.owner_primary_id
LEFT JOIN people ob    ON ob.id = a.owner_backup_id
WHERE a.status <> 'archived';

-- -----------------------------------------------------------------------------
-- v_offboarding_open — حالات المغادرة المفتوحة  ⭐ أهم View في النظام
-- -----------------------------------------------------------------------------
--  يجيب سؤالين مختلفين لا يجب خلطهما:
--    1) صلاحيات لم تُسحب بعد لشخص مغادر  (access_grants)
--    2) أصول بقيت بلا مالك بعد مغادرته   (accounts.owner_primary_id)
--  السؤال الثاني هو الأخطر ويُنسى دائمًا — سحب الصلاحية لا يعيّن مالكًا جديدًا.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_offboarding_open AS
-- 1) صلاحيات ما زالت نشطة في السجل
SELECT
  'open_grant'                        AS issue_type,
  'critical'                          AS severity,
  p.id                                AS person_id,
  p.full_name,
  p.email,
  p.employment_status,
  p.departed_on,
  p.notice_started_on,
  a.id                                AS account_id,
  a.asset_id,
  a.platform::text,
  a.handle,
  g.role::text                        AS detail,
  g.granted_at                        AS since,
  EXTRACT(DAY FROM now() - coalesce(p.departed_on::timestamptz, p.notice_started_on::timestamptz, now()))::int
                                      AS days_open,
  'اسحب صلاحية ' || g.role || ' من ' || a.handle || ' على ' || a.platform
                                      AS required_action
FROM people p
JOIN access_grants g ON g.person_id = p.id AND g.status = 'active'
JOIN accounts a      ON a.id = g.account_id AND a.status <> 'archived'
WHERE p.employment_status IN ('departed','notice_period')

UNION ALL

-- 1b) 🔴🔴 الحالة الأخطر: السجل يقول "مسحوبة" لكن لم تُنفَّذ على المنصة.
--     الشخص المغادر لا يزال أدمن فعلي. الـ trigger سحبها في القاعدة فقط.
--     هذا الفرع هو ما يمنع النظام من الكذب على نفسه.
SELECT
  'revoked_not_enforced'              AS issue_type,
  'critical'                          AS severity,
  p.id, p.full_name, p.email, p.employment_status, p.departed_on, p.notice_started_on,
  a.id, a.asset_id, a.platform::text, a.handle,
  g.role::text                        AS detail,
  g.revoked_at                        AS since,
  EXTRACT(DAY FROM now() - g.revoked_at)::int AS days_open,
  '🔴 نُفِّذ في السجل فقط — ادخل ' || a.platform || ' واسحب ' || g.role
    || ' من ' || a.handle || ' فعليًا، ثم املأ platform_revoked_at'
                                      AS required_action
FROM access_grants g
JOIN people p   ON p.id = g.person_id
JOIN accounts a ON a.id = g.account_id AND a.status <> 'archived'
WHERE g.status = 'revoked'
  AND g.platform_revoked_at IS NULL

UNION ALL

-- 2) أصول بلا مالك بسبب مغادرة
SELECT
  'orphaned_asset'                    AS issue_type,
  'critical'                          AS severity,
  p.id, p.full_name, p.email, p.employment_status, p.departed_on, p.notice_started_on,
  a.id, a.asset_id, a.platform::text, a.handle,
  'owner_primary'                     AS detail,
  a.updated_at                        AS since,
  EXTRACT(DAY FROM now() - coalesce(p.departed_on::timestamptz, now()))::int AS days_open,
  'عيّن مالكًا أساسيًا جديدًا للأصل ' || a.asset_id AS required_action
FROM people p
JOIN accounts a ON a.owner_primary_id = p.id AND a.status <> 'archived'
WHERE p.employment_status = 'departed'

UNION ALL

-- 3) أصول مربوطة ببريد شخصي لشخص مغادر — أخطر حالة ممكنة
SELECT
  'departed_personal_email'           AS issue_type,
  'critical'                          AS severity,
  p.id, p.full_name, p.email, p.employment_status, p.departed_on, p.notice_started_on,
  a.id, a.asset_id, a.platform::text, a.handle,
  a.linked_email::text                AS detail,
  a.updated_at                        AS since,
  EXTRACT(DAY FROM now() - coalesce(p.departed_on::timestamptz, now()))::int AS days_open,
  '🔴 الأصل ' || a.asset_id || ' مربوط ببريد شخصي لشخص مغادر — ابدأ إجراء الاسترجاع فورًا'
                                      AS required_action
FROM people p
JOIN accounts a ON a.linked_email = p.email AND a.status <> 'archived'
WHERE p.employment_status = 'departed'
  AND a.email_type = 'personal';

-- -----------------------------------------------------------------------------
-- v_critical_risk — الحسابات التي تحتاج تدخّلًا الآن
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_critical_risk AS
SELECT
  h.*,
  CASE
    WHEN NOT h.is_owned_by_company AND h.email_type = 'personal' THEN 1
    WHEN NOT h.is_owned_by_company                               THEN 2
    WHEN h.email_type = 'personal'                               THEN 3
    WHEN NOT h.mfa_enabled                                       THEN 4
    WHEN h.owner_backup_id_missing                               THEN 5
    ELSE 9
  END AS fix_priority
FROM (
  SELECT v.*, (v.owner_backup IS NULL) AS owner_backup_id_missing
  FROM v_account_health v
) h
WHERE h.health_band IN ('critical','at_risk')
ORDER BY fix_priority, h.health_score;

-- -----------------------------------------------------------------------------
-- v_dormant_accounts — حسابات خامدة (خطر انتحال الهوية + هدر ترخيص)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_dormant_accounts AS
SELECT
  a.id, a.asset_id, bu.code AS bu_code, a.platform, a.handle,
  a.followers_count,
  a.last_post_at,
  EXTRACT(DAY FROM now() - a.last_post_at)::int AS days_since_post,
  a.status,
  CASE
    WHEN a.last_post_at IS NULL                      THEN 'never_posted'
    WHEN a.last_post_at < now() - interval '180 days' THEN 'dormant_180'
    WHEN a.last_post_at < now() - interval '90 days'  THEN 'dormant_90'
    ELSE 'dormant_60'
  END AS dormancy_band,
  -- حساب خامد + متابعون كثيرون = هدف جاذب للاختراق
  CASE WHEN a.followers_count > 5000 AND NOT a.mfa_enabled
       THEN true ELSE false END AS high_value_unprotected
FROM accounts a
JOIN business_units bu ON bu.id = a.business_unit_id
WHERE a.status IN ('active','dormant')
  AND (a.last_post_at IS NULL OR a.last_post_at < now() - interval '60 days');

-- -----------------------------------------------------------------------------
-- v_agency_access_expiring — صلاحيات أطراف خارجية على وشك الانتهاء أو أبدية
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_agency_access_expiring AS
SELECT
  p.full_name, p.email, p.employment_status,
  a.asset_id, a.platform, a.handle,
  g.role, g.granted_at, g.expires_at,
  CASE
    WHEN g.expires_at IS NULL THEN 'no_expiry_set'   -- 🔴 صلاحية أبدية
    WHEN g.expires_at < now() THEN 'expired_not_revoked'
    ELSE 'expiring_soon'
  END AS condition,
  CASE WHEN g.expires_at IS NULL THEN 'critical' ELSE 'high' END AS severity
FROM access_grants g
JOIN people p   ON p.id = g.person_id
JOIN accounts a ON a.id = g.account_id
WHERE g.status = 'active'
  AND (p.is_external = true OR g.role = 'agency')
  AND (g.expires_at IS NULL OR g.expires_at < now() + interval '30 days');

-- -----------------------------------------------------------------------------
-- v_governance_kpi — صف واحد للوحة التنفيذية
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_governance_kpi AS
SELECT
  (SELECT count(*) FROM accounts WHERE status <> 'archived')            AS total_accounts,
  (SELECT round(avg(health_score),1) FROM v_account_health)             AS avg_health_score,
  (SELECT count(*) FROM v_account_health WHERE health_band='healthy')   AS healthy_count,
  (SELECT count(*) FROM v_account_health WHERE health_band='at_risk')   AS at_risk_count,
  (SELECT count(*) FROM v_account_health WHERE health_band='critical')  AS critical_count,
  (SELECT round(100.0*count(*) FILTER (WHERE is_owned_by_company)/nullif(count(*),0),1)
     FROM accounts WHERE status <> 'archived')                          AS pct_company_owned,
  (SELECT round(100.0*count(*) FILTER (WHERE mfa_enabled)/nullif(count(*),0),1)
     FROM accounts WHERE status <> 'archived')                          AS pct_mfa_enabled,
  (SELECT round(100.0*count(*) FILTER (WHERE email_type IN ('corporate','group_alias'))
                /nullif(count(*),0),1)
     FROM accounts WHERE status <> 'archived')                          AS pct_corporate_email,
  (SELECT count(*) FROM v_offboarding_open)                             AS open_offboarding_issues,
  -- 🔴 المؤشر الذي يجب أن يكون صفرًا دائمًا: قرارات سحب لم تُنفَّذ على المنصات
  (SELECT count(*) FROM access_grants
     WHERE status='revoked' AND platform_revoked_at IS NULL)            AS revocations_not_enforced,
  (SELECT count(*) FROM v_dormant_accounts)                             AS dormant_accounts,
  (SELECT count(*) FROM v_agency_access_expiring
     WHERE condition = 'no_expiry_set')                                 AS perpetual_agency_grants,
  (SELECT count(*) FROM platform_apps WHERE review_status = 'approved') AS apps_approved,
  (SELECT count(*) FROM platform_apps
     WHERE review_status IN ('submitted','in_review'))                  AS apps_pending_review;

COMMIT;
