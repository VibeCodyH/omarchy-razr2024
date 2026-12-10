# Omarchy 4.0 on Motorola Razr 2024 (`aito` / `MT6878`) — Bare-Metal Linux

**Zero Android. PID 1 is Linux (`/init`).**

A standalone, cold-booting bare-metal **Arch Linux ARM + Wayland (Sway 1.12) + Omarchy 4.0** pocket runner box running directly on `/dev/dri/card0` across **both OLED displays** of the Motorola Razr 2024 / Razr 50 (`XT2453`), backed by a persistent **214 GiB `ext4` UFS rootfs**, OpenSSH, native **GTK3 + Cairo vector cover dashboards**, **42 live-switching Omarchy themes** (with 4K/WebP wallpapers & translucent glass), real **magnetic Hall-sensor flip switching**, both Goodix touchscreens, and hardware **Power / Volume** controls.

Inspired by [@tcballard](https://x.com/tcballard)'s *"Omarchy on Apple TV"* — **can a flip phone run bare-metal Omarchy?**

<p align="center">
  <img src="assets/cover-fallout.png" width="23%" alt="Cover OLED Runner — Retro Fallout" />
  <img src="assets/cover-akane.png" width="23%" alt="Cover OLED Runner — Akane" />
  <img src="assets/cover-weather.png" width="23%" alt="Cover OLED Native Cairo Clock & Weather — Liftoff" />
  <img src="assets/inner-liftoff.png" width="23%" alt="Unfolded 6.9-inch 120Hz OLED — Omarchy + btop" />
</p>

<p align="center">
  <em>Left to right: Native Wayland GTK3+Cairo Runner dashboard (Retro Fallout &amp; Akane), swipeable native vector Clock &amp; Weather (Liftoff), and automatic Hall-sensor flip to the 6.9&quot; 120 Hz inner OLED.</em><br/>
  <strong><a href="assets/demo.mp4">Watch the uncut 18s hardware demo video (assets/demo.mp4)</a></strong>
</p>

---

## What Works on Bare-Metal Hardware (`motorola,aito`)

| Component | Hardware | Bare-Metal Linux Status |
|---|---|---|
| **SoC** | MediaTek Dimensity 7300X (`MT6878`, 4×A78 + 4×A55) | **Working** — all 8 cores up to 2.50 GHz |
| **RAM** | 8 GB LPDDR4X (~7.01 GiB usable) | **Working** |
| **Storage** | 256 GB Micron UFS (`userdata` `/dev/sdc93`) | **Working** — persistent **214 GiB `ext4` rootfs** (~196 GiB free), cold-boots standalone |
| **Inner OLED (`DSI-1`)** | 6.9" CSOT NT37707 `1080×2640 @ 120.13 Hz` | **Working** — live Sway 1.12 + Waybar + translucent `btop` + terminal |
| **Outer Cover OLED (`DSI-2`)** | 3.6" CSOT NT37705 `1056×1066 @ 60/90 Hz` (`CRTC 3`) | **Working** — 100% artifact-free (`TDSHP1` PQ bypass) native GTK3+Cairo swipeable Runner + Clock/Weather GUI |
| **Magnetic Flip Hinge** | Dual Hall-effect switches (`GPIO4` & `GPIO30`) | **Working** — automatic open/close CRTC handoff (~1.0 s) via `omarchy-flipd` |
| **Touchscreens (Both)** | Goodix GT9916S (`goodix_ts`, SPI3) & Marseille (`gdx_cli_0`, SPI4) | **Working** — native Wayland `libinput` + 1-finger 30 FPS cover swipe |
| **Volume Buttons** | `gpio-keys` (Vol+) & `mtk-pmic-keys` (Vol-) | **Working** — live-cycles 42 Omarchy themes (wallpapers, glass, live OSC 4/10/11, Waybar, `btop`, GTK GUI) |
| **Power Button** | `mtk-pmic-keys` (`KEY_POWER`) | **Working** — short press = instant OLED sleep/wake; long press (~0.9 s) = floating touch Power Menu (Reboot / Power Off / Cancel) |
| **USB-C & SSH** | MediaTek MTU3 (`11201000.usb0`) | **Working** — CDC-NCM Ethernet (`172.16.42.1/24`), OpenSSH, USB-C NAT internet, + CDC-ACM Serial |
| **Wi-Fi (CONNSYS)** | MediaTek `wlan_drv_gen4m_6878` | **WIP** — module loads (`rc=0` with `rfkill.ko` + `cfg80211.ko`), awaiting CONNSYS reserved-memory DTB node (`vbmeta --flags 3` skips LK mblock) |
| **Mainline Framebuffer** | Verified from live `/proc/device-tree` (`mblock-15-framebuffer`) | `0xfd3df000`, size `0x02c20000` (44 MiB) |

---

## Using It as a Pocket ARM64 Runner Box

Once booted (~50 s from cold power-on, zero PC needed), plug in USB-C to offload builds, benchmarks, or background jobs over SSH and watch all 8 cores spike live on the 3.6" cover OLED:

```bash
# One-time permanent Linux host setup (plug-and-play USB-C NCM + NAT across any port/reboot)
sudo ./scripts/host-setup-linux.sh

# SSH into the bare-metal Razr
ssh root@172.16.42.1

# Offload an async 8-core ARM64 job (shows live on the cover OLED!)
ssh root@172.16.42.1 'omarchy-runner submit --name 8core-bench "python3 -c \"import multiprocessing as mp, math; print(sum(mp.Pool(8).map(lambda _: sum(math.isqrt(i) for i in range(500_000)), range(8))))\""'

# Check history & output logs
ssh root@172.16.42.1 'omarchy-runner list'
ssh root@172.16.42.1 'omarchy-runner logs 1'

# Install ANY community theme straight from https://omarchy.org/themes/
ssh root@172.16.42.1 'omarchy-theme install https://github.com/dhh/omarchy-giants-theme'
```

---

## Architecture & Hard-Won Bring-Up Discoveries (`MT6878` / `aito`)

Instead of running inside Android/Termux/PRoot, this boots **bare-metal Linux directly from Motorola's LK bootloader (`slot _a`)** while leaving `slot _b` untouched:

1. **Kernel (`boot_a`) & Modules (`vendor_boot_a`)**: Stock Android 14 GKI `6.1.141` ARM64 kernel (header v4, AVB footer stripped) + untouched stock `vendor_boot_a` (221 vendor modules & DTB).
2. **AVB / EL2 Unlock (`vbmeta_a`)**: `avbtool --flags 3 --rollback_index 27 --padding_size 8192` disables AVB and Motorola's `KERN_PROT_META` (GenieZone EL2 protection).
3. **Bare-Metal PID 1 (`init_boot_a`)**: Custom LZ4-Legacy (`0x184c2102`) ramdisk with static ARM64 BusyBox at `/omarchy/bin/busybox` (sidestepping `vendor_boot`'s `/bin -> /system/bin` symlink trap). Feeds `/dev/watchdog0`, configures USB-C CDC-NCM + CDC-ACM gadget (with emergency root shell on TCP `4444`), waits 40 s for early SoC/PMIC/clock probes to settle, loads all 221 vendor modules in topological `modules.dep` order, disables `MTK_DRM_OPT_ESD_CHECK_RECOVERY`, mounts persistent UFS `userdata` onto `/mnt/arch`, and hands off to `/usr/local/bin/omarchy-boot`.
4. **Solved: Cover OLED (`DSI-2` / `CRTC 3`) ~300 px Vertical Static Strip**: Without Android's PQ daemon, MediaTek's `TDSHP1` (`comp_id: 8`) line-buffer SRAM on `CRTC 3` stays uninitialized after `lcm_prepare`, injecting a fixed vertical static column into every frame. Calling `DRM_IOCTL_MTK_PQ_PROXY` (`0xc0206477`) on CRTC `209` with virtual commands `0x000a0384` (bypass Color/CCORR/Gamma/Dither/AAL/C3D/TDSHP) + `0x000a0385` (`relay=1`) puts `TDSHP1` into hardware bypass and makes live 60 Hz Sway on `DSI-2` **100% pixel-perfect** ([scripts/omarchy-pq-bypass](scripts/omarchy-pq-bypass)).
5. **Solved: Magnetic Flip Detection Without SCP**: Because LK skips `scp_a` under `vbmeta --flags 3`, the two physical Hall-effect switches are read 100% read-only from `/sys/kernel/debug/pinctrl/10005000.pinctrl-pinctrl_mtk_v2/pins` as **`GPIO4`** and **`GPIO30`** (`DIN=1` unfolded, `DIN=0` folded).
6. **Solved: `1e802000.iommu` Runtime-Suspend `-ENOMEM` on Display Sleep**: Keeping both CRTCs disabled for >1 s lets MediaTek's display IOMMU enter runtime-suspend, breaking subsequent wlroots atomic commits with `-ENOMEM`. Short-pressing Power therefore kills both OLED backlights to true `0` + disables touch while keeping the active CRTC alive (~10 ms instant sleep/wake).

---

## Compatibility

- **Drop-In:** Motorola Razr 2024 (`XT2453-3`) & Motorola Razr 50 (`XT2453-1` / `XT2453-2`) — same `aito` / `MT6878` board.
- **Reusable Low-Level Bring-Up:** Other **MediaTek Dimensity 7300 (`MT6878`)** phones (CMF Phone 1, Moto Edge 50 Neo, Poco X7, Redmi Note 14 Pro 5G, Razr 2025/60) can reuse the PID 1 initramfs pattern, topological loader, and `TDSHP1` PQ bypass with their own stock `boot`/`vendor_boot` and `vbmeta` rollback index.
- **100% Portable Userspace:** `omarchy-cover-ui`, `omarchy-runner`, `omarchy-theme`, and `omarchy-powermenu` are pure Wayland/Sway + GTK3/Cairo Python and run on *any* Linux phone or small touchscreen.

---

## Safety Warnings

- **Back up all user data first** — unlocking the bootloader wipes `userdata`.
- **Never touch `slot _b`**, `preloader`, or `lk_a`/`lk_b`.
- **Never re-lock the bootloader** while modified `vbmeta` / `init_boot` images are flashed.
- Keep your exact stock `vbmeta.img`, `boot.img`, and `init_boot.img` saved locally so you can return to stock Android in seconds via `fastboot flash`.

## Quick Start (Build & Flash `slot _a`)

```bash
# 1. Build AVB-disabled vbmeta (rollback index 27)
./scripts/build-vbmeta.sh out/vbmeta_disabled_r27.img

# 2. Build bare-metal PID 1 init_boot image (LZ4 Legacy, header v4)
./scripts/build-init-boot.sh out

# 3. Flash slot _a only (bootloader unlocked; boot-clean.img is stock boot.img without AVB footer)
fastboot --set-active=a
fastboot flash vbmeta_a out/vbmeta_disabled_r27.img
fastboot flash boot_a   stock/boot-clean.img
fastboot flash init_boot_a out/omarchy-init_boot.img
fastboot reboot
```

## Repo Layout

- [initramfs/init](initramfs/init) — Bare-metal PID 1 init (watchdog keeper, USB-C NCM/ACM gadget, 40 s settle, 221-module loader, persistent UFS auto-mount)
- [scripts/omarchy-boot](scripts/omarchy-boot) — Standalone UFS boot entrypoint (Goodix touchscreens, `libinput` tags, OpenSSH, PQ bypass, Sway 1.12, `omarchy-flipd`)
- [scripts/omarchy-cover-ui](scripts/omarchy-cover-ui) — Native Wayland GTK3+Cairo swipeable cover OLED GUI (Runner instrument + animated vector Clock & Weather)
- [scripts/omarchy-runner](scripts/omarchy-runner) — ARM64 job runner CLI (`submit` / `run` / `list` / `logs`) + fallback terminal TUI (`watch`)
- [scripts/omarchy-theme](scripts/omarchy-theme) — Live full-system theme engine (all 3 Omarchy theme formats, 4K/WebP wallpapers, translucent glass, live OSC 4/10/11, luminance contrast guard, `install <url>`)
- [scripts/omarchy-flipd](scripts/omarchy-flipd) — Automatic Hall-sensor (`GPIO4` + `GPIO30`) dual-OLED switcher + physical Power button sleep/wake & Power Menu daemon
- [scripts/omarchy-powermenu](scripts/omarchy-powermenu) — Centered floating touch & keyboard Power Menu (Reboot / Power Off / Cancel)
- [scripts/omarchy-pq-bypass](scripts/omarchy-pq-bypass) — `DRM_IOCTL_MTK_PQ_PROXY` helper bypassing `TDSHP1` and cover PQ engines on `CRTC 3`
- [scripts/host-setup-linux.sh](scripts/host-setup-linux.sh) — Permanent Linux host `udev` + `NetworkManager` + NAT plug-and-play USB-C NCM setup
- [scripts/build-init-boot.sh](scripts/build-init-boot.sh) & [scripts/build-vbmeta.sh](scripts/build-vbmeta.sh) — Reproducible image builders
- [dts/mt6878-motorola-aito.dts](dts/mt6878-motorola-aito.dts) — Mainline Linux DTS for Razr 2024 (`aito`) with verified `0xfd3df000` framebuffer
- [assets/](assets/) — Uncut SDR hardware demo video (`demo.mp4`) and extracted hardware screenshots

## Credits

- [basecamp/omarchy](https://github.com/basecamp/omarchy), [@dhh](https://x.com/dhh), and the [omarchy.org/themes](https://omarchy.org/themes/) community theme authors (`giants`, `akane`, `retro-fallout`, `forest-night`, `liftoff`, `aetheria`, `amberbyte`, `abyssal-cartographer`, `apollo-after-dark`, `abstract-black`, `apexer`, `omatrix`, `amstrad-cpc464`, and more)
- [@tcballard](https://x.com/tcballard) for the *"Omarchy on Apple TV"* inspiration (and the `liftoff` theme!)
- [mt6878-mainline](https://github.com/mt6878-mainline) for MT6878 mainline research and DTS reference

## License

MIT — see [LICENSE](LICENSE).
