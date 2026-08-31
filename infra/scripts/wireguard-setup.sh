#!/usr/bin/env bash
# ==============================================================================
#  wireguard-setup.sh — شبكة الإدارة الخاصة (Admin VPN)
# ==============================================================================
#  الغرض: الطريق الوحيد للوصول للوحات الإدارة (NocoDB / n8n / Metabase / Kuma).
#  الخدمات دي مربوطة في docker-compose.yml على 127.0.0.1 حصرًا، يعني:
#     - غير موجودة على الإنترنت إطلاقًا (مش محجوبة — غير موجودة)
#     - وغير قابلة للوصول حتى من الشبكة المحلية للمضيف
#  السكربت ده بيبني القناة الوحيدة اللي بتوصلها.
#
#  🔴 المسألة التقنية اللي بيحلّها السكربت (وأغلب الأدلة على الإنترنت بتغفلها):
#     تشغيل WireGuard لوحده **لا يكفي**. لمّا العميل على 10.8.0.2 يطلب
#     http://10.8.0.1:3000، الحزمة توصل المضيف لكن Metabase سامع على
#     127.0.0.1:3000 — مش على 10.8.0.1. النتيجة: Connection refused.
#     الحل المُطبَّق هنا: DNAT من واجهة wg0 إلى 127.0.0.1 مع تمكين
#     net.ipv4.conf.wg0.route_localnet=1 (لأن لينكس افتراضيًا يرفض توجيه
#     أي حزمة قادمة من الخارج نحو 127/8 — وهي حماية سليمة نفتحها على
#     واجهة واحدة فقط، لا على النظام كله).
#     القواعد دي داخل PostUp/PostDown في wg0.conf، يعني عمرها = عمر الواجهة:
#     توقف الـ VPN → تُمسح القواعد تلقائيًا. مفيش قواعد يتيمة.
#
#  الاستخدام:
#     sudo ./scripts/wireguard-setup.sh                    # تجهيز الخادم (idempotent)
#     sudo ./scripts/wireguard-setup.sh --add-client ahmed  # إضافة موظّف
#     sudo ./scripts/wireguard-setup.sh --revoke ahmed      # سحب الوصول (خروج موظّف)
#     sudo ./scripts/wireguard-setup.sh --list              # من عنده وصول
#     sudo ./scripts/wireguard-setup.sh --status            # آخر اتصال لكل عميل
#     sudo ./scripts/wireguard-setup.sh --verify            # تشخيص كامل
#          ./scripts/wireguard-setup.sh --dry-run           # عرض بلا تنفيذ (بلا root)
#          ./scripts/wireguard-setup.sh --self-test         # اختبار منطق السكربت
#
#  الخروج: 0 = نجاح · 1 = فشل · 2 = استخدام خاطئ
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# ---- إعدادات قابلة للتخصيص (تُقرأ من .env إن وُجدت) --------------------------
WG_DIR="${WG_DIR:-/etc/wireguard}"
WG_IFACE="${WG_IFACE:-wg0}"
WG_PORT="${WG_PORT:-51820}"
WG_SUBNET="${WG_SUBNET:-10.8.0.0/24}"
WG_SERVER_IP="${WG_SERVER_IP:-10.8.0.1}"
WG_CLIENT_DNS="${WG_CLIENT_DNS:-}"          # فارغ = لا نفرض DNS على العميل
WG_KEEPALIVE="${WG_KEEPALIVE:-25}"

# المنافذ الإدارية المربوطة على 127.0.0.1 في docker-compose.yml
# (nocodb 8080 · n8n 5678 · metabase 3000 · uptime-kuma 3001)
ADMIN_PORTS="${ADMIN_PORTS:-8080 5678 3000 3001}"

CLIENT_DIR="${WG_DIR}/clients"
SERVER_CONF="${WG_DIR}/${WG_IFACE}.conf"

# ---- عرض ---------------------------------------------------------------------
if [[ -t 1 ]]; then
  R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; B=$'\e[1m'; N=$'\e[0m'
else
  R=''; G=''; Y=''; C=''; B=''; N=''
fi
ok()   { printf '  %s✅%s %s\n' "$G" "$N" "$1"; }
bad()  { printf '  %s❌%s %s\n' "$R" "$N" "$1" >&2; }
warn() { printf '  %s⚠️ %s %s\n' "$Y" "$N" "$1"; }
info() { printf '  %s•%s  %s\n' "$C" "$N" "$1"; }
sect() { printf '\n%s── %s%s\n' "$B" "$1" "$N"; }
die()  { bad "$1"; exit "${2:-1}"; }

DRY_RUN=0
run() {
  if (( DRY_RUN )); then
    printf '  %s[dry-run]%s %s\n' "$Y" "$N" "$*"
    return 0
  fi
  "$@"
}

need_root() {
  (( DRY_RUN )) && return 0
  [[ "$(id -u)" -eq 0 ]] || die "لازم root — شغّل: sudo $0 $*"
}

# ==============================================================================
#  دوال مساعدة نقية (قابلة للاختبار بلا root ولا wireguard)
# ==============================================================================

# تحقّق اسم عميل: حروف/أرقام/شرطة/سفلية فقط، 2..32
# السبب: الاسم يُستخدم كاسم ملف وكمُعرّف في السجل — أي مسافة أو '/' يفتح
# باب path traversal ويكسر التحليل النصي في --list.
valid_client_name() {
  [[ "${1:-}" =~ ^[a-zA-Z0-9_-]{2,32}$ ]]
}

# بادئة الشبكة من WG_SUBNET: 10.8.0.0/24 → 10.8.0
subnet_prefix() {
  local base="${WG_SUBNET%%/*}"
  printf '%s' "${base%.*}"
}

