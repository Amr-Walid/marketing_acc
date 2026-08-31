#!/usr/bin/env python3
# ==============================================================================
#  metabase-provision.py — تطبيق لوحات الحوكمة على Metabase OSS
# ==============================================================================
#  الغرض: يبني قاعدة البيانات + المجموعة + البطاقات + اللوحات المعرَّفة في
#         infra/metabase/dashboards.json — بأمر واحد، وبشكل idempotent.
#
#  🔴 ليه السكربت ده موجود من الأساس؟
#     ميزة Serialization الرسمية (أوامر export/import و /api/ee/serialization)
#     حصرية للخطط المدفوعة. النص الحرفي من توثيق Metabase:
#       "Serialization is only available on Pro and Enterprise plans
#        (both self-hosted and on Metabase Cloud)."
#     ونحن على OSS بـ $0. فالبديل الوحيد هو REST API العادي — وهو ما يفعله
#     السكربت. النتيجة نفسها: لوحات مُتتبَّعة في git وقابلة لإعادة البناء.
#
#  🔴 idempotent يعني إيه هنا بالظبط؟
#     التعرّف على العناصر بالاسم (name)، لا بالـ id. تشغيل السكربت مرتين:
#       - القاعدة موجودة؟ يحدّث بياناتها ولا يضيف تكرارًا
#       - البطاقة موجودة؟ PUT يحدّث SQL والعرض
#       - اللوحة موجودة؟ يُعيد بناء dashcards من الملف
#     يعني: dashboards.json هو الحقيقة. أي تعديل يدوي في الواجهة
#     بيتشال في أول إعادة تطبيق — وده مقصود، لا عيب.
#
#  الاستخدام:
#     export MB_URL=http://127.0.0.1:3000
#     export MB_USER=admin@yourcompany.com
#     export MB_PASSWORD='...'
#     export PG_HOST=postgres PG_PORT=5432 PG_DB=governance
#     export PG_USER=gov_reader PG_PASSWORD='...'
#     python3 scripts/metabase-provision.py            # طبّق
#     python3 scripts/metabase-provision.py --dry-run  # اعرض بلا كتابة
#     python3 scripts/metabase-provision.py --verify   # تحقّق أن كل بطاقة تشتغل
#
#  🔴 PG_USER المفروض يكون مستخدم قراءة فقط (SELECT على governance).
#     Metabase أداة عرض. إعطاؤها صلاحية كتابة = خطر بلا أي مقابل.
#     أنشئه بـ:
#       CREATE ROLE gov_reader LOGIN PASSWORD '...';
#       GRANT USAGE ON SCHEMA governance TO gov_reader;
#       GRANT SELECT ON ALL TABLES IN SCHEMA governance TO gov_reader;
#       ALTER DEFAULT PRIVILEGES IN SCHEMA governance
#         GRANT SELECT ON TABLES TO gov_reader;
#
#  الخروج: 0 = نجاح · 1 = فشل · 2 = إعداد ناقص
# ==============================================================================
from __future__ import annotations

import json
import os
import sys
import http.client
import socket
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

# 🔴 الأخطاء العابرة (transient) اللي لازم نلفّها ونعيد المحاولة عليها.
#    نقطة جوهرية: TimeoutError و RemoteDisconnected **مش** أبناء URLError،
#    فـ `except urllib.error.URLError` ما بيمسكهمش. النتيجة لو ما لفّيناهم:
#    السكربت يرمي traceback خام في وش مهندس البنية التحتية بدل رسالة مفهومة.
#    ده بالظبط اللي حصل في اختبار حقيقي:
#      TimeoutError: timed out
#      http.client.RemoteDisconnected: Remote end closed connection without response
TRANSIENT = (
    TimeoutError,               # مهلة قراءة الـ socket (Metabase مشغول/مخنوق ذاكرة)
    socket.timeout,             # اسم قديم لنفس الشيء على بايثون أقدم
    ConnectionResetError,       # الطرف الآخر قطع الاتصال (RST)
    ConnectionRefusedError,     # لسه ما فتحش المنفذ
    http.client.RemoteDisconnected,      # أغلق الاتصال بلا رد
    http.client.BadStatusLine,           # رد مشوّه أثناء الإقلاع
    http.client.IncompleteRead,          # الرد اتقطع في نصّه
)

