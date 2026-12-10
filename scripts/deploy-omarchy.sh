#!/usr/bin/env bash
# Deploy Arch Linux ARM + Omarchy 4.0 onto a booted bare-metal Motorola Razr 2024 (172.16.42.1).
# Prerequisites on host:
#   - ArchLinuxARM-aarch64-latest.tar.gz in $WORK_DIR (or pass path as $1)
#   - basecamp/omarchy assets tarball in $WORK_DIR/omarchy-assets.tar.gz (or pass as $2)
#   - USB-C NCM interface configured as 172.16.42.2/24 with NAT forwarding to internet
set -euo pipefail

RAZR_IP="${RAZR_IP:-172.16.42.1}"
ARCH_TAR="${1:-./ArchLinuxARM-aarch64-latest.tar.gz}"
OMARCHY_TAR="${2:-./omarchy-assets.tar.gz}"

[ -f "$ARCH_TAR" ] || { echo "Missing $ARCH_TAR"; exit 1; }
[ -f "$OMARCHY_TAR" ] || { echo "Missing $OMARCHY_TAR"; exit 1; }

echo "[1/4] Mounting 4GB tmpfs and streaming Arch Linux ARM to $RAZR_IP..."
nc -w 5 "$RAZR_IP" 4444 <<'EOF'
mkdir -p /mnt/arch /dev/dri
[ -c /dev/dri/card0 ] || /omarchy/bin/mknod -m 666 /dev/dri/card0 c 226 0
mountpoint -q /mnt/arch || mount -t tmpfs -o size=4096M tmpfs /mnt/arch
( /omarchy/bin/nc -l -p 4445 | /omarchy/bin/tar -xzf - -C /mnt/arch ) >/tmp/tar1.log 2>&1 &
sleep 0.3
EOF
nc -w 60 "$RAZR_IP" 4445 < "$ARCH_TAR"
sleep 1

echo "[2/4] Streaming Omarchy 4.0 themes & assets..."
nc -w 5 "$RAZR_IP" 4444 <<'EOF'
mkdir -p /mnt/arch/opt/omarchy
( /omarchy/bin/nc -l -p 4446 | /omarchy/bin/tar -xzf - -C /mnt/arch/opt/omarchy ) >/tmp/tar2.log 2>&1 &
sleep 0.3
EOF
nc -w 30 "$RAZR_IP" 4446 < "$OMARCHY_TAR"
sleep 1

echo "[3/4] Installing Wayland (Sway 1.12, Waybar, Foot, btop, fastfetch, JetBrainsMono Nerd Font)..."
nc "$RAZR_IP" 4444 <<'EOF'
export PATH=/omarchy/bin:/sbin:/usr/bin:/bin
mount -t proc proc /mnt/arch/proc 2>/dev/null || true
mount -t sysfs sysfs /mnt/arch/sys 2>/dev/null || true
mount --bind /dev /mnt/arch/dev 2>/dev/null || true
mkdir -p /mnt/arch/dev/pts /mnt/arch/dev/shm /mnt/arch/run/user/0
mount -t devpts devpts /mnt/arch/dev/pts 2>/dev/null || true
mount -t tmpfs tmpfs /mnt/arch/dev/shm 2>/dev/null || true
chmod 700 /mnt/arch/run/user/0
rm -f /mnt/arch/etc/resolv.conf
printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > /mnt/arch/etc/resolv.conf
sed -i "s/^CheckSpace/#CheckSpace/" /mnt/arch/etc/pacman.conf
grep -q "^DisableSandbox" /mnt/arch/etc/pacman.conf || sed -i "/^\[options\]/a DisableSandbox" /mnt/arch/etc/pacman.conf
sed -i "s/^SigLevel.*/SigLevel = Never/" /mnt/arch/etc/pacman.conf
chroot /mnt/arch /bin/bash -c '
  pacman -Sy --noconfirm --needed --overwrite "/usr/lib/libcrypto.so.3,/usr/lib/libssl.so.3" \
    expat sway waybar foot swaybg grim btop fastfetch ttf-jetbrains-mono-nerd mesa python jq libdrm dbus procps-ng
'
EOF

echo "[4/4] Launching bare-metal dual-OLED Sway session (single-shot to preserve LK cover-panel init)..."
nc -w 15 "$RAZR_IP" 4444 <<'EOF'
chroot /mnt/arch /bin/bash -s <<'CHROOT'
set -e
export HOME=/root USER=root XDG_RUNTIME_DIR=/run/user/0
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LANG=C.UTF-8 LC_ALL=C.UTF-8

mkdir -p /root/.config/sway /root/.config/waybar /root/.config/foot

cat > /root/.config/sway/config <<'SEOF'
set $mod Mod4
set $term foot
font pango:JetBrainsMono Nerd Font 12
default_border pixel 2
default_floating_border pixel 2
gaps inner 10
gaps outer 14
smart_borders off

output DSI-1 enable scale 1 pos 0 0
output DSI-2 enable mode 1056x1066@60.109Hz scale 1 transform 180 pos 1080 0

workspace 1 output DSI-1
workspace 2 output DSI-2

include /root/.config/sway/theme.conf
exec_always sh -c 'pkill -x waybar 2>/dev/null; sleep 0.2; HOME=/root PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 LC_ALL=C.UTF-8 waybar &'
SEOF

export LIBSEAT_BACKEND=noop
export WLR_BACKENDS=drm
export WLR_DRM_DEVICES=/dev/dri/card0
export WLR_RENDERER=pixman
export WLR_NO_HARDWARE_CURSORS=1
export WLR_DRM_NO_MODIFIERS=1
nohup dbus-run-session -- sway --unsupported-gpu -c /root/.config/sway/config >/tmp/baremetal-sway.log 2>&1 </dev/null &
sleep 3
ps -ef | grep -iE 'sway|waybar' | grep -v grep
CHROOT

echo 0 > /sys/class/leds/lcd-backlight/brightness 2>/dev/null || true
echo 0 > /sys/class/leds/lcd-backlight1/brightness 2>/dev/null || true
sleep 0.2
echo 12000 > /sys/class/leds/lcd-backlight/brightness 2>/dev/null || true
echo 12000 > /sys/class/leds/lcd-backlight1/brightness 2>/dev/null || true
EOF
echo "Done! Bare-metal Omarchy 4.0 is live on both Razr 2024 OLED displays."
