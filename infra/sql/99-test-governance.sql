-- =============================================================================
--  99-test-governance.sql — اختبار وظيفي لمنطق الحوكمة
-- =============================================================================
--  شغّله على قاعدة اختبار فقط (لا على الإنتاج):
--     psql -d gov_test -f 99-test-governance.sql
--  يفشل بصوت عالٍ لو أي قاعدة حوكمة انكسرت.
-- =============================================================================

SET search_path TO governance, public;
\set ON_ERROR_STOP on

-- ---------- بيانات تجريبية ----------------------------------------------------
INSERT INTO business_units (id, code, name_ar, name_en, legal_entity) VALUES
  ('11111111-1111-1111-1111-111111111111','ABC','مصنع ألفا','Alpha Mfg','Alpha Industries LLC'),
  ('22222222-2222-2222-2222-222222222222','XYZ','تجزئة زيتا','Zeta Retail','Zeta Trading LLC');

INSERT INTO people (id, employee_code, full_name, email, business_unit_id, job_title, employment_status, is_external) VALUES
  ('aaaaaaaa-0000-0000-0000-000000000001','E001','سارة منصور','sara@company.com','11111111-1111-1111-1111-111111111111','Social Lead','active',false),
  ('aaaaaaaa-0000-0000-0000-000000000002','E002','كريم فؤاد','karim@company.com','11111111-1111-1111-1111-111111111111','Content Editor','active',false),
  ('aaaaaaaa-0000-0000-0000-000000000003','E003','منى راشد','mona@company.com','22222222-2222-2222-2222-222222222222','Brand Manager','active',false),
  ('aaaaaaaa-0000-0000-0000-000000000004',NULL ,'وكالة نوفا','ops@nova-agency.com',NULL,'Agency','agency',true);

-- حساب مثالي (يجب أن يحصل على 100)
INSERT INTO accounts (asset_id, business_unit_id, platform, handle, platform_internal_id,
    is_owned_by_company, email_type, linked_email, owner_primary_id, owner_backup_id,
    mfa_enabled, mfa_method, recovery_codes_vaulted, status, last_audited_at, last_post_at, followers_count)
VALUES ('ABC-MFG-IG-01','11111111-1111-1111-1111-111111111111','instagram','alpha_mfg','17841400000000001',
    true,'corporate','social@company.com','aaaaaaaa-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000002',
    true,'totp',true,'active', now() - interval '10 days', now() - interval '2 days', 24000);

-- حساب كارثي (ملكية شخصية + بريد شخصي + بلا MFA + بلا احتياطي)
INSERT INTO accounts (asset_id, business_unit_id, platform, handle,
    is_owned_by_company, email_type, linked_email, owner_primary_id,
    mfa_enabled, recovery_codes_vaulted, status, last_post_at, followers_count)
VALUES ('XYZ-RET-FB-01','22222222-2222-2222-2222-222222222222','facebook','zeta_retail',
    false,'personal','mona@company.com','aaaaaaaa-0000-0000-0000-000000000003',
    false,false,'active', now() - interval '200 days', 9000);

-- حساب متوسط
INSERT INTO accounts (asset_id, business_unit_id, platform, handle, platform_internal_id,
    is_owned_by_company, email_type, linked_email, owner_primary_id, owner_backup_id,
    mfa_enabled, mfa_method, recovery_codes_vaulted, status, last_post_at)
VALUES ('ABC-MFG-TT-01','11111111-1111-1111-1111-111111111111','tiktok','alpha_tt','7100000000000001',
    true,'group_alias','social-team@company.com','aaaaaaaa-0000-0000-0000-000000000002',NULL,
    true,'totp',false,'active', now() - interval '5 days');

-- صلاحيات
INSERT INTO access_grants (account_id, person_id, role, status, expires_at)
SELECT a.id,'aaaaaaaa-0000-0000-0000-000000000003','admin','active',NULL
FROM accounts a WHERE a.asset_id='XYZ-RET-FB-01';

INSERT INTO access_grants (account_id, person_id, role, status, expires_at)
SELECT a.id,'aaaaaaaa-0000-0000-0000-000000000004','agency','active',NULL   -- 🔴 بلا انتهاء
FROM accounts a WHERE a.asset_id='ABC-MFG-IG-01';

