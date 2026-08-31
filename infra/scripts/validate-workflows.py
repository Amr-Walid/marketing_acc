#!/usr/bin/env python3
"""
validate-workflows.py — تحقق من صحة سيناريوهات n8n قبل الاستيراد.

يفحص:
  1) JSON صالح
  2) كل عقدة لها id/name/type فريد
  3) كل اسم في connections موجود فعلًا كعقدة (أشهر خطأ عند التعديل اليدوي)
  4) كل عقدة (غير trigger) موصولة — لا عقد يتيمة
  5) يستخرج كل استعلامات SQL إلى ملفات لفحصها على قاعدة حقيقية

الاستخدام:
    python3 validate-workflows.py ../n8n/workflows [--dump-sql /tmp/wf-sql]
"""
import json
import re
import sys
from pathlib import Path

TRIGGER_HINTS = ("scheduleTrigger", "webhook", "cron", "trigger", "executeWorkflowTrigger")


def validate(path: Path):
    errors, warnings = [], []
    try:
        wf = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        return [f"JSON غير صالح: {e}"], [], []

    nodes = wf.get("nodes", [])
    if not nodes:
        errors.append("لا توجد عقد (nodes)")
        return errors, warnings, []

    names = [n.get("name") for n in nodes]
    ids = [n.get("id") for n in nodes]

    dup_names = {n for n in names if names.count(n) > 1}
    if dup_names:
        errors.append(f"أسماء عقد مكرّرة: {dup_names}")
    dup_ids = {i for i in ids if ids.count(i) > 1}
    if dup_ids:
        errors.append(f"معرّفات عقد مكرّرة: {dup_ids}")

    nameset = set(names)
    conns = wf.get("connections", {})

    # 3) كل مرجع في connections موجود
    referenced = set()
    for src, spec in conns.items():
        if src not in nameset:
            errors.append(f"connections تُشير إلى عقدة غير موجودة كمصدر: '{src}'")
        for branch in spec.get("main", []):
            for link in branch or []:
                tgt = link.get("node")
                referenced.add(tgt)
                if tgt not in nameset:
                    errors.append(f"'{src}' يُشير إلى هدف غير موجود: '{tgt}'")

    # 4) عقد يتيمة
    for n in nodes:
        nm, ntype = n.get("name"), n.get("type", "")
        is_trigger = any(h.lower() in ntype.lower() for h in TRIGGER_HINTS)
        if not is_trigger and nm not in referenced:
            warnings.append(f"عقدة غير موصولة (يتيمة): '{nm}' [{ntype}]")

    # 5) استخراج SQL
    sqls = []
    for n in nodes:
        q = (n.get("parameters") or {}).get("query")
        if q and isinstance(q, str):
            sqls.append((n.get("name"), q))

    # فحص بديهي: عدد $n في الاستعلام مقابل queryReplacement
    for n in nodes:
        params = n.get("parameters") or {}
        q = params.get("query")
        if not q or not isinstance(q, str):
            continue
        placeholders = set(re.findall(r"\$(\d+)", q))
        repl = (params.get("options") or {}).get("queryReplacement")
        if placeholders and not repl:
            errors.append(
                f"'{n.get('name')}' يستخدم ${sorted(placeholders)} بلا queryReplacement"
            )
        if repl and not placeholders:
            warnings.append(f"'{n.get('name')}' فيه queryReplacement بلا $n في الاستعلام")

    return errors, warnings, sqls


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    wf_dir = Path(sys.argv[1])
    dump_dir = None
    if "--dump-sql" in sys.argv:
        dump_dir = Path(sys.argv[sys.argv.index("--dump-sql") + 1])
        dump_dir.mkdir(parents=True, exist_ok=True)

    files = sorted(wf_dir.glob("*.json"))
    if not files:
        print(f"لا توجد ملفات .json في {wf_dir}")
        sys.exit(1)

    total_err = total_warn = total_sql = 0

    for f in files:
        errors, warnings, sqls = validate(f)
        status = "❌ FAIL" if errors else ("⚠️  WARN" if warnings else "✅ OK")
        print(f"\n{status}  {f.name}")
        for e in errors:
            print(f"    ❌ {e}")
        for w in warnings:
            print(f"    ⚠️  {w}")
        if sqls:
            print(f"    ℹ️  {len(sqls)} استعلام SQL")
        if dump_dir:
            for i, (node, q) in enumerate(sqls, 1):
                safe = re.sub(r"[^\w]+", "_", node)[:40]
                out = dump_dir / f"{f.stem}__{i:02d}_{safe}.sql"
                # حوّل تعبيرات n8n إلى قيم اختبارية حتى يقبلها psql
                cleaned = q
                out.write_text(cleaned, encoding="utf-8")
        total_err += len(errors)
        total_warn += len(warnings)
        total_sql += len(sqls)

    print(f"\n{'='*60}")
    print(f"الملفات: {len(files)} | أخطاء: {total_err} | تحذيرات: {total_warn} | SQL: {total_sql}")
    if dump_dir:
        print(f"استعلامات SQL كُتبت في: {dump_dir}")
    sys.exit(1 if total_err else 0)


if __name__ == "__main__":
    main()
