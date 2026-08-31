#!/usr/bin/env python3
# ==============================================================================
#  app.py — موقع استعراض مخرجات نظام حوكمة السوشيال ميديا
# ==============================================================================
#  الغرض: تشغيل المخرجات فعليًا أمام صاحب القرار، لا وصفها.
#
#  🔴 نقطة جوهرية: اللوحات في هذا الموقع **ليست صورًا ولا HTML مكتوبًا بيد**.
#     كل بطاقة تُنفَّذ لحظيًا كـ SQL على PostgreSQL حقيقي، بنفس الاستعلام
#     الحرفي المخزَّن في infra/metabase/dashboards.json.
#     يعني: لو الاستعلام غلط، الصفحة تكشفه. ولو صح، فأنت شفته يعمل.
#     الفرق بين "شوف الشغل" و "اقرا وصف الشغل".
#
#  🔴 الاتصال بمستخدم gov_reader للقراءة فقط — نفس المستخدم الموصى به
#     في الإنتاج. الكتابة مرفوضة على مستوى القاعدة لا على مستوى الكود.
#
#  التشغيل:
#     pip install flask markdown pygments psycopg2-binary
#     python3 viewer/app.py
# ==============================================================================
from __future__ import annotations

import html
import json
import os
import re
import subprocess
import time
from pathlib import Path

import markdown
import psycopg2
import psycopg2.extras
from flask import Flask, abort, jsonify, render_template, request

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
INFRA = ROOT / "infra"
SPEC_FILE = INFRA / "metabase" / "dashboards.json"

DB = {
    "host": os.environ.get("PG_HOST", "127.0.0.1"),
    "port": int(os.environ.get("PG_PORT", "55432")),
    "dbname": os.environ.get("PG_DB", "gov4"),
    "user": os.environ.get("PG_USER", "gov_reader"),
    "password": os.environ.get("PG_PASSWORD", "Reader-Pass-7k2M!"),
}

app = Flask(__name__)
app.jinja_env.globals["now"] = lambda: time.strftime("%Y-%m-%d %H:%M")


# 🔴 التلوين على الخادم بـ Pygments، لا بمكتبة JS.
#    السبب: الموقع مفروض يشتغل خلف VPN بلا إنترنت خارجي، فأي CDN
#    لمكتبة تلوين هيفشل هناك. التلوين هنا جزء من الـ HTML المُرسَل.
def _highlight(code_text: str, lang: str) -> str:
    try:
        from pygments import highlight as _h
        from pygments.formatters import HtmlFormatter
        from pygments.lexers import get_lexer_by_name

        lexer = get_lexer_by_name(lang, stripall=False)
        return _h(code_text, lexer, HtmlFormatter(cssclass="codehilite", nowrap=False))
    except Exception:
        # الفشل هنا مش كارثة — نرجع الكود خامًا بدل ما نكسر الصفحة
        return f'<pre>{html.escape(code_text)}</pre>'


app.jinja_env.filters["hl"] = _highlight


# ==============================================================================
#  قاعدة البيانات
# ==============================================================================
def connect():
    conn = psycopg2.connect(connect_timeout=8, **DB)
    # 🔴 إجباري: psycopg2 يرث client_encoding من لغة نظام التشغيل.
    #    بدون السطر ده، أول حرف عربي في النتيجة يفجّر UnicodeDecodeError.
    conn.set_client_encoding("UTF8")
    return conn


def run_sql(sql: str, limit: int = 400):
    """ينفّذ استعلامًا للقراءة ويرجّع (أعمدة، صفوف، خطأ، مدة_ms)."""
    t0 = time.time()
    try:
        with connect() as conn:
            # للقراءة فقط — نمنع أي كتابة عرضًا على مستوى المعاملة أيضًا
            conn.set_session(readonly=True, autocommit=False)
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute(sql)
                rows = cur.fetchmany(limit)
                cols = [d[0] for d in cur.description]
        ms = int((time.time() - t0) * 1000)
        return cols, [dict(r) for r in rows], None, ms
    except Exception as e:
        ms = int((time.time() - t0) * 1000)
        return [], [], str(e).strip().split("\n")[0], ms


