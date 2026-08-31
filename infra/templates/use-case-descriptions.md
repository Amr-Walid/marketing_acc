# نصوص Use Case جاهزة — لكل منصة

> **هذا الملف هو الأهم في مجلد القوالب.** وصف الـ Use Case الغامض هو السبب الأول
> للرفض بعد الـ Screencast.
>
> **القاعدة الحاكمة في سطر واحد:**
> اكتب أنك أداة داخلية لأصول تملكها، **بلا مواربة**. لا تحاول أن تبدو منصة SaaS —
> المراجع سيطلب دليلًا على وجود عملاء خارجيين ولن تجده، فتُرفض.
>
> ⚠️ **استبدل كل `{{...}}`** — ولا تنسخ النصوص بلا تعديل. أرقامك ووحداتك يجب أن
> تكون حقيقية، لأن المراجع قد يتحقق منها.

---

## 0. جدول: أي نص أستخدم؟

| المنصة | المسار | تحتاج نص Use Case؟ | القسم |
|---|---|---|---|
| Meta (Standard Access) | لا مراجعة | ❌ لا — لا يوجد فورم | — |
| Meta (Advanced Access) | مراجعة كاملة | ✅ نعم، لكل صلاحية | §2 |
| LinkedIn Development Tier | فورم وصول | ✅ **نعم — ستحتاجه فعلًا** | §1 |
| LinkedIn Standard Tier | فورم + Screencast | ✅ نعم | §1.4 |
| YouTube | فورم تدقيق | ✅ نعم | §3 |
| TikTok | — | ❌ **لا تقدّم** (راجع `docs/19 §4`) | §4 |

---

## 1. LinkedIn — Community Management API

### 1.1 الوصف الأساسي (Description of your use case)

```
{{COMPANY_LEGAL_NAME}} is a multi-brand group operating {{N_BUSINESS_UNITS}} business
units. We are building an internal content publishing and governance system used
exclusively by our own marketing employees to manage the {{N_LINKEDIN_PAGES}} LinkedIn
Company Pages that our group owns.

We are not a software vendor and this application is not offered to third parties.
There are no external customers, no resale, and no public sign-up. The only users are
{{N_EMPLOYEES}} named employees of {{COMPANY_LEGAL_NAME}}, authenticated through our
internal identity system.

Our use of the Community Management API covers two approved use cases:

1. Page Management — our marketing team composes a post once, and the system
   publishes it to the relevant LinkedIn Company Pages we own. The team also reads
   comments on our own posts so they can respond to our audience.

2. Page Analytics — we retrieve aggregate follower and post statistics for our own
   Pages to produce a consolidated monthly performance report for our management.

Business problem this solves: our brands' social media accounts are currently managed
through shared passwords and personal accounts, with no central record of who has
access to which asset. When an employee leaves, we have no reliable way to know which
accounts they still control. This system establishes a single register of our owned
accounts, enforced corporate ownership, and an auditable access-revocation process.

Expected API volume: approximately {{DAILY_CALLS}} calls per day across
{{N_LINKEDIN_PAGES}} Pages, well within the Development tier limit of 500 calls per
application per 24 hours.

Data handling: LinkedIn data is stored on infrastructure we control in
{{HOSTING_COUNTRY}}. We do not sell, share, or transfer LinkedIn data to any third
party. We do not build profiles of members. The only member personal data we display
is the public display name and profile image of members who comment on our own posts,
shown to our own moderators for the purpose of responding.
```

### 1.2 لماذا يعمل هذا النص

| العنصر | الوظيفة |
|---|---|
| "multi-brand group... {{N}} business units" | يشرح سبب الحاجة لأداة مركزية |
| "**We are not a software vendor**" | يمنع تصنيفك كـ SaaS يحتاج Standard Tier |
| "no external customers, no resale, no public sign-up" | ينفي الاستخدامات المقيّدة صراحةً |
| **يسمّي حالتي الاستخدام بأسماء LinkedIn الرسمية** | Page Management / Page Analytics — يطابق تصنيفهم |
| "Business problem this solves" | LinkedIn تريد حالة استخدام تجارية حقيقية |
| رقم حجم النداءات + مقارنته بالحد | يبرهن أن Development Tier كافٍ |
| فقرة معالجة البيانات | تجيب على أسئلة الخصوصية قبل أن تُسأل |

### 1.3 الحقول القصيرة في الفورم

