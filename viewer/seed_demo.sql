-- ==============================================================================
--  seed_demo.sql — بيانات عرض واقعية للاستعراض المباشر
-- ==============================================================================
--  🔴 ده ملف عرض فقط. لا يُشغَّل على الإنتاج أبدًا.
--     الغرض: تعبئة القاعدة بحالات مخاطر حقيقية عشان اللوحات تُظهر
--     شغلها. قاعدة فيها 3 حسابات سليمة بتخلّي كل اللوحات فاضية —
--     وده ما بيثبتش إن منطق الحوكمة شغّال.
--
--  الحالات المزروعة عن قصد (كل واحدة تمثّل خطرًا حقيقيًا):
--     · حساب بلا 2FA وبإيميل شخصي  ⇒ Health Score منخفض
--     · موظّف خرج وصلاحيته لسه فعّالة ⇒ Offboarding مفتوح
--     · سحب مُسجَّل بلا تنفيذ على المنصّة ⇒ فجوة التنفيذ (المؤشّر الحرج)
--     · وكالة بصلاحية بلا تاريخ انتهاء ⇒ وصول دائم
--     · حساب خامل عالي القيمة بلا حماية
--     · طابور نشر يدوي فيه متأخّرات ومنشورات بإثبات
-- ==============================================================================
BEGIN;

-- 🔴 لازم governance في search_path.
--    دوال التريجر بتستخدم أنواعًا مثل employment_status_t بلا تأهيل
--    بالمخطّط، فلو المخطّط مش في المسار بيرجع:
--      ERROR: type "employment_status_t" does not exist
--    وده مش عيب في بيانات العرض — ده عيب حقيقي في 02-triggers.sql
--    مسجَّل في viewer/FINDINGS.md ويستحق الإصلاح بـ SET search_path
--    على مستوى الدالة.
SET search_path = governance, public;

-- تنظيف بيانات العرض السابقة (بترتيب التبعية)
DELETE FROM governance.content_queue;
DELETE FROM governance.access_grants;
-- 🔴 ملاحظة: `audit_log` مش مذكور هنا عن قصد — ومش سهو.
--    محاولة DELETE عليه بترجع:
--      ERROR: audit_log is append-only (attempted DELETE)
--    التريجر deny_audit_mutation() بيمنع الحذف والتعديل. سجل تدقيق
--    تقدر تحذف منه مش سجل تدقيق، ده مسوّدة. فبنسيبه يتراكم.

-- 🔴 والحسابات كذلك محميّة من الحذف:
--      ERROR: لا يمكن حذف الأصل ABC-MFG-IG-01.
--             حدّث status إلى 'archived' بدلًا من ذلك.
--    السبب التصميمي: حذف صف الحساب بيمحي تاريخ من كان له وصول عليه.
--    وده بالظبط التاريخ اللي بتحتاجه وقت التحقيق في اختراق.
--    فبنعطّل التريجر مؤقتًا لبيانات العرض فقط — وبنرجّعه فورًا.
--    (على الإنتاج: استخدم status='archived'، لا تعطّل التريجر أبدًا)
ALTER TABLE governance.accounts DISABLE TRIGGER trg_acc_no_delete;
DELETE FROM governance.accounts;
ALTER TABLE governance.accounts ENABLE TRIGGER trg_acc_no_delete;

DELETE FROM governance.people;
DELETE FROM governance.platform_apps;

-- ============================ الأشخاص ==========================================
INSERT INTO governance.people
  (id, employee_code, full_name, email, business_unit_id, job_title,
   employment_status, is_external, hired_on, notice_started_on, departed_on)
