#!/bin/bash
# ==============================================================================
#  restore.sh — الاستعادة
# ==============================================================================
#  🔴 نسخة احتياطية لم تُختبر استعادتها ليست نسخة احتياطية. هي أمل.
#
#  الاستخدام:
#     docker compose exec backup restore.sh list
#     docker compose exec backup restore.sh drill          ← تدريب آمن (شهريًا)
#     docker compose exec backup restore.sh fetch <snap-id>
#     docker compose exec backup restore.sh pg <file.dump> <target_db>
#     docker compose exec backup restore.sh mysql <file.sql.gz>
# ==============================================================================
set -euo pipefail

CMD="${1:-help}"
WORK="/staging/restore"

case "$CMD" in

  list)
    echo "=== اللقطات المتاحة ==="
    restic snapshots --compact
    ;;

  # ---------------------------------------------------------------------------
  # drill — تدريب استعادة على قاعدة مؤقتة. لا يمسّ الإنتاج.
  # شغّله شهريًا. لو فشل، عندك مشكلة تعرفها الآن وليس وقت الكارثة.
  # ---------------------------------------------------------------------------
  drill)
    echo "=== تدريب استعادة (لا يمسّ الإنتاج) ==="
    mkdir -p "$WORK" && rm -rf "${WORK:?}"/*

    echo "[1/4] جلب أحدث لقطة..."
    restic restore latest --target "$WORK" --include '/staging'

    DUMP=$(find "$WORK" -name "pg_${PG_DB}_*.dump" | sort | tail -1)
    [ -z "$DUMP" ] && { echo "❌ لم يُعثر على تفريغ لـ ${PG_DB}"; exit 1; }
    echo "      وُجد: $(basename "$DUMP")"

    echo "[2/4] فحص فهرس التفريغ..."
    pg_restore --list "$DUMP" >/dev/null || { echo "❌ التفريغ تالف"; exit 1; }

    DRILL_DB="drill_$(date +%s)"
    echo "[3/4] استعادة إلى قاعدة مؤقتة ${DRILL_DB}..."
    psql -h "$PGHOST" -U "$PGUSER" -d postgres -c "CREATE DATABASE ${DRILL_DB};" >/dev/null
    pg_restore -h "$PGHOST" -U "$PGUSER" -d "$DRILL_DB" --no-owner --no-privileges "$DUMP" \
      >/dev/null 2>&1 || echo "      ⚠ تحذيرات (طبيعي مع --no-owner)"

    echo "[4/4] التحقق من البيانات المستعادة..."
    # 🔴 التحقق الحقيقي: هل الجداول موجودة والصفوف معقولة؟
    #    "الاستعادة نجحت" بلا فحص صفوف = لا معنى لها.
    RESULT=$(psql -h "$PGHOST" -U "$PGUSER" -d "$DRILL_DB" -tAF'|' -c "
      SELECT
        (SELECT count(*) FROM governance.accounts),
        (SELECT count(*) FROM governance.people),
        (SELECT count(*) FROM governance.access_grants),
        (SELECT count(*) FROM governance.audit_log),
        (SELECT count(*) FROM information_schema.views
          WHERE table_schema='governance');
    ")
    IFS='|' read -r n_acc n_ppl n_grt n_aud n_vw <<< "$RESULT"

    echo ""
    echo "      accounts      : $n_acc"
    echo "      people        : $n_ppl"
    echo "      access_grants : $n_grt"
    echo "      audit_log     : $n_aud"
    echo "      views         : $n_vw"
    echo ""

    OK=1
    [ "$n_acc" -lt 1 ] && { echo "❌ لا توجد حسابات مستعادة!"; OK=0; }
    [ "$n_vw"  -lt 6 ] && { echo "❌ الـ views ناقصة (${n_vw}/6)"; OK=0; }

    # تحقق أن منطق الحوكمة نفسه يعمل بعد الاستعادة
    if [ "$OK" = "1" ]; then
      HEALTH=$(psql -h "$PGHOST" -U "$PGUSER" -d "$DRILL_DB" -tA \
        -c "SELECT round(avg(health_score),1) FROM governance.v_account_health;")
      echo "      متوسط Health Score بعد الاستعادة: ${HEALTH}"
      [ -z "$HEALTH" ] && { echo "❌ v_account_health لا تعمل"; OK=0; }
    fi

    psql -h "$PGHOST" -U "$PGUSER" -d postgres -c "DROP DATABASE ${DRILL_DB};" >/dev/null
    rm -rf "${WORK:?}"/*

    if [ "$OK" = "1" ]; then
      echo "✅ نجح التدريب — النسخ الاحتياطية قابلة للاستعادة فعلًا."
    else
      echo "❌ فشل التدريب — أصلح المشكلة قبل أن تحتاجها."
      exit 1
    fi
    ;;

  fetch)
    SNAP="${2:?استخدم: restore.sh fetch <snapshot-id>}"
    mkdir -p "$WORK"
    restic restore "$SNAP" --target "$WORK"
    echo "✅ استُعيد إلى ${WORK}"
    find "$WORK" -type f \( -name '*.dump' -o -name '*.sql.gz' \) -exec ls -lh {} \;
    ;;

  pg)
    FILE="${2:?استخدم: restore.sh pg <file.dump> <target_db>}"
    TARGET="${3:?حدّد قاعدة الهدف}"
    echo "⚠️  سيُستعاد ${FILE} فوق ${TARGET}. اكتب YES للتأكيد:"
    read -r confirm
    [ "$confirm" != "YES" ] && { echo "أُلغي."; exit 1; }
    pg_restore -h "$PGHOST" -U "$PGUSER" -d "$TARGET" --clean --if-exists \
               --no-owner --no-privileges --verbose "$FILE"
    echo "✅ تمت الاستعادة"
    ;;

  mysql)
    FILE="${2:?استخدم: restore.sh mysql <file.sql.gz>}"
    echo "⚠️  سيُستعاد ${FILE} فوق ${MYSQL_DATABASE}. اكتب YES للتأكيد:"
    read -r confirm
    [ "$confirm" != "YES" ] && { echo "أُلغي."; exit 1; }
    gunzip -c "$FILE" | mysql --host="$MYSQL_HOST" --user="$MYSQL_USER"
    echo "✅ تمت الاستعادة"
    ;;

  *)
    sed -n '2,15p' "$0"
    ;;
esac
