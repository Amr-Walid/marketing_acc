# 05 — Business Manager لكل منصة (الإعداد الصحيح)

> **ده الملف الفني الأهم.** الملكية المؤسسية هي أساس كل حاجة تانية.
> **الجمهور:** Governance Admin + IT
> **الوقت المطلوب للتنفيذ:** 2–4 أسابيع

---

## 1. ليه ده أهم من الأداة؟

| السؤال | الإجابة |
|---|---|
| لو ألغيت اشتراك أداة الـ SMM بكرة، هتفقد حساباتك؟ | ❌ لا |
| لو الموظف اللي عنده الحساب مشي، هتفقد حساباتك؟ | ✅ **أيوه — لو مفيش Business Manager** |

**الخلاصة:** الأداة قابلة للتبديل. الملكية لأ.

---

## 2. مفهوم أساسي: الفرق بين 4 حاجات

الناس بتلخبط بين دي، والخلط بيسبب أخطاء كارثية:

| المصطلح | إيه هو | مثال |
|---|---|---|
| **الحساب الشخصي** (Personal Profile) | بروفايل شخص حقيقي | بروفايل أحمد على فيسبوك |
| **الأصل** (Asset) | الحساب اللي بتنشر منه | صفحة "ABC Factory" |
| **الحاوية** (Business Manager) | الكيان المؤسسي اللي **يملك** الأصول | ABC Industries Meta BM |
| **الأداة** (SMM Tool) | برنامج بينشر عبر الـ API | Sendible |

### التسلسل الصح

```
   الشركة (كيان قانوني)
        │ تملك
        ▼
   Business Manager  ← المستوى اللي لازم تسيطر عليه
        │ يملك
        ▼
   الأصول (صفحات، حسابات، Pixels)
        │ يُدار عبر
        ▼
   حسابات شخصية (بصلاحيات محددة)  ← الأشخاص أدوات، مش مالكين
```

### التسلسل الغلط (اللي غالبًا عندك)

```
   حساب شخصي (أحمد)
        │ يملك
        ▼
   صفحة الشركة        ← ❌ الشركة مش موجودة في المعادلة!
```

---

## 3. Meta (Facebook + Instagram + Threads + WhatsApp)

### أ) الهيكل الصح

```
Meta Business Portfolio: "ABC Industries LLC"
│
├── 👥 People
│   ├── System Owner        → Full Control
│   ├── Governance Admin    → Full Control
│   └── Brand Owners        → Partial Access
│
├── 📄 Pages
│   ├── ABC Group (FB)
│   ├── ABC Factory (FB)
│   └── ABC Retail (FB)
│
├── 📷 Instagram Accounts
│   ├── @abcgroup
│   ├── @abcfactory
│   └── @abcretail
│
├── 💰 Ad Accounts
│   ├── ABC Group Ads
│   └── ABC Factory Ads
│
├── 🎯 Datasets (Pixels)
├── 🛒 Catalogs
├── 🌐 Domains (verified)
├── 💳 Payment Methods (بطاقة الشركة)
└── 🔗 Business Integrations (Tokens الأدوات)
```

### ب) BM واحد ولا متعدد؟

| الحالة | التوصية |
|---|---|
| الشركات كلها **نفس الكيان القانوني** | **BM واحد** + تنظيم داخلي |
| الشركات **كيانات قانونية منفصلة** | **BM لكل كيان** |
| في مصنع بفواتير منفصلة | BM منفصل |
| عايز فصل محاسبي كامل | BM منفصل |

**تحذير مهم:** Meta بتحد عدد الـ BMs اللي حساب شخصي واحد يقدر ينشئها (عادة 2 في البداية، وتزيد مع الوقت وحسن السلوك). خطّط لده.

**التوصية لحالتك:** لو الشركات كيانات قانونية منفصلة → **BM لكل كيان**، وربط الـ BMs عبر Partner Access.

### ج) خطوات الإعداد

#### الخطوة 1: إنشاء / التحقق من الـ BM

