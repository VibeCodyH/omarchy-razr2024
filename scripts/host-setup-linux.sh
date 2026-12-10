#!/usr/bin/env bash
# Permanent Linux host plug-and-play USB-C NCM + NAT setup for Omarchy Razr 2024
# Usage: sudo ./scripts/host-setup-linux.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run with sudo: sudo $0" >&2
  exit 1
fi

cat > /usr/local/bin/omarchy-razr-net-up <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
IFACE="${1:-}"
[ -n "$IFACE" ] || exit 0
sleep 0.5
ip addr replace 172.16.42.2/24 dev "$IFACE"
ip link set "$IFACE" up
sysctl -w net.ipv4.ip_forward=1 >/dev/null 2>&1 || true

WAN_IF=$(ip route show default 2>/dev/null | awk '{print $5; exit}')
if [ -n "${WAN_IF:-}" ] && [ "$WAN_IF" != "$IFACE" ] && command -v iptables >/dev/null 2>&1; then
  iptables -t nat -C POSTROUTING -s 172.16.42.0/24 -o "$WAN_IF" -j MASQUERADE 2>/dev/null || \
    iptables -t nat -A POSTROUTING -s 172.16.42.0/24 -o "$WAN_IF" -j MASQUERADE
  iptables -C FORWARD -i "$IFACE" -o "$WAN_IF" -j ACCEPT 2>/dev/null || \
    iptables -I FORWARD 1 -i "$IFACE" -o "$WAN_IF" -j ACCEPT
  iptables -C FORWARD -i "$WAN_IF" -o "$IFACE" -m state --state RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || \
    iptables -I FORWARD 1 -i "$WAN_IF" -o "$IFACE" -m state --state RELATED,ESTABLISHED -j ACCEPT
fi
EOF
chmod 755 /usr/local/bin/omarchy-razr-net-up

cat > /etc/udev/rules.d/99-omarchy-razr.rules <<'EOF'
# Motorola Razr 2024 bare-metal Omarchy USB-C CDC-NCM gadget:
# Keep NetworkManager hands-off and auto-configure 172.16.42.2/24 + NAT on any USB port.
SUBSYSTEM=="net", ACTION=="add", ATTRS{idVendor}=="1d6b", ATTRS{idProduct}=="0104", ENV{ID_MODEL}=="Motorola_Razr_2024_Bare-Metal_Linux", ENV{NM_UNMANAGED}="1", RUN+="/usr/bin/systemd-run --no-block /usr/local/bin/omarchy-razr-net-up %k"
EOF

udevadm control --reload-rules
udevadm trigger --subsystem-match=net --attr-match=idVendor=1d6b --attr-match=idProduct=0104 || true
echo "Installed /usr/local/bin/omarchy-razr-net-up and /etc/udev/rules.d/99-omarchy-razr.rules"
