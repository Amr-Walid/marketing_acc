# قالب Terms of Service — لصفحة عامة على دومينك

> **الغرض:** Google (YouTube OAuth consent screen) يشترط رابط ToS. Meta تطلبه لـ Advanced Access.
> **الملاحظة الأهم:** التطبيق داخلي، فالـ ToS هنا **بين الشركة وموظفيها** — لا يجوز
> نسخ قالب SaaS يتحدث عن "العملاء" و"الاشتراكات" و"الفواتير". التطابق مع نموذج
> استخدام لا يطابق واقعك سبب رفض متكرر.
>
> استبدل كل `{{...}}`، وانشرها على `https://social.<domain>/terms` **خارج الـ VPN**.

---

# Terms of Service — {{APP_NAME}}

**Last updated:** {{YYYY-MM-DD}}
**Effective date:** {{YYYY-MM-DD}}

## 1. Scope and Acceptance

These Terms of Service ("Terms") govern access to and use of **{{APP_NAME}}** (the
"Application"), an internal content publishing and governance system operated by
{{COMPANY_LEGAL_NAME}} ("the Company"), registered at {{REGISTERED_ADDRESS}}.

**The Application is not a public service.** Access is granted only to employees,
contractors and authorized agents of the Company and its business units
("Authorized Users"). By accessing the Application, an Authorized User accepts these
Terms. If you do not accept these Terms, do not access the Application.

## 2. Purpose

The Application enables Authorized Users to:

1. Create, schedule and publish content to social media accounts **owned by the
   Company**;
2. View aggregate performance reporting for the Company's own content;
3. Maintain a governance record of access to the Company's digital assets.

The Application does **not** provide services to third parties and does **not**
publish to accounts the Company does not own.

## 3. Eligibility and Access

- Access requires a valid corporate account issued by the Company's IT department.
- Access is granted on a least-privilege basis and is tied to the Authorized User's
  role.
- Access terminates automatically when the Authorized User's engagement with the
  Company ends.
- Credentials are personal and **must not be shared**. Sharing credentials is a
  material breach of these Terms.

## 4. Acceptable Use

Authorized Users **must**:

- Publish only content approved through the Company's content approval process;
- Comply with the terms and community guidelines of every platform they publish to,
  including but not limited to Meta, LinkedIn, Google/YouTube and TikTok;
- Comply with all applicable advertising, disclosure and consumer protection laws,
  including disclosure of paid partnerships and promotional content;
- Report any suspected security incident immediately to {{SECURITY_CONTACT_EMAIL}}.

Authorized Users **must not**:

- Use the Application to publish to any account not owned by the Company;
- Attempt to extract, export or retain platform data beyond what is required for
  their role;
- Circumvent access controls, rate limits, or audit logging;
- Use the Application for personal accounts or personal purposes;
- Publish unlawful, deceptive, infringing, or harassing content;
- Share, export or publish access tokens, credentials or secrets.

## 5. Content Ownership and Responsibility

- All content published through the Application is the Company's content and remains
  the Company's responsibility.
- Authorized Users are accountable for the content they publish under their account.
- The Company reserves the right to remove any content and revoke access at any time.

## 6. Third-Party Platforms

The Application integrates with third-party social media platforms via their public
APIs. Those platforms are independent of the Company. Their availability, rate
limits, features and terms may change without notice, and such changes may affect the
Application's functionality.

Use of these integrations is additionally governed by:

- [Meta Platform Terms](https://developers.facebook.com/terms/)
- [LinkedIn Marketing API Terms](https://www.linkedin.com/legal/l/marketing-api-terms)
- [YouTube Terms of Service](https://www.youtube.com/t/terms) and the
  [YouTube API Services Terms of Service](https://developers.google.com/youtube/terms/api-services-terms-of-service)

Where these Terms conflict with a platform's terms in respect of that platform's
data, the platform's terms prevail.

## 7. Monitoring, Logging and Audit

Authorized Users acknowledge that the Application records actions taken within it,
including publishing actions, access grants and configuration changes, for security,
accountability and audit purposes. These records are retained as described in the
[Privacy Policy]({{PRIVACY_POLICY_URL}}).

## 8. Security Obligations

Authorized Users must:

- Enable multi-factor authentication where offered;
- Store all credentials only in the Company's approved secrets manager;
- Never store credentials in messaging apps, spreadsheets, email or plain text files;
- Use a Company-managed device for administrative access.

## 9. Availability

The Application is provided on an "as available" basis for internal use. The Company
does not warrant uninterrupted availability and may suspend access for maintenance,
security or operational reasons.

## 10. Termination

The Company may suspend or terminate any Authorized User's access at any time,
including immediately and without notice, in the event of a suspected security
incident or breach of these Terms.

Upon termination, the Authorized User must cease all use of the Application and
return or destroy any Company data in their possession.

## 11. Limitation of Liability

To the maximum extent permitted by {{APPLICABLE_LAW}}, the Application is provided
without warranties of any kind. The Company is not liable for indirect, incidental or
consequential damages arising from use of the Application.

## 12. Changes to These Terms

The Company may amend these Terms. Material changes will be communicated to
Authorized Users through internal channels and reflected in the "Last updated" date.
Continued use after notification constitutes acceptance.

## 13. Governing Law

These Terms are governed by the laws of {{GOVERNING_JURISDICTION}}. Disputes are
subject to the exclusive jurisdiction of the courts of {{GOVERNING_JURISDICTION}}.

## 14. Contact

| | |
|---|---|
| **Legal entity** | {{COMPANY_LEGAL_NAME}} |
| **Registered address** | {{REGISTERED_ADDRESS}} |
| **General contact** | {{CONTACT_EMAIL}} |
| **Security contact** | {{SECURITY_CONTACT_EMAIL}} |
| **Privacy Policy** | {{PRIVACY_POLICY_URL}} |

---

## ✅ قائمة تحقق قبل النشر

- [ ] كل `{{...}}` مستبدل (ابحث عن `{{`)
- [ ] الرابط يعمل عامًا: `curl -I https://social.<domain>/terms` → 200
- [ ] الاسم القانوني مطابق لسجل الشركة ولما كُتب في Privacy Policy
- [ ] الرابط مُدخل في Google Cloud → OAuth consent screen
- [ ] لا يوجد ذكر لـ "subscription" أو "billing" أو "customers" (نموذج غير مطابق)
- [ ] مراجعة قانونية موثّقة