| الحقل | النص |
|---|---|
| Company name | `{{COMPANY_LEGAL_NAME}}` (الاسم القانوني حرفيًا) |
| Company website | `{{COMPANY_WEBSITE}}` |
| App name | `{{GROUP_NAME}} Social Publisher` 🔴 بلا "Linked"/"In" |
| Business email | `{{NAME}}@{{DOMAIN}}` 🔴 بلا Gmail |
| Privacy policy URL | `https://social.{{DOMAIN}}/privacy` (تعمل الآن) |
| Are you an agency? | `No — we manage only our own Pages.` |
| Number of clients | `0 — internal use only.` |

### 1.4 إضافة لـ Standard Tier (فقط إذا احتجته)

> ⚠️ راجع `docs/19 §3.2` أولًا: **غالبًا لا تحتاجه، والتقديم قد يضرّك.**

```
We are requesting Standard Tier because our publishing volume has grown to
{{ACTUAL_CALLS}} calls per day, which exceeds the Development tier limit of 500 calls
per application per 24 hours. Our integration is complete and in production use by
{{N_EMPLOYEES}} employees across {{N_LINKEDIN_PAGES}} Company Pages.

The attached screen recording demonstrates each use case listed in this form:
the complete OAuth authorization flow, publishing a post to a Company Page we own,
how a member's comment on that post is displayed to our moderators, and exactly which
personal data fields (public display name and profile image only) are shown.
```

---

## 2. Meta — Advanced Access (للطوارئ فقط)

> 🔴 في السلة A أنت على **Standard Access** ولا يوجد فورم تملؤه.
> استخدم هذا فقط إذا تغيّر نموذج العمل. راجع `docs/19 §2.7`.

**قاعدة Meta:** الوصف يجب أن يكون **محددًا لكل صلاحية**، لا وصفًا عامًا للتطبيق.

### `pages_manage_posts`

```
Our marketing team manages {{N_FB_PAGES}} Facebook Pages owned by
{{COMPANY_LEGAL_NAME}}. Our application requires pages_manage_posts so that an
authorized employee can compose a post once in our system and publish it to the
correct Page, then edit or delete that post from the same interface without logging
into Facebook directly.

Specific example: our {{BRAND_EXAMPLE}} brand publishes {{N_POSTS}} posts per week.
Today each post is published manually by an employee logging into Facebook with
shared credentials — which is why we cannot audit who published what. With this
permission, posts are published by our system under a named employee's account, and
every action is logged for accountability.

This permission is used only on Pages owned by {{COMPANY_LEGAL_NAME}} and claimed by
our Business Portfolio. We do not publish to Pages we do not own.
```

### `pages_read_engagement`

```
pages_read_engagement is a required dependency of pages_manage_posts.

We also use it to display our own published posts back to our team inside the
application, so that an employee can confirm a scheduled post was published
correctly and see its engagement without leaving the tool. Additionally, we retrieve
aggregate Page metadata to produce a monthly internal performance report.
```

### `pages_show_list`

```
pages_show_list allows an authorized employee to see the list of Facebook Pages they
administer when connecting an account, so they can select the correct Page as the
publishing target. Without it, an employee cannot choose which of our
{{N_FB_PAGES}} Pages to publish to.
```

### `instagram_content_publish`

```
Our group operates {{N_IG_ACCOUNTS}} Instagram professional accounts, each linked to a
Facebook Page we own. We require instagram_content_publish so an authorized employee
can publish a photo or video post to the correct Instagram account from our internal
system, using the same approved content and scheduling workflow used for Facebook.

This permission is used exclusively on Instagram professional accounts owned by
{{COMPANY_LEGAL_NAME}}.
```

### `instagram_basic`

```
instagram_basic is a required dependency of instagram_content_publish. We use it to
retrieve the Instagram professional account ID and username linked to each Facebook
Page we own, so the employee can confirm they are publishing to the correct brand
account before the post goes live.
```

---

## 3. YouTube — Audit and Quota Extension Form