1. روح [business.facebook.com](https://business.facebook.com)
2. **مهم:** استخدم حساب شخصي لشخص **باقي في الشركة على المدى الطويل** (الـ System Owner)
3. اسم الـ BM = **الاسم القانوني للشركة** (مش الاسم التجاري)
4. أكمل **Business Verification** (توثيق الأعمال) — بيحتاج:
   - سجل تجاري / بطاقة ضريبية
   - إثبات عنوان
   - رقم تليفون الشركة
   - دومين الشركة

> **ليه التوثيق مهم؟** بدونه في حدود على الإعلانات، ومفيش وصول لميزات مهمة، والاسترجاع بيبقى أصعب.

#### الخطوة 2: إضافة الأشخاص (قبل الأصول)

```
Business Settings → Users → People → Add
```

| الشخص | الصلاحية |
|---|---|
| System Owner | Full Control |
| Governance Admin | Full Control |
| Brand Owner 1 | Employee Access + أصول محددة |
| Brand Owner 2 | Employee Access + أصول محددة |

⚠️ **لازم 2+ Full Control** — مش واحد.

#### الخطوة 3: نقل الصفحات للـ BM

**السيناريو أ) الصفحة مملوكة لبروفايل شخصي (المشكلة الشائعة)**

```
1. الشخص اللي عنده Full Control على الصفحة:
   يروح Page Settings → Page Roles → يتأكد إنه Admin

2. من الـ BM:
   Business Settings → Accounts → Pages → Add → "Add a Page"
   (مش "Request Access" — ده للصفحات اللي مش بتاعتك)

3. لو ظهر خطأ "You don't have permission":
   يعني الشخص مش Admin كامل على الصفحة → صحّح ده أولًا

4. بعد الإضافة، تأكد:
   Business Settings → Accounts → Pages → الصفحة ظاهرة ✅
```

**السيناريو ب) الصفحة تحت BM شخص تاني (فريلانسر / وكالة سابقة)**

```
الخيار 1 (المفضل): تطلب منهم ينقلوها
   BM بتاعهم → Pages → الصفحة → ... → Transfer Ownership → BM بتاعك

الخيار 2: Request Access (بيديك إدارة مش ملكية)
   ⚠️ ده مش حل — انت لازم الملكية

الخيار 3: لو رفضوا / مش موجودين
   → روح Meta Business Support → Report a Problem
   → جهّز: سجل تجاري، إثبات ملكية الدومين، إثبات العلامة التجارية
   → المدة: 2–8 أسابيع، والنتيجة مش مضمونة
```

#### الخطوة 4: ربط انستجرام

```
Business Settings → Accounts → Instagram accounts → Add
```

**شروط:**
- الحساب لازم يكون **Business** أو **Creator** (مش Personal)
- الأفضل: يكون مربوط بصفحة فيسبوك (بيسهّل النشر عبر API)

⚠️ **ملاحظة تقنية مهمة:** النشر التلقائي على انستجرام عبر أي أداة بيحتاج:
- Instagram Business/Creator Account
- مربوط بـ Facebook Page
- الاتنين في نفس الـ BM

لو مش متحقق من الشروط دي، الأداة مش هتقدر تنشر تلقائيًا (هتبعت Reminder بس).

#### الخطوة 5: الأمان

```
Business Settings → Security Center
```

| البند | الإجراء |
|---|---|
| Two-factor authentication | **Required for everyone** ✅ |
| Business verification | Complete ✅ |
| Admin count | 2+ ✅ |
| Allowed domains | أضف دومين الشركة |

#### الخطوة 6: طرق الدفع

```
Business Settings → Payments → Payment Methods
```
- ✅ بطاقة/حساب الشركة
- ❌ شيل أي بطاقة شخصية
- ✅ حدد Spending Limit لكل حساب إعلاني

#### الخطوة 7: تدقيق الـ Integrations

```
Business Settings → Integrations → Business Integrations
```

هنا هتلاقي **كل أداة خارجية عندها Token على حساباتك**. غالبًا هتلاقي أدوات نسيتها.

**الإجراء:** شيل أي أداة مش بتستخدمها. كل Token = باب دخول محتمل.

### د) Checklist Meta

- [ ] BM بالاسم القانوني للشركة
- [ ] Business Verification مكتمل
- [ ] 2+ أشخاص بـ Full Control
- [ ] كل الصفحات ظاهرة في `Accounts → Pages`
- [ ] كل حسابات انستجرام ظاهرة في `Accounts → Instagram`
- [ ] كل حسابات انستجرام نوعها Business/Creator
- [ ] 2FA مفروض على الكل (Required)
- [ ] الدومين متحقق (Domain Verification)
- [ ] بطاقة شركة فقط في الدفع
- [ ] Spending Limits محددة
- [ ] الـ Integrations منظّفة
- [ ] صفر صفحات مملوكة لبروفايلات شخصية