VALUES
  ('a0000001-0000-0000-0000-000000000001','EMP-001','أحمد محمود','ahmed@alpha-mfg.com',
   '11111111-1111-1111-1111-111111111111','مدير التسويق','active',false,'2023-02-01',NULL,NULL),
  ('a0000002-0000-0000-0000-000000000002','EMP-002','سارة عبد الله','sara@alpha-mfg.com',
   '11111111-1111-1111-1111-111111111111','أخصائي سوشيال ميديا','active',false,'2024-01-15',NULL,NULL),
  -- 🔴 خرج من الشركة — صلاحياته المفروض تكون مسحوبة
  -- يُدخَل 'active' ثم يُحوَّل 'departed' في آخر الملف — ودي مش حيلة،
  -- دي محاكاة الواقع: الشخص كان موظّفًا لمّا استلم الحساب، وخرج بعدها.
  -- التريجر validate_account_owners بيمنع تعيين مغادر كمالك من الأصل،
  -- وهو محقّ: ما ينفعش تنشئ الخطر بضغطة زر، الخطر بيتكوّن بمرور الوقت.
  ('a0000003-0000-0000-0000-000000000003','EMP-003','كريم فؤاد','karim@alpha-mfg.com',
   '11111111-1111-1111-1111-111111111111','مصمم جرافيك','active',false,'2022-06-01','2026-07-15','2026-08-15'),
  -- 🔴 في فترة إخطار — الساعة بتدق
  ('a0000004-0000-0000-0000-000000000004','EMP-004','منى حسن','mona@zeta-retail.com',
   '22222222-2222-2222-2222-222222222222','مدير المحتوى','notice_period',false,'2023-09-01','2026-08-20',NULL),
  ('a0000005-0000-0000-0000-000000000005','EMP-005','طارق سمير','tarek@zeta-retail.com',
   '22222222-2222-2222-2222-222222222222','رئيس التجزئة','active',false,'2021-03-01',NULL,NULL),
  -- 🔴 وكالة خارجية
  ('a0000006-0000-0000-0000-000000000006','AGY-001','وكالة نيكسوس','ops@nexus-agency.com',
   '22222222-2222-2222-2222-222222222222','وكالة إعلانية','agency',true,'2025-01-01',NULL,NULL),
  ('a0000007-0000-0000-0000-000000000007','EMP-007','ليلى إبراهيم','laila@alpha-mfg.com',
   '11111111-1111-1111-1111-111111111111','محلل بيانات','active',false,'2024-11-01',NULL,NULL);

-- ============================ الحسابات =========================================
INSERT INTO governance.accounts
  (id, asset_id, business_unit_id, platform, handle, display_name, profile_url,
   is_owned_by_company, email_type, linked_email, owner_primary_id, owner_backup_id,
   mfa_enabled, mfa_method, recovery_codes_vaulted, vaultwarden_item_id, status,
   followers_count, last_post_at, last_audited_at, is_api_connected, token_expires_at, notes)