HERE = Path(__file__).resolve().parent
INFRA = HERE.parent
SPEC_FILE = INFRA / "metabase" / "dashboards.json"

# ---- عرض ---------------------------------------------------------------------
_TTY = sys.stdout.isatty()
R = "\033[31m" if _TTY else ""
G = "\033[32m" if _TTY else ""
Y = "\033[33m" if _TTY else ""
B = "\033[1m" if _TTY else ""
N = "\033[0m" if _TTY else ""


def ok(m: str) -> None:
    print(f"  {G}✅{N} {m}")


def bad(m: str) -> None:
    print(f"  {R}❌{N} {m}", file=sys.stderr)


def warn(m: str) -> None:
    print(f"  {Y}⚠️ {N} {m}")


def info(m: str) -> None:
    print(f"  •  {m}")


def sect(m: str) -> None:
    print(f"\n{B}── {m}{N}")


class Fail(Exception):
    """فشل يوقف التطبيق — نرفعه بدل sys.exit لنطبع تقريرًا موحّدًا."""


# ==============================================================================
#  عميل HTTP بسيط (بلا اعتماديات خارجية — السكربت يشتغل بـ python3 وحده)
# ==============================================================================
#  🔴 سياسة إعادة المحاولة — القرار الهندسي الأهم في هذا الملف
#
#     Metabase تحت ضغط ذاكرة بيتصرّف بثلاث طرق: مهلة، قطع اتصال، أو 5xx.
#     كلها عابرة. لكن "أعِد المحاولة على كل حاجة" غلط خطير:
#
#       • GET / PUT / DELETE → idempotent بطبيعتها. إعادة المحاولة آمنة تمامًا.
#       • POST → **مش** idempotent. لو الطلب وصل الخادم ونُفّذ ثم انقطع الرد،
#         إعادة إرساله بتُنشئ نسخة ثانية. يعني لوحة مكرّرة أو قاعدة مكرّرة.
#
#     الحل المطبَّق: POST بيقبل دالة recheck. قبل أي إعادة إرسال نسأل الخادم:
#     "هل العنصر اتعمل فعلًا؟" لو أيوه — نستخدمه ونرجع بلا إنشاء جديد.
#     لو لأ — نعيد الإرسال. ده يحلّ المشكلة من أصلها لا يخفيها.

_MAX_TRIES = 4
_BACKOFF = (2, 5, 12)  # ثواني الانتظار بين المحاولات — تصاعدي
# 5xx عابرة (الخادم مخنوق). 4xx **لا** — دي أخطاء في طلبنا، إعادة المحاولة
# عليها بتضيّع الوقت وبتخفي العيب الحقيقي.
_TRANSIENT_HTTP = {429, 500, 502, 503, 504}