---

## 4. TikTok Business Center

### أ) الهيكل

```
TikTok Business Center: "ABC Industries"
│
├── 👥 Members
│   ├── Admin (System Owner)
│   ├── Admin (Governance Admin)
│   └── Members (Brand Owners)
│
├── 📱 TikTok Accounts (العضوية)
│   ├── @abcgroup
│   └── @abcfactory
│
├── 💰 Advertiser Accounts
├── 🏪 TikTok Shops
└── 🤝 Partners
```

### ب) نقطة مهمة جدًا

TikTok بتفصل بين:
1. **حسابات TikTok العضوية** (اللي بتنشر منها فيديوهات)
2. **الحسابات الإعلانية** (Advertiser Accounts)

**لازم تربط الاتنين** في الـ Business Center — الناس بتنسى الأول.

### ج) خطوات الإعداد

```
1. business.tiktok.com → Create Business Center

2. إضافة الأعضاء:
   Members → Invite → اختار الصلاحية (Admin / Standard / Analyst)

3. ربط حساب TikTok عضوي:
   Assets → TikTok Accounts → Add
   ← بيحتاج صاحب الحساب يوافق من التطبيق (Authorization)

4. ربط حساب إعلاني:
   Assets → Advertiser Accounts → Create/Add

5. الأمان:
   Settings → 2FA على كل الأعضاء
```

### د) تحذيرات TikTok

| ⚠️ التحذير | التفصيل |
|---|---|
| **حسابات TikTok الشخصية** | لازم تحوّلها لـ Business Account عشان تنشر عبر API |
| **الـ Authorization بينتهي** | التصريح بيحتاج تجديد دوري — راقبه |
| **النشر عبر API محدود** | TikTok عندها قيود على أنواع المحتوى القابل للنشر تلقائيًا |
| **حساب واحد ممكن يكون في BC واحد بس** | لو الحساب في BC تاني، لازم يتشال منه أولًا |

### هـ) Checklist TikTok

- [ ] Business Center منشأ باسم الشركة
- [ ] 2+ Admins
- [ ] كل حسابات TikTok العضوية مربوطة
- [ ] كل الحسابات نوعها Business
- [ ] الحسابات الإعلانية مربوطة
- [ ] 2FA على كل الأعضاء
- [ ] بطاقة شركة في الدفع

---

## 5. LinkedIn

### أ) الهيكل

```
LinkedIn Business Manager: "ABC Industries"
│
├── 👥 People (Admin / Employee)
├── 📄 Pages
│   ├── ABC Group
│   ├── ABC Manufacturing  ← Showcase Page ممكن
│   └── ABC Retail
├── 💰 Ad Accounts
└── 👥 Matched Audiences
```

### ب) مشكلة LinkedIn الخاصة ⚠️

**المشكلة:** أدمن صفحة LinkedIn لازم يكون بروفايله الشخصي **مربوط بالشركة كموظف حالي**.

**الخطر:** لو الموظف مشي وشال الشركة من بروفايله (أو حدّث وظيفته) → **ممكن يفقد صلاحية الأدمن تلقائيًا**.

**النتيجة الكارثية:** لو كان هو الأدمن الوحيد → الصفحة بتبقى **بدون أدمن**، واسترجاعها بيحتاج تواصل مع دعم LinkedIn (عملية طويلة).

**الحل:**
1. ✅ **3+ Super Admins على كل صفحة** — إلزامي
2. ✅ راجع الأدمنز كل 3 شهور
3. ✅ استخدم Business Manager (بيقلل الاعتماد على البروفايلات الشخصية)

### ج) خطوات الإعداد

```
1. business.linkedin.com/marketing-solutions/business-manager
   → Create Business Manager

2. إضافة الأشخاص:
   People → Invite → Admin / Employee

3. ربط الصفحات:
   Pages → Add Page → (لازم تكون Super Admin عليها)

4. ربط الحسابات الإعلانية:
   Ad Accounts → Add

5. على كل صفحة:
   Page → Admin tools → Manage admins
   → تأكد من 3+ Super Admins
```

### د) صلاحيات صفحة LinkedIn