def db_alive() -> tuple[bool, str]:
    try:
        with connect() as conn:
            conn.set_client_encoding("UTF8")
            with conn.cursor() as cur:
                cur.execute("SELECT version()")
                v = cur.fetchone()[0]
        return True, v.split(",")[0]
    except Exception as e:
        return False, str(e).strip().split("\n")[0]


# ==============================================================================
#  الوثائق
# ==============================================================================
MD = markdown.Markdown(
    extensions=["tables", "fenced_code", "codehilite", "toc", "attr_list", "sane_lists"],
    extension_configs={"codehilite": {"guess_lang": False, "noclasses": False}},
)


def doc_list():
    out = []
    for f in sorted(DOCS.glob("*.md")):
        m = re.match(r"^(\d+)-(.+)\.md$", f.name)
        if not m:
            continue
        num, slug = m.group(1), m.group(2)
        title = slug.replace("-", " ")
        # أول عنوان H1 داخل الملف أدق من اسم الملف
        try:
            head = f.read_text(encoding="utf-8")[:4000]
            h1 = re.search(r"^#\s+(.+)$", head, re.M)
            if h1:
                title = h1.group(1).strip()
        except Exception:
            pass
        out.append({
            "num": num, "name": f.name, "title": title,
            "kb": round(f.stat().st_size / 1024, 1),
            "lines": sum(1 for _ in f.open(encoding="utf-8", errors="replace")),
        })
    return out


PART_MAP = {
    "الجزء الأول — الأساسيات": ["00", "01", "02"],
    "الجزء الثاني — السجل والحوكمة": ["03", "04", "05"],
    "الجزء الثالث — الأدوات والقرار": ["06", "07", "08"],
    "الجزء الرابع — التقنيات والأمان": ["09", "10", "11"],
    "الجزء الخامس — التشغيل والتنفيذ": ["12", "13", "14"],
    "الجزء السادس — القوالب والمخاطر": ["15", "16", "17"],
    "الجزء السابع — «عندنا سيرفراتنا»": ["18", "19", "20"],
}


# ==============================================================================
#  ملفات البنية التحتية
# ==============================================================================
INFRA_FILES = [
    ("infra/docker-compose.yml", "yaml", "11 خدمة إنتاجية · 3 شبكات · شبكة data معزولة"),
    ("infra/.env.example", "bash", "كل المتغيّرات المطلوبة"),
    ("infra/caddy/Caddyfile", "nginx", "SSL تلقائي · بوابة CIDR للواجهات الإدارية"),
    ("infra/sql/01-schema.sql", "sql", "المخطّط: accounts · people · access_grants · audit_log"),
    ("infra/sql/02-triggers.sql", "sql", "تريجرات الحماية: منع الحذف · سجل append-only"),
    ("infra/sql/03-views.sql", "sql", "9 عروض — كل منطق الحوكمة هنا"),
    ("infra/sql/99-test-governance.sql", "sql", "17 تأكيد حوكمة"),
    ("infra/scripts/wireguard-setup.sh", "bash", "شبكة الإدارة — DNAT إلى 127.0.0.1"),
    ("infra/scripts/preflight.sh", "bash", "بوابة ما قبل التشغيل — 8 أقسام"),
    ("infra/scripts/metabase-provision.py", "python", "تطبيق اللوحات — مُحصَّن ضد أعطال الشبكة"),
    ("infra/scripts/validate-workflows.py", "python", "تحقّق من سيناريوهات n8n"),
    ("infra/metabase/dashboards.json", "json", "3 لوحات · 14 بطاقة"),
    ("infra/backup/backup.sh", "bash", "pg_dump + mysqldump + restic مشفّر"),
    ("infra/backup/restore.sh", "bash", "الاستعادة — نسخة بلا استعادة مُجرَّبة ليست نسخة"),
    ("infra/n8n/workflows/01-daily-governance-scan.json", "json", "فحص يومي + تنبيه"),
    ("infra/n8n/workflows/02-offboarding-immediate.json", "json", "خروج موظّف — فوري"),
    ("infra/n8n/workflows/03-token-expiry-watch.json", "json", "مراقبة انتهاء التوكن"),
    ("infra/templates/privacy-policy.md", "markdown", "قالب سياسة الخصوصية"),
    ("infra/templates/terms-of-service.md", "markdown", "قالب شروط الخدمة"),
    ("infra/templates/use-case-descriptions.md", "markdown", "قوالب وصف حالات الاستخدام"),
    ("infra/templates/data-deletion.md", "markdown", "قالب حذف البيانات — 11/11 اختبار"),
    ("viewer/seed_demo.sql", "sql", "بيانات العرض — للاستعراض فقط"),
    ("viewer/FINDINGS.md", "markdown", "🔴 7 عيوب حقيقية اكتُشفت بالتنفيذ — 4 منها «أخضر كدّاب»"),
    ("viewer/app.py", "python", "كود الموقع ده نفسه — مفتوح للفحص"),
]


