#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${VPN_USER:-}" || -z "${VPN_PASS:-}" ]]; then
  echo "VPN_USER and VPN_PASS must be set" >&2
  exit 1
fi

auth_file="${VPN_AUTH_FILE:-/tmp/openvpn/auth.txt}"
log_file="${VPN_LOG_FILE:-/tmp/openvpn/openvpn.log}"
config_file="${VPN_CONFIG:-/etc/openvpn/sg-free-19.protonvpn.udp.ovpn}"

install -m 700 -d "$(dirname "$auth_file")" "$(dirname "$log_file")"
printf "%s\n%s\n" "$VPN_USER" "$VPN_PASS" > "$auth_file"
chmod 600 "$auth_file"

if ps -eo comm= | grep -qx openvpn; then
  echo "OpenVPN is already running"
  exit 0
fi

/usr/sbin/openvpn \
  --config "$config_file" \
  --auth-user-pass "$auth_file" \
  --auth-nocache \
  --daemon \
  --log "$log_file"

wait_seconds="${VPN_WAIT_SECONDS:-40}"
for _ in $(seq 1 "$wait_seconds"); do
  if ip route show | grep -q "0.0.0.0/1 .* tun0"; then
    echo "OpenVPN connected; log: $log_file"
    # Allow port 9119 (dashboard) to reply via eth0, bypassing the VPN.
    # Without this, response packets for incoming Docker connections get
    # routed through the VPN tunnel and the connection is reset.
    _GW=$(ip route | awk '/default via.*eth0/{print $3; exit}')
    if [[ -n "$_GW" ]]; then
      ip route replace default via "$_GW" dev eth0 table 100 2>/dev/null || \
        ip route add    default via "$_GW" dev eth0 table 100 2>/dev/null || true
      /usr/sbin/iptables -t mangle -C OUTPUT -p tcp --sport 9119 -j MARK --set-mark 1 2>/dev/null || \
        /usr/sbin/iptables -t mangle -A OUTPUT -p tcp --sport 9119 -j MARK --set-mark 1
      ip rule show | grep -q 'fwmark 0x1 lookup 100' || \
        ip rule add fwmark 1 table 100
      echo "Dashboard routing bypass applied (table 100 via $_GW)"
    fi
    exit 0
  fi

  if ! ps -eo comm= | grep -qx openvpn; then
    echo "OpenVPN exited before the tunnel came up" >&2
    tail -80 "$log_file" >&2 || true
    exit 1
  fi

  sleep 1
done

echo "OpenVPN did not connect within ${wait_seconds}s" >&2
tail -80 "$log_file" >&2 || true
exit 1
