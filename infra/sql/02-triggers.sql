-- =============================================================================
--  02-triggers.sql — التدقيق التلقائي + منطق الحماية
-- =============================================================================
--  المبدأ: الحوكمة لا تُطبَّق في طبقة التطبيق. تُطبَّق في القاعدة.
--  أي شخص يعدّل عبر NocoDB أو psql أو n8n — كله يمرّ من هنا.
-- =============================================================================

BEGIN;
SET search_path TO governance, public;

-- -----------------------------------------------------------------------------
-- تحديث updated_at تلقائيًا
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION governance.touch_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;

CREATE TRIGGER trg_bu_touch    BEFORE UPDATE ON business_units
  FOR EACH ROW EXECUTE FUNCTION governance.touch_updated_at();
CREATE TRIGGER trg_people_touch BEFORE UPDATE ON people
  FOR EACH ROW EXECUTE FUNCTION governance.touch_updated_at();
CREATE TRIGGER trg_acc_touch   BEFORE UPDATE ON accounts
  FOR EACH ROW EXECUTE FUNCTION governance.touch_updated_at();
CREATE TRIGGER trg_papps_touch BEFORE UPDATE ON platform_apps
  FOR EACH ROW EXECUTE FUNCTION governance.touch_updated_at();

-- -----------------------------------------------------------------------------
-- التدقيق العام: يسجّل الأعمدة التي تغيّرت فعلًا فقط
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION governance.audit_row()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  v_old   jsonb;
  v_new   jsonb;
  v_cols  text[];
  v_id    text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_new := to_jsonb(NEW);
    v_id  := (v_new ->> 'id');
    INSERT INTO governance.audit_log(table_name, record_id, action, new_values)
    VALUES (TG_TABLE_NAME, v_id, 'INSERT', v_new);
    RETURN NEW;

  ELSIF TG_OP = 'UPDATE' THEN
    v_old := to_jsonb(OLD);
    v_new := to_jsonb(NEW);

    -- استخرج أسماء الأعمدة المتغيّرة فقط (يقلّل حجم السجل بشكل كبير)
    SELECT array_agg(key ORDER BY key) INTO v_cols
    FROM jsonb_each(v_new) n
    WHERE n.value IS DISTINCT FROM (v_old -> n.key)
      AND n.key <> 'updated_at';

    IF v_cols IS NULL THEN
      RETURN NEW;   -- تغيير صوري، لا تسجّله
    END IF;

    INSERT INTO governance.audit_log(
      table_name, record_id, action, changed_cols, old_values, new_values)
    VALUES (
      TG_TABLE_NAME, (v_new ->> 'id'), 'UPDATE', v_cols,
      -- سجّل القيم القديمة/الجديدة للأعمدة المتغيّرة فقط
      (SELECT jsonb_object_agg(k, v_old -> k) FROM unnest(v_cols) k),
      (SELECT jsonb_object_agg(k, v_new -> k) FROM unnest(v_cols) k)
    );
    RETURN NEW;

  ELSIF TG_OP = 'DELETE' THEN
    v_old := to_jsonb(OLD);
    INSERT INTO governance.audit_log(table_name, record_id, action, old_values)
    VALUES (TG_TABLE_NAME, (v_old ->> 'id'), 'DELETE', v_old);
    RETURN OLD;
  END IF;
  RETURN NULL;
END $$;

CREATE TRIGGER trg_audit_accounts
  AFTER INSERT OR UPDATE OR DELETE ON accounts
  FOR EACH ROW EXECUTE FUNCTION governance.audit_row();

CREATE TRIGGER trg_audit_grants
  AFTER INSERT OR UPDATE OR DELETE ON access_grants
  FOR EACH ROW EXECUTE FUNCTION governance.audit_row();

CREATE TRIGGER trg_audit_people
  AFTER INSERT OR UPDATE OR DELETE ON people
  FOR EACH ROW EXECUTE FUNCTION governance.audit_row();

CREATE TRIGGER trg_audit_papps
  AFTER INSERT OR UPDATE OR DELETE ON platform_apps
  FOR EACH ROW EXECUTE FUNCTION governance.audit_row();

-- -----------------------------------------------------------------------------
-- 🔴 حماية: لا يُسمح بحذف حساب. يُؤرشف فقط.
--    السبب: حذف السجل يمحو تاريخ الملكية — وهو بالضبط الشيء الذي بنينا
--    النظام كله لحفظه. والحذف عن طريق الخطأ في NocoDB سهل جدًا.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION governance.deny_account_delete()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION
    'لا يمكن حذف الأصل %. حدّث status إلى ''archived'' بدلًا من ذلك.', OLD.asset_id;
END $$;