| الصلاحية | يقدر يعمل | لمين |
|---|---|---|
| **Super Admin** | كل حاجة + إضافة/إزالة أدمنز | 3 أشخاص (System Owner, Gov Admin, Brand Owner) |
| **Content Admin** | نشر وتعديل المحتوى | Publisher |
| **Curator** | يقترح محتوى للموظفين | Content Creator |
| **Analyst** | التحليلات فقط | Analyst |
| **Paid Media Admin** | الحملات المدفوعة | من يدير الإعلانات |

### هـ) Checklist LinkedIn

- [ ] Business Manager منشأ
- [ ] 3+ Super Admins على **كل** صفحة
- [ ] كل الصفحات في الـ Business Manager
- [ ] كل الأدمنز موظفين حاليين
- [ ] مفيش أدمن واحد على أي صفحة
- [ ] مراجعة ربع سنوية مجدولة

---

## 6. Google (YouTube + Google Business Profile)

### أ) YouTube — الأخطر في الاسترجاع ⚠️

#### المشكلة الشائعة
قناة YouTube منشأة على **حساب Gmail شخصي**. لو الشخص مشي أو نسي الباسورد → **الاسترجاع شبه مستحيل**.

من منتديات دعم Google، حالات كتير زي:
> «فقدنا الوصول لقناة الشركة بعد ما الموظف مشي، ومش عارفين أصلًا ايميل مين كان مربوط.»

Google **مش عندها عملية واضحة** لاسترجاع قناة شركة من حساب شخصي.

#### الحل: Brand Account

**Brand Account** = حساب YouTube منفصل عن أي بروفايل شخصي، ويقدر يكون له **أكتر من مدير**.

```
Google Workspace (الشركة)
      │
      ▼
  Brand Account: "ABC Group"
      │ يديره
      ├── youtube.admin@abc.com     (Owner)
      ├── social.group@abc.com       (Manager)
      └── ahmed@abc.com              (Manager)
```

#### إزاي تحوّل قناة موجودة لـ Brand Account

```
1. من الحساب الحالي:
   YouTube → Settings → Advanced settings
   → "Move channel to a Brand Account"

2. لو الخيار مش موجود، القناة أصلًا Brand Account ✅

3. بعد التحويل:
   Settings → Permissions → Invite
   → أضف 2+ مديرين بايميلات شركة
```

⚠️ **تحذير قبل النقل:** نقل قناة لـ Brand Account بيأثر على بعض الميزات (مثل التعليقات القديمة والربط بـ Google Ads). اقرا تحذيرات Google قبل التنفيذ، واعمله في وقت هادئ.

#### صلاحيات Brand Account

| الصلاحية | يقدر يعمل |
|---|---|
| **Primary Owner** | كل حاجة + حذف القناة. **واحد بس** — خليه ايميل شركة إداري |
| **Owner** | كل حاجة عدا حذف القناة |
| **Manager** | رفع، تعديل، إدارة |
| **Editor** | تعديل بدون رفع |
| **Viewer** | مشاهدة |

**التوصية:** Primary Owner = `youtube.admin@abc.com` (ايميل إداري مش لشخص) + 2 Owners

---

### ب) Google Business Profile (مهم جدًا للمصنع والفروع)

لو عندك مصنع وفروع، الـ GBP هو **أهم أصل رقمي** — لأنه اللي بيظهر في خرايط Google والبحث المحلي.

#### الهيكل الصح

```
Organization Account: "ABC Industries"
│
├── 📍 Business Group: "المصانع"
│   ├── ABC Factory - 6th of October
│   └── ABC Factory - Sadat City
│
├── 📍 Business Group: "الفروع"
│   ├── ABC Retail - Nasr City
│   ├── ABC Retail - Maadi
│   └── ABC Retail - Alexandria
│
└── 📍 Business Group: "المكاتب"
    └── ABC HQ
```

#### الصلاحيات

| المستوى | الصلاحية | لمين |
|---|---|---|
| Organization | Owner | الشركة |
| Business Group | Owner / Manager | Governance Admin |
| Location | Manager / Site Manager | مدير الفرع |

#### إعداد

```
1. business.google.com → Businesses
2. Create business group لكل تصنيف
3. انقل الأماكن للمجموعات
4. أضف المستخدمين على مستوى المجموعة (مش لكل مكان)
```

