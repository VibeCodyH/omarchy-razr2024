# Omarchy 4.0 on Motorola Razr 2024 (`aito` / `MT6878`) — Bare-Metal Linux Runner Box

**Zero Android.** PID 1 is Linux (`/init`), cold-booting standalone from a persistent **214 GiB `ext4` UFS rootfs (`userdata`)** directly into **Arch Linux ARM + OpenSSH + Wayland (Sway 1.12) + Waybar + Omarchy 4.0** (all 24 official themes) on `/dev/dri/card0` across **both OLED displays** of the Motorola Razr 2024 / Razr 50 (`XT2453`).

- **Flip closed:** 3.6" outer cover OLED (`DSI-2`) shows a live **Omarchy Runner** status dashboard (`omarchy-runner watch` — CPU/load, RAM, UFS storage, battery, SSH IP, active/recent offloaded ARM64 jobs) framed cleanly above the dual cameras.
- **Flip open:** 6.9" 120 Hz inner OLED (`DSI-1`) wakes automatically via the real magnetic Hall sensors (`GPIO4` + `GPIO30`) with `btop` + an interactive Omarchy terminal and full touch + button support.
- **Over USB-C:** Offload builds, scripts, and ARM64 compute jobs directly over SSH (`ssh root@172.16.42.1 omarchy-runner submit "..."`) with **zero PC streaming** and **zero Android**.