# استخراج كل عناوين العملاء المستخدمة من ملف الخادم
# ملاحظة: نقرأ من SERVER_CONF لا من ملفات العملاء — الخادم هو مصدر الحقيقة،
# وملف عميل محذوف يدويًا لا يجب أن يعيد تخصيص عنوان لسه مُستخدَم في wg0.
used_octets() {
  local conf="${1:-$SERVER_CONF}"
  [[ -f "$conf" ]] || return 0
  grep -oE '^[[:space:]]*AllowedIPs[[:space:]]*=[[:space:]]*[0-9.]+' "$conf" 2>/dev/null \
    | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' \
    | awk -F. '{print $4}'
}

# أول octet حر في المدى 2..254
next_free_octet() {
  local conf="${1:-$SERVER_CONF}"
  local -A taken=()
  local o
  while read -r o; do
    [[ -n "$o" ]] && taken["$o"]=1
  done < <(used_octets "$conf")
  # 1 محجوز للخادم دائمًا
  taken["${WG_SERVER_IP##*.}"]=1
  for o in $(seq 2 254); do
    [[ -z "${taken[$o]:-}" ]] && { printf '%s' "$o"; return 0; }
  done
  return 1
}

# بناء سطور PostUp/PostDown لـ DNAT الإدارة
# $1 = up|down
admin_nat_rules() {
  local mode="$1" port line=""
  if [[ "$mode" == "up" ]]; then
    # route_localnet لازم يُضبط بعد وجود الواجهة — لذلك هو داخل PostUp
    line="sysctl -q -w net.ipv4.conf.${WG_IFACE}.route_localnet=1"
    for port in $ADMIN_PORTS; do
      line+="; iptables -t nat -A PREROUTING -i ${WG_IFACE} -p tcp --dport ${port} -j DNAT --to-destination 127.0.0.1:${port}"
    done
    for port in $ADMIN_PORTS; do
      line+="; iptables -A INPUT -i ${WG_IFACE} -p tcp --dport ${port} -d 127.0.0.1 -j ACCEPT"
    done
  else
    for port in $ADMIN_PORTS; do
      line+="iptables -t nat -D PREROUTING -i ${WG_IFACE} -p tcp --dport ${port} -j DNAT --to-destination 127.0.0.1:${port} 2>/dev/null || true; "
    done
    for port in $ADMIN_PORTS; do
      line+="iptables -D INPUT -i ${WG_IFACE} -p tcp --dport ${port} -d 127.0.0.1 -j ACCEPT 2>/dev/null || true; "
    done
    line+="sysctl -q -w net.ipv4.conf.${WG_IFACE}.route_localnet=0 2>/dev/null || true"
  fi
  printf '%s' "$line"
}

# ==============================================================================
#  1. تجهيز الخادم
# ==============================================================================
cmd_setup() {
  need_root
  sect "1/6 · المتطلبات"

  local os_id=""
  [[ -r /etc/os-release ]] && os_id="$(. /etc/os-release && printf '%s' "${ID:-}")"
  info "التوزيعة: ${os_id:-غير معروفة}"

  if ! command -v wg >/dev/null 2>&1; then
    warn "wireguard-tools غير مثبّت — جاري التثبيت"
    case "$os_id" in
      ubuntu|debian)
        run apt-get update -qq
        run apt-get install -y -qq wireguard wireguard-tools iptables qrencode ;;
      almalinux|rocky|rhel|centos)
        run dnf install -y -q epel-release
        run dnf install -y -q wireguard-tools iptables qrencode ;;
      fedora)
        run dnf install -y -q wireguard-tools iptables qrencode ;;
      *)
        die "توزيعة غير مدعومة تلقائيًا — ثبّت wireguard-tools و qrencode يدويًا ثم أعد التشغيل" ;;
    esac
  fi
  command -v wg >/dev/null 2>&1 && ok "wg $(wg --version 2>/dev/null | awk '{print $2}')"

  if command -v qrencode >/dev/null 2>&1; then
    ok "qrencode موجود (QR للموبايل)"
  else
    warn "qrencode غير موجود — الإضافة للموبايل ستكون بنسخ الملف يدويًا"
  fi

  # وحدة الكيرنل: في 5.6+ مدمجة. لو مش محمّلة، جرّب التحميل.
  if (( ! DRY_RUN )); then
    if ! lsmod 2>/dev/null | grep -q '^wireguard'; then
      modprobe wireguard 2>/dev/null \
        && ok "وحدة كيرنل wireguard محمّلة" \
        || warn "modprobe wireguard فشل — لو الكيرنل ≥ 5.6 فهي مدمجة، تحقق بـ --verify"
    else
      ok "وحدة كيرنل wireguard محمّلة"
    fi
  fi

  # ---------------------------------------------------------------------------
  sect "2/6 · مفاتيح الخادم"
  run install -d -m 700 "$WG_DIR"
  run install -d -m 700 "$CLIENT_DIR"

  if [[ -f "${WG_DIR}/server.key" ]]; then
    ok "مفتاح الخادم موجود — لن يُستبدل"
    # 🔴 إعادة توليد مفتاح الخادم = إبطال كل تكوينات العملاء فورًا. لا نفعلها ضمنيًا.
  else
    if (( DRY_RUN )); then
      info "[dry-run] توليد server.key / server.pub"
    else
      umask 077
      wg genkey | tee "${WG_DIR}/server.key" | wg pubkey > "${WG_DIR}/server.pub"
      chmod 600 "${WG_DIR}/server.key"
      chmod 644 "${WG_DIR}/server.pub"
      ok "مفتاح خادم جديد تم توليده"
    fi
  fi

  # ---------------------------------------------------------------------------
  sect "3/6 · معاملات النواة"
  # ip_forward مطلوب لأن DNAT إلى 127.0.0.1 يمرّ بمسار التوجيه
  if (( DRY_RUN )); then
    info "[dry-run] كتابة /etc/sysctl.d/99-wireguard.conf"
  else
    cat > /etc/sysctl.d/99-wireguard.conf <<EOF