class MB:
    def __init__(self, base: str, dry_run: bool = False) -> None:
        self.base = base.rstrip("/")
        self.token: str | None = None
        self.dry_run = dry_run

    # -- الطلب الخام: محاولة واحدة، بلا إعادة ---------------------------------
    def _once(self, method: str, path: str, body: Any, timeout: int) -> Any:
        url = f"{self.base}{path}"
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Content-Type", "application/json")
        if self.token:
            req.add_header("X-Metabase-Session", self.token)
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            return json.loads(raw) if raw else None

    def _req(self, method: str, path: str, body: Any = None,
             timeout: int = 120, retry: bool = True,
             recheck: Any = None) -> Any:
        """
        ينفّذ الطلب مع إعادة محاولة محدودة على الأخطاء العابرة فقط.

        retry=False  → محاولة واحدة (لطلبات لا نريد تكرارها مطلقًا)
        recheck      → دالة بلا وسائط تُرجع العنصر لو اتعمل فعلًا، أو None.
                       تُستخدم مع POST لمنع الإنشاء المزدوج.
        """
        tries = _MAX_TRIES if retry else 1
        last = ""
        for attempt in range(tries):
            try:
                return self._once(method, path, body, timeout)

            except urllib.error.HTTPError as e:
                detail = e.read().decode("utf-8", "replace")[:600]
                # 4xx = عيب في طلبنا. نفشل فورًا ولا نعيد المحاولة.
                if e.code not in _TRANSIENT_HTTP:
                    raise Fail(f"{method} {path} → HTTP {e.code}\n     {detail}") from e
                last = f"HTTP {e.code}: {detail.strip()[:160]}"

            except TRANSIENT as e:
                last = f"{type(e).__name__}: {e}"

            except urllib.error.URLError as e:
                # URLError بيلفّ أخطاء الشبكة. لو جوّاه خطأ عابر نعيد المحاولة.
                if isinstance(getattr(e, "reason", None), TRANSIENT):
                    last = f"URLError({type(e.reason).__name__}): {e.reason}"
                else:
                    raise Fail(f"{method} {path} → تعذّر الاتصال: {e.reason}") from e

            # وصلنا هنا = الخطأ عابر. خلصت المحاولات؟
            if attempt == tries - 1:
                break

            # 🔴 قبل إعادة إرسال POST: نتأكد إن العنصر ما اتعملش بالفعل.
            if recheck is not None:
                try:
                    found = recheck()
                except Exception:
                    found = None
                if found:
                    warn(f"{method} {path} انقطع لكن العنصر أُنشئ فعلًا — نستخدمه بلا تكرار")
                    return found

            wait = _BACKOFF[min(attempt, len(_BACKOFF) - 1)]
            warn(f"{method} {path} تعذّر ({last}) — إعادة المحاولة بعد {wait}ث "
                 f"[{attempt + 2}/{tries}]")
            time.sleep(wait)

        raise Fail(
            f"{method} {path} فشل بعد {tries} محاولات — آخر خطأ:\n     {last}\n"
            f"     السبب الأشيع: Metabase مخنوق ذاكرة. تأكّد من -Xmx وذاكرة المضيف.\n"
            f"     السكربت idempotent — أعِد تشغيله بأمان بعد الإصلاح."
        )

    def get(self, p: str, timeout: int = 120) -> Any:
        return self._req("GET", p, timeout=timeout)

    def post(self, p: str, b: Any, recheck: Any = None, timeout: int = 120) -> Any:
        if self.dry_run:
            info(f"[dry-run] POST {p}")
            return {"id": 0, "_dry": True}
        return self._req("POST", p, b, timeout=timeout, recheck=recheck)

    def put(self, p: str, b: Any, timeout: int = 120) -> Any:
        if self.dry_run:
            info(f"[dry-run] PUT {p}")
            return {"id": 0, "_dry": True}
        # PUT في Metabase idempotent — إعادة المحاولة آمنة بلا recheck
        return self._req("PUT", p, b, timeout=timeout)

    # -- المصادقة --------------------------------------------------------------
    def login(self, user: str, password: str) -> None:
        # POST /api/session لا يحتاج توكن — نستخدم _req مباشرة.
        # إعادة المحاولة آمنة هنا: جلسة زائدة ليست تلوّثًا للبيانات، ومحاولة
        # ثانية بكلمة سر صحيحة ترجع توكن صالح. لكن 401 (سر خاطئ) بتفشل فورًا
        # لأنها 4xx — وده المطلوب: ما نضيّعش 20 ثانية على كلمة سر غلط.
        r = self._req("POST", "/api/session", {"username": user, "password": password})
        self.token = r["id"]

    def wait_ready(self, timeout: int = 300) -> None:
        """
        Metabase بيرد 503 أثناء الإقلاع. ننتظر status=ok.

        🔴 هنا نستخدم retry=False عن قصد. الحلقة دي **هي** آلية إعادة
        المحاولة. لو خلّينا _req يعيد المحاولة جوّاها، كل نبضة فحص كانت
        هتستهلك 19 ثانية backoff زيادة، فالمهلة 300ث تتحوّل فعليًا لـ 5
        نبضات بس بدل 60. إعادة محاولة داخل إعادة محاولة = عيب تصميمي.
        """
        deadline = time.time() + timeout
        last = ""
        while time.time() < deadline:
            try:
                h = self._req("GET", "/api/health", timeout=15, retry=False)
                if h and h.get("status") == "ok":
                    return
                last = str(h)
            except Fail as e:
                last = str(e).splitlines()[0]
            time.sleep(5)
        raise Fail(f"Metabase لم يجهز خلال {timeout}ث — آخر حالة: {last}")