**فايدة الـ Business Groups:** تدير 20 فرع بإضافة شخص مرة واحدة، مش 20 مرة.

### ج) Checklist Google

**YouTube:**
- [ ] كل القنوات = Brand Accounts (مش Gmail شخصي)
- [ ] Primary Owner = ايميل إداري للشركة
- [ ] 2+ Owners/Managers
- [ ] مفيش قناة على حساب شخصي

**Google Business Profile:**
- [ ] Organization Account منشأ
- [ ] Business Groups منظّمة
- [ ] كل الأماكن في مجموعات
- [ ] صفر أماكن على حسابات شخصية
- [ ] معلومات كل مكان محدّثة (ساعات، تليفون، عنوان)

---

## 7. X (Twitter) — الأضعف حوكميًا

### المشكلة
X **مش عندها Business Manager** حقيقي للحسابات العضوية. الحساب بيتحكم فيه من عنده الايميل والباسورد.

### الحل (تقليل المخاطر)

| الإجراء | التفصيل |
|---|---|
| ✅ ايميل شركة | `social.brand@abc.com` — Group مش فرد |
| ✅ كلمة سر قوية في Vault | صفر مشاركة يدوية |
| ✅ 2FA بـ TOTP مشترك | مش SMS |
| ✅ حفظ Backup Codes | في الـ Vault + خزنة ورقية |
| ✅ النشر عبر أداة SMM | متسلّمش كلمة السر لحد |
| ✅ رقم استرجاع = خط شركة | مش موبايل موظف |
| ⚠️ تجنّب الاعتماد على X للأعمال الحرجة | لأن الاسترجاع صعب |

### ملاحظة تقنية
X غيّرت نموذج الـ API لنموذج **مدفوع بالاستخدام** (Pay-per-use). ده معناه:
- النشر عبر أدوات SMM ممكن يكون محدود أو له تكلفة إضافية
- بعض الأدوات بتحمّل رسوم إضافية للـ X (مثال: Metricool بتحمّل $10/شهر لكل حساب X)

**التوصية:** لو X مش منصة أساسية لجمهورك (وفي مصر غالبًا مش أساسية للـ B2B الصناعي)، خفّض أولويتها.

---

## 8. المنصات الأخرى

### Pinterest
```
Pinterest Business Hub → Business Access
- Admin / Analyst / Content Creator roles
- ايميل شركة + 2FA
```

### Snapchat
```
Snapchat Business Manager
- Organization → Members → Roles
- مهم لو جمهورك شباب
```

### WhatsApp Business
| النوع | الحوكمة |
|---|---|
| **WhatsApp Business App** | مربوط برقم — لازم **خط شركة** مش موبايل موظف ⚠️ |
| **WhatsApp Business API** | تحت Meta BM ✅ الأفضل مؤسسيًا |

⚠️ **خطر شائع:** WhatsApp Business على موبايل مندوب. لو المندوب مشي، الرقم والمحادثات بتمشي معاه. **ده أصل تجاري حقيقي — أمّنه.**

### Telegram
- قنوات: لازم 2+ أدمن
- مربوطة بحسابات شخصية → خطر
- استخدم حسابات بأرقام شركة

---

## 9. جدول ملخص: مستوى الخطر لكل منصة

| المنصة | قوة الحوكمة | صعوبة الاسترجاع | الأولوية |
|---|---|---|---|
| **Meta** (FB/IG) | 🟢 قوية (BM ممتاز) | 🟡 متوسطة | 🔴 عالية (أهم منصة) |
| **TikTok** | 🟡 متوسطة | 🟠 صعبة | 🟠 عالية |
| **LinkedIn** | 🟡 متوسطة (مشكلة الأدمن) | 🟠 صعبة | 🟠 عالية (B2B) |
| **YouTube** | 🟡 متوسطة (Brand Account) | 🔴 **صعبة جدًا** | 🔴 **عاجلة** |
| **Google Business** | 🟢 قوية (Org Account) | 🟡 متوسطة | 🔴 عالية (المصنع/الفروع) |
| **X** | 🔴 ضعيفة | 🔴 صعبة جدًا | 🟡 متوسطة |
| **WhatsApp Business App** | 🔴 ضعيفة (مربوط برقم) | 🔴 صعبة | 🟠 عالية |
| **Pinterest** | 🟢 معقولة | 🟡 متوسطة | 🟢 منخفضة |
| **Snapchat** | 🟡 متوسطة | 🟡 متوسطة | 🟢 منخفضة |
| **Telegram** | 🔴 ضعيفة | 🟠 صعبة | 🟡 متوسطة |