INSERT INTO access_grants (account_id, person_id, role, status, expires_at)
SELECT a.id,'aaaaaaaa-0000-0000-0000-000000000002','editor','active', now() + interval '365 days'
FROM accounts a WHERE a.asset_id='ABC-MFG-IG-01';

\echo ''
\echo '=============== TEST 1: Health Score ==============='
SELECT asset_id, health_score, health_band, array_to_string(compliance_flags,', ') AS flags
FROM v_account_health ORDER BY health_score DESC;

DO $$
DECLARE s int;
BEGIN
  SELECT health_score INTO s FROM v_account_health WHERE asset_id='ABC-MFG-IG-01';
  IF s <> 100 THEN RAISE EXCEPTION 'FAIL T1a: perfect account scored % (expected 100)', s; END IF;

  SELECT health_score INTO s FROM v_account_health WHERE asset_id='XYZ-RET-FB-01';
  -- 0 ملكية + 0 mfa + 0 بريد + 0 احتياطي + 0 أكواد + 5 مالك أساسي + 0 تدقيق = 5
  IF s <> 5 THEN RAISE EXCEPTION 'FAIL T1b: disaster account scored % (expected 5)', s; END IF;

  SELECT health_score INTO s FROM v_account_health WHERE asset_id='ABC-MFG-TT-01';
  -- 30 + 20 + 15 + 0 + 0 + 5 + 0 = 70
  IF s <> 70 THEN RAISE EXCEPTION 'FAIL T1c: mid account scored % (expected 70)', s; END IF;

  RAISE NOTICE 'PASS T1: health scores correct (100 / 70 / 5)';
END $$;

\echo ''
\echo '=============== TEST 2: append-only audit_log ==============='
DO $$
BEGIN
  BEGIN
    UPDATE audit_log SET action='TAMPERED' WHERE id=(SELECT min(id) FROM audit_log);
    RAISE EXCEPTION 'FAIL T2: audit_log UPDATE was allowed!';
  EXCEPTION WHEN raise_exception THEN
    IF sqlerrm LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS T2a: audit_log UPDATE blocked';
  END;
  BEGIN
    DELETE FROM audit_log WHERE id=(SELECT min(id) FROM audit_log);
    RAISE EXCEPTION 'FAIL T2: audit_log DELETE was allowed!';
  EXCEPTION WHEN raise_exception THEN
    IF sqlerrm LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS T2b: audit_log DELETE blocked';
  END;
END $$;

\echo ''
\echo '=============== TEST 3: account delete is blocked ==============='
DO $$
BEGIN
  BEGIN
    DELETE FROM accounts WHERE asset_id='ABC-MFG-IG-01';
    RAISE EXCEPTION 'FAIL T3: account DELETE was allowed!';
  EXCEPTION WHEN raise_exception THEN
    IF sqlerrm LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS T3: account DELETE blocked (archive instead)';
  END;
END $$;

\echo ''
\echo '=============== TEST 4: audit trigger records changes ==============='
UPDATE accounts SET mfa_enabled=true, mfa_method='totp' WHERE asset_id='XYZ-RET-FB-01';
SELECT table_name, action, array_to_string(changed_cols,', ') AS cols
FROM audit_log WHERE table_name='accounts' AND action='UPDATE'
ORDER BY id DESC LIMIT 1;

DO $$
DECLARE c text[];
BEGIN
  SELECT changed_cols INTO c FROM audit_log
  WHERE table_name='accounts' AND action='UPDATE' ORDER BY id DESC LIMIT 1;
  IF NOT ('mfa_enabled' = ANY(c)) THEN
    RAISE EXCEPTION 'FAIL T4: mfa_enabled not captured in changed_cols (%)', c;
  END IF;
  RAISE NOTICE 'PASS T4: audit captured changed columns only';
END $$;
-- ارجع الحالة
UPDATE accounts SET mfa_enabled=false, mfa_method=NULL WHERE asset_id='XYZ-RET-FB-01';

\echo ''
\echo '=============== TEST 5: departure cascade ==============='
UPDATE people
   SET employment_status='departed', departed_on=current_date
 WHERE id='aaaaaaaa-0000-0000-0000-000000000003';