# ==============================================================================
#  1. قاعدة البيانات
# ==============================================================================
def ensure_database(mb: MB, spec: dict, cfg: dict) -> int:
    name = spec["name"]
    payload = {
        "name": name,
        "engine": "postgres",
        "details": {
            "host": cfg["PG_HOST"],
            "port": int(cfg["PG_PORT"]),
            "dbname": cfg["PG_DB"],
            "user": cfg["PG_USER"],
            "password": cfg["PG_PASSWORD"],
            "ssl": False,
            # 🔴 نقيّد Metabase على مخطّط governance فقط.
            # بدون ده هيفحص كل المخطّطات — بما فيها مخطّط NocoDB الداخلي،
            # فيظهر للمستخدمين جداول ميتاداتا لا معنى لها.
            "schema-filters-type": "inclusion",
            "schema-filters-patterns": spec.get("schema_filter", "governance"),
            "tunnel-enabled": False,
        },
        "is_on_demand": False,
        "is_full_sync": True,
    }

    def find() -> dict | None:
        data = (mb.get("/api/database") or {}).get("data", [])
        return next((d for d in data if d["name"] == name), None)

    existing = find()
    if existing:
        mb.put(f"/api/database/{existing['id']}", payload)
        ok(f"القاعدة '{name}' موجودة — حُدّثت (id={existing['id']})")
        return existing["id"]

    # 🔴 POST /api/database هو أخطر طلب في السكربت كله، لسببين:
    #
    #  1) Metabase بيختبر الاتصال بالقاعدة قبل حفظها، ومهلة الاختبار عنده
    #     **10 ثوانٍ ثابتة**. تحت ضغط ذاكرة بيفشل بـ:
    #       HTTP 400 {"message":"Timed out after 10.0 s"}
    #     دي 400 — يعني سياستنا ما بتعيدش المحاولة عليها، وصح: المشكلة
    #     مش عابرة في الشبكة، دي بيئة محتاجة إصلاح. فنطبع تشخيصًا مفيدًا.
    #
    #  2) لو الاتصال نجح والقاعدة اتحفظت ثم انقطع الرد، إعادة الإرسال
    #     بتُنشئ قاعدة ثانية بنفس الاسم. عشان كده نمرّر recheck=find.
    try:
        created = mb.post("/api/database", payload, recheck=find)
    except Fail as e:
        if "Timed out after" in str(e) or "HTTP 400" in str(e):
            raise Fail(
                f"{e}\n"
                "     🔴 تشخيص: Metabase فشل في اختبار الاتصال بـ PostgreSQL.\n"
                "        مهلة الاختبار عنده 10ث ثابتة وغير قابلة للتعديل.\n"
                "        افحص بالترتيب:\n"
                f"          1) الشبكة:  docker compose exec metabase nc -zv {cfg['PG_HOST']} {cfg['PG_PORT']}\n"
                "             (خدمتا metabase و postgres لازم تكونا على شبكة data)\n"
                f"          2) الصلاحية: psql -h ... -U {cfg['PG_USER']} -d {cfg['PG_DB']} -c '\\dn'\n"
                "          3) الذاكرة:  free -m  —  JVM مخنوق بيتجاوز الـ 10ث\n"
                "             وهو بيتصل بقاعدة سليمة تمامًا. ارفع -Xmx أو ذاكرة المضيف."
            ) from e
        raise

    # لو recheck رجّع القاعدة القائمة، ممكن يكون الرد شكله مختلف — نطبّع
    db_id = created["id"]
    ok(f"القاعدة '{name}' أُنشئت (id={db_id})")
    return db_id