### الترتيب الموصى به للتنفيذ

| الأسبوع | المنصة | ليه |
|---|---|---|
| **1** | **YouTube** | أصعب استرجاع = أعلى خطر |
| **1** | **WhatsApp Business** | أصل تجاري مربوط بموبايلات |
| **2** | **Meta** (FB + IG) | أكبر عدد حسابات، وأهم منصة |
| **3** | **Google Business Profile** | مهم للمصنع والفروع |
| **3** | **LinkedIn** | مشكلة الأدمن الوحيد |
| **4** | **TikTok** | Business Center |
| **4** | **X + الباقي** | أقل أهمية |

---

## 10. جدول تتبع التنفيذ

استخدم الجدول ده لتتبع الشغل:

| المنصة | BM موجود؟ | موثّق؟ | 2+ أدمن؟ | كل الأصول مربوطة؟ | 2FA؟ | دفع شركة؟ | Integrations نظيفة؟ | ✅ |
|---|---|---|---|---|---|---|---|---|
| Meta | | | | | | | | |
| TikTok | | | | | | | | |
| LinkedIn | | | | | | | | |
| YouTube | | | | | | | | |
| Google Business | | | | | | | | |
| X | N/A | N/A | | | | | | |
| Pinterest | | | | | | | | |
| WhatsApp | | | | | | | | |

---

## 11. مشاكل شائعة وحلولها

| المشكلة | الحل |
|---|---|
| «مش عارف أضيف الصفحة للـ BM» | تأكد إنك Full Admin على الصفحة نفسها أولًا |
| «الصفحة تحت BM حد تاني» | اطلب Transfer Ownership. لو رفض → Meta Support بإثبات ملكية |
| «الحساب على انستجرام Personal» | حوّله لـ Business من التطبيق: Settings → Account type |
| «مش عارف مين عمل الحساب» | Meta: Page → About → Page transparency. TikTok/آخرين: دعم المنصة |
| «القناة على Gmail موظف مشي» | حاول Google Account Recovery. لو فشل → دعم Google + إثبات علامة تجارية. صعب جدًا |
| «صفحة LinkedIn بدون أدمن» | LinkedIn Help → "Claim admin access" بإثبات إنك موظف بايميل شركة |
| «حساب معلّق (Suspended)» | Appeal من داخل المنصة. جهّز إثبات الهوية والملكية |
| «في حساب مزيّف باسمنا» | Report Impersonation + إثبات العلامة التجارية. راجع ملف 16 |
| «فقدنا الـ 2FA» | استخدم Backup Codes. لو مفقودة → عملية استرجاع طويلة |
| «BM محظور (Restricted)» | Business Support → Appeal. جهّز الأوراق القانونية |

---

## 12. جهّز الأوراق مسبقًا (Documentation Pack)

كل عمليات الاسترجاع والتوثيق بتطلب نفس الأوراق. جهّزها مرة واحدة في فولدر آمن:

| المستند | الاستخدام |
|---|---|
| السجل التجاري | توثيق الأعمال + الاسترجاع |
| البطاقة الضريبية | توثيق الأعمال |
| شهادة تسجيل العلامة التجارية | حالات التزييف والاسترجاع |
| إثبات ملكية الدومين | Domain Verification |
| فاتورة مرافق باسم الشركة | إثبات عنوان |
| صورة هوية المسؤول | التحقق الشخصي |
| خطاب تفويض من الشركة | لو المسؤول مش المالك |
| Screenshots للـ BM الحالي | إثبات إدارة سابقة |

**احفظها في:** فولدر مشترك مقيّد الصلاحية + نسخة في Vault.

---

## الخطوة التالية

- **الأدوات:** [`06-مقارنة-الأدوات-الجاهزة.md`](06-مقارنة-الأدوات-الجاهزة.md)
- **الأمان:** [`10-الأمان-وإدارة-الأسرار.md`](10-الأمان-وإدارة-الأسرار.md)
- **إيه لو فقدنا حساب:** [`16-المخاطر-والاسترجاع.md`](16-المخاطر-والاسترجاع.md)

---

*آخر تحديث: 25 أغسطس 2026*