# WireGuard admin VPN — تُدار بواسطة wireguard-setup.sh
net.ipv4.ip_forward = 1
EOF
    sysctl -q --system 2>/dev/null || sysctl -q -p /etc/sysctl.d/99-wireguard.conf
    ok "net.ipv4.ip_forward = $(sysctl -n net.ipv4.ip_forward)"
    # 🔴 route_localnet **لا** يُضبط هنا عالميًا. يُضبط على wg0 فقط داخل PostUp.
    info "route_localnet سيُفعّل على ${WG_IFACE} فقط عند الإقلاع (لا على النظام)"
  fi

  # ---------------------------------------------------------------------------
  sect "4/6 · تكوين الخادم"
  if [[ -f "$SERVER_CONF" ]]; then
    ok "${SERVER_CONF} موجود — الحفاظ على العملاء الحاليين"
    local n
    n=$(grep -c '^\[Peer\]' "$SERVER_CONF" 2>/dev/null || true)
    info "عدد العملاء المسجّلين: ${n:-0}"
    # نُحدّث فقط سطور PostUp/PostDown لو المنافذ اتغيّرت
    _sync_nat_rules
  else
    _write_server_conf
  fi

  # ---------------------------------------------------------------------------
  sect "5/6 · الجدار الناري"
  _open_wg_port

  # ---------------------------------------------------------------------------
  sect "6/6 · تشغيل الخدمة"
  if (( DRY_RUN )); then
    info "[dry-run] systemctl enable --now wg-quick@${WG_IFACE}"
  else
    systemctl enable "wg-quick@${WG_IFACE}" >/dev/null 2>&1 || true
    if systemctl is-active --quiet "wg-quick@${WG_IFACE}"; then
      # syncconf يطبّق التغييرات بلا قطع الأنفاق القائمة (خلافًا لـ restart)
      wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE") 2>/dev/null \
        && ok "التكوين طُبّق بلا قطع الاتصالات (syncconf)" \
        || { systemctl restart "wg-quick@${WG_IFACE}"; ok "الخدمة أُعيد تشغيلها"; }
    else
      systemctl start "wg-quick@${WG_IFACE}" \
        && ok "الخدمة تعمل" \
        || die "فشل تشغيل wg-quick@${WG_IFACE} — راجع: journalctl -u wg-quick@${WG_IFACE} -n 50"
    fi
  fi

  printf '\n%s✅ الخادم جاهز.%s الخطوة التالية:\n' "$G" "$N"
  printf '   sudo %s --add-client <اسم-الموظّف>\n\n' "$0"
}