def sync_and_wait(mb: MB, db_id: int) -> None:
    """
    🔴 لازم نعمل sync قبل إنشاء البطاقات.
    Metabase مش عارف إن الجداول موجودة لحد ما يفحص. بطاقة native SQL
    بتشتغل بلا sync، لكن الحقول ما بتظهرش في محرّر الرسوم — فالرسم
    البياني يطلع فاضي والمستخدم يشتكي إن "اللوحة مكسورة".
    """
    if mb.dry_run:
        info("[dry-run] sync_schema")
        return
    mb.post(f"/api/database/{db_id}/sync_schema", {})
    for _ in range(24):  # حتى دقيقتين
        time.sleep(5)
        tables = mb.get(f"/api/database/{db_id}/metadata") or {}
        n = len(tables.get("tables", []))
        if n:
            ok(f"الفحص تمّ — {n} جدول/عرض مرئي لـ Metabase")
            return
    warn("الفحص لم يُرجع جداول بعد — البطاقات ستعمل لكن محرّر الرسوم قد يتأخر")


# ==============================================================================
#  2. المجموعة
# ==============================================================================
def ensure_collection(mb: MB, spec: dict) -> int:
    name = spec["name"]

    def find() -> dict | None:
        return next(
            (c for c in (mb.get("/api/collection") or []) if c.get("name") == name),
            None,
        )

    existing = find()
    if existing:
        ok(f"المجموعة '{name}' موجودة (id={existing['id']})")
        return existing["id"]
    created = mb.post(
        "/api/collection",
        {"name": name, "description": spec.get("description", ""), "parent_id": None},
        recheck=find,   # يمنع مجموعتين بنفس الاسم لو انقطع الرد
    )
    ok(f"المجموعة '{name}' أُنشئت (id={created['id']})")
    return created["id"]


# ==============================================================================
#  3. البطاقات
# ==============================================================================
def card_payload(card: dict, db_id: int, collection_id: int) -> dict:
    return {
        "name": card["name"],
        "description": card.get("_why", ""),
        "display": card["display"],
        "collection_id": collection_id,
        "visualization_settings": card.get("viz", {}),
        "dataset_query": {
            "type": "native",
            "database": db_id,
            "native": {"query": card["sql"], "template-tags": {}},
        },
    }


def ensure_cards(mb: MB, dash: dict, db_id: int, collection_id: int,
                 index: dict[str, dict]) -> dict[str, int]:
    """يرجّع {slug: card_id}. يستخدم الاسم للتعرّف (idempotency)."""
    ids: dict[str, int] = {}
    for card in dash["cards"]:
        payload = card_payload(card, db_id, collection_id)
        found = index.get(card["name"])
        if found:
            mb.put(f"/api/card/{found['id']}", payload)
            ids[card["slug"]] = found["id"]
            print(f"     ↻ {card['name']}")
        else:
            cname = card["name"]

            def find_card(_n: str = cname) -> dict | None:
                return next(
                    (c for c in (mb.get("/api/card") or [])
                     if c.get("name") == _n and not c.get("archived")),
                    None,
                )

            created = mb.post("/api/card", payload, recheck=find_card)
            ids[card["slug"]] = created["id"]
            index[card["name"]] = created
            print(f"     + {card['name']}")
    return ids