CREATE TRIGGER trg_acc_no_delete BEFORE DELETE ON accounts
  FOR EACH ROW EXECUTE FUNCTION governance.deny_account_delete();

-- -----------------------------------------------------------------------------
-- سحب الصلاحيات عند تسجيل مغادرة شخص.
--
-- 🔴 تحذير معماري (كشفه اختبار T9 في 99-test-governance.sql):
--    هذا الـ trigger يغيّر status إلى 'revoked' في القاعدة فقط.
--    هو لا يسحب — ولا يمكنه أن يسحب — الصلاحية من فيسبوك أو لينكدإن.
--    لذلك يترك platform_revoked_at فارغًا عن قصد، فتظهر الصلاحية في
--    v_offboarding_open تحت 'revoked_not_enforced' حتى ينفّذها إنسان
--    على المنصة ويسجّل الإثبات.
--    الخطر الذي نتجنّبه: نظام يقول "تم" بينما الشخص المغادر لا يزال أدمن.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION governance.cascade_departure()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  v_count integer;
BEGIN
  IF NEW.employment_status = 'departed'
     AND OLD.employment_status <> 'departed' THEN

    UPDATE access_grants
       SET status        = 'revoked',
           revoked_at    = now(),
           revoke_reason = 'auto: employment_status -> departed (PENDING platform enforcement)'
           -- platform_revoked_at يُترك NULL عن قصد. راجع التحذير أعلاه.
     WHERE person_id = NEW.id
       AND status    = 'active';

    GET DIAGNOSTICS v_count = ROW_COUNT;

    -- سجّل حدثًا حتى لو لم توجد صلاحيات (غياب الصلاحيات نفسه معلومة)
    INSERT INTO governance.alert_log(alert_key, alert_type, severity, entity_id, payload)
    VALUES (
      'departure:' || NEW.id::text,
      'employee_departed',
      CASE WHEN v_count > 0 THEN 'critical' ELSE 'medium' END,
      NEW.id::text,
      jsonb_build_object(
        'person',          NEW.full_name,
        'email',           NEW.email,
        'grants_revoked',  v_count,
        'departed_on',     NEW.departed_on,
        -- 🔴 هذه هي قائمة المهام اليدوية الفعلية على المنصات.
        --    السجل حدّث نفسه؛ المنصات لم تتحدّث.
        'platform_actions_required', (
          SELECT coalesce(jsonb_agg(jsonb_build_object(
                   'platform', a.platform, 'handle', a.handle,
                   'asset_id', a.asset_id, 'role', g.role)), '[]'::jsonb)
          FROM access_grants g JOIN accounts a ON a.id = g.account_id
          WHERE g.person_id = NEW.id
            AND g.status = 'revoked'
            AND g.platform_revoked_at IS NULL
        ),
        -- 🔴 هذه هي الحسابات التي كان هذا الشخص مالكها الأساسي.
        --    سحب الصلاحية لا يحلّها — لازم إعادة تعيين مالك.
        'accounts_orphaned', (
          SELECT coalesce(jsonb_agg(jsonb_build_object(
                   'asset_id', a.asset_id, 'handle', a.handle, 'platform', a.platform)), '[]'::jsonb)
          FROM accounts a
          WHERE a.owner_primary_id = NEW.id AND a.status <> 'archived'
        )
      )
    );
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER trg_people_departure AFTER UPDATE ON people
  FOR EACH ROW EXECUTE FUNCTION governance.cascade_departure();

-- -----------------------------------------------------------------------------
-- منع تعارض منطقي: لا يمكن تعيين شخص مغادر كمالك لأصل
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION governance.validate_account_owners()
RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
  v_status employment_status_t;
BEGIN
  IF NEW.owner_primary_id IS NOT NULL THEN
    SELECT employment_status INTO v_status FROM people WHERE id = NEW.owner_primary_id;
    IF v_status = 'departed' THEN
      RAISE EXCEPTION 'لا يمكن تعيين شخص مغادر كمالك أساسي للأصل %', NEW.asset_id;
    END IF;
  END IF;

  IF NEW.owner_backup_id IS NOT NULL THEN
    SELECT employment_status INTO v_status FROM people WHERE id = NEW.owner_backup_id;
    IF v_status = 'departed' THEN
      RAISE EXCEPTION 'لا يمكن تعيين شخص مغادر كمالك احتياطي للأصل %', NEW.asset_id;
    END IF;
  END IF;

  RETURN NEW;
END $$;

CREATE TRIGGER trg_acc_validate_owners BEFORE INSERT OR UPDATE ON accounts
  FOR EACH ROW EXECUTE FUNCTION governance.validate_account_owners();

COMMIT;