# كتابة ملف تكوين الخادم من الصفر
_write_server_conf() {
  local pub_iface priv
  pub_iface="$(ip route show default 2>/dev/null | awk '/default/{print $5; exit}')"
  pub_iface="${pub_iface:-eth0}"
  priv="$( (( DRY_RUN )) && printf '<SERVER_PRIVATE_KEY>' || cat "${WG_DIR}/server.key" )"

  local up down
  up="$(admin_nat_rules up)"
  down="$(admin_nat_rules down)"

  if (( DRY_RUN )); then
    info "[dry-run] كتابة ${SERVER_CONF} (الواجهة العامة: ${pub_iface})"
    printf '\n%s----- محتوى wg0.conf المُتوقّع -----%s\n' "$C" "$N"
  fi

  local content
  content=$(cat <<EOF
# ==============================================================================
#  ${WG_IFACE} — Admin VPN لمنصة حوكمة السوشيال ميديا
#  مُولَّد بواسطة wireguard-setup.sh — عدّل بحذر
#
#  🔴 لا تحرّر أقسام [Peer] يدويًا. استخدم:
#       --add-client <name>   /   --revoke <name>
# ==============================================================================
[Interface]
Address    = ${WG_SERVER_IP}/${WG_SUBNET##*/}
ListenPort = ${WG_PORT}
PrivateKey = ${priv}

# SaveConfig = false (افتراضي) — مقصود.
# لو true، أي 'wg set' يعيد كتابة الملف ويمحو التعليقات وأسماء العملاء.
# نحن نحتفظ بالأسماء كتعليقات '# client: NAME' وهي مصدر --list و --revoke.

# --- DNAT: يجعل لوحات الإدارة المربوطة على 127.0.0.1 قابلة للوصول عبر VPN فقط ---
PostUp   = ${up}
PostDown = ${down}

# ملاحظة: مفيش MASQUERADE إلى ${pub_iface} عن قصد.
# ده VPN إدارة (split tunnel) لا بوّابة إنترنت. العميل يوجّه ${WG_SUBNET} فقط.
# إضافة MASQUERADE تحوّل السيرفر لبروكسي خروج = مسؤولية قانونية وسطح هجوم بلا مقابل.
EOF
)

  if (( DRY_RUN )); then
    printf '%s\n' "$content"
    printf '%s-----------------------------------%s\n' "$C" "$N"
  else
    umask 077
    printf '%s\n' "$content" > "$SERVER_CONF"
    chmod 600 "$SERVER_CONF"
    ok "${SERVER_CONF} تم إنشاؤه (الواجهة العامة: ${pub_iface})"
  fi
}

# تحديث سطور PostUp/PostDown في ملف قائم بلا لمس أقسام [Peer]
_sync_nat_rules() {
  (( DRY_RUN )) && { info "[dry-run] مزامنة سطور PostUp/PostDown"; return 0; }
  [[ -f "$SERVER_CONF" ]] || return 0
  local up down tmp
  up="$(admin_nat_rules up)"
  down="$(admin_nat_rules down)"
  tmp="$(mktemp)"
  # نستخدم awk لا sed: النص فيه '/' و '&' بكثافة (مسارات وقواعد iptables)
  # و sed s/// هيفسّرها. awk بيتعامل مع القيمة كنص خام.
  awk -v up="PostUp   = ${up}" -v down="PostDown = ${down}" '
    /^PostUp[[:space:]]*=/   { print up;   next }
    /^PostDown[[:space:]]*=/ { print down; next }
    { print }
  ' "$SERVER_CONF" > "$tmp"
  if cmp -s "$tmp" "$SERVER_CONF"; then
    ok "قواعد DNAT مُطابقة للمنافذ الحالية (${ADMIN_PORTS// /، })"
    rm -f "$tmp"
  else
    cp -a "$SERVER_CONF" "${SERVER_CONF}.bak.$(date +%Y-%m-%d_%H%M%S)"
    cat "$tmp" > "$SERVER_CONF"
    rm -f "$tmp"
    chmod 600 "$SERVER_CONF"
    ok "قواعد DNAT حُدّثت (نسخة احتياطية محفوظة)"
  fi
}

# فتح منفذ WireGuard فقط — لا شيء غيره
_open_wg_port() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
    run ufw allow "${WG_PORT}/udp" comment 'WireGuard admin VPN'
    ok "UFW: ${WG_PORT}/udp مفتوح"
    # 🔴 UFW يمنع التوجيه افتراضيًا (DEFAULT_FORWARD_POLICY=DROP)
    if (( ! DRY_RUN )) && grep -q 'DEFAULT_FORWARD_POLICY="DROP"' /etc/default/ufw 2>/dev/null; then
      warn "UFW: DEFAULT_FORWARD_POLICY=DROP — قواعد DNAT قد تُحجب"
      info "الحل: sed -i 's/DEFAULT_FORWARD_POLICY=\"DROP\"/DEFAULT_FORWARD_POLICY=\"ACCEPT\"/' /etc/default/ufw && ufw reload"
    fi
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
    run firewall-cmd --permanent --add-port="${WG_PORT}/udp" >/dev/null
    run firewall-cmd --permanent --add-masquerade >/dev/null
    run firewall-cmd --reload >/dev/null
    ok "firewalld: ${WG_PORT}/udp مفتوح"
  else
    warn "لا UFW ولا firewalld نشط — تأكد أن ${WG_PORT}/udp مسموح في Security Group للمزوّد"
  fi
}