# ==============================================================================
#  4. اللوحات
# ==============================================================================
def ensure_dashboard(mb: MB, dash: dict, collection_id: int,
                     card_ids: dict[str, int]) -> int:
    name = dash["name"]

    def find() -> dict | None:
        return next(
            (d for d in (mb.get("/api/dashboard") or []) if d.get("name") == name),
            None,
        )

    found = find()
    if found:
        dash_id = found["id"]
        print(f"     ↻ اللوحة '{name}' (id={dash_id})")
    else:
        created = mb.post(
            "/api/dashboard",
            {
                "name": name,
                "description": dash.get("description", ""),
                "collection_id": collection_id,
            },
            recheck=find,   # يمنع لوحتين بنفس الاسم لو انقطع الرد
        )
        dash_id = created["id"]
        print(f"     + اللوحة '{name}' (id={dash_id})")

    if mb.dry_run:
        info(f"[dry-run] PUT /api/dashboard/{dash_id} بـ {len(dash['cards'])} بطاقة")
        return dash_id

    # 🔴 نقطة الفخّ الأساسية في الـ API:
    #    PUT /api/dashboard/:id/cards مهجور (deprecated). الصح:
    #    PUT /api/dashboard/:id مع مفتاح "dashcards".
    #    والبطاقة الجديدة لازم تاخد id سالب — Metabase بيفهمه كـ
    #    "أنشئ dashcard جديد" ويستبدله بـ id حقيقي في الرد.
    #    لو بعتنا id موجب لصف غير موجود → 404.
    dashcards = []
    for i, card in enumerate(dash["cards"]):
        cid = card_ids[card["slug"]]
        dashcards.append(
            {
                "id": -(i + 1),  # سالب = إنشاء
                "card_id": cid,
                "row": card["row"],
                "col": card["col"],
                "size_x": card["size_x"],
                "size_y": card["size_y"],
                "parameter_mappings": [],
                "visualization_settings": {},
            }
        )

    mb.put(f"/api/dashboard/{dash_id}", {"dashcards": dashcards, "tabs": []})
    ok(f"'{name}' — {len(dashcards)} بطاقة مرتّبة")
    return dash_id


# ==============================================================================
#  5. التحقّق: هل كل بطاقة بترجّع بيانات فعلًا؟
# ==============================================================================
def verify_cards(mb: MB, all_ids: dict[str, int]) -> int:
    """
    🔴 الفحص ده هو اللي يفرق بين "اللوحة اتعملت" و "اللوحة شغّالة".
    إنشاء بطاقة بـ SQL غلط بينجح (Metabase ما بيتحققش وقت الإنشاء).
    الخطأ يظهر لأول مستخدم يفتح اللوحة. فنشغّل كل بطاقة هنا.
    """
    failures = 0
    for name, cid in all_ids.items():
        try:
            res = mb.get(f"/api/card/{cid}/query_metadata")  # فحص خفيف أولًا
            del res
            # 🔴 تشغيل البطاقة POST لكنه قراءة محضة (SELECT) — ما بينشئش أي
            #    شيء، فإعادة المحاولة آمنة تمامًا بلا recheck.
            #    ومهلة أطول (180ث): أول تشغيل لا يوجد له cache وبعض
            #    العروض (v_account_health) فيها حسابات مركّبة.
            r = mb._req("POST", f"/api/card/{cid}/query",
                        {"ignore_cache": True}, timeout=180)
            status = (r or {}).get("status")
            if status == "completed":
                rows = len((r.get("data") or {}).get("rows", []))
                ok(f"{name} → {rows} صف")
            else:
                err = (r or {}).get("error") or status
                bad(f"{name} → {err}")
                failures += 1
        except Fail as e:
            bad(f"{name} → {str(e).splitlines()[0]}")
            failures += 1
    return failures


# ==============================================================================
#  main
# ==============================================================================
REQUIRED_ENV = ["MB_URL", "MB_USER", "MB_PASSWORD",
                "PG_HOST", "PG_PORT", "PG_DB", "PG_USER", "PG_PASSWORD"]


