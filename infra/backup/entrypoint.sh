#!/bin/bash
# ==============================================================================
#  entrypoint.sh — يشغّل cron داخل الحاوية
# ==============================================================================
set -euo pipefail

echo "[entrypoint] backup service starting (TZ=${TZ:-UTC})"

# cron لا يرى متغيّرات بيئة الحاوية — لازم نصدّرها لملف يُحمَّل قبل التنفيذ
printenv | grep -E '^(PG|MYSQL|RESTIC|AWS|RETENTION|ALERT|TZ)' \
  | sed 's/^/export /' > /etc/backup.env
chmod 600 /etc/backup.env

# النسخ اليومي + تدريب استعادة شهري (أول أحد من كل شهر)
cat > /etc/crontabs/root <<EOF
${BACKUP_CRON:-30 3 * * *} . /etc/backup.env && /usr/local/bin/backup.sh >> /proc/1/fd/1 2>&1
0 5 1-7 * 0 . /etc/backup.env && /usr/local/bin/restore.sh drill >> /proc/1/fd/1 2>&1
EOF

echo "[entrypoint] الجدولة:"
cat /etc/crontabs/root

# نسخة أولى فورية عند أول تشغيل، للتأكد أن الإعداد صحيح الآن
# وليس بعد 24 ساعة عندما لا يشاهد أحد.
if ! restic snapshots >/dev/null 2>&1; then
  echo "[entrypoint] لا توجد لقطات — تشغيل نسخة أولى للتحقق من الإعداد..."
  /usr/local/bin/backup.sh || echo "[entrypoint] ⚠ النسخة الأولى فشلت — راجع الإعداد!"
fi

exec crond -f -l 8