# ==============================================================================
#  2. إضافة عميل
# ==============================================================================
cmd_add_client() {
  local name="${1:-}"
  need_root
  valid_client_name "$name" \
    || die "اسم غير صالح: '${name}' — المسموح: حروف/أرقام/_/- بطول 2..32" 2
  [[ -f "$SERVER_CONF" ]] || die "شغّل السكربت بلا معاملات أولًا لتجهيز الخادم"

  if grep -q "^# client: ${name}\$" "$SERVER_CONF" 2>/dev/null; then
    die "العميل '${name}' موجود بالفعل — استخدم --revoke ${name} أولًا لو عايز تعيد إصداره"
  fi

  local octet ip prefix
  prefix="$(subnet_prefix)"
  octet="$(next_free_octet)" || die "الشبكة ${WG_SUBNET} ممتلئة (253 عميل)"
  ip="${prefix}.${octet}"

  sect "إضافة العميل: ${name} → ${ip}"

  # نقطة الاتصال العامة: نستنتجها لكن نطلب التأكيد لو الاستنتاج فشل
  local endpoint="${WG_ENDPOINT:-}"
  if [[ -z "$endpoint" ]]; then
    endpoint="$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || true)"
    [[ -z "$endpoint" ]] && endpoint="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')"
  fi
  [[ -n "$endpoint" ]] || die "تعذّر تحديد IP العام — أعد التشغيل مع: WG_ENDPOINT=1.2.3.4 $0 --add-client ${name}"

  if (( DRY_RUN )); then
    info "[dry-run] توليد مفاتيح ${name} وإضافة [Peer] وملف ${CLIENT_DIR}/${name}.conf"
    return 0
  fi

  umask 077
  local ckey cpub cpsk spub
  ckey="$(wg genkey)"
  cpub="$(printf '%s' "$ckey" | wg pubkey)"
  # PresharedKey: طبقة تناظرية إضافية. تكلفتها صفر وتقاوم فكّ التشفير المستقبلي
  # (harvest-now-decrypt-later) لأنها لا تعتمد على Curve25519.
  cpsk="$(wg genpsk)"
  spub="$(cat "${WG_DIR}/server.pub")"

  # --- تسجيل الـ Peer في تكوين الخادم -----------------------------------------
  cat >> "$SERVER_CONF" <<EOF

# client: ${name}
# added:  $(date -u +%Y-%m-%dT%H:%M:%SZ)
[Peer]
PublicKey    = ${cpub}
PresharedKey = ${cpsk}
AllowedIPs   = ${ip}/32
EOF
  chmod 600 "$SERVER_CONF"
  ok "الـ Peer أُضيف لتكوين الخادم"

  # --- ملف العميل -------------------------------------------------------------
  local cconf="${CLIENT_DIR}/${name}.conf"
  {
    printf '# %s — Admin VPN\n' "$name"
    printf '# 🔴 الملف ده سرّ. سلّمه عبر Vaultwarden (Send) لا واتساب ولا إيميل.\n'
    printf '[Interface]\n'
    printf 'PrivateKey = %s\n' "$ckey"
    printf 'Address    = %s/32\n' "$ip"
    [[ -n "$WG_CLIENT_DNS" ]] && printf 'DNS        = %s\n' "$WG_CLIENT_DNS"
    printf '\n[Peer]\n'
    printf 'PublicKey    = %s\n' "$spub"
    printf 'PresharedKey = %s\n' "$cpsk"
    printf 'Endpoint     = %s:%s\n' "$endpoint" "$WG_PORT"
    printf '# split tunnel: %s فقط يمرّ بالنفق. باقي إنترنت الموظّف لا يتأثر\n' "$WG_SUBNET"
    printf 'AllowedIPs   = %s\n' "$WG_SUBNET"
    printf 'PersistentKeepalive = %s\n' "$WG_KEEPALIVE"
  } > "$cconf"
  chmod 600 "$cconf"
  ok "ملف العميل: ${cconf}"

  # --- تطبيق فوري بلا قطع الآخرين ---------------------------------------------
  if systemctl is-active --quiet "wg-quick@${WG_IFACE}"; then
    wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE") \
      && ok "طُبّق فورًا (بلا قطع العملاء الآخرين)" \
      || warn "syncconf فشل — نفّذ: systemctl restart wg-quick@${WG_IFACE}"
  else
    warn "الخدمة غير نشطة — شغّلها: systemctl start wg-quick@${WG_IFACE}"
  fi

  # --- QR للموبايل -------------------------------------------------------------
  if command -v qrencode >/dev/null 2>&1; then
    printf '\n%s── امسح الكود من تطبيق WireGuard على الموبايل%s\n\n' "$B" "$N"
    qrencode -t ansiutf8 < "$cconf"
  fi

  cat <<EOF

${B}── التسليم للموظّف${N}
  1) ارفع ${cconf} كـ Vaultwarden Send بصلاحية "حذف بعد أول قراءة".
     ${R}لا${N} ترسله على واتساب/إيميل — الملف فيه المفتاح الخاص بلا تشفير.
  2) بعد ما يأكّد الاستلام، امسح النسخة من السيرفر:
       shred -u ${cconf}
     (السجل في ${SERVER_CONF} كافٍ لـ --list و --revoke — لا يحتاج المفتاح الخاص)
  3) سجّل المنح في القاعدة:

     INSERT INTO governance.access_grants
       (person_id, account_id, platform, access_level, granted_by, notes)
     SELECT p.id, NULL, 'other', 'admin', '<اسمك>',
            'Admin VPN — WireGuard peer ${ip}'
     FROM governance.people p WHERE p.email = '${name}@yourcompany.com';

  ${Y}🔴 التزام offboarding:${N} أول بند في إجراء خروج الموظّف لازم يكون
     sudo $0 --revoke ${name}

EOF
}

# ==============================================================================
#  3. سحب الوصول
# ==============================================================================
cmd_revoke() {
  local name="${1:-}"
  need_root
  valid_client_name "$name" || die "اسم غير صالح: '${name}'" 2
  [[ -f "$SERVER_CONF" ]] || die "لا يوجد تكوين خادم"

  grep -q "^# client: ${name}\$" "$SERVER_CONF" \
    || die "العميل '${name}' غير موجود — راجع: $0 --list"

  sect "سحب وصول: ${name}"

  if (( DRY_RUN )); then
    info "[dry-run] حذف كتلة [Peer] الخاصة بـ ${name} + إسقاط النفق"
    return 0
  fi

  # المفتاح العام مطلوب قبل الحذف — لإسقاط النفق الحالي فورًا
  local cpub
  cpub="$(awk -v n="# client: ${name}" '
    $0 == n            { found=1 }
    found && /^PublicKey/ { print $3; exit }
  ' "$SERVER_CONF")"

  cp -a "$SERVER_CONF" "${SERVER_CONF}.bak.$(date +%Y-%m-%d_%H%M%S)"

  # حذف الكتلة: من سطر "# client: NAME" حتى السطر الفارغ قبل الكتلة التالية
  local tmp; tmp="$(mktemp)"
  awk -v n="# client: ${name}" '
    $0 == n { skip=1; next }
    skip && /^\[Peer\]|^PublicKey|^PresharedKey|^AllowedIPs|^# added:/ { next }
    skip && /^[[:space:]]*$/ { skip=0; next }
    skip && /^# client:/ { skip=0 }
    { print }
  ' "$SERVER_CONF" > "$tmp"
  cat "$tmp" > "$SERVER_CONF"
  rm -f "$tmp"
  chmod 600 "$SERVER_CONF"
  ok "الـ Peer حُذف من التكوين"

  # 🔴 الحذف من الملف لا يقطع نفقًا قائمًا. wg set ... remove يقطعه فورًا.
  if [[ -n "$cpub" ]] && systemctl is-active --quiet "wg-quick@${WG_IFACE}"; then
    wg set "$WG_IFACE" peer "$cpub" remove 2>/dev/null \
      && ok "النفق الحالي قُطع فورًا" \
      || warn "لم يُقطع النفق — نفّذ: systemctl restart wg-quick@${WG_IFACE}"
  fi

  [[ -f "${CLIENT_DIR}/${name}.conf" ]] && { shred -u "${CLIENT_DIR}/${name}.conf" 2>/dev/null || rm -f "${CLIENT_DIR}/${name}.conf"; ok "ملف العميل مُحي بأمان"; }

  cat <<EOF

  ${Y}🔴 السحب ده تقني فقط.${N} أكمل الحوكمة:

    UPDATE governance.access_grants SET revoked_at = now(), revoked_by = '<اسمك>'
    WHERE notes LIKE 'Admin VPN — WireGuard%'
      AND person_id = (SELECT id FROM governance.people
                       WHERE email = '${name}@yourcompany.com');

  وراجع باقي بنود الخروج: SELECT * FROM governance.v_offboarding_open;

EOF
}

