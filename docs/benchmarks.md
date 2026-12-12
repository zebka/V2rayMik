# Benchmarks

Measured numbers only, on the devices below. Everything is a single-run
observation on one node and one link — re-measure on your own hardware before
quoting any of it. Image tag and RouterOS version are noted with each run.

## CPU and RAM under load — read before you run it

CPU percentages below are whole-router readings (`cpu-load`, the sum of all
cores as RouterOS reports it), not a per-core figure and not a promise for
your device. They depend on the CPU, the node and protocol, the tunnel MTU,
how many other clients and containers share the router, and — for the
panel numbers — whether the subscription list is already cached. Treat
them as orders of magnitude from the measured runs, and check
`/system resource print` (and the container's `memory-current`) on your own
hardware before leaving it unattended.

| Device | Idle (no tunnel / panel only) | Under load (tunnel carrying traffic) |
| --- | --- | --- |
| hAP ax3 (arm64, 1 GB) | not recorded separately | ~0.7% router CPU at ~113.4 MiB container RSS during the Speedtest runs below |
| CHR x86_64 (2 vCPU, 1536 MiB) | 4% after connect | not separately sampled during downloads; free memory fell to 148.7 MiB with the tunnel up |
| L009UiGS (arm64, 2×800 MHz, 512 MiB) | 2% after the manual-scope test | single sequential panel downloads; the 800 MHz CPU, not the path, was the ceiling |
| hAP ax S (EN7562CT arm32v5, 512 MiB, SIM uplink) | 0–1% idle (no tunnel or tunnel up, no test running); ~290 MiB free, container cgroup ~10 MiB | **50–60% observed under load, peaks to ~70%** during panel/node tests; panel parsing before the list cache briefly pegged `jq` (~80% in WinBox Profile); after the cache, full `state` polls dropped from ~82 s to ~2.2 s. Tunnel downloads were uplink-bound (10–13 Mbps), so no saturated-CPU throughput number exists for this device. |

Use on a device you do not own, cannot reach, or cannot afford to have slow
or reboot is **your responsibility**: monitor CPU and memory after install,
keep the subscription list cache enabled (it is on by default), and do not
assume a percentage from another CPU, node or network transfers to yours.

## hAP ax3 (arm64) — 1.3.x

| Item | Value |
| --- | --- |
| Device | MikroTik hAP ax3 (C53UiG+5HPaxD2HPaxD), RouterOS 7.25.1, 1 GB RAM |
| Storage | USB (`usb2`) |
| Scope | `list`, `192.168.30.0/24` on a separate Wi-Fi/bridge |
| TUN | `TUN_MTU=1400`, `TUN_STACK=mixed` |
| Limits | `memory-high=268435456` (256 MiB), `GOMEMLIMIT=80MiB` |
| Client / exit | Mobile on 5 GHz / 802.11ax Wi-Fi, no other client active; sing-box exit US (Kansas City, MO) |
| Tool | Speedtest.net, multi-connection |

| Run | Download | Upload | Idle ping | Loaded ping (down / up) |
| --- | --- | --- | --- | --- |
| 1 (peak) | **127.37 Mbps** | **81.19 Mbps** | 333 ms | 356 ms / 246 ms |
| 2 (low jitter) | 56.23 Mbps | 62.46 Mbps | 232 ms | 237 ms / 234 ms |

Run 2 is the repeat with the smallest change under load (+5 ms down, +2 ms
up), so the queue stayed short. Container RSS under load was about
**113.4 MiB** at roughly **0.7%** router CPU — which is why the older 96 MiB
ceiling throttled sing-box and 256 MiB does not.

## CHR (x86_64) — 1.3.34

Clean install test of the released `linux/amd64` image on CHR 7.25.2
(Hyper-V, AMD 2 vCPU, 1536 MiB RAM), second run included a full tunnel test.
The CHR system disk stays 89.2 MiB (CHR only auto-grows its system partition
on the very first boot), so the install used a second formatted 1 GiB virtual
disk. Its mount name is not stable across reboots (`sata2` became `sata1`) —
pass the current name as `MikDisk`, or leave `MikDisk` unset to auto-detect.

Findings worth knowing before a fresh CHR install:

- A fresh CHR has `container: no` in device-mode; enabling it needs
  `/system device-mode update container=yes` plus a VM stop/start to confirm
  (see [install](install.md)).
- A re-import after a failed first import now repoints the `/data` mount
  when its `src` is stale (this CHR measured the "prepare root dir" failure
  otherwise).
- Uninstall can stick on the veth removal ("in use by container" even with
  no container left, until a reboot). It now retries and warns instead of
  aborting, so the DNS restore still runs.

Results, image `ghcr.io/zebka/v2raymik:1.3.34`:

| Check | Result |
| --- | --- |
| Import + GHCR pull | completes, container starts; second disk 14% used after install |
| Panel | HTTP 200 on `:8081`; `state` reports 1.3.34 |
| Subscription + node test | parsed; 10 MB panel test code 204, exit US (hysteria2/sing-box) |
| Connect (US node) | ok; live probe 204 in 446 ms, DNS via tunnel |
| RouterOS healthcheck | `good` |
| Update check | current = latest = 1.3.34 |

Download test on the Turkey direct node (`Tr-Direct`, VLESS via the Xray
engine — the first Xray-path run on hardware; exit TR each time). The panel
reports the effective rate over the whole download, so bigger sizes read
higher. After connecting, three light-state probes through the tunnel
answered 204 in 420 ms, 284 ms and 346 ms:

| Size | Result (panel) |
| --- | --- |
| 10 MB | 53.6 Mbps |
| 50 MB | 70.9 Mbps |
| 99 MB | 124.3 Mbps |

RouterOS `free-memory` fell to 148.7 MiB with the tunnel up (under the
container's 256 MiB `memory-high` ceiling); CPU load was 4% at idle after
the connect.

## L009UiGS (arm64) — manual-scope test

Production L009UiGS (ARM64, 2×800 MHz, 512 MiB, RouterOS 7.25.2) with two
other containers already running, tested with scope `manual` (no mangle,
FastTrack or DNS changes) on the existing USB disk `usb1` (8 GiB, ~6.6 GiB
free). Existing containers and veths untouched throughout.

- Import + GHCR pull: ok; healthcheck `good`.
- Panel: HTTP 200 on `:8081`, version 1.3.34 (also reached over WireGuard).
- Subscription: 10 provider entries parsed.
- Connect (Tr-Direct): ok, probes 542 / 341 / 336 ms, DNS via tunnel.
- Router after test: 259.8 MiB free of 512 MiB, CPU 2% idle.

Panel download tests (all code 204, exit TR, unless noted; single sequential
runs — the 1400 row shows the run-to-run spread):

| Node | Engine | TUN_MTU | Size | Result |
| --- | --- | --- | --- | --- |
| Tr-Direct | xray | 1400 | 10 MB | 33.6 Mbps |
| Tr-Direct | xray | 1400 | 50 MB | 47.3, then 42.5 Mbps |
| Tr-Direct | xray | 1400 | 99 MB | 45.8 Mbps |
| Tr-Direct | xray | 1380 | 50 MB | 39.6 Mbps |
| Tr-Direct | xray | 1420 | 50 MB | 45.1 Mbps |
| Tr-Direct | xray | 1450 | 50 MB | 48.9 Mbps |
| Tr-Tunnel 2 | xray | 1400 | 10 MB | 31.4 Mbps |
| Tr-CF2 | sing-box | 1400 | 50 MB | timeout (code 0) |
| De-1 | xray | 1450 | 99 MB | 69.2 Mbps (exit DE) |

No MTU cliff in 1380–1450: the spread is within run-to-run variance, and the
ceiling is the 800 MHz CPU (the same Tr-Direct node read 124.3 Mbps at
99 MB on the CHR). The Tr-CF2 timeout is node/path-specific — Direct,
Tunnel 2 and De-1 all worked in the same session.

## hAP ax S (EN7562CT, arm32v5) — experimental test image

Borrowed hAP ax S (E62iUGS-2axD5axT, EN7562CT, 2 CPU, 512 MiB, RouterOS
7.24.8 long-term) behind a SIM-card modem — the uplink is mobile data, so
absolute numbers here are **not** comparable with the fiber numbers above.
Test image: `ghcr.io/zebka/v2raymik-armtest:armv5-86c96a8…` (port/armv5
branch, `MikScope manual`, USB disk `usb1`, TUN_MTU 1400). The container
package was not installed; it was fetched for 7.24.8 (arm package) and
installed with a reboot. Device-mode already allowed containers.

What was measured:

- Import + GHCR pull: completes; container starts; panel answers on
  `:8081` (via the WireGuard address). RouterOS healthcheck `good`.
- Subscription: 10 provider entries parsed (same sub as the CHR/L009 runs).
- Before the dnsutils fix in the armv5 image, every hostname node failed
  with `resolve failed` on both engines while the IP-literal subscription
  fetch (curl) worked — BusyBox on Alpine carried `nslookup`, Debian splits
  it out, and the armv5 Dockerfile missed it. Fixed in `fafe755`.
- After the fix, panel `state` first poll re-parsed the subscription; with
  the list cache (`53de84c`/`027c9d2`) a full state poll dropped from
  ~82 s to ~2.2 s on this CPU.
- Node tests (panel, 10 MB):
  - Tr-Direct (Xray): code 204, exit TR — 10.1 Mbps, then 12.9 Mbps at
    50 MB, 11.4 Mbps in the final cached-image run.
  - USA / NL (sing-box): `reality verification failed`.
  - Tr-CF2 (sing-box): `timed out after 8s`.
- REALITY attribution (confirmed after the runs above): the USA/NL failures
  are **not** an armv5 bug, not the node, not the SIM uplink and not the
  router clock (the clock was ~15.5 h behind during the first runs;
  correcting it to exact UTC repeated the identical sing-box failure, while
  the same USA link then passed **204 / US** when forced through Xray).
  Root cause is upstream `SagerNet/sing-box#4520`: official sing-box strips
  `X25519MLKEM768` from the REALITY ClientHello, while Xray servers
  >= 26.9.8 may require that group. USA and NL carry
  `support-x25519mlkem768`, so sing-box fails verification and Xray passes.
  Fixed by routing every `security=reality` vless/trojan link (and any
  truthy `support-x25519mlkem768`) to Xray and preserving `spx` as
  `spiderX` (`ffacadc` on `main`; `885f779` merge on `port/armv5`).
- Re-test on this device with the routing fix (1 MB panel tests, clock
  correct, SIM uplink):
  - Tr-CF1 (`security=tls`, `type=ws`, sing-box control): `timed out after 8s`.
  - FI: code 204, exit FI, 3.4 Mbps (now classified xray).
  - USA: code 204, exit US, 3.3 Mbps (now classified xray; previously
    `reality verification failed` via sing-box).
  - Tr-Direct: code 204, exit TR, 3.4 Mbps (xray regression pass).
- Connect fix re-test (image `armv5-a138311…`, `MikScope manual`, SIM uplink;
  operator-driven from the panel, screenshots recorded):
  - USA via **xray**: Connect succeeded — `Tunnel up`, probe ok 811 ms,
    DNS through tunnel, no problem reported.
  - Masoud-VPNy via **sing-box**: Connect succeeded — `Tunnel up`,
    probe ok 285 ms, DNS through tunnel, no problem reported.
  Both engines therefore connect on armv5 after the REALITY routing change
  and the Connect state-write fix (`a138311` merge; `b8070a8` on `main`).
  Connect takes ~10–15 s on this CPU.
- CPU: 0–1% load at idle (no active node), **50–60% observed under load,
  with peaks to ~70%** during panel/node tests (operator-observed in
  WinBox); 274–296 MiB free of 512 MiB — the CPU is not the bottleneck here;
  the SIM uplink and node paths are.
- Idle with a tunnel up (sing-box active, no test running): router CPU ~1%,
  free memory ~290 MiB of 512 MiB; inside the container `MemAvailable`
  ~421 MiB and cgroup `memory.current` ~10 MiB, with only `entrypoint.sh`,
  `httpd` and `sing-box` running.

So on real EN7562CT hardware the experimental armv5 image installs, serves
the panel, resolves hostnames (after `fafe755`), caches the list, and
tunnels through both engines: Xray (FI, USA and Tr-Direct above) and
sing-box (Masoud-VPNy Connect, above). The earlier sing-box REALITY failures are
attributed to upstream `SagerNet/sing-box#4520` (above), not to the armv5
build; the routing fix was re-tested on this device with FI, USA and
Tr-Direct all passing via Xray. The remaining sing-box control, Tr-CF1,
timed out over the SIM uplink and is recorded as measured. Do not quote the
Mbps figures as device capability.

## Not measured yet

- Upload and multi-stream throughput on CHR; iperf3 in either direction
  on the current build.
- Xray engine on the hAP ax3 (CHR, L009 and hAP ax S runs above are the Xray hardware runs).
- Boot time to first tunnelled packet, and ICMP latency to fixed targets.

## How to reproduce

```
# on the server
iperf3 -s

# through the tunnel, from a client behind the router
iperf3 -c <server> -P 1 -t 20
iperf3 -c <server> -P 4 -t 20
iperf3 -c <server> -P 1 -t 20 -R
```

Note the RouterOS version and the image tag with every run; a RouterOS
change can move these numbers more than the image can.
