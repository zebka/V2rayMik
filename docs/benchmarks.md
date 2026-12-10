# Benchmarks

Measured numbers only, on the two devices below. Everything is a single-run
observation on one node and one link — re-measure on your own hardware before
quoting any of it. Image tag and RouterOS version are noted with each run.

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

## Not measured yet

- Upload and multi-stream throughput on CHR; iperf3 in either direction
  on the current build.
- Xray engine on the hAP ax3 (CHR and L009 runs above are the Xray hardware runs).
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