```
{{COMPANY_LEGAL_NAME}} is a multi-brand group that owns and operates
{{N_YT_CHANNELS}} YouTube channels, one per brand. We are requesting an API
compliance audit for our internal content publishing system.

What our API client does: an authorized employee of {{COMPANY_LEGAL_NAME}} uploads a
video through our internal system, which calls videos.insert to upload it to the
correct brand channel with the title, description and metadata that were approved in
our internal review process. The system also calls channels.list and videos.list to
display our own channels and confirm that an upload completed successfully.

Who our users are: {{N_EMPLOYEES}} named employees of {{COMPANY_LEGAL_NAME}}. There
are no external users, no public sign-up, and the application is not offered to third
parties.

API methods used: videos.insert, channels.list, videos.list. We use no other methods.

Estimated daily usage: {{DAILY_UPLOADS}} videos.insert calls per day across
{{N_YT_CHANNELS}} channels, plus approximately {{DAILY_READS}} read calls for
verification and reporting.

Why we need the audit: our primary need is not additional quota — our expected volume
is well within the default allocation. We need the audit so that videos uploaded
through our API project are not restricted to private viewing mode, since the videos
we upload are our own brand content intended for public viewing on our own channels.

How we comply with the YouTube API Services Terms of Service:
- We upload only content that {{COMPANY_LEGAL_NAME}} owns or is licensed to publish.
- We do not display YouTube data publicly outside our own internal reporting.
- We do not store YouTube user data beyond the aggregate metrics for our own
  channels described in our Privacy Policy.
- We do not sell, transfer or share YouTube data with any third party.
- We do not modify or obscure the YouTube player or branding.
- Our OAuth client requests the narrowest scopes sufficient for this purpose:
  youtube.upload, youtube.readonly and yt-analytics.readonly. We deliberately do not
  request the broad "youtube" scope because our use case does not require the ability
  to delete content.

Privacy Policy: https://social.{{DOMAIN}}/privacy
Terms of Service: https://social.{{DOMAIN}}/terms
```

> **⭐ لماذا الفقرة الأخيرة قوية:** أن تشرح **لماذا لم تطلب** `youtube` الواسع
> يُظهر للمراجع أنك تفهم مبدأ أقل صلاحية. هذه إشارة ثقة نادرة في الفورمات.

---

## 4. TikTok

```
لا يوجد نص. القرار المؤسسي: عدم التقديم.
السبب: قواعد الاستخدام المقصود لدى TikTok ترفض صراحةً "أداة لمساعدة فريقك على رفع
محتوى للحسابات التي تديرها" — وهو وصف حرفي لحالتنا.
راجع docs/19 §4 للتفصيل والبديل التشغيلي.
```

---

## 5. 🔴 عبارات تُسبب الرفض — ومقابلها الصحيح

| ❌ لا تكتب | ✅ اكتب | لماذا |
|---|---|---|
| "social media management platform" | "internal publishing system for our own accounts" | الأولى تعني SaaS → تصنيف أصعب |
| "for our clients" | "for our own business units" | "clients" تعني أطراف ثالثة → Standard Tier إجباري |
| "we may collect user data" | "we retrieve X, Y and Z only" | الغموض يُقرأ كإخفاء |
| "to improve user experience" | غرض محدد بالاسم | لا تعني شيئًا للمراجع |
| "scalable to thousands of accounts" | العدد الحقيقي: "{{N}} accounts" | المبالغة تستدعي تدقيقًا أعمق |
| "similar to Hootsuite/Buffer" | صِف نظامك أنت | تدعو للمقارنة بمنصة اجتازت مراجعة أصعب |
| "we store all API responses" | سياسة احتفاظ محددة بمدة | يفشل تدقيق البيانات |
| "and other purposes" | أنهِ القائمة | الفئة المفتوحة سبب رفض |

---

## 6. قائمة تحقق قبل الإرسال

- [ ] كل `{{...}}` مستبدل بقيمة حقيقية — **ابحث عن `{{`**
- [ ] الأرقام حقيقية ومطابقة لسجل الأصول (`SELECT count(*) FROM accounts WHERE platform='...'`)
- [ ] كلمة "internal" أو "our own" مذكورة صراحةً
- [ ] لا وجود لكلمة "client" أو "customer" بمعنى طرف ثالث
- [ ] Privacy Policy و ToS يفتحان عامًا **الآن** (اختبرهما بـ `curl -I`)
- [ ] اسم الشركة القانوني متطابق في: الفورم، الـ Privacy Policy، سجل الشركة
- [ ] الصلاحيات المطلوبة = الحد الأدنى فقط (راجع جداول `docs/19`)
- [ ] لكل صلاحية في Meta: نص مستقل يشرحها هي تحديدًا
- [ ] 🔴 نسخة من النص النهائي محفوظة في `platform_apps.next_action` أو مستند مؤرشف
      — لأنك ستحتاجه حرفيًا عند التجديد السنوي أو إعادة التقديم
