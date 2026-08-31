# 19 — دليل App Review والتطبيقات (Playbook قابل للتنفيذ)

> **الجمهور:** مهندس البنية التحتية + مالك النظام
> **وقت القراءة:** 45 دقيقة · **وقت التنفيذ:** 3–10 أسابيع (مش 3–6 شهور — اقرا القسم 0)
> **الملف ده مكمّل لـ:** `18` (قرار السلة A) · `infra/` (الكود) · `20` (الخطة الزمنية)
> **كل الأرقام والاقتباسات متحققة من التوثيق الرسمي — أغسطس 2026** (المصادر في القسم 12)

---

## 0. 🔴 اقرا ده الأول — الاكتشاف اللي بيغيّر الخطة كلها

الملفات السابقة (`09` و `18 §8`) قالت: «App Review هو المسار الحرج، 2–6 شهور، وده أخطر بند في السلة A».

**ده صح للأدوات التجارية. وده غلط لحالتك.**

الفرق في سطر واحد:

> منصات السوشيال بتفرّق بين **«تطبيق بينشر لحسابات غيره»** و **«تطبيق بينشر لحسابات صاحبه»**.
> إنت الحالة التانية. ومعظم إجراءات المراجعة **مش مطلوبة منك أصلًا**.

### الدليل — بالنص من توثيق Meta الرسمي