Inspired by ["Omarchy on Apple TV"](https://x.com/tcballard) — *can it run Omarchy?*

## Hardware Verified (`motorola,aito`)

| Component | Hardware | Bare-Metal Linux Status |
|---|---|---|
| **SoC** | MediaTek Dimensity 7300X (`MT6878`, 8-core ARM64) | Working (all 8 cores) |
| **RAM** | 8 GB LPDDR4X (~7.01 GiB usable) | Working |
| **Storage** | 256 GB Micron UFS (`sda`/`sdb`/`sdc`) | Working — persistent **214 GiB `ext4` rootfs** on `userdata` (`/dev/sdc93`), auto-mounted at cold boot |
| **Inner OLED (`DSI-1`)** | 6.9" CSOT NT37707 `1080x2640 @ 120.13 Hz` | Working — live Sway 1.12 + Waybar + `btop` |
| **Outer Cover OLED (`DSI-2`)** | 3.6" CSOT NT37705 `1056x1066 @ 60/90 Hz` (`CRTC 3`) | Working — 100% artifact-free live Sway 1.12 (`TDSHP1` PQ bypass) + live `omarchy-runner watch` dashboard |
| **Magnetic Flip Hinge** | Dual Hall-effect EINT switches (`GPIO4` & `GPIO30`) | Working — automatic flip open/close switching (~0.6 s) via `omarchy-flipd` |
| **Touchscreens (Both)** | Goodix GT9916S (`goodix_ts`, SPI3) & Marseille (`gdx_cli_0`, SPI4) | Working natively via `WLR_BACKENDS=drm,libinput` |
| **Hardware Buttons** | `gpio-keys` (`Volume Up`) & `mtk-pmic-keys` (`Volume Down` / `Power`) | Working — Vol+ / Vol- cycle all 24 official Omarchy 4.0 themes live |
| **USB-C & SSH** | MediaTek MTU3 (`11201000.usb0`) | Working — CDC-NCM Ethernet (`172.16.42.1/24`), OpenSSH (`ssh root@172.16.42.1`), + CDC-ACM Serial (`/dev/ttyACM0`) |
| **Wi-Fi (CONNSYS)** | MediaTek `wlan_drv_gen4m_6878` | WIP — module loads (`rc=0` with `rfkill.ko` + `cfg80211.ko`), awaiting CONNSYS reserved-memory DTB node (`vbmeta --flags 3` skips LK mblock) |
| **Mainline Framebuffer** | Verified from live `/proc/device-tree` (`mblock-15-framebuffer`) | `0xfd3df000`, size `0x02c20000` (44 MiB) |

## Architecture

Instead of running inside Android/Termux/PRoot, this boots **bare-metal Linux directly from Motorola's LK bootloader (`slot _a`)** while leaving `slot _b` untouched:

1. **Kernel (`boot_a`)**: Stock Android 14 GKI `6.1.141` ARM64 kernel (header v4, AVB footer stripped) + untouched stock `vendor_boot_a` (221 vendor modules & DTB for MediaTek DRM, dual OLED panels, UFS, PMIC, USB-C).
2. **AVB / EL2 Unlock (`vbmeta_a`)**: `avbtool --flags 3 --rollback_index 27 --padding_size 8192` disables AVB and removes Motorola's `KERN_PROT_META` (GenieZone EL2 protection).
3. **Bare-Metal PID 1 (`init_boot_a`)**: Custom LZ4-Legacy (`0x184c2102`) ramdisk with static ARM64 BusyBox at `/omarchy/bin/busybox` (avoiding `vendor_boot`'s `/bin -> /system/bin` symlink collision). On boot, PID 1:
   - Feeds `/dev/watchdog0` so the SoC stays up indefinitely.
   - Switches MediaTek MTU3 USB-C to peripheral role and binds a composite **CDC-NCM Ethernet (`172.16.42.1/24`) + CDC-ACM Serial** gadget with a root shell on TCP `4444` and `/dev/ttyACM0`.
   - Waits 40 s for early SoC/PMIC/clock probes to settle, loads all 221 first-stage vendor modules in topological `modules.dep` order (`mediatek-drm`, dual panel drivers, UFS, chargers, keys), disables `MTK_DRM_OPT_ESD_CHECK_RECOVERY` / `MTK_DRM_OPT_ESD_CHECK_SWITCH` in `/sys/kernel/debug/mtkfb`, mounts the persistent 214 GiB `ext4` `userdata` partition onto `/mnt/arch`, and hands off automatically to `/usr/local/bin/omarchy-boot`.
4. **Standalone Persistent Userspace (Arch Linux ARM + Omarchy 4.0 Runner)**:
   - Runs natively from persistent UFS storage (`/mnt/arch`, ~207 GiB free) directly on `/dev/dri/card0` with **zero Android processes** and **no host PC required at boot**.
   - Loads both Goodix touchscreen drivers (`goodix_brl_u_mmi.ko`, `goodix_gt96x_u_mmi.ko`) from `/opt/razr-vendor/modules`, populates `/run/udev/data/c13:*` for `libinput`, starts OpenSSH (`sshd` on port 22), and launches Sway 1.12 with `LIBSEAT_BACKEND=noop WLR_BACKENDS=drm,libinput WLR_RENDERER=pixman`.
   - Runs `omarchy-flipd` to monitor `GPIO4` and `GPIO30` and hand off `CRTC 0` (`DSI-1`, inner `btop` + terminal) ↔ `CRTC 3` (`DSI-2`, live `omarchy-runner watch` dashboard) cleanly on every physical fold/unfold.
   - Includes all 24 official [basecamp/omarchy](https://github.com/basecamp/omarchy) themes (`tokyo-night`, `catppuccin`, `hackerman`, `last-horizon`, `retro-82`, `lumon`, `gruvbox`, `rose-pine`, `kanagawa`, `nord`, etc.) with live theme cycling via Volume Up / Volume Down or tapping the Waybar theme pill.

## Key Bring-Up Discoveries (`MT6878` / `aito`)

- **Cover OLED (`DSI-2` / `CRTC 3`) ~300 px Static Column Strip — SOLVED:** On bare-metal Linux without Android's PQ daemon, MediaTek's `TDSHP1` (`comp_id: 8`) line-buffer SRAM on `CRTC 3` stays uninitialized after `lcm_prepare` (`mtk_disp_tdshp_write_reg: comp 8 not initialized`), injecting a fixed ~300 px vertical static band into every frame. Calling `DRM_IOCTL_MTK_PQ_PROXY` (`0xc0206477`) on CRTC ID `209` with virtual command `0x000a0384` (`PQ_GET_PERSIST_PROPERTY`, setting bypass flags for Color/CCORR/Gamma/Dither/AAL/C3D/TDSHP) + `0x000a0385` (`PQ_RELAY_ENGINES`, `relay=1`) puts `TDSHP1` and the cover PQ pipeline into hardware bypass and makes live 60 Hz Sway on the 3.6" cover OLED **100% pixel-perfect** (see [scripts/omarchy-pq-bypass](scripts/omarchy-pq-bypass)).
- **Magnetic Flip Detection Without SCP:** Because LK skips loading `scp_a` when `vbmeta` has `--flags 3`, MediaTek's `scp.ko` sensor hub cannot map `reserve-memory-scp_share`. Instead, the Razr's two physical Hall-effect switches (`hall_s_eint` / `hall_n_eint`) are directly readable 100% read-only via `/sys/kernel/debug/pinctrl/10005000.pinctrl-pinctrl_mtk_v2/pins` as **`GPIO4`** and **`GPIO30`** (`DIN=1` when unfolded, `DIN=0` when closed).
- **Dual-OLED CRTC Handoff:** `mediatek-drm` will not resume `CRTC 3` (`DSI-2`) while `CRTC 0` (`DSI-1`, ID `116`) is enabled (`--crtc3 not enable`). Keeping one persistent Sway instance and calling `swaymsg "output DSI-1 disable"` → `omarchy-pq-bypass` → `swaymsg "output DSI-2 enable power on"` (with a 1-shot retry for wlroots legacy gamma-LUT `ENOSYS`) switches cleanly in ~0.6 s without restarting Sway (see [scripts/omarchy-flipd](scripts/omarchy-flipd)).
- **Deferred Probe Settle & ESD Check:** Loading `mediatek-drm.ko` before `t=40s` races with early `mmdvfs`/`dsi-te` probes, leaving `1401a000.dsi0` at `0` IRQs (`cmdq timeout` on GCE event 641). Waiting 40 s in `init` yields clean 120 Hz (`+120 IRQs/sec`), and disabling `MTK_DRM_OPT_ESD_CHECK_RECOVERY` prevents idle power-downs before Sway starts.
- **No `fastboot boot` / No AVB Footer on `boot_a`:** Motorola LK (`MBM-3.1-aito`) returns `command is not implemented!` for `fastboot boot`; images must be flashed to `slot _a`, and `boot_a` must have its AVB footer stripped (`mkbootimg --header_version 4`).
- **`vendor_ramdisk00` Symlink Trap:** `vendor_boot` unpacks `/bin -> /system/bin` and `/etc -> /system/etc`. Placing BusyBox in `/omarchy/bin/` with `#!/omarchy/bin/busybox sh` avoids all PID 1 collisions.
- **No `CONFIG_DEVTMPFS` or `CONFIG_VT`:** Device nodes (`/dev/dri/card0`, `/dev/input/event*`, `/dev/ptmx`) are `mknod`-created from `/sys`, `/dev/shm` is mounted as `tmpfs`, `/run/udev/data/c13:*` tags expose touchscreens and keys to `libinput` without needing `udevd`, and `LIBSEAT_BACKEND=noop` lets Sway run without `tty0`.
- **Mainline Linux DTS:** Included in [dts/mt6878-motorola-aito.dts](dts/mt6878-motorola-aito.dts) with the live-verified `0xfd3df000` (`44 MiB`) framebuffer address for ongoing mainline bring-up alongside [mt6878-mainline](https://github.com/mt6878-mainline).

## Safety Warnings

- **Back up all user data first** — unlocking the bootloader wipes `userdata`.
- **Never touch `slot _b`**, `preloader`, or `lk_a`/`lk_b`.
- **Never re-lock the bootloader** while modified `vbmeta` / `init_boot` images are flashed.
- Keep your exact stock `vbmeta.img`, `boot.img`, and `init_boot.img` saved locally so you can return to stock Android in seconds via `fastboot flash`.

## Quick Start

```bash
# 1. Build AVB-disabled vbmeta (rollback index 27)
./scripts/build-vbmeta.sh out/vbmeta_disabled_r27.img

# 2. Build bare-metal PID 1 init_boot image (LZ4 Legacy, header v4)
./scripts/build-init-boot.sh out

# 3. Flash slot _a only (with bootloader unlocked; boot-clean.img is stock boot.img without AVB footer)
fastboot --set-active=a
fastboot flash vbmeta_a out/vbmeta_disabled_r27.img
fastboot flash boot_a   stock/boot-clean.img
fastboot flash init_boot_a out/omarchy-init_boot.img
fastboot reboot
```

After ~15 seconds, a USB-C CDC-NCM Ethernet interface appears on the host, and after ~50 seconds the Razr cold-boots standalone into persistent Arch + Omarchy 4.0, OpenSSH, and live dual-OLED Sway:

```bash
sudo nmcli dev set <usb-iface> managed no
sudo ip addr replace 172.16.42.2/24 dev <usb-iface>
sudo ip link set <usb-iface> up

# SSH straight into the bare-metal Razr runner box:
ssh root@172.16.42.1

# Offload an async job & watch it live on the 3.6" cover OLED:
ssh root@172.16.42.1 'omarchy-runner submit "python3 -c \"import math; print(sum(math.isqrt(i) for i in range(2_000_000)))\""'
ssh root@172.16.42.1 'omarchy-runner list'
ssh root@172.16.42.1 'omarchy-runner logs 1'

# Emergency PID 1 recovery shell (always available even before UFS mounts):
nc 172.16.42.1 4444
```

## Repo Layout

- [initramfs/init](initramfs/init) — Bare-metal PID 1 init (watchdog keeper, USB-C NCM/ACM gadget, 40 s deferred-probe settle, topological module loader, ESD check disable, persistent UFS auto-mount & boot handoff)
- [scripts/omarchy-boot](scripts/omarchy-boot) — Standalone UFS boot entrypoint (Goodix touchscreens, `libinput` udev tags, OpenSSH, `omarchy-pq-bypass`, dual-OLED Sway 1.12, `omarchy-flipd`)
- [scripts/omarchy-runner](scripts/omarchy-runner) — ARM64 job runner CLI (`submit` / `run` / `list` / `logs`) + live 3.6" cover-OLED status dashboard (`watch`)
- [scripts/omarchy-pq-bypass](scripts/omarchy-pq-bypass) — `DRM_IOCTL_MTK_PQ_PROXY` helper bypassing `TDSHP1` and cover PQ engines on `CRTC 3`
- [scripts/omarchy-flipd](scripts/omarchy-flipd) — Automatic Hall-sensor (`GPIO4` + `GPIO30`) dual-OLED Sway flip-switching daemon
- [scripts/omarchy-theme](scripts/omarchy-theme) — Live 24-theme Omarchy 4.0 switcher (`--next` / `--prev` / `<theme>`)
- [scripts/cover_show.py](scripts/cover_show.py) — Optional standalone single-shot DRM cover framebuffer renderer
- [scripts/deploy-omarchy.sh](scripts/deploy-omarchy.sh) — Arch Linux ARM + Omarchy 4.0 deployment script over USB-C NCM
- [scripts/build-init-boot.sh](scripts/build-init-boot.sh) — Reproducible LZ4 Legacy `init_boot.img` builder
- [scripts/build-vbmeta.sh](scripts/build-vbmeta.sh) — `avbtool` generator for `vbmeta_disabled_r27.img`
- [dts/mt6878-motorola-aito.dts](dts/mt6878-motorola-aito.dts) — Mainline Linux DTS for Razr 2024 (`aito`) with verified `0xfd3df000` framebuffer
- [shim/](shim/) — Experimental ARM64 boot shim for mainline Linux / U-Boot bring-up

## Credits

- [basecamp/omarchy](https://github.com/basecamp/omarchy) for Omarchy 4.0 and its 24 themes
- [mt6878-mainline](https://github.com/mt6878-mainline) for MT6878 mainline research and DTS reference
- [@tcballard](https://x.com/tcballard) for the "Omarchy on Apple TV" inspiration

## License

MIT — see [LICENSE](LICENSE).
