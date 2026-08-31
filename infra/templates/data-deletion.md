# قالب Data Deletion — الصفحة العامة + الـ Callback

> **الغرض:** Meta تشترط على **كل** تطبيق أحد الخيارين في
> `App Dashboard → Settings → Basic`:
> - **Data Deletion Instructions URL** — صفحة نصية تشرح كيف يطلب المستخدم الحذف، أو
> - **Data Deletion Callback URL** — نقطة نهاية (endpoint) تستقبل طلب حذف موقّعًا من Meta.
>
> ## 🔴 أيّهما تختار؟ — قاعدة قرار من سطرين
>
> ```
> هل تطبيقك بيسجّل دخول مستخدمين خارجيين (Facebook Login لأشخاص مش موظفينك)؟
> ├── لأ (حالة السلة A) → اختر Instructions URL. صفحة ثابتة. خلاص.
> └── أيوه            → لازم Callback URL (كود شغّال). اقرأ القسم ب.
> ```
>
> **في حالتنا (Standard Access + System User + موظفون فقط): `Instructions URL` كافية.**
> لا تبنِ callback لا تحتاجه — كود مكشوف على الإنترنت بلا داعٍ = سطح هجوم إضافي.
>
> ## قبل الاستخدام
>
> 1. **استبدل كل `{{...}}`.** أي متغيّر متبقٍّ = رفض.
> 2. 🔴 **انشرها خارج الـ VPN** على `https://social.<domain>/data-deletion`
>    واختبر: `curl -sI https://social.<domain>/data-deletion | head -1` → لازم `200`.
> 3. الرابط ده هو نفسه `{{DATA_DELETION_URL}}` المذكور في `privacy-policy.md §7`.

---

# القسم أ — Data Deletion Instructions (الصفحة الثابتة)

<!-- انسخ ما بعد هذا السطر إلى صفحة HTML/Markdown عامة -->

# Data Deletion Instructions — {{APP_NAME}}

**Last updated:** {{YYYY-MM-DD}}

## About this Application

**{{APP_NAME}}** is an internal tool operated by {{COMPANY_LEGAL_NAME}}. It is used
solely by our authorized employees to publish and schedule content to social media
accounts **owned and operated by {{COMPANY_LEGAL_NAME}}**.

The Application does **not** offer accounts to the public, does **not** allow
third parties to sign in, and does **not** store personal data about visitors to our
social media pages beyond what is described below.

## What data the Application holds

| Data | Whose data | Where it comes from |
|---|---|---|
| Name and corporate email | Our own authorized employees | Our internal IT directory |
| OAuth access tokens | Our own company accounts | The platform API |
| Content we published, and its scheduling metadata | {{COMPANY_LEGAL_NAME}} | Created by our employees |
| Aggregate performance metrics | {{COMPANY_LEGAL_NAME}} | The platform API |
| Public comments on our own posts, incl. the commenter's public display name | Members of the public who chose to comment | The platform API |

## How to request deletion

### 1. If you commented on, or interacted with, one of our pages

Send an email to **{{PRIVACY_CONTACT_EMAIL}}** with the subject line
**"Data Deletion Request"** and include:

1. The public display name shown on your comment or interaction;
2. The URL of the post or page where the interaction took place;
3. The approximate date of the interaction.

We will delete the copy of that interaction held in the Application within
**{{DELETION_DAYS}} days** and confirm by email.