> "Standard Access is the default access level for all apps... **If your app only serves your Instagram professional account or an account you manage, Standard Access is all your app needs.**"
> — [Instagram Platform Overview، تحديث 30 يونيو 2026](https://developers.facebook.com/documentation/instagram-platform/overview)

> "Advanced Access is the access level required if your app serves Instagram professional accounts **that you don't own or manage**... This access level requires App Review and Business Verification."
> — نفس المصدر

**ترجمة تشغيلية:** حساباتك كلها بتخصّك، وكل الناس اللي هتستخدم النظام موظفين عندك. يعني إنت **مش محتاج App Review ولا Business Verification** لفيسبوك وإنستجرام. محتاج تضيف كل ناشر كـ **Developer/Tester** على التطبيق، وخلاص.

### 🔴 وفيه سبب تاني أهم — إنت *مش قادر* تجتاز المراجعة أصلًا

Mixpost عندك self-hosted جوّه VPN. المراجع في Meta لا يستطيع الوصول له. Meta بتقول بالحرف:

> "**If reviewers are unable to test your app because it is behind a private intranet**, has no user interface, or has not implemented Facebook Login for Business, you can request approval **only for the following permissions: `instagram_basic`, `instagram_manage_comments`**"
> — [Instagram Platform Overview](https://developers.facebook.com/documentation/instagram-platform/overview)

يعني `instagram_business_content_publish` (النشر — الصلاحية اللي محتاجها فعلًا) **مستحيل تتوافق عليها لتطبيق داخلي محجوب**.

**النتيجة:** Standard Access مش «طريق مختصر». هو **الطريق الوحيد** المتاح لك. ولحسن الحظ هو كفاية تمامًا.

### المصفوفة الحقيقية — إيه اللي محتاج مراجعة وإيه اللي لأ

| المنصة | المسار الصحيح لحالتك | مراجعة؟ | الزمن الواقعي | النشر عبر API؟ |
|---|---|---|---|---|
| **Facebook Pages** | Standard Access + System User | ❌ لا | **1–3 أيام** | ✅ نعم |
| **Instagram Professional** | Standard Access | ❌ لا | **1–3 أيام** | ✅ نعم |
| **LinkedIn Pages** | Community Management **Development Tier** | ✅ نعم (خفيفة) | **1–4 أسابيع** | ✅ نعم (500 نداء/يوم كفاية) |
| **YouTube** | Audit (لفكّ حبس الفيديوهات على private) | ✅ نعم | **4–8 أسابيع** | ⚠️ بعد الـ audit |
| **TikTok** | 🔴 **لا يوجد مسار** — اقرا القسم 4 | — | — | ❌ **لأ — يدوي** |

### الخلاصة اللي لازم توصل للإدارة

```
الاعتقاد القديم:  انتظار 3–6 شهور قبل أول بوست آلي.
الواقع المتحقَّق:  ✅ فيسبوك + إنستجرام شغّالين في الأسبوع الأول.
                  ⚠️ لينكدإن في الأسبوع 2–5.
                  ⚠️ يوتيوب في الأسبوع 6–12.
                  🔴 تيك توك يدوي — بشكل دائم، مش مؤقت.

يعني ≈ 70% من حجم النشر بيشتغل آليًا من الأسبوع الأول.
```

> **⚠️ حدود الاكتشاف ده — كن أمينًا مع نفسك:**
> 1. Standard Access بيشترط إن **كل** شخص بيربط حساب يكون له **دور على التطبيق** (Admin/Developer/Tester). ماشي لـ 15–25 موظف، بيتكسر لو بقيت 200.
> 2. Meta بتقول "some features might not work properly" في Standard Access. **اختبر النشر فعليًا قبل ما تلغي أي اشتراك مدفوع.**
> 3. لو قررت بعدين تبيع النظام لعملاء خارجيين → ترجع للمسار الطويل بالكامل.

---

## 1. المفاهيم الأربعة اللي لازم تفهمها قبل أي كليك

معظم الفشل في المراجعات سببه خلط بين 4 حاجات مختلفة تمامًا.

| # | المفهوم | إيه هو | مطلوب منك؟ |
|---|---|---|---|
| 1 | **Access Level** (Standard / Advanced) | هل التطبيق يخدم أصولك أم أصول غيرك | Standard ✅ |
| 2 | **App Review** | مراجعة بشرية لكل صلاحية Advanced | ❌ (Meta) · ✅ (LinkedIn/YouTube) |
| 3 | **Business Verification** | إثبات أن الشركة كيان قانوني حقيقي | ❌ لـ Standard · ✅ مفيد لأسباب تانية |
| 4 | **Rate Limits / Quota** | كم نداء API مسموح | ✅ دايمًا — بغضّ النظر عن المراجعة |

**الخطأ الأكثر تكلفة:** الناس بتقدّم على App Review وهي مش محتاجاه، بتترفض (لأن التطبيق داخلي ومحجوب)، والرفض بيتراكم، وبعد 5 رفضات المنصة بتوقفك أسبوع. **كل ده كان قابل للتجنّب بعدم التقديم من الأساس.**

### قاعدة القرار — استخدمها قبل أي تقديم

```
هل التطبيق هيستخدمه شخص مش موظف عندك وملوش دور على التطبيق؟
├── لأ  → Standard Access. متقدّمش على App Review. خلاص.
└── أيوه → Advanced Access. وقتها بس اقرا باقي الملف كأنه إلزامي.
```

---

## 2. Meta — فيسبوك + إنستجرام (المسار السريع، بدون مراجعة)

> **الهدف:** تطبيق واحد + System User واحد + توكن لا ينتهي، ينشر لكل صفحات المجموعة.
> **الزمن:** 1–3 أيام · **المراجعة:** غير مطلوبة · **التكلفة:** $0

### 2.1 المتطلبات المسبقة (متعديهاش)

| # | المتطلب | ليه | لو ناقص |
|---|---|---|---|
| 1 | كل صفحة تحت **Business Portfolio** واحد للمجموعة | System User بيشوف بس أصول محفظته | التوكن هيرجع صفحات فاضية |
| 2 | إيميل شركة (`social@brand.com`) كأدمن | ملكية مؤسسية (ملف `05`) | موظف يمشي = الحساب يمشي معاه |
| 3 | حساب إنستجرام **Professional** مربوط بصفحة فيسبوك | الـ API لا يشوف الحسابات الشخصية | `instagram_business_account` هيرجع `null` |
| 4 | 2FA على حساب الأدمن | Meta بتقفل أصول بلا 2FA | قفل مفاجئ |

### 2.2 إنشاء التطبيق — خطوة بخطوة

```
1. developers.facebook.com/apps → Create App
2. Use case: اختار "Other" ← 🔴 مهم: متختارش "Manage everything on your Page"
   (بتفرض عليك Advanced Access وتدخلك مسار المراجعة بلا داعي)
3. App type: Business
4. Business portfolio: اختار محفظة المجموعة ← 🔴 لازم من الأول، تغييرها بعدين موجع
5. من الداشبورد: App settings → Basic → سجّل App ID و App Secret
   → خزّنهم في Vaultwarden فورًا (اقرا §2.5)
```

**بعد الإنشاء أضف المنتجات دي بس:**

| المنتج | ليه | ملاحظة |
|---|---|---|
| **Facebook Login for Business** | لازم لتوليد التوكنات | مش هنستخدم شاشة الدخول فعليًا |
| **Instagram** → *API setup with Facebook login* | نشر إنستجرام | مش "Business login for Instagram" |

> ⚠️ **متضيفش** Webhooks أو Messenger أو Marketing API. كل منتج زيادة = صلاحيات زيادة = احتمال إن Meta تطلب مراجعة.

### 2.3 الصلاحيات الدنيا — بالظبط، ولا واحدة زيادة

Meta بتقول بالحرف: *"Selecting unneeded permissions is a common reason for rejection during app review."*

**للنشر على صفحات فيسبوك:**

| الصلاحية | إلزامية؟ | ليه | تعتمد على |
|---|---|---|---|
| `pages_show_list` | ✅ | قراءة قائمة الصفحات | — |
| `pages_read_engagement` | ✅ | تابعة إلزاميًا لـ `pages_manage_posts` | `pages_show_list` |
| `pages_manage_posts` | ✅ | **النشر/التعديل/الحذف** | `pages_read_engagement`, `pages_show_list` |
| `business_management` | ⚠️ فقط لو هتقرأ الأصول برمجيًا | مزامنة السجل | `pages_read_engagement`, `pages_show_list` |
| `pages_manage_engagement` | ❌ | إدارة تعليقات — لو Chatwoot بس | |
| `pages_manage_metadata` | ❌ | Webhooks — مش محتاجها | |
| `pages_messaging` | ❌ | رسائل — مش محتاجها | |

**للنشر على إنستجرام (Facebook Login):**

| الصلاحية | إلزامية؟ | ملاحظة |
|---|---|---|
| `instagram_basic` | ✅ | ربط الحساب وقراءة الـ ID |
| `instagram_content_publish` | ✅ | **النشر** |
| `instagram_manage_insights` | ⚠️ | لو عايز أرقام الأداء في Metabase |
| `instagram_manage_comments` | ❌ | تعليقات فقط |

> 🔴 **فخ التسمية — بيضيّع أيام:** فيه طقمين مختلفين تمامًا:
> - `instagram_basic` / `instagram_content_publish` → لـ **Facebook Login** (حساب IG مربوط بصفحة FB) ← **ده اللي إنت عليه**
> - `instagram_business_basic` / `instagram_business_content_publish` → لـ **Business Login for Instagram** (IG لوحده بلا صفحة)
>
> خلطهم = `(#200) Requires instagram_basic permission` وإنت شايف إنك طلبتها.

**القائمة النهائية (انسخها):**
```
pages_show_list
pages_read_engagement
pages_manage_posts
instagram_basic
instagram_content_publish
```

### 2.4 🔴 System User — أهم خطوة في القسم كله

التوكن العادي بينتهي بعد 60 يوم → النشر يقف بلا سبب واضح → العميل يقولك، مش النظام. **System User بيحل ده جذريًا.**

```
Business Settings (business.facebook.com/settings)
└── Users → System Users → Add
    ├── الاسم: mixpost-publisher     ← اسم واضح، مش "test"
    └── الدور: Employee              ← 🔴 مش Admin. أقل صلاحية تكفي.

ثم: Assets → Pages → اختار كل صفحات المجموعة
    └── Assign → Partial access → ✅ Create content  (+ ✅ Manage Page لو محتاج حذف)
        🔴 متديهاش "Full control". لو التوكن اتسرب، الضرر محدود.

ثم: System Users → mixpost-publisher → Add Assets → Apps → التطبيق بتاعك → Develop

ثم: Generate New Token
    ├── App: التطبيق بتاعك
    ├── Token expiration: Never          ← ⭐ السبب الأساسي لكل الخطوة دي
    └── Scopes: pages_show_list, pages_read_engagement, pages_manage_posts,
                instagram_basic, instagram_content_publish
```

**اختبر التوكن فورًا — قبل أي حاجة تانية:**
```bash
# 1) هل التوكن سليم وشايف الصفحات؟
curl -s "https://graph.facebook.com/v21.0/me/accounts?access_token=$SYS_TOKEN" \
  | python3 -m json.tool

# 2) هل الصفحة مربوطة بحساب إنستجرام Professional؟
curl -s "https://graph.facebook.com/v21.0/$PAGE_ID?fields=instagram_business_account&access_token=$SYS_TOKEN"
#    لو رجع null → الحساب مش Professional أو مش مربوط. اتصرف قبل ما تكمّل.

# 3) 🔴 الاختبار الحقيقي: انشر بوست فعلي على صفحة تجريبية
curl -s -X POST "https://graph.facebook.com/v21.0/$PAGE_ID/feed" \
  -d "message=اختبار النظام — يتم حذفه" \
  -d "access_token=$PAGE_TOKEN"
#    نجح؟ خلاص. Meta مش هتسألك حاجة تانية. امسح البوست.
```

> **قاعدة:** التوكن اللي مجرّبتوش في نشر حقيقي = توكن غير موجود. متكتبش "تم" في أي جدول قبل بوست ناجح.

### 2.5 تخزين التوكن — والتسجيل في السجل

```bash
# في Vaultwarden: عنصر من نوع Secure Note
#   الاسم: META — System User Token (mixpost-publisher)
#   الحقول: app_id / app_secret / system_user_token / تاريخ التوليد / مين ولّده

# في قاعدة الحوكمة: سجّل التطبيق (بدون التوكن نفسه — أبدًا)
psql "$DATABASE_URL" <<'SQL'
INSERT INTO governance.platform_apps
  (platform, app_name, app_external_id, review_status,
   requested_scopes, approved_scopes, business_verified, rate_limit_notes, next_action)
VALUES
  ('facebook', 'MixPost Publisher — Meta', '<APP_ID>', 'approved',
   ARRAY['pages_show_list','pages_read_engagement','pages_manage_posts',
         'instagram_basic','instagram_content_publish'],
   ARRAY['pages_show_list','pages_read_engagement','pages_manage_posts',
         'instagram_basic','instagram_content_publish'],
   false,
   'Standard Access — لا مراجعة. System User token بلا انتهاء. '
   || 'IG: 4800 × عدد الـ impressions / 24س. كل ناشر لازم يكون Developer/Tester على التطبيق.',
   'راجع سنويًا: Data Use Checkup + تأكد إن كل الناشرين لسه لهم أدوار على التطبيق');
SQL
```

> 🔴 **`token_expires_at` في جدول `accounts`:** سيبها **NULL** للحسابات اللي بتستخدم System User — لأنه فعلًا بلا انتهاء. الـ workflow `03-token-expiry-watch` بيتجاهل الـ NULL عن قصد. **متحطّش تاريخ وهمي** لأنه بيولّد تنبيهات كاذبة وبيقتل الثقة في النظام.

### 2.6 إضافة الناشرين — الشرط اللي بيتنسى

Standard Access = الصلاحية تشتغل بس مع ناس **لهم دور على التطبيق**.

```
App Dashboard → App roles → Roles → Add People
└── لكل موظف بينشر: أضفه كـ  Developer  أو  Tester
    (Tester أقل صلاحية = الأفضل لغير المهندسين)
```

**ده بند Offboarding إلزامي.** لما موظف يمشي لازم يتشال من هنا كمان — والنظام بيفتكرك:

```sql
-- أضف صفًا في checklist المغادرة (يظهر في v_offboarding_open عبر access_grants)
-- الدور 'app_developer' موجود في role_t? لو لأ استخدم 'admin' مع ملاحظة صريحة.
COMMENT ON TABLE governance.platform_apps IS
  'تذكير Offboarding: شيل الموظف المغادر من App roles على كل تطبيق مطوّرين، '
  'مش بس من الصفحات. Standard Access بيعتمد على الدور ده.';
```

### 2.7 لو (ولو فقط لو) اضطررت لـ Advanced Access

مش محتاجها في السلة A. بس لو اتغيّرت الظروف (عملاء خارجيين مثلًا):

**الترتيب الإلزامي — عكسه = رفض مؤكد:**
```
1. Business Verification أولًا (5–7 أيام) — وثائق الشركة الرسمية
2. نادِ الـ API بنجاح مرة واحدة على الأقل بكل صلاحية بتطلبها
   🔴 Meta تختبر التطبيق فعليًا: "we will test your app to verify that it
      actually uses the permissions and features you are requesting"
3. Data Handling Questions
4. اربط دومين عام (المراجع لازم يوصل — VPN = رفض)
5. قدّم مع Screencast لكل صلاحية على حدة (القسم 6)
6. 🔴 متعدّلش أي إعداد في التطبيق وهو تحت المراجعة — بيصفّر الطابور
```

**متطلبات الـ Screencast لكل صلاحية — بالنص من Meta:**

| الصلاحية | المراجع لازم يشوف |
|---|---|
| `pages_manage_posts` | (1) عملية دخول فيسبوك كاملة ومنح الصلاحية (2) المستخدم **ينشئ ويعدّل ويحذف** بوست (3) البوست الجديد ظاهر على الصفحة |
| `pages_read_engagement` | (1) الدخول والمنح (2) الوصول لمحتوى بوست (3) المحتوى معروض في تطبيقك |
| `instagram_content_publish` | (1) الدخول والمنح (2) إنشاء بوست صورة ونشره على الـ feed |
| `pages_show_list` | (1) الدخول والمنح (2) قائمة الصفحات معروضة |

---

## 3. LinkedIn — Community Management API (مراجعة حقيقية، لكن Development Tier كفاية)

> **الزمن:** 1–4 أسابيع للـ Development Tier · **التكلفة:** $0
> **الخلاصة مقدمًا:** ⭐ **Development Tier كفاية لحالتك. متقدّمش على Standard Tier.**

### 3.1 المنتج الصح — أول فخّ

| المنتج | مناسب؟ |
|---|---|
| ❌ Advertising API | لا — للإعلانات المدفوعة، مراجعة أصعب بكتير |
| ❌ Sign In with LinkedIn | لا — تسجيل دخول بس، مفيهوش نشر |
| ✅ **Community Management API** | **أيوه** — إدارة صفحات الشركة والنشر |
| ❌ Member Post Management | **مقفول** — `r_member_social` صلاحية **closed**، LinkedIn: *"We're not accepting access requests at this time due to resource constraints"* |

### 3.2 🔴 الطبقتان — والرقم اللي يحدد قرارك

| | Development Tier | Standard Tier |
|---|---|---|
| **الحد لكل تطبيق/24س** | **500 نداء** | أعلى |
| **الحد لكل عضو/24س** | **100 نداء** | أعلى |
| `BATCH_GET` | ❌ ممنوع | ✅ |
| Webhooks | ❌ معطّلة | ✅ |
| **Screencast** | ❌ **غير مطلوب** | ✅ مطلوب |
| **بيانات اعتماد للمراجع** | ❌ غير مطلوبة | ✅ مطلوبة |
| مدة الصلاحية | يجب إكمال التكامل خلال **12 شهر** | — |

**الحساب اللي بيحدد القرار:**
```
55 حساب، منها ≈ 8 صفحات لينكدإن.
النشر:            8 صفحات × 3 بوستات/يوم × ≈ 3 نداءات/بوست  =  72 نداء
سحب التحليلات:    8 صفحات × 4 نداءات                          =  32 نداء
مزامنة السجل:     8 صفحات × 2                                 =  16 نداء
                                                        الإجمالي ≈ 120 نداء/يوم

الحد المتاح: 500  →  استخدام ≈ 24%.  ✅ Development Tier كفاية بفارق 4 أضعاف.
```

> **⭐ القيمة الحقيقية للرقم ده:** Standard Tier محتاج Screencast + بيانات اعتماد للمراجع + تطبيق منشور علنًا. تطبيقك جوّه VPN. **يعني Standard Tier غالبًا هيترفض، و Development Tier مش هيترفض ومش محتاجه أصلًا.** وفّرت أسابيع وتجنّبت رفضًا.

### 3.3 المتطلبات المسبقة — LinkedIn أصرم من Meta هنا

LinkedIn بتقول بالحرف: *"our Community Management APIs are only available to **registered legal organizations for commercial use cases only**"* و *"**Personal email addresses won't pass the vetting process**"*.

| # | المتطلب | التحقق |
|---|---|---|
| 1 | **صفحة شركة على LinkedIn** بها Super Admin | مطلوبة لتوثيق التطبيق |
| 2 | **إيميل بدومين الشركة** (مش Gmail) | LinkedIn ترسل إيميل تحقق — **شوف مجلد الـ Spam والـ Promotions** |
| 3 | الاسم القانوني + العنوان المسجّل + الموقع | يتطابق مع سجل الشركة |
| 4 | **Privacy Policy على دومينك، عامة وحقيقية** | القالب في `infra/templates/` |
| 5 | 🔴 **اسم التطبيق مفيهوش "Linked" ولا "In" ولا شعار LinkedIn** | *"Ensure that your application doesn't include any portion of the LinkedIn or Microsoft names or logos (e.g. Linked or In)"* |
| 6 | Super Admin يوثّق التطبيق من صفحة الشركة | خطوة منفصلة، بتتنسى كتير |

> 🔴 **فخّ التسمية:** `LinkedIn Publisher` أو `SocialLinked` → **رفض**. سمّه `<اسم المجموعة> Social Publisher`.

### 3.4 خطوات التنفيذ

```
1. linkedin.com/developers/apps → Create app
   ├── App name: "<GroupName> Social Publisher"   ← بلا "Linked"/"In"
   ├── LinkedIn Page: صفحة شركة المجموعة
   ├── Privacy policy URL: https://social.<domain>/privacy   ← لازم شغّالة الآن
   └── App logo: شعار شركتك

2. 🔴 تبويب Settings → "Verify" → ابعت الرابط للـ Super Admin ليضغط تأكيد
   (بلا الخطوة دي التقديم بيترفض تلقائيًا)

3. تبويب Products → "Community Management API" → Request access
   → املأ فورم الوصول (النص الجاهز في infra/templates/use-case-descriptions.md §2)

4. انتظر 1–4 أسابيع. تابع الحالة من Developer Portal.

5. بعد الموافقة: Auth → سجّل Client ID + Client Secret → Vaultwarden
   Redirect URL: https://social.<domain>/callback/linkedin
```

### 3.5 الصلاحيات الدنيا

| الصلاحية | إلزامية؟ | الغرض |
|---|---|---|
| `w_organization_social` | ✅ | **النشر** لصفحة الشركة |
| `r_organization_social` | ⚠️ | قراءة البوستات والتعليقات (للتحليلات) |
| `rw_organization_admin` | ⚠️ | قراءة الأدمنز — **مفيدة جدًا للحوكمة** |
| `r_organization_admin` | ⚠️ | بديل للقراءة فقط لو مش محتاج كتابة |
| `w_member_social` | ❌ | نشر على البروفايلات الشخصية — مش نطاقنا |
| `r_member_social` | 🚫 | **مقفولة من LinkedIn** — متطلبهاش |

> **`rw_organization_admin` تستحق وقفة:** هي الصلاحية الوحيدة في المنصات كلها اللي بتخليك **تقرأ قائمة أدمنز الصفحة برمجيًا**. يعني تقدر تكشف آليًا "مين أدمن على لينكدإن ومش مسجّل في السجل؟" — الفجوة اللي في Meta بتتكشف يدوي بس. **اطلبها.**

### 3.6 🔴 تحذير موعد نهائي حقيقي

> **Marketing Version 202508 هتتوقف في 17 أغسطس 2026.**

الإصدار في كل نداء (هيدر `LinkedIn-Version: 202508`). لو Mixpost بيستخدم إصدارًا قديمًا → النشر بيتوقف في التاريخ ده بلا سابق إنذار.

```sql
-- سجّل الموعد ده كي يظهر في تنبيهات n8n
INSERT INTO governance.platform_apps
  (platform, app_name, review_status, requested_scopes,
   rate_limit_notes, next_action, submitted_at)
VALUES
  ('linkedin', 'Social Publisher — LinkedIn', 'submitted',
   ARRAY['w_organization_social','r_organization_social','rw_organization_admin'],
   'Development Tier: 500/تطبيق/24س + 100/عضو/24س. BATCH_GET ممنوع. Webhooks معطّلة. '
   || 'الاستخدام المتوقع ≈120 نداء/يوم (24%).',
   '🔴 تحقق من LinkedIn-Version في Mixpost قبل 2026-08-17 (سقوط 202508). '
   || 'وأكمل التكامل خلال 12 شهر من الموافقة وإلا يسقط الوصول.',
   now());
```

---

## 4. TikTok — 🔴 الحقيقة الصعبة: مفيش مسار API لحالتك

> **الاستنتاج مقدمًا: متقدّمش. النشر هيبقى يدوي. اقرا ليه — وليه ده مش فشل.**

### 4.1 الاقتباس اللي بيحدد كل حاجة

قواعد TikTok للاستخدام المقصود (Intended Use) بتقول بالحرف:

> "**API Clients must not be limited to test applications and should be intended for a wide audience, not limited to internal groups/private use.**
> **Not acceptable: A utility tool to help upload contents to the account(s) you or your team manages.**"
> — [TikTok Content Sharing Guidelines](https://developers.tiktok.com/doc/content-sharing-guidelines/)

**اقرا السطر التاني تاني.** ده **وصف حرفي** لنظامك: أداة تساعدك ترفع محتوى للحسابات اللي فريقك بيديرها. TikTok مش بترفضه لأن تطبيقك ضعيف — بترفضه **بحكم التصميم**، وده مذكور كمثال صريح على "غير مقبول".

### 4.2 وبدون التدقيق (audit) الوضع أسوأ من مجرد بطء

| القيد | بدون audit | مع audit |
|---|---|---|
| عدد المستخدمين اللي ينشروا/24س | **5 بس** | حسب تقديرات فورم التدقيق |
| **رؤية المحتوى** | 🔴 **`SELF_ONLY` إجباري** | عام |
| حد النشر/منشئ/24س | ≈ 15 بوست (مشترك بين كل التطبيقات) | نفسه |

**معنى `SELF_ONLY` عمليًا:** كل بوست هينشره النظام **مش هيشوفه غير صاحب الحساب**. مفيش جمهور. عشان تخليه عام، صاحب الحساب لازم **يدخل يدويًا** ويغيّر خصوصية كل بوست على حدة.

> يعني حتى في أفضل حالة تقنية بدون audit: **النظام بيضيف خطوة يدوية بدل ما يشيلها.** أسوأ من النشر اليدوي المباشر.

### 4.3 ولو افترضنا جدلًا إنك اجتزت التدقيق — التكلفة الهندسية

TikTok بتفرض قائمة UX إلزامية لازم Mixpost يطبّقها **بالحرف** (وهو مش مطبّقها):

- استدعاء `creator_info` عند كل فتح لشاشة النشر، وعرض **nickname** المنشئ
- إيقاف النشر لو الـ API قال إن المنشئ وصل حدّه
- التحقق من `max_video_post_duration_sec` قبل الرفع
- **قائمة الخصوصية من `privacy_level_options` بلا أي قيمة افتراضية** — اختيار يدوي إلزامي
- مفاتيح Comment/Duet/Stitch: **كلها غير مفعّلة افتراضيًا**، ومعطّلة ورمادية لو المنصة قالت إنها مقفولة
- إفصاح المحتوى التجاري: مفتاح مقفول افتراضيًا → "Your brand" / "Branded content" بنصوص إشعار **حرفية** ("Your photo/video will be labeled as 'Promotional content'" / "'Paid partnership'")
- Branded Content **ممنوع** مع خصوصية "only me" — بمنطق تعطيل وتلميحات محددة
- إقرار إلزامي قبل زر النشر بنص محدد ("By posting, you agree to TikTok's Music Usage Confirmation" — ويتغيّر النص لو Branded Content متحدد)
- معاينة المحتوى · **بلا علامات مائية** · نص قابل للتعديل · استطلاع `publish/status/fetch`
- `PULL_FROM_URL` يشترط **إثبات ملكية الدومين** عبر Manage URL properties

**التقدير الهندسي:** 3–6 أسابيع تعديل على Mixpost. **ثم يترفض على قاعدة الاستخدام المقصود في §4.1.**

### 4.4 القرار الموصى به — والبديل التشغيلي

```
❌ لا تقدّم على Content Posting API audit.
❌ لا تستثمر وقت هندسي في تكامل TikTok.
✅ النشر اليدوي عبر تطبيق TikTok — مع تسجيل كامل في السجل.
```

**ده مش استسلام. ده تخصيص صحيح للموارد** — بتوفّر 3–6 أسابيع هندسة كانت هتنتهي برفض متوقع.

**البديل التشغيلي (اليدوي المنظّم):**

| العنصر | الإجراء |
|---|---|
| **الملكية** | TikTok Business Center + إيميل شركة (`social@brand.com`) |
| **الأسرار** | Vaultwarden — كلمة السر + أكواد الاستعادة + 2FA |
| **الجدولة** | جدولة TikTok الأصلية (تدعم حتى 10 أيام مقدمًا) |
| **التسجيل** | كل حساب في `accounts` بـ `is_api_connected = false` |
| **الحوكمة** | كل شيء آخر يعمل: Health Score، Offboarding، التنبيهات |

```sql
-- سجّل القرار صراحةً — ليه؟ عشان محدش يعيد الاستثمار في نفس الطريق المسدود
INSERT INTO governance.platform_apps
  (platform, app_name, review_status, requested_scopes, rejection_reason,
   rate_limit_notes, next_action)
VALUES
  ('tiktok', '— لا يوجد تطبيق (قرار مؤسسي) —', 'not_submitted',
   ARRAY[]::text[],
   'قرار مؤسسي بعدم التقديم: قواعد الاستخدام المقصود لدى TikTok ترفض صراحةً '
   || '"أداة لمساعدة فريقك على رفع محتوى للحسابات التي تديرها" — وهو وصف حرفي لحالتنا.',
   'بدون audit: 5 مستخدمين/24س + المحتوى SELF_ONLY إجباري (بلا جمهور). '
   || 'ومع audit: قائمة UX إلزامية تتطلب 3-6 أسابيع تعديل على Mixpost.',
   'النشر يدوي عبر تطبيق TikTok + جدولته الأصلية. '
   || 'أعِد التقييم فقط إذا غيّرت TikTok قاعدة الاستخدام المقصود (راجع سنويًا).');
```

> **⚠️ متعملش الغلطة الشائعة:** ناس كتير بتقدّم على تيك توك، تترفض، تقدّم تاني بتعديلات شكلية، تترفض تاني، وتفضل كده شهور. **سبب الرفض مش في تطبيقك — هو في نموذج استخدامك.** ومفيش تعديل تقني بيحله.

---

## 5. YouTube — القيد الحقيقي مش الحصة (Quota)

> **الزمن:** 4–8 أسابيع للـ audit · **التكلفة:** $0

### 5.1 القيد اللي بيفوته الناس

معظم الأدلة بتتكلم عن الحصة. **القيد الحقيقي حاجة تانية خالص:**

> "All videos uploaded using the `videos.insert` endpoint **from unverified API projects** created after 28 July 2020 **will be restricted to private viewing mode**."
> — [YouTube Data API — Videos](https://developers.google.com/youtube/v3/docs/videos)

يعني بدون audit: **كل فيديو ترفعه بالـ API بيتحبس على private.** نفس مشكلة `SELF_ONLY` بتاعة تيك توك.

### 5.2 وأما الحصة — هي أكرم من سمعتها

الحصة الافتراضية (متحققة من التوثيق الرسمي، تحديث 1 يونيو 2026):

```
100  نداء search.list  /يوم   (سلة منفصلة، كل نداء = 1)
100  نداء videos.insert /يوم   (سلة منفصلة، كل نداء = 1)  ← ⭐
10,000 وحدة /يوم لكل باقي الـ endpoints
```

> 🔴 **تصحيح خطأ منتشر:** الشائع إن `videos.insert` بتكلّف **1,600 وحدة** → 6 فيديوهات/يوم بس. **ده لم يعد دقيقًا.** جوجل نقلت `videos.insert` لسلة منفصلة: **100 رفعة/يوم، كل واحدة = 1**. (الرقم 1,600 لسه في جدول التكاليف كقيمة الميثود، لكن الملاحظة أسفله بتقول: *"The `search.list` and `videos.insert` methods have their own quota buckets. Each of these methods has a default daily limit of 100 per day. The quota cost is 1 per call."*)

**التقدير لحالتك:** 8 قنوات × 1–2 فيديو/يوم = **8–16 رفعة**. الحد 100. ✅ **الحصة مش مشكلة عندك أصلًا.**

**النتيجة:** إنت مش محتاج الـ audit للحصة — إنت محتاجه **لفكّ حبس الفيديوهات على private فقط**.

### 5.3 الخطوات

```
1. console.cloud.google.com → مشروع جديد: "<GroupName>-Social-Publisher"
2. APIs & Services → Library → YouTube Data API v3 → Enable
3. OAuth consent screen:
   ├── User type: External   ← 🔴 مش Internal، إلا لو كل القنوات على Workspace واحد
   ├── App name / Support email / Logo
   ├── 🔴 Authorized domains: دومينك (لازم موثّق في Search Console)
   ├── Privacy Policy URL + Terms of Service URL   ← إلزاميان
   └── Scopes: أضف السكوبات في §5.4
4. Credentials → OAuth client ID → Web application
   └── Redirect URI: https://social.<domain>/callback/youtube
5. 🔴 Publish app  (لو سايبه "Testing" التوكنات بتنتهي كل 7 أيام)
6. قدّم "YouTube API Services — Audit and Quota Extension Form"
   support.google.com/youtube/contact/yt_api_form
```

### 5.4 الصلاحيات الدنيا

| السكوب | إلزامي؟ | الغرض | خطر |
|---|---|---|---|
| `youtube.upload` | ✅ | **رفع الفيديوهات** | منخفض — رفع فقط |
| `youtube.readonly` | ⚠️ | قراءة القنوات والفيديوهات | منخفض |
| `yt-analytics.readonly` | ⚠️ | أرقام الأداء لـ Metabase | منخفض |
| `youtube` | 🔴 | **تحكم كامل — بيقدر يمسح فيديوهات** | **عالي — تجنّبه** |
| `youtubepartner` | 🔴 | إدارة حقوق | عالي — تجنّبه |

> 🔴 **`youtube` مقابل `youtube.upload`:** السكوب الواسع `youtube` بيسمح بالحذف. لو التوكن اتسرب، حد يقدر يمسح أرشيف القناة كله. **استخدم `youtube.upload` — وتوكن مسروق أقصى ضرره إنه يرفع فيديو، مش يمسح تاريخك.**

### 5.5 فورم التدقيق — نصائح تقلّل جولات الرفض

| السؤال في الفورم | إجابة قوية |
|---|---|
| Description of API client | صريح: نظام نشر داخلي لقنوات المجموعة المملوكة. لا مستخدمين خارجيين |
| Are you a YouTube partner? | لأ |
| Which API methods? | `videos.insert`, `channels.list`, `videos.list` — **بس** |
| Estimated daily usage | أرقام واقعية: 8–16 رفعة/يوم. **متبالغش** |
| Who are your users? | موظفو المجموعة فقط (15–25 مستخدم) |
| Do you display YouTube data publicly? | لأ — الاستخدام داخلي |

**الأخطاء الشائعة:**
- ❌ تقدير مبالغ فيه للاستخدام → أسئلة إضافية وتأخير
- ❌ عدم نشر شاشة الموافقة (تفضل Testing) → التوكنات تنتهي كل 7 أيام
- ❌ دومين غير موثّق في Search Console → الفورم بيترفض
- ❌ Privacy Policy مش عامة أو 404

```sql
INSERT INTO governance.platform_apps
  (platform, app_name, review_status, requested_scopes,
   rate_limit_notes, next_action, submitted_at)
VALUES
  ('youtube', 'Social Publisher — YouTube', 'submitted',
   ARRAY['youtube.upload','youtube.readonly','yt-analytics.readonly'],
   '100 رفعة videos.insert/يوم (سلة منفصلة، 1 وحدة/نداء) + 10,000 وحدة لبقية الـ endpoints. '
   || 'الاستخدام المتوقع 8-16 رفعة/يوم. الحصة ليست القيد — القيد أن الفيديوهات '
   || 'تُحبس على private قبل اجتياز التدقيق.',
   'تابع فورم التدقيق. حتى اجتيازه: ارفع يدويًا أو ارفع بالـ API ثم انشر يدويًا من Studio.',
   now());
```

---

## 6. Screencast — المتطلبات وسكربتات جاهزة

> **متى تحتاجه؟** LinkedIn Standard Tier · Meta Advanced Access.
> **لحالتك (Development Tier + Standard Access): غير مطلوب.** القسم ده للطوارئ.

### 6.1 المتطلبات الرسمية — بالنص

**LinkedIn:**
- "Ensure the screen recording is **high resolution and downloadable**"
- "**Limit your screencast to just the screens associated with your application**" (اقفل كل النوافذ التانية)
- "**Narration is recommended.** Our reviewers should be able to readily understand what you're demonstrating"
- لازم يغطي **كل use case** حددته في الفورم
- لو وظيفة معينة مش موجودة في تطبيقك → **قُلها صوتًا في التسجيل**

**Meta:** لكل صلاحية على حدة، لازم يبان: (1) عملية الدخول الكاملة ومنح الصلاحية (2) الوظيفة تُنفَّذ فعلًا (3) النتيجة ظاهرة.

### 6.2 قائمة تحقق قبل التسجيل

| ✓ | البند | ليه |
|---|---|---|
| ☐ | دقة 1080p أو أعلى | "high resolution" شرط صريح |
| ☐ | نافذة المتصفح **بس** — بلا Slack/إيميل/تابات شخصية | شرط صريح + خطر تسريب بيانات |
| ☐ | ملف MP4 قابل للتنزيل (مش رابط Loom محمي) | "downloadable" شرط صريح |
| ☐ | سرعة حقيقية — **بلا تسريع** | التسريع = المراجع مش شايف الخطوات |
| ☐ | ابدأ من شاشة **تسجيل الدخول**، مش من داخل التطبيق | OAuth flow لازم يبان كامل |
| ☐ | بيانات وهمية/تجريبية بس | خطر تسريب بيانات عملاء |
| ☐ | تعليق صوتي أو ترجمة إنجليزية | "narration is recommended" |
| ☐ | أقل من 5 دقائق | المراجع بيراجع عشرات الفيديوهات |
| ☐ | 🔴 **النداء بينجح فعلًا وبتوريه** | أهم بند — السبب #1 للرفض |

### 6.3 سكربت جاهز — LinkedIn (Page Management)

```
[0:00–0:15] الافتتاحية
  الشاشة: صفحة تسجيل الدخول للنظام
  الصوت:  "This is <GroupName> Social Publisher, an internal tool used by our
           marketing team to publish content to the LinkedIn Pages our company owns."

[0:15–0:50] 🔴 OAuth الكامل — أهم مقطع
  الشاشة: اضغط "Connect LinkedIn" → شاشة تفويض LinkedIn
          → 🔴 توقّف 3 ثوان على شاشة الصلاحيات (المراجع لازم يقراها)
          → اضغط Allow → العودة للنظام وظهور الصفحة متصلة
  الصوت:  "The user authorizes access to their LinkedIn Page. You can see the
           exact permissions requested: w_organization_social and r_organization_social."

[0:50–1:40] النشر على الصفحة
  الشاشة: أنشئ بوست → اكتب نصًا → اختار الصفحة → Publish
          → 🔴 افتح صفحة LinkedIn في تاب جديد ووري البوست منشورًا فعلًا
  الصوت:  "The post is published to the company Page. Here it is live on LinkedIn."

[1:40–2:20] عرض تعليق عضو
  الشاشة: عضو يعلّق على البوست → النظام يعرض التعليق
          → 🔴 أشِر بالماوس لبيانات المعلّق المعروضة (الاسم، الصورة)
  الصوت:  "Comments are displayed here. The only personal data fields we display
           are the commenter's name and profile photo. We do not store profile data."

[2:20–2:40] الخاتمة
  الصوت:  "Our application does not include Brand Engagement or Employee Advocacy
           use cases, so those are not demonstrated."
           ← 🔴 بند صريح: "If your application doesn't include certain
              functionality... please just note that in your recording"
```

### 6.4 سكربت جاهز — Meta (`pages_manage_posts`)

Meta بتطلب **إنشاء + تعديل + حذف** — التسجيل اللي بيوري النشر بس **بيترفض**.

```
[0:00–0:30] Facebook Login الكامل
  → اضغط "Connect Facebook" → شاشة الصلاحيات → توقّف 3 ثوان → Continue
  → اختيار الصفحة → Save

[0:30–1:10] ✅ إنشاء (Create)
  → أنشئ بوست + صورة → Publish → افتح الصفحة على فيسبوك ووري البوست

[1:10–1:40] ✅ تعديل (Edit)   ← البند اللي بيتنسى
  → عدّل نص البوست من النظام → Save → حدّث صفحة فيسبوك ووري النص الجديد

[1:40–2:05] ✅ حذف (Delete)   ← البند اللي بيتنسى
  → احذف البوست من النظام → حدّث صفحة فيسبوك ووري إنه اتشال

الصوت: "This demonstrates the create, edit, and delete capabilities that
        pages_manage_posts provides."
```

### 6.5 أدوات التسجيل (كلها مجانية)

```bash
# OBS Studio — الأفضل (تحكم كامل + صوت)
sudo apt install obs-studio
#   الإعداد: Base 1920x1080 · Output 1920x1080 · 30fps · MP4

# ffmpeg — تسجيل سريع بلا واجهة
ffmpeg -f x11grab -s 1920x1080 -r 30 -i :0.0 \
       -f pulse -i default -c:v libx264 -preset fast -crf 22 screencast.mp4

# قصّ بلا إعادة ترميز (بلا فقدان جودة)
ffmpeg -i screencast.mp4 -ss 00:00:03 -to 00:04:30 -c copy final.mp4

# 🔴 تحقق قبل الإرسال: الدقة والمدة وحجم الملف
ffprobe -v error -show_entries stream=width,height,duration \
        -of default=noprint_wrappers=1 final.mp4
```

---

## 7. حسابات المراجعين التجريبية

> **مطلوبة لـ:** LinkedIn Standard Tier · Meta Advanced Access. **مش مطلوبة لحالتك.**

### 7.1 🔴 القاعدة الحاكمة

> **متدّيش المراجع وصولًا لأصل حقيقي. أبدًا.**

المراجع شخص خارجي مجهول. لو أعطيته صلاحية على صفحة حقيقية، تكون كسرت كل الحوكمة في الملف `04`.

### 7.2 التصميم الصحيح — بيئة معزولة

```
Business Portfolio منفصل تمامًا: "<GroupName> — Review Sandbox"
├── صفحة فيسبوك تجريبية: "Review Test Page — Do Not Use"
├── حساب إنستجرام Professional تجريبي، مربوط بالصفحة دي
├── صفحة LinkedIn تجريبية (لو محتاج)
├── مستخدم تجريبي: reviewer@<domain>  (كلمة سر طويلة عشوائية في Vaultwarden)
└── 🔴 صفر ارتباط بأي أصل حقيقي — لا أدمنز مشتركين، لا محفظة مشتركة
```

### 7.3 إجراء التسليم (SOP)

| # | الخطوة | التوقيت |
|---|---|---|
| 1 | أنشئ المحفظة والأصول التجريبية | قبل التقديم |
| 2 | املأ الصفحات بمحتوى وهمي معقول (3–5 بوستات) | قبل التقديم — الصفحة الفاضية تبدو مشبوهة |
| 3 | سجّلها في `accounts` بـ `notes = 'REVIEW SANDBOX — للحذف'` | قبل التقديم |
| 4 | سلّم البيانات في **فورم المراجعة فقط** — مش إيميل | وقت التقديم |
| 5 | 🔴 **بعد قرار المراجعة: غيّر كلمة السر فورًا** | خلال 24 ساعة |
| 6 | 🔴 **بعد 30 يوم: احذف المحفظة التجريبية بالكامل** | جدوله في n8n |

```sql
-- تنبيه تلقائي لتنظيف بيئة المراجعة (يظهر في الفحص اليومي)
INSERT INTO governance.alert_log (alert_key, alert_type, severity, payload)
VALUES ('cleanup:review-sandbox', 'housekeeping', 'medium',
        jsonb_build_object(
          'action', 'احذف Business Portfolio التجريبي وغيّر كلمة سر reviewer@',
          'due', (now() + interval '30 days')::date
        ));
```

> **⚠️ الخطر الحقيقي:** بيئات المراجعة بتُنسى. تفضل موجودة سنين بكلمات سر ضعيفة وبلا 2FA — وتبقى **أضعف نقطة في النظام كله**. الخطوتان 5 و 6 مش اختياريتين.

---

## 8. لما التقديم يترفض — كتالوج الأخطاء والعلاج

> **الفلسفة هنا:** الرفض مش نهاية، لكنه **مش مجاني** كذلك. Meta بتوقف التقديمات
> بعد رفضات متكررة، و LinkedIn بتطلب **تطبيق جديد بالكامل** بعد الرفض (مش إعادة
> تقديم بنفس التطبيق). فالهدف: نجاح من أول مرة، ولو حصل رفض تعرف تقرأه صح.

### 8.1 كيف تقرأ رسالة الرفض

رسائل الرفض بتيجي عامة عن قصد. القاعدة: **الرسالة بتقول "إيه"، إنت لازم تستنتج "ليه"**.

| الرسالة اللي بتوصلك | السبب الحقيقي في 90% من الحالات | العلاج |
|---|---|---|
| "We were unable to verify your use case" | المراجع **مقدرش يوصل** للتطبيق (VPN / رابط ميت / بيانات دخول غلط) | راجع القسم 7 — بيئة معزولة عامة |
| "Your app doesn't appear to use this permission" | نديت الـ API بالصلاحية دي **ولا مرة** | نادِ كل صلاحية بنجاح مرة على الأقل **قبل** التقديم |
| "The screencast did not demonstrate..." | الفيديو ما فيهوش خطوة الـ **login + منح الصلاحية** | القسم 6 — كل فيديو يبدأ من شاشة الدخول |
| "Your use case is not eligible" | وصفت نفسك SaaS وإنت أداة داخلية (أو العكس) | `use-case-descriptions.md` — جدول عبارات الرفض |
| "Privacy policy URL is not accessible" | الصفحة ورا VPN أو 404 | `curl -sI` من شبكة خارجية |
| "Business verification required" | قدّمت على Advanced قبل التوثيق | التوثيق أولًا — الترتيب في §2.7 |

### 8.2 قاعدة الرفضات — سجّلها ولا تكرّرها

```sql
-- سجّل كل رفض مع سببه الحقيقي (مش نص Meta العام) — ده اللي يمنع التكرار
UPDATE governance.platform_apps
SET review_status   = 'rejected',
    rejection_count = rejection_count + 1,
    decided_at      = now(),
    rejection_reason = 'نص المنصة: "We were unable to verify your use case". '
                    || 'السبب الحقيقي: المراجع مقدرش يوصل — التطبيق كان ورا VPN. '
                    || 'العلاج: بيئة مراجعة عامة معزولة (docs/19 §7).',
    next_action     = '🔴 لا تعيد التقديم قبل: (1) رابط عام يفتح من incognito '
                   || '(2) نداء ناجح لكل صلاحية (3) screencast يبدأ من شاشة الدخول',
    updated_at      = now()
-- 🔴 لاحظ: `platform` هو ENUM `platform_t` وفيه 'facebook' و 'instagram' —
--    مفيش قيمة اسمها 'meta'. كتابة 'meta' بترفع
--    `invalid input value for enum` (اتصيد الخطأ ده في الاختبار فعلًا).
WHERE platform = 'facebook' AND app_name = 'MixPost Publisher — Meta';

-- تنبيه لو تطبيق اترفض مرتين أو أكتر — وقتها المشكلة في الفهم لا في التنفيذ
INSERT INTO governance.alert_log (alert_key, alert_type, severity, entity_id, payload)
SELECT 'review-stuck:' || pa.id::text,
       'app_review_stuck',
       'critical',
       pa.id::text,
       jsonb_build_object(
         'platform',        pa.platform,
         'app',             pa.app_name,
         'rejection_count', pa.rejection_count,
         'action',          'وقّف التقديم. اقرا docs/19 §8 وراجع الافتراضات من الأول.'
       )
FROM governance.platform_apps pa
WHERE pa.review_status = 'rejected'
  AND pa.rejection_count >= 2
  AND NOT EXISTS (
        SELECT 1 FROM governance.alert_log al
        WHERE al.alert_key = 'review-stuck:' || pa.id::text
          AND al.sent_at > now() - interval '7 days');
```

### 8.3 🔴 عقوبات الرفض المتكرر — لكل منصة

| المنصة | العقوبة الحقيقية |
|---|---|
| **Meta** | إيقاف مؤقت للتقديمات. وتعديل إعدادات التطبيق وهو تحت المراجعة **بيصفّر الطابور** من الأول |
| **LinkedIn** | 🔴 **لازم تطبيق جديد بالكامل** — مش إعادة تقديم. Client ID جديد، وربط جديد، ومن أول الطابور |
| **YouTube** | جولات مراجعة إضافية. كل جولة 2–4 أسابيع |
| **TikTok** | غير ذي صلة — إحنا مش بنقدّم (§4) |

> **الاستنتاج التشغيلي:** لأن عقوبة LinkedIn هي الأقسى، **قدّم على LinkedIn آخر
> حاجة** — بعد ما تكون خلّصت Meta وفهمت إيقاع المراجعات. الترتيب ده مطبَّق في `20`.

---

## 9. التحقق بعد الموافقة — إثبات إن النظام شغّال فعلًا

> **المبدأ:** "الموافقة" مش "النشر شغّال". اختبر بنفسك قبل ما تبلّغ الفريق.

### 9.1 اختبار قبول لكل منصة (نفّذه يوم الموافقة)

```bash
# ── Meta: انشر واحذف على صفحة تجريبية ─────────────────────────────────────
PAGE_TOKEN="..."      # توكن الصفحة من System User
PAGE_ID="..."

POST_ID=$(curl -s -X POST "https://graph.facebook.com/v21.0/${PAGE_ID}/feed" \
  -d "message=Acceptance test $(date -u +%FT%TZ)" \
  -d "access_token=${PAGE_TOKEN}" | python3 -c 'import sys,json; print(json.load(sys.stdin)["id"])')
echo "نُشر: ${POST_ID}"

# التعديل (pages_manage_posts بيشمله — اختبره)
curl -s -X POST "https://graph.facebook.com/v21.0/${POST_ID}" \
  -d "message=Acceptance test — edited" -d "access_token=${PAGE_TOKEN}"

# الحذف — ونظّف وراك
curl -s -X DELETE "https://graph.facebook.com/v21.0/${POST_ID}?access_token=${PAGE_TOKEN}"
echo "✅ Meta: نشر + تعديل + حذف تمّوا"

# ── LinkedIn: تحقّق من الطبقة والحدود الفعلية ─────────────────────────────
# 🔴 الهيدر ده إلزامي في كل نداء — بدونه بيرجع 426
curl -s -H "Authorization: Bearer ${LI_TOKEN}" \
     -H "LinkedIn-Version: 202508" \
     -H "X-Restli-Protocol-Version: 2.0.0" \
     "https://api.linkedin.com/rest/organizationAcls?q=roleAssignee&role=ADMINISTRATOR&state=APPROVED" \
     | python3 -m json.tool | head -20
# نجح؟ يبقى rw_organization_admin شغّالة → الحوكمة الآلية متاحة

# ── YouTube: 🔴 الاختبار الحاسم — هل الفيديو لسه محبوس على private؟ ──────
# ارفع فيديو تجريبي بـ privacyStatus=public ثم اقرا حالته الفعلية:
curl -s -H "Authorization: Bearer ${YT_TOKEN}" \
  "https://www.googleapis.com/youtube/v3/videos?part=status&id=${VIDEO_ID}" \
  | python3 -c 'import sys,json; s=json.load(sys.stdin)["items"][0]["status"]; \
print("privacyStatus =", s["privacyStatus"]); \
print("✅ الـ audit نجح" if s["privacyStatus"]=="public" else "🔴 لسه محبوس — الـ audit لم يُعتمد")'
```

> 🔴 **اختبار YouTube ده هو الوحيد اللي بيثبت نجاح الـ audit.** لوحة Google
> ممكن تقول "approved" والفيديوهات لسه بتتحوّل private تلقائيًا. **اعتمد على
> `privacyStatus` المقروء من الـ API، لا على اللوحة.**

### 9.2 سجّل الموافقة في قاعدة الحوكمة

```sql
UPDATE governance.platform_apps
SET review_status   = 'approved',
    decided_at      = now(),
    approved_scopes = ARRAY['pages_show_list','pages_read_engagement',
                            'pages_manage_posts','instagram_basic',
                            'instagram_content_publish'],
    next_action     = 'اختبار القبول تمّ (نشر+تعديل+حذف). '
                   || 'المتابعة: راقب أخطاء 190/463 في لوج Mixpost.',
    updated_at      = now()
WHERE platform = 'facebook' AND app_name = 'MixPost Publisher — Meta';
```

### 9.3 الأخطاء اللي هتشوفها بعد الإنتاج — ومعناها

| الكود | المعنى | الإجراء |
|---|---|---|
| `190` subcode `463` | التوكن انتهى | لو System User بتوكن دائم فالمشكلة إن حد غيّر كلمة سر أدمن — أعِد التوليد |
| `190` subcode `458` | المستخدم شال التطبيق | راجع §2.6 — الناشر لازم يكون له دور |
| `200` | صلاحية ناقصة | راجع §2.3 — وتحقّق من فخ `instagram_*` مقابل `instagram_business_*` |
| `4` / `17` | تعدّي حد الاستدعاء | خفّف تكرار المزامنة. راجع `rate_limit_notes` |
| `368` | سلوك مؤقت محجوب | وقّف النشر التلقائي فورًا وراجع المحتوى — ده تحذير سياسات |
| LinkedIn `429` | تعدّي 500/يوم | 🔴 غير متوقع (استخدامنا 24%) — يبقى فيه حلقة استدعاء معطوبة |
| LinkedIn `426` | هيدر `LinkedIn-Version` ناقص | أضِفه لكل نداء |

---

## 10. ما بعد الموافقة — الالتزامات المستمرة

> **الفكرة:** الموافقة ليست دائمة. كل منصة عندها التزامات مستمرة، وإخلالها
> بيسحب الوصول. الجدول ده لازم يبقى في التقويم لا في ذاكرة حد.

| # | الالتزام | المنصة | الدورية | آلية التذكير |
|---|---|---|---|---|
| 1 | تحقّق من `LinkedIn-Version` قبل سقوط الإصدار | LinkedIn | ربع سنوي | `platform_apps.next_action` → الفحص اليومي |
| 2 | إكمال التكامل خلال 12 شهر من الموافقة | LinkedIn | مرة | تنبيه على 10 شهور |
| 3 | مراجعة سنوية لـ Data Handling / التوثيق | Meta | سنوي | تنبيه على 11 شهر |
| 4 | تحديث Privacy Policy عند أي تغيير في البيانات | الكل | عند الحدوث | ضمن SOP التغيير |
| 5 | حذف بيئة المراجعة التجريبية | الكل | بعد 30 يوم | §7.3 — مجدول في `alert_log` |
| 6 | تدوير `app_secret` و `client_secret` | الكل | سنوي | Vaultwarden + تنبيه |
| 7 | تأكيد إن الناشرين لسه لهم أدوار على تطبيق Meta | Meta | عند كل offboarding | `02-offboarding-immediate` |

```sql
-- ولّد التزامات المتابعة تلقائيًا لحظة تسجيل الموافقة
INSERT INTO governance.alert_log (alert_key, alert_type, severity, entity_id, payload)
SELECT 'commitment:' || pa.id::text || ':' || c.tag,
       'app_commitment',
       c.sev,
       pa.id::text,
       jsonb_build_object('platform', pa.platform,
                          'app',      pa.app_name,
                          'action',   c.action,
                          'due',      (pa.decided_at + c.lead)::date)
FROM governance.platform_apps pa
CROSS JOIN (VALUES
    ('version-check', 'high',   'تحقّق من LinkedIn-Version قبل سقوط الإصدار', interval '80 days'),
    ('integration-12m','critical','أكمل التكامل — الوصول يسقط بعد 12 شهر',      interval '300 days'),
    ('annual-review', 'medium', 'مراجعة سنوية للتوثيق وData Handling',         interval '335 days'),
    ('secret-rotate', 'high',   'دوّر app_secret / client_secret',              interval '365 days')
  ) AS c(tag, sev, action, lead)
WHERE pa.review_status = 'approved'
  AND pa.decided_at IS NOT NULL
  AND NOT EXISTS (
        SELECT 1 FROM governance.alert_log al
        WHERE al.alert_key = 'commitment:' || pa.id::text || ':' || c.tag);
```

> **ليه `NOT EXISTS` بلا نافذة زمنية هنا؟** لأن ده التزام **لمرة واحدة** لكل
> تطبيق — مش تنبيه متكرر. الـ dedup هنا أبدي عن قصد، بخلاف تنبيهات §8.2
> اللي ليها نافذة 7 أيام.

---

## 11. ملخص تنفيذي — صفحة واحدة للإدارة

> **انسخ القسم ده كما هو في رسالة للإدارة. مكتوب بلغتهم لا بلغتنا.**

### الخلاصة في ٥ أسطر

1. **٧٠٪ من حجم النشر (فيسبوك + إنستجرام) يمكن أتمتته في الأسبوع الأول** — بلا
   مراجعة وبلا انتظار. الاعتقاد السابق بأن الأمر يستغرق ٣–٦ شهور كان مبنيًّا
   على مسار (Advanced Access) **لا نحتاجه أصلًا**.
2. **لينكدإن يحتاج مراجعة خفيفة، ١–٤ أسابيع**، والطبقة المجانية تكفي احتياجنا
   بأربعة أمثال (نحتاج ١٢٠ نداء/يوم من ٥٠٠ متاحة).
3. **يوتيوب يحتاج ٤–٨ أسابيع**، والقيد الحقيقي ليس عدد الفيديوهات بل أن
   الفيديوهات المرفوعة تُحبس على "خاص" حتى يتم التدقيق.
4. **تيك توك: لا يوجد مسار API** — سياسة المنصة تستثني الأدوات الداخلية نصًّا.
   النشر سيبقى يدويًا، وهذا قرار المنصة لا قصور في التنفيذ.
5. **التكلفة الإضافية: صفر.** كل ما سبق مجاني.

### ما يتغيّر في الخطة

| البند | التصوّر السابق | الواقع بعد التحقق |
|---|---|---|
| بداية النشر الآلي | الشهر الرابع | **الأسبوع الأول** (فيسبوك/إنستجرام) |
| المسار الحرج | App Review لكل المنصات | **يوتيوب فقط** — وهو أقل المنصات حجمًا عندنا |
| تيك توك | ننتظر الموافقة | **لا ننتظر** — يدوي بشكل دائم |
| مخاطر التوقف | توكنات تنتهي كل ٦٠ يومًا | **صفر** — System User بتوكن دائم |

### ما نطلبه من الإدارة

| المطلوب | لماذا | التوقيت |
|---|---|---|
| إيميلات عمل على دومين الشركة للناشرين | لينكدإن ترفض الإيميلات الشخصية نصًّا | الأسبوع ١ |
| صلاحية Super Admin على صفحة لينكدإن للتوثيق | خطوة إلزامية لا تُتخطى | الأسبوع ٢ |
| نشر صفحتي Privacy Policy و Data Deletion على الموقع | متطلب رسمي من لينكدإن وجوجل | الأسبوع ١ |
| الاسم القانوني والعنوان المسجّل للشركة | تُقارن حرفيًّا بالسجل التجاري | الأسبوع ١ |
| قرار مكتوب بأن تيك توك يدوي | حتى لا يُقرأ لاحقًا كتقصير | الأسبوع ٢ |

---

## 12. المصادر — كل رقم واقتباس في هذا الملف

> **قاعدة:** كل رقم أو اقتباس في الملف مأخوذ من توثيق رسمي، ومُدرج أدناه.
> **تاريخ التحقق: أغسطس ٢٠٢٦.** المنصات تغيّر شروطها بلا إنذار — **أعد التحقق
> قبل أي تقديم**، وحدّث الجدول بتاريخ تحققك.

### 12.1 Meta

| المرجع | يوثّق ماذا (القسم) |
|---|---|
| [Instagram Platform — Overview](https://developers.facebook.com/documentation/instagram-platform/overview) | 🔴 "Standard Access is all your app needs" + "Advanced Access... accounts that you don't own or manage" (§0، §1) |
| [Instagram Platform — App Review](https://developers.facebook.com/docs/instagram-platform/app-review) | 🔴 حصر الموافقة على `instagram_basic` + `instagram_manage_comments` للتطبيقات خلف intranet (§0) |
| [Permissions Reference](https://developers.facebook.com/docs/permissions) | جدول الصلاحيات وتبعياتها (§2.3) |
| [App Review — Overview](https://developers.facebook.com/docs/app-review) | "Selecting unneeded permissions is a common reason for rejection" · "we will test your app" (§2.3، §2.7) |
| [Screencast Guidelines](https://developers.facebook.com/docs/app-review/resources/screencast-guidelines) | متطلبات الفيديو لكل صلاحية — create/edit/delete (§2.7، §6) |
| [Business Manager — System Users](https://www.facebook.com/business/help/503306463479099) | System User وتوكن `Never` (§2.4) |
| [Graph API — Error Codes](https://developers.facebook.com/docs/graph-api/guides/error-handling) | أكواد 190/463/458/200/368 (§9.3) |
| [Data Deletion Requests](https://developers.facebook.com/docs/development/create-an-app/data-deletion-callback) | Instructions URL مقابل Callback + عقد الرد (`data-deletion.md`) |
| [Platform Terms](https://developers.facebook.com/terms/) | الالتزامات المستمرة (§10) |

### 12.2 LinkedIn

| المرجع | يوثّق ماذا (القسم) |
|---|---|
| [Community Management API — Overview](https://learn.microsoft.com/en-us/linkedin/marketing/community-management/community-management-overview) | المنتج الصحيح ونطاقه (§3.1) |
| [Development vs Standard Tier](https://learn.microsoft.com/en-us/linkedin/marketing/versioning) | 🔴 ٥٠٠/تطبيق/٢٤س + ١٠٠/عضو/٢٤س · `BATCH_GET` ممنوع · Webhooks معطّلة · ١٢ شهرًا (§3.2) |
| [Access Request Requirements](https://learn.microsoft.com/en-us/linkedin/marketing/community-management/getting-access) | "registered legal organizations for commercial use cases only" · "Personal email addresses won't pass" · حظر Linked/In في الاسم · توثيق Super Admin (§3.3) |
| [API Versioning & Sunset](https://learn.microsoft.com/en-us/linkedin/marketing/versioning) | 🔴 سقوط ٢٠٢٥٠٨ في ٢٠٢٦-٠٨-١٧ + هيدر `LinkedIn-Version` (§3.6، §9.1) |
| [Organization Access Control](https://learn.microsoft.com/en-us/linkedin/marketing/community-management/organizations/organization-access-control) | `rw_organization_admin` وقراءة الأدمنز (§3.5) |
| [Member Post Management](https://learn.microsoft.com/en-us/linkedin/marketing/community-management/member-post-management) | `r_member_social` مقفولة — "not accepting access requests at this time" (§3.1) |
| [Marketing API Terms](https://www.linkedin.com/legal/l/marketing-api-terms) | الالتزامات المستمرة (§10) |

### 12.3 YouTube / Google

| المرجع | يوثّق ماذا (القسم) |
|---|---|
| [Quota and Compliance Audits](https://developers.google.com/youtube/v3/guides/quota_and_compliance_audits) | 🔴 "restricted to private viewing mode" للمشاريع غير المدقّقة بعد ٢٨ يوليو ٢٠٢٠ (§5.1) |
| [Determine Quota Cost](https://developers.google.com/youtube/v3/determine_quota_cost) | 🔴 "`search.list` and `videos.insert`... own quota buckets... default daily limit of 100 per day. The quota cost is 1 per call" — تصحيح أسطورة ١٦٠٠ وحدة (§5.2) |
| [videos.insert](https://developers.google.com/youtube/v3/docs/videos/insert) | نطاقات الرفع (§5.4) |
| [OAuth Scopes](https://developers.google.com/youtube/v3/guides/auth/installed-apps) | `youtube.upload` مقابل `youtube` — خطر الحذف (§5.4) |
| [API Services Terms](https://developers.google.com/youtube/terms/api-services-terms-of-service) | إفصاح يوتيوب في سياسة الخصوصية (`privacy-policy.md §10`) |

### 12.4 TikTok

| المرجع | يوثّق ماذا (القسم) |
|---|---|
| [Content Sharing Guidelines](https://developers.tiktok.com/doc/content-sharing-guidelines/) | 🔴 "Not acceptable: A utility tool to help upload contents to the account(s) you or your team manages" (§4.1) |
| [Content Posting API](https://developers.tiktok.com/doc/content-posting-api-get-started/) | حدود ما قبل التدقيق: ٥ مستخدمين/٢٤س + `SELF_ONLY` إجباري (§4.2) |
| [UX Requirements](https://developers.tiktok.com/doc/content-sharing-guidelines/) | قائمة الـ UX الإلزامية — استطلاع `creator_info`، قائمة الخصوصية بلا قيمة افتراضية، إقرارات الموسيقى والمحتوى التجاري (§4.3) |

### 12.5 كيف تعيد التحقق (قبل أي تقديم)

```bash
# 1) تأكد إن الروابط لسه شغّالة — أي 404 يعني الشرط اتغيّر
for u in \
  "https://developers.facebook.com/documentation/instagram-platform/overview" \
  "https://developers.google.com/youtube/v3/determine_quota_cost" \
  "https://developers.tiktok.com/doc/content-sharing-guidelines/" ; do
  printf '%-70s %s\n' "${u##*/}" "$(curl -s -o /dev/null -w '%{http_code}' "$u")"
done

# 2) 🔴 الأهم: الأرقام الثلاثة اللي لو اتغيّرت تتغيّر الخطة كلها
#    أ) هل Standard Access لسه كافية للحسابات اللي تملكها؟   (§0)
#    ب) هل حصة videos.insert لسه 100/يوم بتكلفة 1؟           (§5.2)
#    ج) هل Development Tier لسه 500 نداء/يوم؟                (§3.2)
```

> **⚠️ إن وجدت اختلافًا:** حدّث هذا الملف **وسجّل التغيير في
> `platform_apps.rate_limit_notes`** — فالتنبيهات في n8n تقرأ من هناك، لا من الملف.

---

## الخطوة التالية

| لو إنت... | اذهب إلى |
|---|---|
| جاهز تبدأ التنفيذ الفعلي | **`20`** — الخطة الزمنية ١٢ أسبوع |
| محتاج النصوص الجاهزة للتقديم | `infra/templates/use-case-descriptions.md` |
| محتاج صفحتي الخصوصية والحذف | `infra/templates/privacy-policy.md` · `data-deletion.md` |
| محتاج تشغّل البنية التحتية | `infra/docker-compose.yml` + `18 §5` |
| محتاج تفهم قرار السلة A | `18 §0` |