def main() -> int:
    args = sys.argv[1:]
    dry_run = "--dry-run" in args
    verify_only = "--verify" in args

    print("=" * 62)
    print(f"{B}  Metabase Provision — لوحات حوكمة السوشيال ميديا{N}")
    print("=" * 62)

    sect("0/5 · الإعداد")
    cfg = {k: os.environ.get(k, "") for k in REQUIRED_ENV}
    missing = [k for k, v in cfg.items() if not v]
    if missing:
        bad(f"متغيّرات بيئة ناقصة: {', '.join(missing)}")
        print("\n  صدّرها أولًا — راجع رأس الملف للتفصيل.\n")
        return 2
    ok(f"Metabase: {cfg['MB_URL']}")
    ok(f"Postgres: {cfg['PG_USER']}@{cfg['PG_HOST']}:{cfg['PG_PORT']}/{cfg['PG_DB']}")
    if dry_run:
        warn("وضع dry-run — لن تُكتب أي تغييرات")

    if not SPEC_FILE.exists():
        bad(f"ملف التعريف غير موجود: {SPEC_FILE}")
        return 2
    spec = json.loads(SPEC_FILE.read_text(encoding="utf-8"))
    n_cards = sum(len(d["cards"]) for d in spec["dashboards"])
    ok(f"التعريف: {len(spec['dashboards'])} لوحة · {n_cards} بطاقة")

    mb = MB(cfg["MB_URL"], dry_run=dry_run)
    try:
        sect("1/5 · الاتصال والمصادقة")
        mb.wait_ready()
        ok("Metabase جاهز (status=ok)")
        mb.login(cfg["MB_USER"], cfg["MB_PASSWORD"])
        ok(f"دخول ناجح: {cfg['MB_USER']}")

        sect("2/5 · قاعدة البيانات")
        db_id = ensure_database(mb, spec["database"], cfg)
        sync_and_wait(mb, db_id)

        sect("3/5 · المجموعة")
        collection_id = ensure_collection(mb, spec["collection"])

        sect("4/5 · البطاقات واللوحات")
        # فهرس البطاقات القائمة مرة واحدة — لا استدعاء لكل بطاقة
        index = {c["name"]: c for c in (mb.get("/api/card") or []) if not c.get("archived")}
        all_ids: dict[str, int] = {}
        for dash in spec["dashboards"]:
            print(f"\n   {B}{dash['name']}{N}")
            ids = ensure_cards(mb, dash, db_id, collection_id, index)
            ensure_dashboard(mb, dash, collection_id, ids)
            for slug, cid in ids.items():
                all_ids[f"{dash['slug']}/{slug}"] = cid

        sect("5/5 · التحقّق — تشغيل كل بطاقة فعليًا")
        if dry_run:
            warn("تخطّي التحقّق في dry-run")
            failures = 0
        else:
            failures = verify_cards(mb, all_ids)

    except Fail as e:
        print()
        bad(str(e))
        return 1

    print()
    if failures:
        print(f"{R}❌ {failures} بطاقة لا تعمل.{N} صلّح الـ SQL في "
              f"{SPEC_FILE.name} ثم أعد التشغيل.\n")
        return 1
    print(f"{G}✅ تمّ.{N} {len(spec['dashboards'])} لوحة · {n_cards} بطاقة — كلها مُتحقَّق منها.")
    print(f"   افتح: {cfg['MB_URL']}  (عبر VPN فقط)\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\nأُلغي. السكربت idempotent — أعد تشغيله بأمان.")
        sys.exit(130)
    except Fail as e:
        # شبكة أمان أخيرة: لو ارتفع Fail خارج نطاق try جوّا main
        bad(str(e))
        sys.exit(1)
    except Exception as e:  # noqa: BLE001
        # 🔴 ما نطبعش traceback خام في وش مهندس البنية التحتية.
        #    طباعة traceback من أداة تشغيل = رسالة "الأداة مكسورة"، وهو ما
        #    يدفع الناس للعمل اليدوي وترك الحوكمة كلها.
        #    نطبع رسالة مفهومة، ونحفظ التفاصيل لمن يطلبها بـ --debug.
        bad(f"خطأ غير متوقّع: {type(e).__name__}: {e}")
        if "--debug" in sys.argv:
            import traceback
            traceback.print_exc()
        else:
            print("  للتفاصيل الكاملة أعد التشغيل بـ --debug", file=sys.stderr)
        sys.exit(1)
