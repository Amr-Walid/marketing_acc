#!/usr/bin/env bash
# ==============================================================================
#  preflight.sh — بوابة ما قبل الإقلاع
# ==============================================================================
#  الغرض: يمنع `docker compose up` وأنت غير جاهز. كل فشل هنا أرخص بمراتب من
#  نفس الفشل بعد الإقلاع (بيانات نصف مهاجرة، شهادات محروقة، أسرار في git).
#
#  الاستخدام:
#     bash scripts/preflight.sh              # الفحص الكامل
#     bash scripts/preflight.sh --quick      # تخطّي فحوص الشبكة الخارجية
#
#  الخروج:  0 = PASSED (ابدأ)   ·   1 = FAILED (لا تُقلع)
#
#  🔴 السكربت لا يعدّل أي شيء. قراءة وتحقق فقط.
# ==============================================================================
set -uo pipefail
# ملاحظة: بلا `-e` عن قصد — عايزين نجمع **كل** الأخطاء في تقرير واحد،
# لا نتوقف عند أول واحد. المهندس يقرأ القائمة مرة ويصلّح مرة.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${INFRA_DIR}" || exit 1

QUICK=0
[[ "${1:-}" == "--quick" ]] && QUICK=1

# ---- عرض ---------------------------------------------------------------------
if [[ -t 1 ]]; then
  R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'
else
  R=''; G=''; Y=''; B=''; N=''
fi

PASS=0; FAIL=0; WARN=0
declare -a FAILURES=() WARNINGS=()

ok()   { printf '  %s✅%s %s\n' "$G" "$N" "$1"; PASS=$((PASS+1)); }
bad()  { printf '  %s❌%s %s\n' "$R" "$N" "$1"; FAIL=$((FAIL+1)); FAILURES+=("$1${2:+ → $2}"); }
warn() { printf '  %s⚠️ %s %s\n' "$Y" "$N" "$1"; WARN=$((WARN+1)); WARNINGS+=("$1${2:+ → $2}"); }
sect() { printf '\n%s── %s%s\n' "$B" "$1" "$N"; }

# ==============================================================================
sect "1/8 · الأدوات الأساسية"
# ==============================================================================
for cmd in docker openssl curl awk sed grep; do
  if command -v "$cmd" >/dev/null 2>&1; then
    ok "$cmd موجود"
  else
    bad "$cmd غير موجود" "ثبّته قبل المتابعة"
  fi
done

if docker compose version >/dev/null 2>&1; then
  ok "docker compose (v2) — $(docker compose version --short 2>/dev/null)"
else
  bad "docker compose v2 غير متاح" "الإصدار v1 (docker-compose) غير مدعوم — الملف يستخدم مزايا v2"
fi

if docker info >/dev/null 2>&1; then
  ok "خدمة Docker تعمل والمستخدم له صلاحية"
else
  bad "لا يمكن الاتصال بـ Docker" "شغّل الخدمة أو أضف المستخدم لمجموعة docker ثم أعد الدخول"
fi

# ==============================================================================
sect "2/8 · موارد النظام"
# ==============================================================================
# الحزمة: Postgres + MySQL + Redis + Mixpost + NocoDB + Vaultwarden + n8n
#        + Metabase (JVM، الأشره) + Kuma + Caddy + backup = 11 حاوية.
# 8GB هو الحد الواقعي؛ 4GB بيقلع لكن Metabase و MySQL بيتخانقوا على الذاكرة.
MEM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)
if   (( MEM_MB >= 7500 )); then ok "الذاكرة: ${MEM_MB}MB (كافية)"
elif (( MEM_MB >= 3800 )); then warn "الذاكرة: ${MEM_MB}MB" "الموصى به 8GB. Metabase وحده يأخذ ~1.5GB. راقب OOM"
else bad "الذاكرة: ${MEM_MB}MB" "أقل من 4GB — الحزمة ستفشل. زد الذاكرة أو استبعد Metabase"
fi

CPUS=$(nproc 2>/dev/null || echo 1)
if (( CPUS >= 4 )); then ok "المعالجات: ${CPUS}"
elif (( CPUS >= 2 )); then warn "المعالجات: ${CPUS}" "الموصى به 4"
else bad "المعالجات: ${CPUS}" "نواة واحدة لا تكفي 11 حاوية"
fi

DISK_GB=$(df -BG --output=avail . 2>/dev/null | tail -1 | tr -dc '0-9')
DISK_GB=${DISK_GB:-0}
if   (( DISK_GB >= 60 )); then ok "المساحة الحرة: ${DISK_GB}GB"
elif (( DISK_GB >= 25 )); then warn "المساحة الحرة: ${DISK_GB}GB" "النسخ الاحتياطي + الوسائط ينمو بسرعة"
else bad "المساحة الحرة: ${DISK_GB}GB" "أقل من 25GB — restic والوسائط سيملآنها"
fi