VALUES
  -- ✅ حساب نموذجي: كل شيء سليم
  ('b0000001-0000-0000-0000-000000000001','ABC-FB-001','11111111-1111-1111-1111-111111111111',
   'facebook','alphamfg','Alpha Manufacturing','https://facebook.com/alphamfg',
   true,'corporate','social@alpha-mfg.com','a0000001-0000-0000-0000-000000000001',
   'a0000002-0000-0000-0000-000000000002',true,'TOTP',true,'vw-item-001','active',
   45200, now() - interval '2 days', now() - interval '10 days', true, now() + interval '58 days',
   'الحساب الرئيسي — مرجع للحالة السليمة'),

  -- 🔴 بلا 2FA + إيميل شخصي + بلا مالك بديل ⇒ أدنى Health Score
  ('b0000002-0000-0000-0000-000000000002','ABC-IG-002','11111111-1111-1111-1111-111111111111',
   'instagram','alpha.mfg','Alpha Mfg IG','https://instagram.com/alpha.mfg',
   true,'personal','ahmed.personal@gmail.com','a0000001-0000-0000-0000-000000000001',
   NULL,false,NULL,false,NULL,'active',
   28900, now() - interval '5 days', NULL, false, NULL,
   'إيميل شخصي — لو الموظّف مشي الحساب يمشي معاه'),

  -- 🔴 غير مملوك للشركة — أخطر حالة: أصل تجاري بيد فرد
  ('b0000003-0000-0000-0000-000000000003','ABC-YT-003','11111111-1111-1111-1111-111111111111',
   'youtube','AlphaMfgOfficial','Alpha Mfg Channel','https://youtube.com/@AlphaMfgOfficial',
   false,'personal','karim.f@yahoo.com','a0000003-0000-0000-0000-000000000003',
   NULL,false,NULL,false,NULL,'active',
   12400, now() - interval '95 days', NULL, false, NULL,
   'مسجّل بإيميل موظّف خرج من الشركة — استرجاع عاجل'),

  -- 🔴 خامل عالي القيمة بلا حماية
  ('b0000004-0000-0000-0000-000000000004','XYZ-FB-004','22222222-2222-2222-2222-222222222222',
   'facebook','zetaretail','Zeta Retail','https://facebook.com/zetaretail',
   true,'group_alias','marketing@zeta-retail.com','a0000005-0000-0000-0000-000000000005',
   NULL,false,NULL,false,NULL,'dormant',
   87300, now() - interval '210 days', now() - interval '180 days', false, NULL,
   '87 ألف متابع ومهجور 7 شهور — هدف مثالي للاختراق'),

  -- ✅ سليم مع ملاحظة انتهاء التوكن
  ('b0000005-0000-0000-0000-000000000005','XYZ-IG-005','22222222-2222-2222-2222-222222222222',
   'instagram','zeta.retail','Zeta Retail IG','https://instagram.com/zeta.retail',
   true,'corporate','social@zeta-retail.com','a0000005-0000-0000-0000-000000000005',
   'a0000004-0000-0000-0000-000000000004',true,'TOTP',true,'vw-item-005','active',
   64100, now() - interval '1 day', now() - interval '5 days', true, now() + interval '9 days',
   'التوكن بينتهي خلال 9 أيام'),

  -- 🔴 LinkedIn بلا مراجعة دورية
  ('b0000006-0000-0000-0000-000000000006','ABC-LI-006','11111111-1111-1111-1111-111111111111',
   'linkedin','alpha-industries','Alpha Industries','https://linkedin.com/company/alpha-industries',
   true,'corporate','hr@alpha-mfg.com','a0000001-0000-0000-0000-000000000001',
   'a0000007-0000-0000-0000-000000000007',true,'SMS',false,NULL,'active',
   9800, now() - interval '12 days', now() - interval '400 days', false, NULL,
   'المصادقة بـ SMS — أضعف من TOTP · وبلا نسخ استرجاع'),

  -- 🔴 TikTok: لا مسار API — نشر يدوي دائم
  ('b0000007-0000-0000-0000-000000000007','XYZ-TT-007','22222222-2222-2222-2222-222222222222',
   'tiktok','zetaretail','Zeta Retail TikTok','https://tiktok.com/@zetaretail',
   true,'corporate','social@zeta-retail.com','a0000004-0000-0000-0000-000000000004',
   'a0000005-0000-0000-0000-000000000005',true,'TOTP',true,'vw-item-007','active',
   31500, now() - interval '3 days', now() - interval '20 days', false, NULL,
   'لا يوجد مسار API صالح — النشر يدوي بشكل دائم');

-- ============================ الصلاحيات ========================================
INSERT INTO governance.access_grants
  (account_id, person_id, role, status, granted_at, expires_at,
   revoked_at, revoke_reason, platform_revoked_at, platform_revoke_evidence)
