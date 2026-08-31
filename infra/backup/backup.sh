#!/bin/bash
# ==============================================================================
#  backup.sh — نسخ احتياطي مشفّر: pg_dump + mysqldump → restic
# ==============================================================================
#  مبادئ غير قابلة للتفاوض في هذا السكربت:
#
#   1) set -euo pipefail + مصيدة أخطاء. نسخة احتياطية تفشل بصمت أسوأ من
#      عدم وجود نسخ إطلاقًا، لأنك تظن أنك محمي.
#   2) التشفير يحدث قبل مغادرة البيانات للسيرفر (restic يشفّر محليًا).
#   3) التحقق من سلامة الأرشيف جزء من العملية، لا خطوة منفصلة تُنسى.
#   4) كل نسخة تُختبر بـ restic check بشكل دوري.
#   5) الفشل يُنبّه فورًا — والنجاح يُنبّه أيضًا (صمت طويل = عملية ميتة).
# ==============================================================================
set -euo pipefail

STAGING="/staging"
TS="$(date +%Y-%m-%dT%H-%M-%S)"
LOG_PREFIX="[backup ${TS}]"
FAILED=0

log()  { echo "${LOG_PREFIX} $*"; }
fail() { echo "${LOG_PREFIX} ❌ $*" >&2; FAILED=1; }

# ------------------------------------------------------------------ التنبيهات
notify() {
  local status="$1" message="$2" color
  [ -z "${ALERT_WEBHOOK_URL:-}" ] && return 0
  case "$status" in
    success) color="good"   ;;
    warning) color="warning";;
    *)       color="danger" ;;
  esac
  curl -fsS -m 15 -X POST -H 'Content-Type: application/json' \
    -d "$(printf '{"attachments":[{"color":"%s","title":"Backup %s","text":%s,"footer":"%s"}]}' \
          "$color" "$status" "$(printf '%s' "$message" | sed 's/"/\\"/g;s/^/"/;s/$/"/')" "$TS")" \
    "$ALERT_WEBHOOK_URL" >/dev/null 2>&1 || echo "${LOG_PREFIX} ⚠ webhook failed"
}

