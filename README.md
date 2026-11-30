# luci-app-airoha-npu

Real-time monitoring and management dashboard for the Airoha AN7581 and AN7583 SoCs on OpenWrt. Covers NPU offload, CPU frequency and temperature, the wireless hardware the board actually carries, Frame Engine internals, and PPE flow tables.

**[Download](https://github.com/xxosdev/luci-app-airoha-npu/releases/latest)**

![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)
![OpenWrt](https://img.shields.io/badge/OpenWrt-24.10%2B-brightgreen.svg)
![Version](https://img.shields.io/badge/version-1.1.0-orange.svg)

## Screenshots

### CPU Frequency & Overclock
![CPU Frequency](screenshots/cpu-frequency.png)

### NPU & Offload Engine
![NPU & Offload Engine](screenshots/npu-offload-engine.png)

### PPE Flow Offload Table
![PPE Flow Table](screenshots/ppe-flow-table.png)

## Features

### CPU Frequency Management
- Current frequency display with visual bar graph
- Governor selection (performance, ondemand, schedutil, etc.)
- Max frequency selection from available OPP entries
- CPU temperature, from the first thermal zone whose name matches `cpu` / `soc` / `core`, falling back to zone 0
- Direct PLL overclock control (500-1600 MHz by default; the ceiling is `AIROHA_OC_MAX_MHZ` in the rpcd backend, and the page reads it rather than keeping its own copy) with hardware register programming
- Overclock detection and warning for unstable frequencies
- Board identity: the model from `/proc/device-tree/compatible` through `boards.sh`, with the raw compatible string next to it

### NPU & Offload Engine
- NPU firmware version (TLB format), clock frequency, core count
- NPU load status (active/inactive) and reserved memory regions
- PPE flow offload summary (bound / total entries)
- One card per radio, enumerated from `/sys/class/ieee80211` and placed in a band by its **carrier frequency**, not by its phy number:
  - 2.4 GHz / 5 GHz / 6 GHz, channel, width and TX power
  - Client count and link health indicator (Good / Fair / Poor)
  - TX retry rate percentage with color-coded thresholds
  - NPU vs DMA path badge, only when the vendor token pool reports that band
  - Interface names (`phyX-apN`) in the card's tooltip

  Nothing here is hardcoded to a chipset: `mt7915e` (MT7916), `mt7996e` (MT7996), `ath11k` and anything else mac80211-based all show up, and a wired-only board shows no cards at all.

### Frame Engine Visualization
- **PSE Shared Buffer** usage bar (congestion indicator)
- **GDM port cards** with live TX/RX packet counters and drop counts. The subtitle is whatever `boards.sh` says the port is, and **nothing at all when it does not know**: a wrong label is worse than a bare `GDM2`
- **CDM offload ratio** bars — HW-forwarded (PPE) vs CPU-path packets
- **PSE Port Queue Status** grid (P0-P9) with IQ/OQ queue depths and drop counts

### PPE Flow Offload Table
- First 100 PPE entries with state (BND/UNB), type (IPv4/IPv6/L2B), 5-tuple, and MAC addresses
- Auto-refreshes every 5 seconds

### Theme Support
- Colors come from the custom properties LuCI themes export (`--background-color-*`, `--text-color-*`, `--primary/success/warn/error-color-*`), each with a literal fallback
- Light and dark mode, and any palette or tint variant a theme offers, are handled by the theme rather than detected here
- The stylesheet lives inside the view and every class and id is prefixed `airoha-npu-`, so it neither outlives the page nor collides with another app

## Requirements

- OpenWrt with LuCI (24.10+)
- Airoha target (`@TARGET_airoha`); the overclock control needs AN7581 or AN7583, which it detects from the device tree, and refuses to write anything on an unrecognised SoC
- Optional: register access for the Frame Engine section and the CPU overclock, which needs two things a default build does not have: the busybox `devmem` applet (`CONFIG_BUSYBOX_CONFIG_DEVMEM=y`) and a kernel with `/dev/mem` (`CONFIG_KERNEL_DEVMEM=y`). Both are build-time options, so installing the package alone does not enable those two parts
- Optional: PPE debugfs (`/sys/kernel/debug/ppe/entries`) for the flow offload table
- Optional: `iw` plus at least one phy under `/sys/class/ieee80211` for the per-radio cards. Every mac80211 driver works; the vendor `mt76` `token_info` patch, when present, adds the NPU/DMA badge and nothing else
- Optional: [air_tools](https://github.com/merbanan/air_tools) scripts for additional Frame Engine debugging

A missing source costs its own section; the rest of the page still renders.

## Supported boards

`root/usr/share/luci-app-airoha-npu/boards.sh` maps `/proc/device-tree/compatible` to a model name and, per GDM port, to a port label. The lookup is a plain `case`, so adding a board is one line and needs no code change.

| Compatible | Model | Notes |
|------------|-------|-------|
| `fiberhome,hg5585f-cu` | FiberHome HG5585F CU | 2.4 + 5 GHz (MT7916), 2.5G LAN |
| `fiberhome,hg5585f-ct` | FiberHome HG5585F CT | same board, CT SKU |
| `h3c,hm2004-du` | H3C HM2004-DU | FTTR topology (`fttr0-16`, `molt_omci`, `br-tr069`) |

Any other board still works: the model row says `Unrecognised` and prints the raw compatible string, and the GDM cards drop their subtitles. **The GDM port labels are deliberately empty**: which GDM is the WAN and which is LAN1-4 differs per board, and guessing it from the register map has been wrong before. They are filled in from a traffic test — plug one port at a time, run `iperf3`, and watch the counters on this page.

`/tmp/sysinfo/model` is not used for identification: it is a vendor string that changes with the SKU while the compatible string stays put.

### PLL readback, measured on an HG5585F CU

The CPU PLL is decoded as `pcw * 50` (posdiv 0) or `pcw * 25` (posdiv 1), from
bits `[31:24]` of `0x1fa202b4` and bits `[6:4]` of `0x1fa202b8`. Walking all 15
OPPs with the `userspace` governor confirms the model and the split that
`set_overclock()` uses:

| Requested | PCW register | PCW | posdiv | Readback |
|-----------|--------------|-----|--------|----------|
| 500–950 MHz | `0x14000000` … `0x26000000` | 20…38 | 1 (`f/25`) | exact, every step |
| 1000 MHz | `0x14000000` | 20 | 0 (`f/50`) | exact |
| 1200 MHz | `0x18000000` | 24 | 0 | exact |

So the boundary really is at 1000 MHz: below it the step is 25 MHz and posdiv
identifies it, at and above it the step doubles. `0x1fa20268` (write protect)
reads `0x00000000` in normal operation, i.e. locked — the `0x12` unlock magic is
only written for the duration of a `setOverclock` call.

**`scaling_cur_freq` and the PLL are sampled at different instants.** Under
`ondemand` the two routinely differ by one or two OPP steps, and the sign is not
consistent — ten consecutive pairs on an HG5585F CU gave 550/850, 900/800,
850/900, 900/900, 850/900, 1200/1000, 900/850, 850/800, 850/800, 800/800. That
is a sampling race, not a decoding error: with the `userspace` governor pinning
each of the 15 OPPs one at a time, the two agree **exactly** on every one of
them, and the difference only appears while the clock is moving between sysfs
being read and the PLL registers being read.

The page is built around that: it prints the PLL value only when it is *above*
the cpufreq ceiling, where it can only mean an overclock. Everywhere else it
shows the cpufreq figure, so a race between the two never surfaces as an alarm.

## Installation

### From a release

Releases carry three packages, all in `apk` format:

| File | What it is | Install |
|------|------------|---------|
| `luci-app-airoha-npu-*.apk` | the page and its rpcd backend | `apk add --allow-untrusted ./luci-app-airoha-npu-*.apk` |
| `luci-i18n-airoha-npu-zh-cn-*.apk` | Simplified Chinese translation | install together with the above |
| `luci-i18n-airoha-npu-es-*.apk` | Spanish translation | install together with the above |

All of them are `Architecture: all`, so the same file fits the AN7581 and the
AN7583.

Only `apk` is published: the `airoha` target exists in OpenWrt snapshots alone —
it is not in the 24.10 tree and not in the 25.12 release target list either — so
no opkg-based firmware for these boards exists and an `.ipk` would have nothing
to install onto. Building the package from source in an opkg-based tree still
produces an `.ipk`; it is just not something CI can ship.

The page and the translations are separate packages. Installing only the first
one leaves the UI in English — install both.

### From OpenWrt build

The LuCI feed has to be installed first: the package build includes
`feeds/luci/luci.mk`.

```sh
# Add to your build tree
git clone https://github.com/xxosdev/luci-app-airoha-npu.git package/luci-app-airoha-npu

# Enable in menuconfig
make menuconfig
# Navigate to: LuCI -> Applications -> luci-app-airoha-npu

# Build
make package/luci-app-airoha-npu/compile V=s
```

The package is `Architecture: all`, so a single build serves both the AN7581 and
the AN7583 — they are the `an7581` and `an7583` subtargets of the same `airoha`
target, and `@TARGET_airoha` is satisfied by either.

It can also be kept out of the build tree as its own feed, which keeps it
out of images that do not ask for it:

```sh
# clone anywhere, then point a feed at the directory holding the clone
git clone https://github.com/xxosdev/luci-app-airoha-npu.git ~/openwrt-feeds/luci-app-airoha-npu
echo "src-link airoha $HOME/openwrt-feeds" >> feeds.conf

./scripts/feeds update airoha
./scripts/feeds install luci-app-airoha-npu
```

### Manual install (dev)

```sh
# Copy files to router
scp root/usr/libexec/rpcd/luci.airoha_npu root@router:/usr/libexec/rpcd/
scp -r root/usr/share/luci-app-airoha-npu root@router:/usr/share/
scp root/usr/share/luci/menu.d/luci-app-airoha-npu.json root@router:/usr/share/luci/menu.d/
scp root/usr/share/rpcd/acl.d/luci-app-airoha-npu.json root@router:/usr/share/rpcd/acl.d/
scp htdocs/luci-static/resources/view/airoha_npu/status.js root@router:/www/luci-static/resources/view/airoha_npu/

# Set permissions and restart
ssh root@router 'chmod +x /usr/libexec/rpcd/luci.airoha_npu && /etc/init.d/rpcd restart'
```

The backend runs under `#!/bin/sh` on the router's own ash, so the copies have
to keep LF line endings: a CRLF checkout produces `: not found` on the shebang
and the same empty page as a non-executable plugin.

## Troubleshooting

### Every field is empty and Overclock says "not available: unrecognised SoC"

That is not a detection failure — it means the page received no data at all,
so rpcd never ran the backend. `L.resolveDefault()` in the view turns a failed
RPC call into `{}`, and every row then renders its empty form (`无` / 0 /
`未运行` / `未知`). The usual cause is a backend that is not executable or not
registered:

```sh
ls -l /usr/libexec/rpcd/luci.airoha_npu       # must be -rwxr-xr-x
chmod 755 /usr/libexec/rpcd/luci.airoha_npu   # if it is not
/etc/init.d/rpcd reload
ubus -v list luci.airoha_npu                  # must list the 8 methods
```

If `ubus -v list` prints `"getStatus":{}` and friends, the backend is fine and
an empty field means the data source itself is missing on that build (see
Requirements) — for example a missing cpufreq policy or a kernel without the
`airoha-npu` driver.

### The package will not install

The package is `Architecture: all` and contains only shell, JavaScript and
compiled catalogs, so nothing is tied to a kernel or an ABI. What *is* tied to
the firmware is the package manager:

```sh
apk --version      # apk-tools → .apk (every airoha firmware today)
opkg --version     # opkg      → .ipk, only if you built it yourself from source
```

A `.apk` built by the snapshot SDK carries no version pin beyond
`Depends: luci-base`, so it installs on any apk-based LuCI of the same major
version. `apk add --allow-untrusted` is needed because the package is not in a
signed repository.

## Translations

The interface strings live in `po/<lang>/luci-app-airoha-npu.po`, and `luci.mk`
turns every directory under `po/` into a **separate** package:
`luci-i18n-airoha-npu-<lang>`. Installing `luci-app-airoha-npu` alone does not
install any translation — the page, the menu entry and the ACL description then
stay English. It ships with:

| Language | Directory | Package | Installed catalog |
|----------|-----------|---------|-------------------|
| Simplified Chinese | `po/zh_Hans` | `luci-i18n-airoha-npu-zh-cn` | `luci-app-airoha-npu.zh-cn.lmo` |
| Spanish | `po/es` | `luci-i18n-airoha-npu-es` | `luci-app-airoha-npu.es.lmo` |

Installing the language package also appends the language to `luci.languages`
through its uci-defaults script, so it appears in *System → System → Language
and Interface* without extra configuration:

```sh
apk add --allow-untrusted ./luci-i18n-airoha-npu-zh-cn-*.apk
# then pick 简体中文 in System -> System and log in again
```

When building from source the language packages are hidden by default and have
to be selected. They are built with `po2lmo`, which is *not* part of the SDK but
comes from `luci-base`'s host build, so a tree that only builds this package
needs that host tool first — otherwise the i18n packages fail with
`po2lmo: command not found`:

```sh
./scripts/feeds update -a
./scripts/feeds install luci-base
make package/feeds/luci/luci-base/host/compile   # provides po2lmo under staging_dir/hostpkg/bin or staging_dir/host/bin

# either in menuconfig: LuCI -> Translations -> Simplified Chinese (zh_Hans)
# or directly:
echo 'CONFIG_LUCI_LANG_zh_Hans=y' >> .config
make defconfig
make package/luci-app-airoha-npu/compile V=s
```

The package format follows the SDK: an SDK from a tree that uses apk (snapshots,
25.12 and newer) emits `.apk`; one from an opkg-based tree (24.10 and older)
emits `.ipk`. That is `CONFIG_USE_APK`, and it comes set per tree — flipping it
by hand in `.config` does not survive `make defconfig`, so use the SDK that
matches the firmware instead.

### Adding or changing strings

`po/` is generated from what the code actually asks for, which is the only way
to be sure a `msgid` matches: a trailing space in `_('Total ')`, for instance,
can never match a catalog entry that says `Total`. After editing the view, the
menu entry or the ACL description, regenerate the three catalogs and re-check
them:

```sh
python3 scripts/gen-po.py          # rewrite po/templates/*.pot, po/es, po/zh_Hans
python3 scripts/gen-po.py --check  # what CI runs: no missing/stale/empty entries
```

The script scans every `_('...')` literal in `status.js` (plus the menu title
and the ACL description), sorts by `msgid`, refreshes the `#:` references, and
fails if a format specifier in a translation does not match its `msgid`.

## Data Sources

| Data | Source | Required |
|------|--------|----------|
| NPU status | `/sys/bus/platform/drivers/airoha-npu/`, `dmesg` | Yes |
| CPU frequency | `/sys/devices/system/cpu/cpufreq/policy0/` | Yes |
| Overclock PLL | `devmem` registers, per SoC: AN7581 0x1fa202b4/0x1fa202b8, AN7583 0x1fa202ac/0x1fa202b0/0x1fa202b8 | devmem |
| PPE entries | `/sys/kernel/debug/ppe/{entries,bind}` | Optional |
| Radios / bands | `/sys/class/ieee80211/phy*` + `iw dev <iface> info` (carrier frequency decides the band) | Optional |
| Radio → interface map | `readlink /sys/class/net/<iface>/phy80211` (not `readlink -f`, which resolves paths that do not exist and turns `eth0` into a phy) | Optional |
| WiFi token pool | `/sys/kernel/debug/ieee80211/phy*/mt76/token_info` | Optional |
| WiFi station stats | `iw dev <iface> station dump` | Optional |
| CPU temperature | `/sys/class/thermal/thermal_zone*/{type,temp}` | Optional |
| Board model | `/proc/device-tree/compatible` → `boards.sh` | Optional |
| Frame Engine (GDM/CDM/PSE) | `devmem` registers (0x1fb50xxx-0x1fb53xxx) | devmem |

## Project Structure

This repository root *is* the package — there is no second
`luci-app-airoha-npu/` level inside it. `include/scan.mk` treats every Makefile
up to five directories deep as its own package, so a nested copy would be
scanned as a duplicate of this one.

```
luci-app-airoha-npu/
├── Makefile                                          # OpenWrt package build
├── htdocs/
│   └── luci-static/resources/view/airoha_npu/
│       └── status.js                                 # LuCI JavaScript view
├── po/
│   ├── templates/luci-app-airoha-npu.pot             # generated from the view
│   ├── es/luci-app-airoha-npu.po                     # Spanish translation
│   └── zh_Hans/luci-app-airoha-npu.po                # Simplified Chinese
├── root/
│   └── usr/
│       ├── libexec/rpcd/
│       │   └── luci.airoha_npu                       # RPC backend (shell)
│       └── share/
│           ├── luci-app-airoha-npu/
│           │   └── boards.sh                          # compatible → model, GDM labels
│           ├── luci/menu.d/
│           │   └── luci-app-airoha-npu.json          # Menu config
│           └── rpcd/acl.d/
│               └── luci-app-airoha-npu.json          # ACL permissions
├── scripts/
│   └── gen-po.py                                     # catalog generator / check
└── screenshots/
```

## RPC Methods

| Method | Description | Parameters |
|--------|-------------|------------|
| `getStatus` | NPU, CPU, PPE summary, temperature, board | — |
| `getPpeEntries` | PPE flow table (first 100) | — |
| `getWifiInfo` | Radios found under `/sys/class/ieee80211`, one record per band, plus the token pool when present | — |
| `getTokenInfo` | Deprecated alias of `getWifiInfo`, kept so an older view keeps working | — |
| `getFrameEngine` | PSE/GDM/CDM register counters | — |
| `setGovernor` | Change CPU governor | `governor` |
| `setMaxFreq` | Set CPU max frequency | `freq` (kHz) |
| `setOverclock` | Direct PLL frequency set | `freq_mhz` |

## Version History

### v1.1.0
- **Board identification.** The model now comes from
  `/proc/device-tree/compatible` through a new `boards.sh`, and the raw
  compatible string is shown next to it. `/tmp/sysinfo/model` is a vendor
  string that changes with the SKU and was never a reliable identity
- **CPU temperature** in the frequency table, from the thermal zone whose name
  matches `cpu` / `soc` / `core` rather than from a hardcoded `zone0`
- **The wireless section was rewritten around what the hardware reports.**
  It used to read `mt76`'s `token_info` in `/sys/kernel/debug`, which is a
  vendor patch for the AN7581 + MT7996 combination and exists in no upstream
  `openwrt/mt76` tree — on an MT7916 board there is no such node, so the
  section was empty. It now enumerates `/sys/class/ieee80211`, maps each phy to
  its interfaces with `readlink`, derives the band from the carrier frequency
  (one wiphy per band, phy order is probe order) and reports channel, width,
  TX power, stations and retries per band. Works with any mac80211 driver and
  disappears entirely on a board without radios
- **GDM labels no longer hardcoded.** `GDM1: Internal Switch (1G LAN3/4)` and
  friends were one board's wiring printed as if it were the SoC's; they now
  come from `boards.sh` and are omitted when it does not know the board
- **Register access hardened.** Every `devmem` read goes through a helper that
  tells "cannot read" from "reads 0"; a failed read now aborts the operation
  instead of being silently treated as zero. `setOverclock` snapshots all six
  PLL registers first, restores them on every failure path, verifies the write
  by reading it back, and reports whether the restore itself succeeded
- **NPU core count** is read from the driver instead of printing a fixed
  "8x RISC-V", which was the W1700K's firmware rather than a fact about the SoC
- ACL gains `getWifiInfo`; `getTokenInfo` stays as an alias
- Catalogs regenerated: `CPU Temperature`, `Board`, `Unrecognised`,
  `Unknown band`, `%d RISC-V cores via PCIe RAM` added, the four hardcoded
  GDM label strings dropped
- **CI publishes `.apk` only.** The `ipk` matrix entry never had a target to
  serve: the `airoha` target is not in 24.10 and not in the 25.12 release tree,
  so `CONFIG_USE_APK` could not even be turned off in a snapshot SDK. Building
  from source in an opkg tree still yields an `.ipk`

### v1.0.2
- Releases now ship **both** `.apk` (OpenWrt 25.12+) and `.ipk` (24.10 and
  older), built from the `an7581` and `an7583` SDK subtargets
- Fixed the i18n build in a package-only tree: `po2lmo` comes from
  `luci-base`'s host build, which the workflow now builds first
- Fixed the empty page: the rpcd backend was tracked as mode `100644`, so
  `luci.mk`'s `cp -pR` installed a plugin rpcd could not execute and every ubus
  call failed. The mode is back to `100755`, a `postinst` re-applies it, and CI
  refuses to build without it
- Added the Simplified Chinese translation (`po/zh_Hans`); it was missing
  entirely, so no `luci-i18n-airoha-npu-zh-cn` package could be built
- Completed the Spanish translation (was 50 of 77 strings empty) and dropped
  its obsolete `#~` entries
- Removed three trailing spaces from `_('Bound ')`, `_('Total ')` and
  `_('Manages: ')` in the view; they could never match a catalog entry
- Regenerated `po/templates/*.pot` from the view, with correct references
- Deleted the stale duplicate package tree that broke `scripts/feeds` and
  shadowed the real files
- CI: build from this checkout on an airoha SDK and ship the language packages
- Added `scripts/gen-po.py` to regenerate and validate the catalogs

### v1.0.1
- Unified Frame Engine diagram with architectural layout matching AN7581 data paths
- WiFi band cards moved into CDM4/WDMA section (reflects actual WiFi DMA path)
- Added NPU and PPE Engine cards with live status and flow counts
- Token pool and PPE flows removed from summary table (now in Frame Engine view)
- Fixed GDM4 register addresses (0x2500, not 0x3500)
- Improved compact WiFi band chip styling

### v1.0.0
- CPU frequency management with governor and overclock controls
- NPU & Offload Engine monitoring with WiFi band cards
- Frame Engine visualization (GDM ports, CDM offload ratio, PSE queues)
- PPE flow offload table with auto-refresh
- Theme-adaptive dark/light mode detection

## License

Apache-2.0

## Author

Ryan Chen — Created for W1700K router (Airoha AN7581 + MT7996 BE19000)

This tree is maintained at
[xxosdev/luci-app-airoha-npu](https://github.com/xxosdev/luci-app-airoha-npu).
It starts from Ryan Chen's v1.0.2 and carries the 1.1.0 changes listed above:
board identification, CPU temperature, a wireless section that enumerates
radios instead of reading an mt76 debugfs node that only exists in a vendor
patch, and hardened PLL register access.