# ==============================================================================
#  4. قوائم وتشخيص
# ==============================================================================
cmd_list() {
  [[ -f "$SERVER_CONF" ]] || die "لا يوجد تكوين خادم على ${SERVER_CONF}"
  sect "العملاء المسجّلون"
  printf '  %-20s %-14s %-22s %s\n' "الاسم" "العنوان" "أُضيف" "ملف محلي؟"
  printf '  %s\n' "$(printf '─%.0s' {1..70})"
  awk -v cd="$CLIENT_DIR" '
    /^# client: / { name=$3; added=""; ip=""; next }
    /^# added:  /  { added=$3; next }
    /^AllowedIPs/  {
      ip=$3
      if (name != "") {
        cmd = "test -f " cd "/" name ".conf && echo نعم || echo لا"
        cmd | getline local_f; close(cmd)
        printf "  %-20s %-14s %-22s %s\n", name, ip, (added?added:"-"), local_f
        name=""
      }
    }
  ' "$SERVER_CONF"
  local n
  n=$(grep -c '^# client: ' "$SERVER_CONF" 2>/dev/null || true)
  printf '\n  الإجمالي: %s\n\n' "${n:-0}"
  printf '  %sملاحظة:%s "ملف محلي = نعم" يعني المفتاح الخاص لسه على السيرفر.\n' "$Y" "$N"
  printf '  بعد تسليمه للموظّف امسحه: shred -u %s/<name>.conf\n\n' "$CLIENT_DIR"
}