SELECT issue_type, severity, full_name, asset_id, platform, required_action
FROM v_offboarding_open ORDER BY issue_type;

DO $$
DECLARE
  n_grants int; n_orphan int; n_pers int; n_alert int; n_unenforced int;
BEGIN
  SELECT count(*) INTO n_grants FROM access_grants
    WHERE person_id='aaaaaaaa-0000-0000-0000-000000000003' AND status='revoked';
  IF n_grants < 1 THEN RAISE EXCEPTION 'FAIL T5a: grants not auto-revoked'; END IF;

  -- 🔴 الاختبار الحرج: الصلاحية المسحوبة في السجل يجب أن تظهر كـ "غير منفَّذة"
  --    حتى ينفّذها إنسان على المنصة. لو لم تظهر، فالنظام يكذب.
  SELECT count(*) INTO n_unenforced FROM v_offboarding_open
    WHERE issue_type='revoked_not_enforced';
  IF n_unenforced < 1 THEN
    RAISE EXCEPTION 'FAIL T5e: revoked grant not flagged as unenforced — النظام يكذب!';
  END IF;

  SELECT count(*) INTO n_orphan FROM v_offboarding_open WHERE issue_type='orphaned_asset';
  IF n_orphan < 1 THEN RAISE EXCEPTION 'FAIL T5b: orphaned asset not detected'; END IF;

  SELECT count(*) INTO n_pers FROM v_offboarding_open WHERE issue_type='departed_personal_email';
  IF n_pers < 1 THEN RAISE EXCEPTION 'FAIL T5c: departed personal-email asset not detected'; END IF;

  SELECT count(*) INTO n_alert FROM alert_log WHERE alert_type='employee_departed';
  IF n_alert < 1 THEN RAISE EXCEPTION 'FAIL T5d: no alert row generated'; END IF;

  RAISE NOTICE 'PASS T5: departure cascade (revoked=% unenforced=% orphan=% personal_email=% alerts=%)',
    n_grants, n_unenforced, n_orphan, n_pers, n_alert;
END $$;

\echo ''
\echo '--- TEST 5f: تنفيذ السحب فعليًا على المنصة يُغلق البند ---'
UPDATE access_grants g
   SET platform_revoked_at = now(),
       platform_revoked_by = 'aaaaaaaa-0000-0000-0000-000000000001',
       platform_revoke_evidence = 'TICKET-4471 + screenshot'
 WHERE g.person_id = 'aaaaaaaa-0000-0000-0000-000000000003'
   AND g.status = 'revoked';

DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM v_offboarding_open WHERE issue_type='revoked_not_enforced';
  IF n <> 0 THEN
    RAISE EXCEPTION 'FAIL T5f: still % unenforced after platform revocation', n;
  END IF;
  RAISE NOTICE 'PASS T5f: closing the loop clears the item';
END $$;

\echo ''
\echo '--- alert payload (accounts_orphaned يجب ألا يكون فارغًا) ---'
SELECT severity, payload->>'person' AS person,
       payload->>'grants_revoked' AS revoked,
       jsonb_pretty(payload->'accounts_orphaned') AS orphaned
FROM alert_log WHERE alert_type='employee_departed' ORDER BY id DESC LIMIT 1;

\echo ''
\echo '=============== TEST 6: departed person cannot own an asset ==============='
DO $$
BEGIN
  BEGIN
    UPDATE accounts SET owner_backup_id='aaaaaaaa-0000-0000-0000-000000000003'
     WHERE asset_id='ABC-MFG-TT-01';
    RAISE EXCEPTION 'FAIL T6: assigned a departed person as owner!';
  EXCEPTION WHEN raise_exception THEN
    IF sqlerrm LIKE 'FAIL%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS T6: departed person rejected as owner';
  END;
END $$;