VALUES
  -- سليمة
  ('b0000001-0000-0000-0000-000000000001','a0000001-0000-0000-0000-000000000001','owner','active',  now() - interval '600 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000001-0000-0000-0000-000000000001','a0000002-0000-0000-0000-000000000002','admin','active',  now() - interval '400 days', NULL, NULL,NULL,NULL,NULL),

  -- 🔴 كريم خرج 2026-08-15 وصلاحيته لسه فعّالة ⇒ Offboarding مفتوح
  ('b0000003-0000-0000-0000-000000000003','a0000003-0000-0000-0000-000000000003','owner','active',  now() - interval '900 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000001-0000-0000-0000-000000000001','a0000003-0000-0000-0000-000000000003','editor','active', now() - interval '500 days', NULL, NULL,NULL,NULL,NULL),

  -- 🔴🔴 الأخطر: سحب مُسجَّل في القاعدة وبلا تنفيذ على المنصّة
  --      ده المؤشّر اللي لازم يكون صفر — غيره يعني النظام بيكدب على نفسه
  ('b0000004-0000-0000-0000-000000000004','a0000003-0000-0000-0000-000000000003','admin','revoked',
   now() - interval '700 days', NULL, now() - interval '10 days','خروج من الشركة', NULL, NULL),
  ('b0000006-0000-0000-0000-000000000006','a0000003-0000-0000-0000-000000000003','editor','revoked',
   now() - interval '450 days', NULL, now() - interval '8 days','خروج من الشركة', NULL, NULL),

  -- ✅ سحب مُنفَّذ بإثبات — المقابل السليم
  ('b0000005-0000-0000-0000-000000000005','a0000003-0000-0000-0000-000000000003','analyst','revoked',
   now() - interval '300 days', NULL, now() - interval '12 days','خروج من الشركة',
   now() - interval '12 days','لقطة شاشة #4471 — أُزيل من Business Manager'),

  -- 🔴 وكالة بلا تاريخ انتهاء ⇒ وصول دائم
  ('b0000004-0000-0000-0000-000000000004','a0000006-0000-0000-0000-000000000006','agency','active',
   now() - interval '580 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000005-0000-0000-0000-000000000005','a0000006-0000-0000-0000-000000000006','agency','active',
   now() - interval '400 days', NULL, NULL,NULL,NULL,NULL),

  -- 🔴 وكالة بصلاحية بتنتهي قريب
  ('b0000007-0000-0000-0000-000000000007','a0000006-0000-0000-0000-000000000006','agency','active',
   now() - interval '200 days', now() + interval '11 days', NULL,NULL,NULL,NULL),

  -- 🔴 منى في فترة إخطار وصلاحيتها owner
  ('b0000007-0000-0000-0000-000000000007','a0000004-0000-0000-0000-000000000004','owner','active',
   now() - interval '350 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000005-0000-0000-0000-000000000005','a0000004-0000-0000-0000-000000000004','admin','active',
   now() - interval '300 days', NULL, NULL,NULL,NULL,NULL),

  ('b0000002-0000-0000-0000-000000000002','a0000001-0000-0000-0000-000000000001','owner','active',  now() - interval '500 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000006-0000-0000-0000-000000000006','a0000007-0000-0000-0000-000000000007','analyst','active', now() - interval '120 days', NULL, NULL,NULL,NULL,NULL),
  ('b0000004-0000-0000-0000-000000000004','a0000005-0000-0000-0000-000000000005','owner','active',   now() - interval '800 days', NULL, NULL,NULL,NULL,NULL);

-- ============================ تطبيقات المنصّات =================================
INSERT INTO governance.platform_apps
  (platform, app_name, app_external_id, review_status, requested_scopes, approved_scopes,
   submitted_at, decided_at, rejection_reason, rejection_count, business_verified,
   rate_limit_notes, next_action, owner_id)
VALUES
  ('facebook','Alpha Social Hub','1122334455','approved',
   ARRAY['pages_manage_posts','pages_read_engagement','business_management'],
   ARRAY['pages_manage_posts','pages_read_engagement','business_management'],
   now() - interval '40 days', now() - interval '26 days', NULL, 0, true,
   'Standard Access — كافٍ تمامًا للنشر المجمَّع','مراقبة انتهاء التوكن',
   'a0000001-0000-0000-0000-000000000001'),

  ('instagram','Alpha IG Publisher','1122334456','in_review',
   ARRAY['instagram_business_basic','instagram_business_content_publish'],
   NULL, now() - interval '9 days', NULL, NULL, 0, true,
   'انتظار المراجعة','النشر اليدوي مستمر لحد الموافقة',
   'a0000002-0000-0000-0000-000000000002'),

  ('linkedin','Zeta LinkedIn Bridge','li-77881','not_submitted',
   ARRAY['w_member_social','r_organization_social','w_organization_social'],
   NULL, NULL, NULL, NULL, 0, false,
   'Development Tier: 500 نداء/24س — كافٍ',
   '🔴 يُقدَّم أخيرًا: عقوبة الرفض بناء تطبيق جديد من الصفر',
   'a0000005-0000-0000-0000-000000000005'),

  ('youtube','Alpha YT Uploader','yt-99001','rejected',
   ARRAY['youtube.upload','youtube.readonly'],
   NULL, now() - interval '55 days', now() - interval '38 days',
   'صفحة سياسة الخصوصية غير متاحة للعامة وقت المراجعة', 1, true,
   'القيد الحقيقي: القفل الخاص للفيديوهات لا الحصّة',
   'إعادة التقديم بعد نشر سياسة الخصوصية',
   'a0000001-0000-0000-0000-000000000001'),

  ('tiktok','Zeta TikTok','tt-00042','blocked',
   ARRAY['video.publish','user.info.basic'], NULL, NULL, NULL,
   'لا يوجد مسار متاح لحسابات الشركات — بالتصميم لا بالخطأ', 0, false,
   'Content Posting API غير متاح لحالتنا',
   'نشر يدوي دائم — قرار مُدوَّن لا عجز مؤقت',
   'a0000004-0000-0000-0000-000000000004');