> **Note:** deleting the copy held by the Application does **not** delete your comment
> from the platform itself. To delete the comment from the platform, delete it from
> your own account, or use the platform's own settings:
> [Facebook](https://www.facebook.com/help/delete_account) ·
> [Instagram](https://help.instagram.com/) ·
> [LinkedIn](https://www.linkedin.com/help/linkedin/answer/63) ·
> [Google/YouTube](https://myaccount.google.com/delete-services-or-account)

### 2. If you are, or were, an authorized employee

Submit the request to **{{PRIVACY_CONTACT_EMAIL}}**. Your access is revoked and your
personal data is deleted or anonymized within **{{OFFBOARDING_DAYS}} days**, except
records we are required to retain for audit or legal purposes. In that case, records
are limited to: the actor identifier, the action performed, and the timestamp.

### 3. To remove a connected company account

An administrator disconnects the account inside the Application. On disconnection:

- the stored access token is deleted **immediately** and the token is revoked at the
  platform;
- data retrieved from that account is deleted within **{{DELETION_DAYS}} days**.

## Revoking the Application's access yourself

You can remove the Application's access at any time from the platform side, without
contacting us:

| Platform | Where |
|---|---|
| Facebook | Settings & privacy → Settings → Apps and Websites |
| Instagram | Settings → Website permissions → Apps and websites |
| LinkedIn | Settings → Data privacy → Permitted services |
| Google / YouTube | myaccount.google.com → Data & privacy → Third-party apps |

Once access is revoked, the Application can no longer read or publish, and the stored
token is deleted at its next scheduled reconciliation, or immediately upon request.

## What we do not do

- We do not sell, rent, or trade data.
- We do not use platform data for advertising or profiling.
- We do not access accounts we do not own.

## Contact

| | |
|---|---|
| **Legal entity** | {{COMPANY_LEGAL_NAME}} |
| **Registered address** | {{REGISTERED_ADDRESS}} |
| **Deletion requests** | {{PRIVACY_CONTACT_EMAIL}} |
| **Response time** | within {{RESPONSE_DAYS}} days |
| **Privacy Policy** | {{PRIVACY_POLICY_URL}} |

<!-- نهاية النص العام -->

---

# القسم ب — Data Deletion Callback (لو اضطررت فقط)

> 🔴 **متنفّذش القسم ده في السلة A.** نفّذه فقط لو بقى في التطبيق تسجيل دخول
> لمستخدمين خارجيين. الـ callback بيستقبل طلبًا **موقّعًا** من Meta ويجب أن يرد
> بـ JSON فيه رابط تتبّع + كود تأكيد.

## ب.1 العقد (contract) اللي Meta بتتوقعه

| البند | القيمة |
|---|---|
| الطريقة | `POST` |
| Content-Type | `application/x-www-form-urlencoded` |
| الحقل | `signed_request` |
| الرد المتوقّع | `200` + `{"url": "...", "confirmation_code": "..."}` |
| `url` | صفحة عامة يفتحها المستخدم ليتابع حالة طلبه |
| `confirmation_code` | معرّف الطلب عندك (نصّي) |

الـ `signed_request` عبارة عن `<base64url(signature)>.<base64url(payload)>`،
والتوقيع هو `HMAC-SHA256(payload_b64, app_secret)`.

## ب.2 التنفيذ — Flask (Python 3.11+، بلا مكتبات خارجية غير Flask)

احفظه في `infra/deletion-callback/app.py`:

```python
#!/usr/bin/env python3
"""Meta Data Deletion Callback — تنفيذ مرجعي.

الأمان: نتحقّق من التوقيع أولًا وقبل أي شيء آخر. أي طلب غير موقّع صحيحًا
يُرفض بـ 400 ولا يُسجّل منه أي بيانات (منع تلويث السجل).

التشغيل: gunicorn -b 127.0.0.1:8099 app:app   (وراء Caddy، مسار عام واحد فقط)
"""
import base64
import hashlib
import hmac
import json
import os
import secrets
import time

import psycopg2
from flask import Flask, request, jsonify

APP_SECRET = os.environ["META_APP_SECRET"].encode()
PUBLIC_BASE = os.environ["PUBLIC_BASE_URL"].rstrip("/")  # https://social.<domain>
DSN = os.environ["GOVERNANCE_DSN"]
MAX_AGE_SECONDS = 300  # ارفض الطلبات القديمة — حماية من إعادة الإرسال

app = Flask(__name__)


def _b64url_decode(segment: str) -> bytes:
    """base64url بلا padding — Meta بتشيل الـ '=' ."""
    padding = "=" * (-len(segment) % 4)
    return base64.urlsafe_b64decode(segment + padding)


def parse_signed_request(signed_request: str) -> dict:
    """يفكّ signed_request ويتحقّق من التوقيع. يرفع ValueError عند أي خلل."""
    try:
        sig_b64, payload_b64 = signed_request.split(".", 1)
    except ValueError as exc:
        raise ValueError("malformed signed_request") from exc

    expected = hmac.new(APP_SECRET, payload_b64.encode(), hashlib.sha256).digest()
    provided = _b64url_decode(sig_b64)

    # compare_digest إلزامية — المقارنة العادية عرضة لهجوم التوقيت
    if not hmac.compare_digest(expected, provided):
        raise ValueError("bad signature")

    data = json.loads(_b64url_decode(payload_b64))

    if data.get("algorithm", "").upper() != "HMAC-SHA256":
        raise ValueError("unexpected algorithm")

    issued_at = int(data.get("issued_at", 0))
    if issued_at and abs(time.time() - issued_at) > MAX_AGE_SECONDS:
        raise ValueError("stale request")

    if not data.get("user_id"):
        raise ValueError("missing user_id")

    return data


def record_request(platform_user_id: str) -> str:
    """يسجّل الطلب في alert_log ويرجّع كود التأكيد.

    ملاحظة تصميمية: بنستخدم alert_log عن قصد — الطلب لازم يظهر في الفحص
    اليومي (01-daily-governance-scan) وميضيعش في لوج نصّي.
    """
    code = secrets.token_hex(8)
    with psycopg2.connect(DSN) as conn:
        # 🔴 إلزامي: psycopg2 بياخد client_encoding من locale نظام التشغيل.
        # لو الحاوية شغّالة بـ POSIX/C locale، أي نص عربي في payload بيرفع
        # UnicodeEncodeError ويرجّع 500 لـ Meta. اتصيد الباج ده في الاختبار.
        conn.set_client_encoding("UTF8")
        cur = conn.cursor()
        cur.execute(
            """
            INSERT INTO governance.alert_log
              (alert_key, alert_type, severity, entity_id, payload)
            VALUES (%s, 'data_deletion_request', 'high', %s, %s::jsonb)
            """,
            (
                f"deletion:{code}",
                platform_user_id,
                json.dumps(
                    {
                        "confirmation_code": code,
                        "platform_user_id": platform_user_id,
                        "action": "امسح أي بيانات مرتبطة بالمستخدم ده ثم اقفل التنبيه",
                        "sla_days": 30,
                    },
                    ensure_ascii=False,
                ),
            ),
        )
    return code


@app.post("/meta/data-deletion")
def data_deletion():
    signed_request = request.form.get("signed_request", "")
    if not signed_request:
        return jsonify(error="signed_request required"), 400

    try:
        payload = parse_signed_request(signed_request)
    except ValueError as exc:
        # لا نسجّل محتوى الطلب — غير موثوق
        app.logger.warning("rejected data deletion callback: %s", exc)
        return jsonify(error="invalid signed_request"), 400

    code = record_request(payload["user_id"])

    return jsonify(
        url=f"{PUBLIC_BASE}/data-deletion/status?code={code}",
        confirmation_code=code,
    )


@app.get("/data-deletion/status")
def status():
    """صفحة عامة يفتحها المستخدم — لا تكشف أي بيانات شخصية."""
    code = request.args.get("code", "")
    if not code:
        return "Missing code", 400

    with psycopg2.connect(DSN) as conn:
        conn.set_client_encoding("UTF8")
        cur = conn.cursor()
        cur.execute(
            """SELECT sent_at, resolved_at FROM governance.alert_log
               WHERE alert_key = %s AND alert_type = 'data_deletion_request'""",
            (f"deletion:{code}",),
        )
        row = cur.fetchone()

    if not row:
        return "Unknown confirmation code.", 404

    received, resolved = row
    state = "Completed" if resolved else "In progress"
    return (
        f"<!doctype html><meta charset=utf-8>"
        f"<title>Deletion request {code}</title>"
        f"<h1>Deletion request</h1>"
        f"<p>Confirmation code: <code>{code}</code></p>"
        f"<p>Received: {received:%Y-%m-%d}</p>"
        f"<p>Status: <strong>{state}</strong></p>"
        f"<p>Questions? Contact {os.environ.get('PRIVACY_CONTACT_EMAIL', '')}</p>"
    )


@app.get("/healthz")
def healthz():
    return "ok", 200
```

## ب.3 مسار Caddy — نقطتان عامتان فقط

أضِف داخل كتلة `social.{$BASE_DOMAIN}` في `infra/caddy/Caddyfile`:

```caddy
	# نقطتا الحذف العامتان — مستثناة من قيد الـ VPN عن قصد
	@deletion path /meta/data-deletion /data-deletion/status /privacy /data-deletion
	handle @deletion {
		reverse_proxy deletion-callback:8099
	}
```

## ب.4 اختبار محلي — ولّد signed_request صحيحًا

```bash
# ولّد طلبًا موقّعًا بنفس منطق Meta ثم اضرب النقطة
python3 - <<'PY'
import base64, hashlib, hmac, json, os, time, urllib.parse
secret = os.environ["META_APP_SECRET"].encode()
payload = {"algorithm": "HMAC-SHA256", "issued_at": int(time.time()),
           "user_id": "1234567890"}
p = base64.urlsafe_b64encode(json.dumps(payload).encode()).rstrip(b"=")
s = base64.urlsafe_b64encode(
        hmac.new(secret, p, hashlib.sha256).digest()).rstrip(b"=")
print(urllib.parse.quote(s.decode() + "." + p.decode()))
PY
# خد الناتج وحطه هنا:
curl -s -X POST http://127.0.0.1:8099/meta/data-deletion \
     -d "signed_request=<الناتج>" | python3 -m json.tool

# 🔴 اختبار الرفض — لازم يرجّع 400 (لو رجّع 200 فالتوقيع مش بيتحقق = ثغرة)
curl -s -o /dev/null -w '%{http_code}\n' -X POST \
     http://127.0.0.1:8099/meta/data-deletion -d 'signed_request=aaa.bbb'
```

## ب.5 مجموعة اختبارات كاملة (11 حالة) — شغّلها قبل التسليم

احفظها في `infra/deletion-callback/test_app.py` ونفّذها بـ `pytest -q`:

```python
"""اختبارات الـ callback — 11 حالة. الحالات 3–8 اختبارات أمنية، لا تحذفها."""
import base64
import hashlib
import hmac
import json
import time

import pytest

import app as A

SECRET = b"testsecret123"  # لازم يطابق META_APP_SECRET في بيئة الاختبار


def make(secret=SECRET, issued_at=None, alg="HMAC-SHA256", uid="1234567890"):
    payload = {"algorithm": alg,
               "issued_at": issued_at or int(time.time()),
               "user_id": uid}
    p = base64.urlsafe_b64encode(json.dumps(payload).encode()).rstrip(b"=")
    s = base64.urlsafe_b64encode(
        hmac.new(secret, p, hashlib.sha256).digest()).rstrip(b"=")
    return s.decode() + "." + p.decode()


@pytest.fixture
def client():
    return A.app.test_client()


def test_01_valid_request_returns_contract(client):
    r = client.post("/meta/data-deletion", data={"signed_request": make()})
    assert r.status_code == 200
    body = r.get_json()
    # العقد اللي Meta بتتوقعه بالحرف
    assert "url" in body and "confirmation_code" in body


def test_02_status_page_visible(client):
    r = client.post("/meta/data-deletion", data={"signed_request": make()})
    code = r.get_json()["confirmation_code"]
    s = client.get(f"/data-deletion/status?code={code}")
    assert s.status_code == 200 and b"In progress" in s.data


def test_03_bad_signature_rejected(client):
    """🔴 لو ده فشل فأي حد على الإنترنت يقدر يحقن سجلات حذف."""
    r = client.post("/meta/data-deletion",
                    data={"signed_request": make(secret=b"wrong")})
    assert r.status_code == 400


def test_04_malformed_rejected(client):
    assert client.post("/meta/data-deletion",
                       data={"signed_request": "aaa.bbb"}).status_code == 400


def test_05_stale_request_rejected(client):
    old = int(time.time()) - 9999
    assert client.post("/meta/data-deletion",
                       data={"signed_request": make(issued_at=old)}
                       ).status_code == 400


def test_06_missing_field_rejected(client):
    assert client.post("/meta/data-deletion", data={}).status_code == 400


def test_07_algorithm_confusion_rejected(client):
    """هجوم alg=none الكلاسيكي."""
    assert client.post("/meta/data-deletion",
                       data={"signed_request": make(alg="none")}
                       ).status_code == 400


def test_08_empty_user_id_rejected(client):
    assert client.post("/meta/data-deletion",
                       data={"signed_request": make(uid="")}
                       ).status_code == 400


def test_09_unknown_code_is_404(client):
    assert client.get("/data-deletion/status?code=deadbeef").status_code == 404


def test_10_missing_code_is_400(client):
    assert client.get("/data-deletion/status").status_code == 400


def test_11_healthz(client):
    assert client.get("/healthz").status_code == 200
```

```bash
# التشغيل
cd infra/deletion-callback
export META_APP_SECRET='testsecret123' \
       PUBLIC_BASE_URL='https://social.example.com' \
       GOVERNANCE_DSN='postgresql://gov_app:pass@127.0.0.1:5432/governance' \
       PRIVACY_CONTACT_EMAIL='privacy@example.com'
pytest -q          # المتوقع: 11 passed
```

> ### 🔴 باج حقيقي اتصاد أثناء تطوير القالب ده — اقرأه
>
> النسخة الأولى كانت بترجّع **500** لـ Meta على كل طلب صحيح. السبب:
> `psycopg2` بياخد `client_encoding` من locale نظام التشغيل، ولمّا الحاوية
> بتشتغل بـ `POSIX`/`C` locale (وده الافتراضي في صور `python:*-slim`)، أي نص
> عربي في `payload` بيرفع `UnicodeEncodeError`.
>
> **العلاج المطبَّق:** `conn.set_client_encoding("UTF8")` بعد كل `connect()`
> — موجود في الكود فوق. **وأيضًا** حدّد الـ locale في الحاوية:
>
> ```yaml
>     environment:
>       LANG: C.UTF-8
>       LC_ALL: C.UTF-8
>       PGCLIENTENCODING: UTF8
> ```
>
> **الدرس:** رد `500` على callback بيخلي Meta تعتبر النقطة معطّلة وتوقف
> التطبيق. الحالة 1 في مجموعة الاختبارات فوق موجودة تحديدًا لصيد ده.

---

## ✅ قائمة تحقق قبل التسليم لـ Meta

- [ ] كل `{{...}}` مستبدل — `grep -c '{{' <الملف المنشور>` = `0`
- [ ] `curl -sI https://social.<domain>/data-deletion | head -1` → `200` **من خارج الـ VPN**
- [ ] الرابط مسجّل في `App Dashboard → Settings → Basic`
- [ ] نفس الرابط مستخدم في `privacy-policy.md §7` (`{{DATA_DELETION_URL}}`)
- [ ] `{{PRIVACY_CONTACT_EMAIL}}` صندوق حقيقي **مراقَب** — لا `noreply@`
- [ ] لو نفّذت القسم ب: اختبار الرفض بيرجّع `400`
- [ ] لو نفّذت القسم ب: `META_APP_SECRET` من ملف `.env` مقيّد `600` — مش في الكود
- [ ] فيه مسؤول مُسمّى لمتابعة تنبيهات `data_deletion_request` (SLA 30 يوم)