\echo ''
\echo '=============== TEST 7: constraints ==============='
DO $$
BEGIN
  -- نفس الشخص مالك أساسي واحتياطي
  BEGIN
    UPDATE accounts SET owner_backup_id=owner_primary_id WHERE asset_id='ABC-MFG-IG-01';
    RAISE EXCEPTION 'FAIL T7a: same person as primary AND backup owner allowed!';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T7a: owners must differ';
  END;

  -- asset_id بصيغة خاطئة
  BEGIN
    INSERT INTO accounts (asset_id, business_unit_id, platform, handle)
    VALUES ('bad id!','11111111-1111-1111-1111-111111111111','x','t');
    RAISE EXCEPTION 'FAIL T7b: malformed asset_id accepted!';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T7b: asset_id format enforced';
  END;

  -- MFA مفعّل بلا طريقة
  BEGIN
    INSERT INTO accounts (asset_id, business_unit_id, platform, handle, mfa_enabled)
    VALUES ('ABC-MFG-LI-01','11111111-1111-1111-1111-111111111111','linkedin','t',true);
    RAISE EXCEPTION 'FAIL T7c: mfa_enabled without mfa_method accepted!';
  EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS T7c: mfa_method required when enabled';
  END;

  -- تكرار platform_internal_id على نفس المنصة
  BEGIN
    INSERT INTO accounts (asset_id, business_unit_id, platform, handle, platform_internal_id)
    VALUES ('ABC-MFG-IG-99','11111111-1111-1111-1111-111111111111','instagram','dup','17841400000000001');
    RAISE EXCEPTION 'FAIL T7d: duplicate platform_internal_id accepted!';
  EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS T7d: platform_internal_id unique per platform';
  END;
END $$;

\echo ''
\echo '=============== TEST 8: agency perpetual grants ==============='
SELECT full_name, asset_id, role, condition, severity FROM v_agency_access_expiring;

DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM v_agency_access_expiring WHERE condition='no_expiry_set';
  IF n < 1 THEN RAISE EXCEPTION 'FAIL T8: perpetual agency grant not flagged'; END IF;
  RAISE NOTICE 'PASS T8: % perpetual agency grant(s) flagged', n;
END $$;

\echo ''
\echo '=============== TEST 9: dormant + KPI ==============='
SELECT asset_id, days_since_post, dormancy_band, high_value_unprotected
FROM v_dormant_accounts ORDER BY days_since_post DESC NULLS FIRST;

SELECT * FROM v_governance_kpi \gx

DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM v_governance_kpi;
  IF r.total_accounts <> 3 THEN RAISE EXCEPTION 'FAIL T9a: total_accounts=%', r.total_accounts; END IF;

  -- بعد T5f بقي بندان: الأصل بلا مالك + الأصل المربوط ببريد شخصي لمغادر.
  -- ملاحظة: كلاهما لا يُغلق بسحب الصلاحية — يحتاج تعيين مالك واسترجاع البريد.
  IF r.open_offboarding_issues <> 2 THEN
    RAISE EXCEPTION 'FAIL T9b: expected 2 open offboarding issues, got %', r.open_offboarding_issues;
  END IF;

  -- 🔴 هذا المؤشر يجب أن يكون صفرًا في الإنتاج دائمًا
  IF r.revocations_not_enforced <> 0 THEN
    RAISE EXCEPTION 'FAIL T9c: revocations_not_enforced=% (should be 0 after T5f)',
      r.revocations_not_enforced;
  END IF;

  IF r.perpetual_agency_grants < 1 THEN RAISE EXCEPTION 'FAIL T9d: perpetual=%', r.perpetual_agency_grants; END IF;
  RAISE NOTICE 'PASS T9: KPI row consistent (accounts=% offboarding=% unenforced=% mfa=%%%)',
    r.total_accounts, r.open_offboarding_issues, r.revocations_not_enforced, r.pct_mfa_enabled;
END $$;

\echo ''
\echo '=============== TEST 10: critical risk ordering ==============='
SELECT asset_id, health_score, fix_priority FROM v_critical_risk;

DO $$
DECLARE first_asset text;
BEGIN
  SELECT asset_id INTO first_asset FROM v_critical_risk LIMIT 1;
  IF first_asset <> 'XYZ-RET-FB-01' THEN
    RAISE EXCEPTION 'FAIL T10: worst account should rank first, got %', first_asset;
  END IF;
  RAISE NOTICE 'PASS T10: risk prioritization correct';
END $$;

\echo ''
\echo '████████  ALL GOVERNANCE TESTS PASSED  ████████'