# ==============================================================================
#  المسارات
# ==============================================================================
@app.route("/")
def home():
    alive, ver = db_alive()
    kpi = {}
    if alive:
        _, rows, err, _ = run_sql("SELECT * FROM governance.v_governance_kpi")
        if rows:
            kpi = rows[0]
    docs = doc_list()
    parts = []
    by_num = {d["num"]: d for d in docs}
    for part, nums in PART_MAP.items():
        parts.append({"title": part, "docs": [by_num[n] for n in nums if n in by_num]})
    spec = json.loads(SPEC_FILE.read_text(encoding="utf-8"))
    return render_template(
        "home.html", db_alive=alive, db_ver=ver, kpi=kpi, parts=parts,
        n_docs=len(docs), n_dash=len(spec["dashboards"]),
        n_cards=sum(len(d["cards"]) for d in spec["dashboards"]),
        n_infra=len(INFRA_FILES),
        total_lines=sum(d["lines"] for d in docs),
    )


@app.route("/dash")
@app.route("/dash/<slug>")
def dash(slug: str | None = None):
    spec = json.loads(SPEC_FILE.read_text(encoding="utf-8"))
    dashboards = spec["dashboards"]
    slug = slug or dashboards[0]["slug"]
    cur = next((d for d in dashboards if d["slug"] == slug), None)
    if not cur:
        abort(404)
    alive, ver = db_alive()
    cards = []
    for c in cur["cards"]:
        cols, rows, err, ms = run_sql(c["sql"]) if alive else ([], [], "القاعدة غير متاحة", 0)
        cards.append({**c, "cols": cols, "rows": rows, "err": err, "ms": ms})
    return render_template(
        "dash.html", dashboards=dashboards, cur=cur, cards=cards,
        db_alive=alive, db_ver=ver,
    )


@app.route("/doc/<name>")
def doc(name: str):
    # 🔴 منع اختراق المسار: نتحقّق أن الملف داخل docs/ فعلًا بعد التحويل
    #    للمسار المطلق. الاعتماد على تنظيف ".." وحده غير كافٍ.
    target = (DOCS / name).resolve()
    if not str(target).startswith(str(DOCS.resolve())) or not target.is_file():
        abort(404)
    raw = target.read_text(encoding="utf-8")
    MD.reset()
    body = MD.convert(raw)
    toc = getattr(MD, "toc", "")
    docs = doc_list()
    idx = next((i for i, d in enumerate(docs) if d["name"] == name), None)
    prev_d = docs[idx - 1] if idx not in (None, 0) else None
    next_d = docs[idx + 1] if idx is not None and idx + 1 < len(docs) else None
    title = next((d["title"] for d in docs if d["name"] == name), name)
    return render_template("doc.html", body=body, toc=toc, title=title,
                           name=name, prev_d=prev_d, next_d=next_d, docs=docs)


@app.route("/code")
@app.route("/code/<path:rel>")
def code(rel: str | None = None):
    allowed = {p for p, _, _ in INFRA_FILES}
    if rel is None:
        return render_template("code.html", files=INFRA_FILES, cur=None,
                               content=None, lang=None, desc=None)
    if rel not in allowed:
        abort(404)
    target = (ROOT / rel).resolve()
    if not str(target).startswith(str(ROOT.resolve())) or not target.is_file():
        abort(404)
    lang = next(l for p, l, _ in INFRA_FILES if p == rel)
    desc = next(d for p, _, d in INFRA_FILES if p == rel)
    content = target.read_text(encoding="utf-8", errors="replace")
    return render_template("code.html", files=INFRA_FILES, cur=rel,
                           content=content, lang=lang, desc=desc,
                           lines=content.count("\n") + 1,
                           kb=round(target.stat().st_size / 1024, 1))