# 🔴 فحص خاص: overlay2 على filesystem لا يدعم d_type يفسد Docker بصمت
if command -v docker >/dev/null 2>&1; then
  BACKING=$(docker info --format '{{.Driver}}' 2>/dev/null || echo unknown)
  if [[ "$BACKING" == "overlay2" || "$BACKING" == "btrfs" || "$BACKING" == "zfs" ]]; then
    ok "مشغّل التخزين: ${BACKING}"
  else
    warn "مشغّل التخزين: ${BACKING}" "overlay2 هو الموصى به للإنتاج"
  fi
fi

# ==============================================================================
sect "3/8 · ملف .env"
# ==============================================================================
if [[ ! -f .env ]]; then
  bad "الملف .env غير موجود" "cp .env.example .env && nano .env"
else
  ok ".env موجود"

  PERM=$(stat -c '%a' .env 2>/dev/null || echo '???')
  if [[ "$PERM" == "600" || "$PERM" == "400" ]]; then
    ok "صلاحيات .env = ${PERM}"
  else
    bad "صلاحيات .env = ${PERM}" "chmod 600 .env — الملف يحتوي كل أسرار النظام"
  fi

  # قيم لم تُعبّأ
  # ملاحظة: `grep -c` يطبع 0 ويرجع exit 1 في نفس الوقت، فـ `|| echo 0`
  # ينتج "0\n0" ويكسر الحساب. الصح: تجاهل حالة الخروج بـ `|| true`.
  UNSET=$(grep -cE '^[A-Z_]+=(CHANGE_ME|)$' .env 2>/dev/null || true)
  UNSET=${UNSET:-0}
  if (( UNSET == 0 )); then
    ok "لا توجد قيم فارغة أو CHANGE_ME"
  else
    bad "${UNSET} قيمة غير معبّأة في .env" "شغّل: grep -nE '^[A-Z_]+=(CHANGE_ME|\$)' .env"
    grep -nE '^[A-Z_]+=(CHANGE_ME|)$' .env | head -8 | sed 's/^/       /'
  fi

  # المتغيرات الإلزامية — أسماؤها مأخوذة من .env.example فعلًا
  REQUIRED=(TZ ACME_EMAIL MIXPOST_DOMAIN VAULTWARDEN_DOMAIN ADMIN_ALLOWED_CIDR
            PG_DB PG_USER PG_PASSWORD MIXPOST_DB_NAME MIXPOST_DB_USER
            MIXPOST_DB_PASSWORD MYSQL_ROOT_PASSWORD REDIS_PASSWORD
            MIXPOST_APP_KEY NOCODB_JWT_SECRET VAULTWARDEN_ADMIN_TOKEN
            RESTIC_REPOSITORY RESTIC_PASSWORD)
  MISSING=()
  for k in "${REQUIRED[@]}"; do
    grep -qE "^${k}=.+" .env || MISSING+=("$k")
  done
  if (( ${#MISSING[@]} == 0 )); then
    ok "كل المتغيرات الإلزامية (${#REQUIRED[@]}) معبّأة"
  else
    bad "متغيرات إلزامية ناقصة: ${MISSING[*]}"
  fi

  # 🔴 قوة الأسرار — سرّ قصير أخطر من سرّ غائب لأنه يعطي إحساسًا زائفًا بالأمان
  WEAK=()
  while IFS='=' read -r key val; do
    [[ -z "${val}" ]] && continue
    (( ${#val} < 20 )) && WEAK+=("${key}(${#val} حرف)")
  done < <(grep -E '^(PG_PASSWORD|MIXPOST_DB_PASSWORD|MYSQL_ROOT_PASSWORD|REDIS_PASSWORD|NOCODB_JWT_SECRET|RESTIC_PASSWORD)=' .env)
  if (( ${#WEAK[@]} == 0 )); then
    ok "كل كلمات السر ≥ 20 حرفًا"
  else
    bad "أسرار ضعيفة: ${WEAK[*]}" "ولّدها: openssl rand -base64 48"
  fi

  # MIXPOST_APP_KEY له صيغة محددة
  if grep -qE '^MIXPOST_APP_KEY=base64:.{40,}' .env; then
    ok "MIXPOST_APP_KEY بصيغة صحيحة (base64:)"
  elif grep -qE '^MIXPOST_APP_KEY=.+' .env; then
    warn "MIXPOST_APP_KEY لا يبدأ بـ base64:" "ولّده من mixpost.app/tools/encryption-key-generator"
  fi

  # الترخيص — بوابة حقيقية لـ Mixpost Pro
  if grep -qE '^MIXPOST_LICENSE_KEY=.+' .env; then
    ok "MIXPOST_LICENSE_KEY معبّأ"
  else
    bad "MIXPOST_LICENSE_KEY فارغ" "صورة Pro لن تقلع بدونه (الترخيص دفعة واحدة)"
  fi

  # 🔴 RESTIC_PASSWORD: فقدانه = فقدان كل النسخ الاحتياطية نهائيًا
  if grep -qE '^RESTIC_PASSWORD=.{20,}' .env; then
    warn "RESTIC_PASSWORD معبّأ — هل خزّنته في مكانين خارج السيرفر؟" \
         "فقدانه يعني فقدان كل النسخ بلا استرجاع ممكن. تحقّق يدويًا الآن"
  fi

  # قيم القوالب المتروكة
  if grep -qE 'yourcompany\.com' .env; then
    bad "لا يزال في .env نطاق القالب yourcompany.com" "استبدله بنطاقك الحقيقي"
  else
    ok "لا توجد نطاقات قالبية متروكة"
  fi
fi

# ==============================================================================
sect "4/8 · حماية الأسرار من git"
# ==============================================================================
if [[ -d ../.git || -d .git ]]; then
  if git -C "${INFRA_DIR}" check-ignore -q .env 2>/dev/null; then
    ok ".env مُستثنى في .gitignore"
  else
    bad ".env غير مُستثنى من git" "أضف 'infra/.env' إلى .gitignore فورًا"
  fi
  # 🔴 الأخطر: هل .env مرفوع في التاريخ أصلًا؟
  if git -C "${INFRA_DIR}" log --oneline --all -- .env 2>/dev/null | grep -q .; then
    bad "🔴 .env موجود في تاريخ git" "الأسرار مكشوفة — دوّرها كلها ونظّف التاريخ"
  else
    ok ".env لم يُرفع في أي commit"
  fi
else
  ok "لا مستودع git هنا (تخطّي)"
fi

# ==============================================================================
sect "5/8 · صحة ملف compose"
# ==============================================================================
if [[ -f docker-compose.yml ]]; then
  ok "docker-compose.yml موجود"
  if CFG_ERR=$(docker compose config -q 2>&1); then
    ok "compose config صحيح (المتغيرات كلها قابلة للاستبدال)"
  else
    bad "compose config فشل" "$(echo "$CFG_ERR" | head -2 | tr '\n' ' ')"
  fi

  # 🔴 البوابة الأمنية: قواعد البيانات يجب ألا تنشر أي منفذ
  if docker compose config 2>/dev/null \
     | awk '/^  (postgres|mysql|redis):/{s=1} /^  [a-z]/{if(!/^  (postgres|mysql|redis):/)s=0} s&&/published:/{print}' \
     | grep -q .; then
    bad "🔴 إحدى قواعد البيانات تنشر منفذًا على المضيف" "احذف قسم ports منها — تُوصل عبر شبكة data فقط"
  else
    ok "قواعد البيانات لا تنشر أي منفذ (معزولة)"
  fi
else
  bad "docker-compose.yml غير موجود" "هل أنت في مجلد infra/ الصحيح؟"
fi

for f in caddy/Caddyfile postgres/init/00-databases.sh sql/01-schema.sql \
         sql/02-triggers.sql sql/03-views.sql backup/backup.sh; do
  [[ -f "$f" ]] && ok "$f موجود" || bad "$f مفقود"
done

# ==============================================================================
sect "6/8 · المنافذ المحلية"
# ==============================================================================
port_busy() {
  if command -v ss >/dev/null 2>&1; then ss -ltn "sport = :$1" 2>/dev/null | grep -q LISTEN
  elif command -v netstat >/dev/null 2>&1; then netstat -ltn 2>/dev/null | grep -q ":$1 "
  else return 1; fi
}
for p in 80 443; do
  if port_busy "$p"; then
    bad "المنفذ ${p} مشغول" "أوقف الخدمة التي تستخدمه (nginx/apache؟): sudo ss -ltnp sport = :${p}"
  else
    ok "المنفذ ${p} حر"
  fi
done

# ==============================================================================
sect "7/8 · الشبكة والنطاقات"
# ==============================================================================
if (( QUICK )); then
  warn "تم تخطّي فحوص الشبكة (--quick)"
else
  if curl -fsS -m 10 -o /dev/null https://registry-1.docker.io/v2/ 2>/dev/null \
     || curl -fsS -m 10 -o /dev/null https://hub.docker.com 2>/dev/null; then
    ok "الوصول لسجل Docker يعمل"
  else
    warn "لا يمكن الوصول لسجل Docker" "سحب الصور سيفشل — تحقّق من DNS/الوكيل"
  fi

  # 🔴 DNS لازم يشير للسيرفر ده قبل الإقلاع، وإلا Caddy بيحرق محاولات ACME
  MY_IP=$(curl -fsS -m 10 https://api.ipify.org 2>/dev/null || echo '')
  if [[ -n "$MY_IP" ]]; then
    ok "العنوان العام: ${MY_IP}"
    if [[ -f .env ]] && command -v getent >/dev/null 2>&1; then
      while IFS='=' read -r _ domain; do
        [[ -z "$domain" || "$domain" == *yourcompany.com ]] && continue
        RESOLVED=$(getent ahostsv4 "$domain" 2>/dev/null | awk 'NR==1{print $1}')
        if [[ -z "$RESOLVED" ]]; then
          bad "DNS للنطاق ${domain} غير موجود" "أضف سجل A → ${MY_IP} قبل الإقلاع"
        elif [[ "$RESOLVED" == "$MY_IP" ]]; then
          ok "DNS: ${domain} → ${MY_IP}"
        else
          bad "DNS: ${domain} → ${RESOLVED} (ليس ${MY_IP})" \
              "Caddy سيفشل في إصدار الشهادة ويستهلك حدود Let's Encrypt"
        fi
      done < <(grep -E '^(MIXPOST_DOMAIN|VAULTWARDEN_DOMAIN|N8N_WEBHOOK_DOMAIN)=' .env)
    fi
  else
    warn "تعذّر تحديد العنوان العام" "تخطّي فحص DNS"
  fi
fi

# ==============================================================================
sect "8/8 · جاهزية الـ VPN (المسارات الإدارية)"
# ==============================================================================
if command -v wg >/dev/null 2>&1; then
  if wg show 2>/dev/null | grep -q 'interface'; then
    ok "WireGuard يعمل — واجهة نشطة"
  else
    warn "WireGuard مثبّت لكن لا واجهة نشطة" "شغّل: sudo ./scripts/wireguard-setup.sh"
  fi
else
  warn "WireGuard غير مثبّت" "الواجهات الإدارية ستكون على 127.0.0.1 وغير قابلة للوصول. شغّل wireguard-setup.sh"
fi

if [[ -f .env ]]; then
  CIDR=$(grep -E '^ADMIN_ALLOWED_CIDR=' .env | cut -d= -f2)
  if [[ "$CIDR" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]]; then
    if [[ "$CIDR" == "0.0.0.0/0" ]]; then
      bad "🔴 ADMIN_ALLOWED_CIDR = 0.0.0.0/0" "هذا يفتح لوحات الإدارة للإنترنت كله"
    else
      ok "ADMIN_ALLOWED_CIDR = ${CIDR}"
    fi
  else
    bad "ADMIN_ALLOWED_CIDR بصيغة غير صحيحة: '${CIDR}'" "مثال: 10.8.0.0/24"
  fi
fi

# ==============================================================================
#  التقرير
# ==============================================================================
printf '\n%s══════════════════════════════════════════════════════════════%s\n' "$B" "$N"
printf '  نجح: %s%d%s   ·   تحذير: %s%d%s   ·   فشل: %s%d%s\n' \
       "$G" "$PASS" "$N" "$Y" "$WARN" "$N" "$R" "$FAIL" "$N"
printf '%s══════════════════════════════════════════════════════════════%s\n' "$B" "$N"

if (( WARN > 0 )); then
  printf '\n%sتحذيرات (لا تمنع الإقلاع، لكن اقرأها):%s\n' "$Y" "$N"
  for w in "${WARNINGS[@]}"; do printf '  ⚠️  %s\n' "$w"; done
fi

if (( FAIL > 0 )); then
  printf '\n%sأخطاء تمنع الإقلاع:%s\n' "$R" "$N"
  for f in "${FAILURES[@]}"; do printf '  ❌ %s\n' "$f"; done
  printf '\n%s🔴 PREFLIGHT FAILED — لا تشغّل docker compose up%s\n\n' "$R" "$N"
  exit 1
fi

cat <<EOF

${G}✅ PREFLIGHT PASSED${N}

الخطوة التالية:
  docker compose up -d
  docker compose ps                      # انتظر حتى تصبح كلها healthy
  docker compose logs -f caddy           # راقب إصدار الشهادات

ثم حمّل مخطط الحوكمة:
  docker compose exec -T postgres psql -U "\$PG_USER" -d "\$PG_DB" \\
    -v ON_ERROR_STOP=1 -f /opt/sql/01-schema.sql \\
    -f /opt/sql/02-triggers.sql -f /opt/sql/03-views.sql

المرجع: docs/20 §4.1
EOF
exit 0