cmd_status() {
  need_root
  command -v wg >/dev/null 2>&1 || die "wg غير مثبّت"
  sect "حالة الاتصالات"
  if ! wg show "$WG_IFACE" >/dev/null 2>&1; then
    warn "الواجهة ${WG_IFACE} غير نشطة"
    return 0
  fi

  # ربط المفتاح العام بالاسم من التعليقات
  declare -A NAMES=()
  if [[ -f "$SERVER_CONF" ]]; then
    local cur=""
    while IFS= read -r line; do
      [[ "$line" =~ ^#\ client:\ (.+)$ ]] && cur="${BASH_REMATCH[1]}"
      [[ "$line" =~ ^PublicKey[[:space:]]*=[[:space:]]*(.+)$ ]] && { NAMES["${BASH_REMATCH[1]}"]="$cur"; cur=""; }
    done < "$SERVER_CONF"
  fi

  printf '  %-20s %-14s %-20s %s\n' "الاسم" "العنوان" "آخر اتصال" "نقل (تحميل/رفع)"
  printf '  %s\n' "$(printf '─%.0s' {1..76})"
  local pub ip handshake rx tx name ago
  while IFS=$'\t' read -r pub _psk _endpoint ips handshake rx tx _rest; do
    name="${NAMES[$pub]:-<غير مسجّل>}"
    ip="${ips%%,*}"
    if [[ "$handshake" == "0" ]]; then
      ago="أبدًا"
    else
      ago="$(( ( $(date +%s) - handshake ) / 60 )) دقيقة"
    fi
    printf '  %-20s %-14s %-20s %s / %s\n' "$name" "$ip" "$ago" \
      "$(numfmt --to=iec "${rx:-0}" 2>/dev/null || echo "${rx:-0}")" \
      "$(numfmt --to=iec "${tx:-0}" 2>/dev/null || echo "${tx:-0}")"
  done < <(wg show "$WG_IFACE" dump | tail -n +2)

  printf '\n  %s💡 عميل "آخر اتصال = أبدًا" بعد 14 يومًا = وصول غير مستخدَم.%s\n' "$Y" "$N"
  printf '     اسحبه. الصلاحية غير المستخدمة خطر بلا فائدة.\n\n'
}

cmd_verify() {
  need_root
  local fail=0
  sect "1/5 · الخدمة والواجهة"
  systemctl is-enabled --quiet "wg-quick@${WG_IFACE}" 2>/dev/null \
    && ok "الخدمة مُمكّنة عند الإقلاع" || { bad "الخدمة غير مُمكّنة"; fail=1; }
  systemctl is-active --quiet "wg-quick@${WG_IFACE}" 2>/dev/null \
    && ok "الخدمة نشطة" || { bad "الخدمة متوقّفة"; fail=1; }
  ip link show "$WG_IFACE" >/dev/null 2>&1 \
    && ok "الواجهة ${WG_IFACE} موجودة — $(ip -4 addr show "$WG_IFACE" 2>/dev/null | awk '/inet /{print $2}')" \
    || { bad "الواجهة ${WG_IFACE} غير موجودة"; fail=1; }

  sect "2/5 · معاملات النواة"
  [[ "$(sysctl -n net.ipv4.ip_forward 2>/dev/null)" == "1" ]] \
    && ok "ip_forward = 1" || { bad "ip_forward ≠ 1 — DNAT لن يعمل"; fail=1; }
  local rl
  rl="$(sysctl -n "net.ipv4.conf.${WG_IFACE}.route_localnet" 2>/dev/null || echo "?")"
  [[ "$rl" == "1" ]] \
    && ok "route_localnet(${WG_IFACE}) = 1" \
    || { bad "route_localnet(${WG_IFACE}) = ${rl} — الحزم نحو 127.0.0.1 ستُسقَط"; fail=1; }
  # التحقّق من عدم تفعيله عالميًا (يجب أن يبقى 0 على الواجهة العامة)
  local rl_all
  rl_all="$(sysctl -n net.ipv4.conf.all.route_localnet 2>/dev/null || echo "?")"
  [[ "$rl_all" == "0" ]] \
    && ok "route_localnet(all) = 0 — النطاق محصور في ${WG_IFACE} ✓" \
    || warn "route_localnet(all) = ${rl_all} — أوسع من اللازم أمنيًا"

  sect "3/5 · قواعد DNAT"
  local port
  for port in $ADMIN_PORTS; do
    if iptables -t nat -C PREROUTING -i "$WG_IFACE" -p tcp --dport "$port" \
         -j DNAT --to-destination "127.0.0.1:${port}" 2>/dev/null; then
      ok "DNAT ${WG_IFACE}:${port} → 127.0.0.1:${port}"
    else
      bad "قاعدة DNAT للمنفذ ${port} مفقودة"; fail=1
    fi
  done

  sect "4/5 · انعدام التعرّض العام"
  # الفحص الحاسم: هل أي لوحة إدارة مسموعة على عنوان غير 127.0.0.1؟
  local exposed=""
  if command -v ss >/dev/null 2>&1; then
    for port in $ADMIN_PORTS; do
      local listeners
      listeners="$(ss -Hltn "sport = :${port}" 2>/dev/null | awk '{print $4}')"
      [[ -z "$listeners" ]] && { warn "المنفذ ${port} لا أحد يسمعه — الخدمة متوقّفة؟"; continue; }
      if grep -qvE '^(127\.0\.0\.1|\[::1\]):' <<<"$listeners"; then
        bad "🔴 المنفذ ${port} مسموع على: ${listeners//$'\n'/ } — مكشوف!"
        exposed="yes"; fail=1
      else
        ok "المنفذ ${port} على 127.0.0.1 فقط"
      fi
    done
  else
    warn "ss غير متاح — تعذّر فحص التعرّض"
  fi
  [[ -z "$exposed" ]] && ok "لا لوحة إدارة واحدة مكشوفة للإنترنت"

  sect "5/5 · الوصول الفعلي عبر النفق"
  # نحاكي عميل VPN: نطلب من عنوان الخادم على wg0 لا من 127.0.0.1
  # (طلب 127.0.0.1 ينجح دائمًا ولا يثبت أن DNAT يعمل — فحص بلا قيمة)
  if ip link show "$WG_IFACE" >/dev/null 2>&1; then
    for port in $ADMIN_PORTS; do
      if curl -fsS -o /dev/null --max-time 4 "http://${WG_SERVER_IP}:${port}" 2>/dev/null \
         || curl -sS -o /dev/null --max-time 4 -w '%{http_code}' "http://${WG_SERVER_IP}:${port}" 2>/dev/null | grep -qE '^[2-4]'; then
        ok "http://${WG_SERVER_IP}:${port} يستجيب عبر ${WG_IFACE}"
      else
        warn "http://${WG_SERVER_IP}:${port} لا يستجيب (الخدمة متوقّفة أو DNAT معطّل)"
      fi
    done
  fi

  printf '\n'
  if (( fail )); then
    printf '%s❌ التشخيص فشل.%s صلّح ما فوق ثم أعد: sudo %s --verify\n\n' "$R" "$N" "$0"
    return 1
  fi
  printf '%s✅ كل الفحوص نجحت — شبكة الإدارة سليمة ومعزولة.%s\n\n' "$G" "$N"
}

# ==============================================================================
#  5. اختبار ذاتي (بلا root، بلا wireguard — يتحقّق من منطق السكربت)
# ==============================================================================
cmd_self_test() {
  local pass=0 f=0
  t_ok()  { printf '  %s✅%s %s\n' "$G" "$N" "$1"; pass=$((pass+1)); }
  t_bad() { printf '  %s❌%s %s\n' "$R" "$N" "$1"; f=$((f+1)); }

  sect "اختبار valid_client_name"
  local good bad_n
  for good in ahmed mona_h dev-01 a1 "$(printf 'x%.0s' {1..32})"; do
    valid_client_name "$good" && t_ok "قُبل: '${good}'" || t_bad "رُفض خطأً: '${good}'"
  done
  for bad_n in "" "a" "ahmed ali" "../etc/passwd" "a/b" "moh;rm" "$(printf 'x%.0s' {1..33})"; do
    valid_client_name "$bad_n" && t_bad "قُبل خطأً: '${bad_n}'" || t_ok "رُفض: '${bad_n:-<فارغ>}'"
  done

  sect "اختبار subnet_prefix"
  [[ "$(WG_SUBNET=10.8.0.0/24 subnet_prefix)" == "10.8.0" ]] \
    && t_ok "10.8.0.0/24 → 10.8.0" || t_bad "subnet_prefix خاطئ"

  sect "اختبار تخصيص العناوين"
  local fake; fake="$(mktemp)"
  cat > "$fake" <<'EOF'
[Interface]
Address = 10.8.0.1/24
# client: a
[Peer]
AllowedIPs   = 10.8.0.2/32
# client: b
[Peer]
AllowedIPs   = 10.8.0.3/32
# client: d
[Peer]
AllowedIPs   = 10.8.0.5/32
EOF
  local got
  got="$(next_free_octet "$fake")"
  [[ "$got" == "4" ]] \
    && t_ok "الفجوة استُخدمت: العنوان التالي .${got} (لا .6)" \
    || t_bad "توقّعنا 4 وحصلنا '${got}' — إعادة استخدام الفجوات معطّلة"

  local n_used
  n_used="$(used_octets "$fake" | tr '\n' ' ')"
  [[ "$n_used" == "2 3 5 " ]] \
    && t_ok "used_octets = ${n_used}" || t_bad "used_octets = '${n_used}'"

  sect "اختبار قواعد DNAT المُولَّدة"
  local up down
  up="$(ADMIN_PORTS='3000 5678' WG_IFACE=wg0 admin_nat_rules up)"
  down="$(ADMIN_PORTS='3000 5678' WG_IFACE=wg0 admin_nat_rules down)"
  grep -q 'route_localnet=1' <<<"$up" \
    && t_ok "PostUp يفعّل route_localnet" || t_bad "route_localnet مفقود من PostUp"
  [[ "$(grep -o 'DNAT' <<<"$up" | wc -l)" -eq 2 ]] \
    && t_ok "قاعدة DNAT لكل منفذ (2)" || t_bad "عدد قواعد DNAT غير صحيح"
  grep -q -- '-A PREROUTING' <<<"$up" && grep -q -- '-D PREROUTING' <<<"$down" \
    && t_ok "PostUp يضيف (-A) و PostDown يحذف (-D)" || t_bad "عدم تناظر A/D"
  grep -q 'route_localnet=0' <<<"$down" \
    && t_ok "PostDown يُرجع route_localnet=0" || t_bad "PostDown لا يُنظّف route_localnet"
  ! grep -q 'MASQUERADE' <<<"$up" \
    && t_ok "لا MASQUERADE — split tunnel كما هو مقصود" || t_bad "MASQUERADE موجود بلا داعٍ"

  sect "اختبار حذف كتلة Peer (منطق --revoke)"
  local out
  out="$(awk -v n="# client: b" '
    $0 == n { skip=1; next }
    skip && /^\[Peer\]|^PublicKey|^PresharedKey|^AllowedIPs|^# added:/ { next }
    skip && /^[[:space:]]*$/ { skip=0; next }
    skip && /^# client:/ { skip=0 }
    { print }
  ' "$fake")"
  ! grep -q 'client: b' <<<"$out" && ! grep -q '10.8.0.3' <<<"$out" \
    && t_ok "كتلة 'b' حُذفت بالكامل" || t_bad "بقايا من 'b' بعد الحذف"
  grep -q 'client: a' <<<"$out" && grep -q '10.8.0.2' <<<"$out" \
    && grep -q 'client: d' <<<"$out" && grep -q '10.8.0.5' <<<"$out" \
    && t_ok "العملاء الآخرون (a, d) لم يتأثروا" || t_bad "🔴 حذف 'b' أتلف عملاء آخرين"
  grep -q 'Address = 10.8.0.1/24' <<<"$out" \
    && t_ok "قسم [Interface] سليم" || t_bad "قسم [Interface] تضرّر"

  sect "اختبار _sync_nat_rules (awk لا sed)"
  # النص فيه '/' و '&' — sed كان هيكسر. نتأكد awk بيمرّ سليمًا.
  local fake2; fake2="$(mktemp)"
  printf '[Interface]\nPostUp   = OLD\nPostDown = OLD\n# client: a\n' > "$fake2"
  local newup; newup="$(ADMIN_PORTS='3000' WG_IFACE=wg0 admin_nat_rules up)"
  awk -v up="PostUp   = ${newup}" '/^PostUp[[:space:]]*=/{print up; next}{print}' "$fake2" > "${fake2}.o"
  grep -q '127.0.0.1:3000' "${fake2}.o" \
    && t_ok "قواعد فيها '/' و ':' كُتبت سليمة" || t_bad "awk أتلف القاعدة"
  grep -q '# client: a' "${fake2}.o" \
    && t_ok "التعليقات (مصدر --list) محفوظة" || t_bad "التعليقات فُقدت"

  rm -f "$fake" "$fake2" "${fake2}.o"

  printf '\n%s── نجح=%s فشل=%s%s\n\n' "$B" "$pass" "$f" "$N"
  (( f == 0 )) || return 1
}

# ==============================================================================
#  توجيه الأوامر
# ==============================================================================
usage() {
  sed -n '2,40p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

main() {
  local action="setup" arg=""
  while (( $# )); do
    case "$1" in
      --add-client)  action="add";    arg="${2:-}"; shift 2 || shift ;;
      --revoke)      action="revoke"; arg="${2:-}"; shift 2 || shift ;;
      --list)        action="list";   shift ;;
      --status)      action="status"; shift ;;
      --verify)      action="verify"; shift ;;
      --self-test)   action="selftest"; shift ;;
      --dry-run)     DRY_RUN=1; shift ;;
      -h|--help)     usage 0 ;;
      *)             bad "معامل غير معروف: $1"; usage 2 ;;
    esac
  done

  printf '%s\n' "════════════════════════════════════════════════════════════"
  printf '%s  WireGuard Admin VPN — %s%s\n' "$B" "$action" "$N"
  printf '%s\n' "════════════════════════════════════════════════════════════"

  case "$action" in
    setup)    cmd_setup ;;
    add)      cmd_add_client "$arg" ;;
    revoke)   cmd_revoke "$arg" ;;
    list)     cmd_list ;;
    status)   cmd_status ;;
    verify)   cmd_verify ;;
    selftest) cmd_self_test ;;
  esac
}

main "$@"