# مصيدة: أي خروج غير متوقّع يُنبّه
on_exit() {
  local code=$?
  rm -rf "${STAGING:?}"/* 2>/dev/null || true
  if [ "$code" -ne 0 ] || [ "$FAILED" -ne 0 ]; then
    notify failure "فشل النسخ الاحتياطي (exit=${code}). راجع: docker compose logs backup"
    exit 1
  fi
}
trap on_exit EXIT

mkdir -p "$STAGING"
rm -rf "${STAGING:?}"/* 2>/dev/null || true

# ------------------------------------------------------- 1. تهيئة مستودع restic
if ! restic snapshots >/dev/null 2>&1; then
  log "المستودع غير مهيّأ — جاري التهيئة..."
  restic init || { fail "restic init فشل"; exit 1; }
fi

# ------------------------------------------------------------- 2. PostgreSQL
# 🔴 --clean --if-exists ضروريان: بدونهما الاستعادة تفشل على قاعدة غير فارغة.
# 🔴 نستخدم format=custom (-Fc) لأنه يسمح باستعادة جدول واحد بدل الكل.
log "تفريغ PostgreSQL..."
for db in ${PG_DB} ${PG_EXTRA_DBS:-}; do
  [ -z "$db" ] && continue
  out="${STAGING}/pg_${db}_${TS}.dump"
  if pg_dump --host="$PGHOST" --username="$PGUSER" --dbname="$db" \
             --format=custom --compress=9 --clean --if-exists \
             --file="$out" 2>"${STAGING}/pg_${db}.err"; then
    size=$(stat -c%s "$out")
    # 🔴 تفريغ بحجم صفر أو صغير جدًا = فشل صامت. لا تقبله.
    if [ "$size" -lt 4096 ]; then
      fail "تفريغ ${db} حجمه ${size} بايت فقط — مشتبه به"
    else
      log "  ✅ ${db}: $((size/1024)) KB"
    fi
  else
    fail "pg_dump فشل على ${db}: $(cat "${STAGING}/pg_${db}.err" | head -3)"
  fi
done

# فحص سلامة كل تفريغ قبل رفعه — pg_restore --list يقرأ الفهرس
log "التحقق من سلامة تفريغات Postgres..."
for f in "${STAGING}"/pg_*.dump; do
  [ -e "$f" ] || continue
  if pg_restore --list "$f" >/dev/null 2>&1; then
    log "  ✅ $(basename "$f") سليم"
  else
    fail "$(basename "$f") تالف — لن يكون قابلًا للاستعادة!"
  fi
done

# ------------------------------------------------------------------- 3. MySQL
# 🔴 --single-transaction إلزامي مع InnoDB: يعطي لقطة متّسقة بدون قفل الجداول.
#    بدونه، النسخة قد تحتوي جدولًا من قبل عملية وجدولًا من بعدها.
log "تفريغ MySQL (Mixpost)..."
mysql_out="${STAGING}/mysql_${MYSQL_DATABASE}_${TS}.sql.gz"
if mysqldump --host="$MYSQL_HOST" --user="$MYSQL_USER" \
             --single-transaction --quick --routines --triggers --events \
             --default-character-set=utf8mb4 \
             --databases "$MYSQL_DATABASE" 2>"${STAGING}/mysql.err" \
   | gzip -9 > "$mysql_out"; then
  size=$(stat -c%s "$mysql_out")
  if [ "$size" -lt 4096 ]; then
    fail "تفريغ MySQL حجمه ${size} بايت فقط — مشتبه به"
  else
    # تحقق أن الـ gzip سليم فعلًا
    if gzip -t "$mysql_out" 2>/dev/null; then
      log "  ✅ mixpost: $((size/1024)) KB"
    else
      fail "أرشيف MySQL تالف (gzip -t فشل)"
    fi
  fi
else
  fail "mysqldump فشل: $(head -3 "${STAGING}/mysql.err")"
fi

rm -f "${STAGING}"/*.err

# ------------------------------------------- 4. الرفع المشفّر إلى restic
log "رفع النسخ إلى المستودع (مشفّرة)..."
restic backup \
  --tag "auto" --tag "db" --tag "$TS" \
  --host "smg-governance" \
  "$STAGING" \
  /data/mixpost_storage \
  /data/vaultwarden \
  /data/n8n \
  --exclude '*.log' \
  --exclude 'cache/**' \
  --exclude '**/tmp/**' \
  || { fail "restic backup فشل"; exit 1; }

log "  ✅ الرفع اكتمل"

# --------------------------------------------------- 5. سياسة الاستبقاء
# forget يحذف الفهارس، prune يحرّر المساحة فعليًا. الاثنان مطلوبان.
log "تطبيق سياسة الاستبقاء..."
restic forget \
  --keep-daily   "${RETENTION_DAILY:-14}" \
  --keep-weekly  "${RETENTION_WEEKLY:-8}" \
  --keep-monthly "${RETENTION_MONTHLY:-12}" \
  --keep-yearly  "${RETENTION_YEARLY:-3}" \
  --prune \
  || fail "restic forget/prune فشل (النسخ موجودة لكن المساحة لم تُحرّر)"

# ------------------------------------------------ 6. فحص سلامة المستودع
# فحص كامل يوم الأحد (يقرأ 5% من البيانات فعليًا)، وفحص بنيوي سريع بقية الأيام.
if [ "$(date +%u)" = "7" ]; then
  log "فحص أسبوعي شامل للمستودع (قراءة فعلية 5%)..."
  restic check --read-data-subset=5% || fail "restic check الشامل فشل — المستودع مشتبه به!"
else
  restic check || fail "restic check البنيوي فشل"
fi

# --------------------------------------------------------- 7. التقرير
SNAP_COUNT=$(restic snapshots --json 2>/dev/null | grep -o '"short_id"' | wc -l || echo "?")
REPO_SIZE=$(restic stats --mode raw-data --json 2>/dev/null \
             | sed -n 's/.*"total_size":\([0-9]*\).*/\1/p' || echo 0)
REPO_HUMAN=$(awk -v b="${REPO_SIZE:-0}" 'BEGIN{printf "%.2f GB", b/1024/1024/1024}')

if [ "$FAILED" -eq 0 ]; then
  log "✅ اكتمل بنجاح | لقطات: ${SNAP_COUNT} | حجم المستودع: ${REPO_HUMAN}"
  notify success "اكتمل النسخ الاحتياطي. اللقطات: ${SNAP_COUNT} — حجم المستودع: ${REPO_HUMAN}"
else
  log "⚠ اكتمل مع أخطاء"
  exit 1
fi