@app.route("/favicon.ico")
def favicon():
    # أيقونة SVG مضمَّنة — بلا ملف ثنائي وبلا 404 في كونسول المتصفح
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
           '<rect width="32" height="32" rx="7" fill="#0b0f14"/>'
           '<path d="M16 5l9 4v7c0 6-4 9.5-9 11-5-1.5-9-5-9-11V9z" '
           'fill="none" stroke="#3b9dff" stroke-width="2.2"/>'
           '<path d="M11.5 16.2l3.2 3.2 5.8-6" fill="none" stroke="#2ecc8f" '
           'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>')
    return app.response_class(svg, mimetype="image/svg+xml")


@app.route("/verify")
def verify():
    return render_template("verify.html")


@app.route("/api/verify/<kind>")
def api_verify(kind: str):
    """
    🔴 الفحوصات دي بتتنفّذ لحظيًا لمّا تضغط الزرار — مش نتائج محفوظة.
       ده الفرق بين "بقول لك إنه شغّال" و "شوفه بيشتغل قدامك".
    """
    out = {"kind": kind, "ok": False, "lines": [], "summary": ""}
    t0 = time.time()
    try:
        if kind == "dashboards":
            spec = json.loads(SPEC_FILE.read_text(encoding="utf-8"))
            ok = bad = 0
            for d in spec["dashboards"]:
                out["lines"].append(f"── {d['name']}")
                for c in d["cards"]:
                    _, rows, err, ms = run_sql(c["sql"])
                    if err:
                        out["lines"].append(f"  ❌ {c['slug']} — {err[:110]}")
                        bad += 1
                    else:
                        out["lines"].append(f"  ✅ {c['slug']} — {len(rows)} صف · {ms}ms")
                        ok += 1
            out["ok"] = bad == 0
            out["summary"] = f"نجح={ok} فشل={bad}"

        elif kind == "governance":
            # 🔴 الملف ده بيبدأ بإدخال بيانات تجريبية بمعرّفات ثابتة، وتعليقه
            #    الأول بيقول صريحًا: "شغّله على قاعدة اختبار فقط".
            #    تشغيله على قاعدة العرض بيرجع:
            #      duplicate key value violates unique constraint "business_units_code_key"
            #    وده مش فشل حوكمة — ده فحص شُغِّل في المكان الغلط.
            #    فبنبني قاعدة مؤقتة، نحمّل عليها المخطّط والتريجرات والعروض،
            #    نشغّل الاختبار، وبعدين نحذفها. عزل كامل بلا تلويث.
            env = dict(os.environ, PGCLIENTENCODING="UTF8")
            base = ["psql", "-h", DB["host"], "-p", str(DB["port"]), "-U", "postgres"]
            tmpdb = f"gov_verify_{int(time.time())}"

            def psql(dbname, *args, timeout=120):
                return subprocess.run(base + ["-d", dbname] + list(args),
                                      capture_output=True, text=True,
                                      errors="replace", env=env, timeout=timeout)

            out["lines"].append(f"── إنشاء قاعدة اختبار معزولة: {tmpdb}")
            body = ""
            try:
                cr = psql("postgres", "-q", "-c", f'CREATE DATABASE "{tmpdb}"', timeout=60)
                if cr.returncode != 0:
                    raise RuntimeError((cr.stderr or "").strip()[:200])
                out["lines"].append("  ✅ أُنشئت")

                for fn in ("01-schema.sql", "02-triggers.sql", "03-views.sql"):
                    lr = psql(tmpdb, "-q", "-v", "ON_ERROR_STOP=1",
                              "-f", str(INFRA / "sql" / fn))
                    if lr.returncode != 0:
                        err_l = next((l for l in (lr.stderr or "").split("\n") if "ERROR" in l),
                                     (lr.stderr or "")[:160])
                        out["lines"].append(f"  ❌ {fn} — {err_l.strip()[:150]}")
                        raise RuntimeError(f"فشل تحميل {fn}")
                    out["lines"].append(f"  ✅ حُمِّل {fn}")

                out["lines"].append("── تشغيل 99-test-governance.sql")
                r = psql(tmpdb, "-f", str(INFRA / "sql" / "99-test-governance.sql"), timeout=180)
                body = (r.stdout or "") + (r.stderr or "")
                keep = [l for l in body.split("\n") if l.strip() and
                        any(k in l for k in ("✅", "❌", "PASS", "FAIL", "ERROR", "نجح", "فشل"))]
                out["lines"] += (keep[:120] or [l for l in body.split("\n") if l.strip()][:60])
                out["ok"] = (r.returncode == 0 and "❌" not in body
                             and "FAIL" not in body and "ERROR" not in body)
                out["summary"] = f"exit={r.returncode}"
            except Exception as e:
                out["lines"].append(f"  ❌ {e}")
                out["ok"] = False
                out["summary"] = "فشل التحضير"
            finally:
                # الحذف في finally: القاعدة المؤقتة تُنظَّف حتى لو الاختبار انهار
                psql("postgres", "-q", "-c",
                     f'DROP DATABASE IF EXISTS "{tmpdb}" WITH (FORCE)', timeout=60)
                out["lines"].append(f"── حُذفت القاعدة المؤقتة {tmpdb}")

        elif kind == "readonly":
            # 🔴 الفحص ده لازم يثبت الطبقة الصح.
            #    لو نفّذنا المحاولة جوّه معاملة READ ONLY، الرفض هييجي من
            #    المعاملة ("cannot execute DELETE in a read-only transaction")
            #    ومش هنعرف أبدًا إن كان gov_reader عنده صلاحية كتابة أصلًا.
            #    ده "نجاح لسبب غلط" — وهو أخطر من الفشل لأنه بيدّي ثقة كدّابة.
            #    فبنفّذها هنا بجلسة عادية (بلا readonly) عشان الرافض يكون
            #    نظام صلاحيات PostgreSQL نفسه: permission denied for table.
            out["lines"].append("── الطبقة 1: صلاحية القاعدة (بلا معاملة readonly)")
            err = None
            try:
                c = connect()          # جلسة عادية — مفيش set_session(readonly)
                try:
                    with c.cursor() as cur:
                        cur.execute("DELETE FROM governance.accounts")
                    c.rollback()
                finally:
                    c.close()
            except Exception as e:
                err = str(e).strip().split("\n")[0]

            if err and "permission denied" in err:
                out["lines"].append(f"  ✅ رفضتها القاعدة: {err[:130]}")
                out["ok"] = True
                out["summary"] = "منع على مستوى الصلاحيات — سليم"
            elif err:
                # اتُرفضت، لكن مش بالسبب الصح — ده مش نجاح
                out["lines"].append(f"  ❌ رُفضت بسبب آخر لا يثبت الصلاحيات: {err[:130]}")
                out["summary"] = "🔴 الفحص لا يثبت الطبقة 1"
            else:
                out["lines"].append("  ❌ لم تُرفض! المستخدم يستطيع الحذف")
                out["summary"] = "🔴 خطر: المستخدم يستطيع الكتابة"

            out["lines"].append("── الطبقة 2: المعاملة READ ONLY (دفاع في العمق)")
            _, _, err_tx, _ = run_sql("DELETE FROM governance.accounts")
            if err_tx and "read-only" in err_tx:
                out["lines"].append(f"  ✅ رفضتها المعاملة أيضًا: {err_tx[:110]}")
            elif err_tx:
                out["lines"].append(f"  ✅ رُفضت: {err_tx[:110]}")
            else:
                out["lines"].append("  ❌ المعاملة لم تمنع الكتابة")
                out["ok"] = False
            out["lines"].append("── محاولة قراءة (المفروض تنجح)")
            _, rows, err2, ms = run_sql("SELECT count(*) AS n FROM governance.accounts")
            if not err2:
                out["lines"].append(f"  ✅ نجحت: {rows[0]['n']} حساب · {ms}ms")
            else:
                out["lines"].append(f"  ❌ فشلت القراءة: {err2}")
                out["ok"] = False

        elif kind == "triggers":
            out["lines"].append("── تريجرات الحماية — نحاول كسرها فعليًا")
            env = dict(os.environ, PGPASSWORD="", PGCLIENTENCODING="UTF8")
            # 🔴 العنصر الثالث في كل صف هو "دليل الرفض المتوقَّع".
            #    وجوده مقصود: مش كفاية إن المحاولة تفشل — لازم تفشل بالسبب الصح.
            #    مثال حقيقي حصل هنا: محاولة النشر بلا إثبات كانت بتفشل بسبب
            #    scheduled_for NOT NULL (عمود ناقص في الاستعلام)، فالفحص كان
            #    "بينجح" بينما قيد published_needs_proof لم يُختبَر من الأصل.
            tests = [
                ("سجل التدقيق append-only",
                 "DELETE FROM governance.audit_log",
                 "append-only"),
                ("منع حذف الحسابات (الأرشفة بدل الحذف)",
                 "DELETE FROM governance.accounts WHERE asset_id='ABC-FB-001'",
                 "archived"),
                ("منع نشر بلا إثبات (published_needs_proof)",
                 "INSERT INTO governance.content_queue"
                 "(account_id,scheduled_for,publish_mode,status,content_ref) "
                 "SELECT id,now(),'manual','published','NO-PROOF' "
                 "FROM governance.accounts LIMIT 1",
                 "published_needs_proof"),
                ("منع تعيين موظّف خارج الخدمة مالكًا",
                 "UPDATE governance.accounts SET owner_primary_id="
                 "(SELECT id FROM governance.people WHERE employment_status='departed' LIMIT 1) "
                 "WHERE asset_id='ABC-FB-001'",
                 # 🔴 الدليل هنا عربي عن قصد: رسالة التريجر في 02-triggers.sql
                 #    مكتوبة بالعربي ("لا يمكن تعيين شخص مغادر كمالك أساسي").
                 #    دليل بالإنجليزي "departed" كان بيخلّي الفحص يقول "لم يُختبَر"
                 #    بينما التريجر كان بيحمي فعلًا — خطأ في الفاحص لا في المفحوص.
                 "مغادر"),
            ]
            allok = True
            for label, sql, expect in tests:
                r = subprocess.run(
                    ["psql", "-h", DB["host"], "-p", str(DB["port"]), "-U", "postgres",
                     "-d", DB["dbname"], "-v", "ON_ERROR_STOP=1",
                     "-c", "SET search_path = governance, public;", "-c", sql],
                    capture_output=True, text=True, errors="replace", env=env, timeout=30)
                blob = (r.stderr or "") + (r.stdout or "")
                first = next((l for l in blob.split("\n") if "ERROR" in l), blob[:130]).strip()
                if r.returncode == 0:
                    out["lines"].append(f"  ❌ {label} — لم يُمنع! ثقب حوكمة حقيقي")
                    allok = False
                elif expect.lower() in blob.lower():
                    out["lines"].append(f"  ✅ {label} — مُنع بالسبب الصحيح: {first[:130]}")
                else:
                    # فشل، لكن بسبب مختلف ⇒ القيد المقصود لم يُختبَر
                    out["lines"].append(
                        f"  ⚠️ {label} — فشل بسبب آخر، القيد لم يُختبَر: {first[:120]}")
                    allok = False
            out["ok"] = allok
            out["summary"] = "كل التريجرات تحمي" if allok else "🔴 تريجر لا يحمي"

        elif kind == "scripts":
            out["lines"].append("── فحص صياغة السكربتات")
            allok = True
            for rel in ["infra/scripts/wireguard-setup.sh", "infra/scripts/preflight.sh",
                        "infra/backup/backup.sh", "infra/backup/restore.sh"]:
                r = subprocess.run(["bash", "-n", str(ROOT / rel)],
                                   capture_output=True, text=True, errors="replace", timeout=30)
                if r.returncode == 0:
                    out["lines"].append(f"  ✅ bash -n {rel}")
                else:
                    out["lines"].append(f"  ❌ {rel} — {r.stderr.strip()[:110]}")
                    allok = False
            for rel in ["infra/scripts/metabase-provision.py", "infra/scripts/validate-workflows.py"]:
                r = subprocess.run(["python3", "-c",
                                    f"import ast;ast.parse(open({str(ROOT / rel)!r},encoding='utf-8').read())"],
                                   capture_output=True, text=True, errors="replace", timeout=30)
                if r.returncode == 0:
                    out["lines"].append(f"  ✅ ast.parse {rel}")
                else:
                    out["lines"].append(f"  ❌ {rel} — {r.stderr.strip()[:110]}")
                    allok = False
            out["lines"].append("── الاختبار الذاتي لسكربت WireGuard")
            r = subprocess.run(["bash", str(ROOT / "infra/scripts/wireguard-setup.sh"), "--self-test"],
                               capture_output=True, text=True, errors="replace", timeout=120)
            tail = [l for l in (r.stdout or "").split("\n") if "نجح=" in l or "فشل=" in l]
            out["lines"] += (tail or ["  (لا مخرجات)"])
            if r.returncode != 0:
                allok = False
            out["ok"] = allok
            out["summary"] = "كل السكربتات سليمة" if allok else "خطأ في سكربت"

        elif kind == "workflows":
            # 🔴 السكربت بياخد مسار مجلّد السيناريوهات كوسيط إلزامي.
            #    بدونه بيطبع رسالة المساعدة ويرجع exit=1 — وكان الفحص بيقرأ
            #    ده كـ"فشل تحقّق" بينما السيناريوهات سليمة تمامًا.
            #    فشل الفاحص لا يعني فشل المفحوص.
            r = subprocess.run(["python3", str(ROOT / "infra/scripts/validate-workflows.py"),
                                str(INFRA / "n8n" / "workflows")],
                               capture_output=True, text=True, errors="replace",
                               timeout=60, cwd=str(INFRA))
            body = (r.stdout or "") + (r.stderr or "")
            out["lines"] = [l for l in body.split("\n") if l.strip()][:80]
            out["ok"] = r.returncode == 0
            out["summary"] = f"exit={r.returncode}"

        else:
            abort(404)
    except subprocess.TimeoutExpired:
        out["lines"].append("  ❌ انتهت المهلة")
        out["summary"] = "timeout"
    except Exception as e:
        out["lines"].append(f"  ❌ {type(e).__name__}: {e}")
        out["summary"] = "خطأ"
    out["ms"] = int((time.time() - t0) * 1000)
    return jsonify(out)