-- ============================ طابور النشر ======================================
INSERT INTO governance.content_queue
  (account_id, assigned_to, scheduled_for, publish_mode, status,
   content_ref, published_url, published_at, notes)
VALUES
  -- ✅ منشور بإثبات كامل
  ('b0000007-0000-0000-0000-000000000007','a0000002-0000-0000-0000-000000000002',
   now() - interval '3 days','manual','published','TT-2026-W35-001',
   'https://tiktok.com/@zetaretail/video/7411229', now() - interval '3 days',
   'نشر يدوي — TikTok بلا API'),
  ('b0000002-0000-0000-0000-000000000002','a0000002-0000-0000-0000-000000000002',
   now() - interval '5 days','manual','published','IG-2026-W35-004',
   'https://instagram.com/p/CxYz881', now() - interval '5 days',
   'نشر يدوي — انتظار موافقة Meta'),
  ('b0000001-0000-0000-0000-000000000001','a0000002-0000-0000-0000-000000000002',
   now() - interval '2 days','automated','published','FB-2026-W35-009',
   'https://facebook.com/alphamfg/posts/9921', now() - interval '2 days',
   'عبر API — التطبيق معتمد'),
  ('b0000005-0000-0000-0000-000000000005','a0000004-0000-0000-0000-000000000004',
   now() - interval '1 day','manual','published','IG-2026-W35-011',
   'https://instagram.com/p/CxYz902', now() - interval '1 day','نشر يدوي'),

  -- 🔴 متأخّرات: موعدها فات وحالتها pending
  ('b0000007-0000-0000-0000-000000000007','a0000002-0000-0000-0000-000000000002',
   now() - interval '2 days','manual','pending','TT-2026-W35-002',NULL,NULL,
   '🔴 متأخّر يومين'),
  ('b0000002-0000-0000-0000-000000000002','a0000001-0000-0000-0000-000000000001',
   now() - interval '1 day','manual','pending','IG-2026-W35-007',NULL,NULL,
   '🔴 متأخّر يوم'),
  ('b0000006-0000-0000-0000-000000000006','a0000007-0000-0000-0000-000000000007',
   now() - interval '4 days','manual','pending','LI-2026-W34-003',NULL,NULL,
   '🔴 متأخّر 4 أيام — LinkedIn لسه ما تم تقديمه'),

  -- مجدول للمستقبل
  ('b0000007-0000-0000-0000-000000000007','a0000002-0000-0000-0000-000000000002',
   now() + interval '1 day','manual','pending','TT-2026-W36-001',NULL,NULL,'مجدول'),
  ('b0000006-0000-0000-0000-000000000006','a0000007-0000-0000-0000-000000000007',
   now() + interval '2 days','manual','pending','LI-2026-W36-002',NULL,NULL,'مجدول'),
  ('b0000001-0000-0000-0000-000000000001','a0000002-0000-0000-0000-000000000002',
   now() + interval '3 days','automated','pending','FB-2026-W36-005',NULL,NULL,'مجدول عبر API'),
  ('b0000005-0000-0000-0000-000000000005','a0000004-0000-0000-0000-000000000004',
   now() + interval '2 days','manual','pending','IG-2026-W36-008',NULL,NULL,'مجدول');

-- ============================ محاكاة الخروج ====================================
-- 🔴 الخطوة دي هي جوهر العرض.
--    كريم كان موظّفًا فعليًا، واستلم الحسابات وهو 'active'. الآن خرج.
--    ملاحظة: التريجر بيمنع *تعيين* مغادر كمالك، لكنه لا يمنع خروج مالك
--    قائم — وده صح: الشركة لا تتحكّم في قرار الاستقالة.
--    والنتيجة بالظبط هي الخطر الحقيقي اللي النظام موجود عشانه:
--      حساب بمالك مغادر، وصلاحياته لسه فعّالة على المنصّة.
UPDATE governance.people
   SET employment_status = 'departed', departed_on = '2026-08-15'
 WHERE employee_code = 'EMP-003';

COMMIT;