@app.route("/api/sql", methods=["POST"])
def api_sql():
    """
    🔴 محرّر SQL للاستعراض — القراءة فقط، بثلاث طبقات حماية:
       1) مستخدم gov_reader بلا صلاحية كتابة على مستوى القاعدة
       2) معاملة readonly على مستوى الجلسة
       3) قائمة كلمات ممنوعة كطبقة أخيرة
       الطبقة 1 هي الحقيقية. الـ 2 و 3 دفاع في العمق لا بديل عنها.
    """
    sql = (request.json or {}).get("sql", "").strip()
    if not sql:
        return jsonify({"err": "استعلام فارغ"})
    banned = re.search(r"\b(insert|update|delete|drop|alter|truncate|grant|revoke|create|copy)\b",
                       sql, re.I)
    if banned:
        return jsonify({"err": f"ممنوع: '{banned.group(1)}' — القراءة فقط"})
    cols, rows, err, ms = run_sql(sql, limit=200)
    return jsonify({"cols": cols, "rows": rows, "err": err, "ms": ms,
                    "n": len(rows)})


@app.route("/explore")
def explore():
    _, views, _, _ = run_sql("""
        SELECT table_name AS v FROM information_schema.views
        WHERE table_schema='governance' ORDER BY 1""")
    _, tables, _, _ = run_sql("""
        SELECT table_name AS t FROM information_schema.tables
        WHERE table_schema='governance' AND table_type='BASE TABLE' ORDER BY 1""")
    return render_template("explore.html",
                           views=[v["v"] for v in views],
                           tables=[t["t"] for t in tables])


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "8081"))
    print(f"→ http://0.0.0.0:{port}")
    app.run(host="0.0.0.0", port=port, debug=False, threaded=True)
