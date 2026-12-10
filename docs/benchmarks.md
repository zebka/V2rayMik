# Benchmarks

> **Read this first.** The legacy numbers below were measured on the 1.0.x
> build — the five-file layout with the `iran-ips` split, sing-box only. Since
> 1.2.0 the gateway is full-tunnel, carries **two engines**, and has no ISP
> fallback; nothing here transfers automatically. The image is bigger (both
> cores) and uses more RSS. Re-measure on your own hardware before quoting any
> of this. A live 1.3.x run is recorded separately in
> [Current build: hAP ax3](#current-build-hap-ax3-13x); do not mix the two. The
> Xray engine path has a CHR run in the CHR section below; it has no ax3 run yet.

All numbers come from the reference device. Anything marked **TBD** has not been
measured and must not be quoted as a result.

## Reference device

| Item | Value |
| --- | --- |
| Device | MikroTik hAP ax³ (C53UiG+5HPaxD2HPaxD), arm64 |
| RouterOS | 7.25.1 |
| RAM | 1 GB |
| Storage | USB 2.0 SATA enclosure, ext4, 233 GB |
| Uplink | DHCP behind a modem (double NAT) |
| Exit | Xray over TCP (REALITY 8999, WebSocket 2087 via CDN, plain VLESS 8089/3010 all tested) |
| Split | `iran-ips` on RouterOS, `to-world` table |

## Footprint

| Metric | Value |
| --- | --- |
| Image, compressed | 17.5 MB (amd64 build; arm64 measured in Task 12) |
| Image, uncompressed layers | 64.6 MB (amd64 build) |
| Container RSS at idle | 10–17 MiB fresh, 21.3 MiB after a day of traffic |
| Container RSS under load (1.3.x, hAP ax3) | ~113.4 MiB at ~0.7% router CPU |
| Container size on disk (root-dir) | ~46 MiB |
| Boot to first tunnelled packet | TBD |

## Throughput

Measured with `iperf3` against the exit server, once per direction, single-stream
and four-stream. Record the CPU percentage during the run
(`/system resource print`).

| Test | Result |
| --- | --- |
| Download, 1 stream, from the router (`tool fetch`, 9.5 MiB) | **≈ 13 Mbps** |
| Download, 10 MB through the panel's own test (three nodes, TR) | **30–38 Mbps** |
| Download, 4 streams | TBD |
| Upload, 1 stream | TBD |
| Upload, 4 streams | TBD |
| CPU during download | TBD |

The first figure is a `tool fetch` of a 10 MB file through the tunnel, from the
router itself, on 7.25.1, on one early node. The second is the panel's speed test
on three later nodes (`/cgi-bin/test`: a short-lived Xray, a `generate_204`, then
a 10 MB download), which is a different method and a different path — treat both
as order-of-magnitude results, not as a spec. The container eats roughly none of
the link: the path is the limit.

### Reference: OpenVPN/TCP on the same box

Before Xray, the same device ran OpenVPN over **TCP 9443** to a Turkish server
(the ISP drops outbound UDP, so WireGuard and L2TP never connected):

| Test | Result |
| --- | --- |
| Download, `iperf3`, 1 stream | ~14 Mbps |
| Upload, `iperf3`, 1 stream | ~15.8 Mbps |
| Exit | `loc=TR`, verified with `cdn-cgi/trace` |

So 13–14 Mbps was the ceiling of that path at the time; the later Xray nodes
reached 30–38 on better paths. Upload and four-stream numbers are still to be
taken on either setup.

## Current build: hAP ax3 (1.3.x)

Measured on the full-tunnel 1.3.x image, not on the 1.0.x build described above.
The client was on Wi-Fi, the tunnel was in `sing-box`, and no other client was
active during the runs.

| Item | Value |
| --- | --- |
| Device | MikroTik hAP ax³ (arm64), RouterOS 7.25.1 |
| RAM | 1 GB |
| Storage | USB (`usb2`) |
| Scope | `list`, `192.168.30.0/24` on a separate Wi-Fi/bridge |
| TUN | `TUN_MTU=1400`, `TUN_STACK=mixed` |
| Memory limit | `memory-high=268435456` (256 MiB), `GOMEMLIMIT=80MiB` |
| Client | Mobile device on 5 GHz / 802.11ax Wi-Fi |
| Exit | `sing-box`, US (Kansas City, MO) |
| Tool | Speedtest.net, multi-connection |

| Run | Download | Upload | Idle ping | Loaded ping (down / up) |
| --- | --- | --- | --- | --- |
| 1 (peak) | **127.37 Mbps** | **81.19 Mbps** | 333 ms | 356 ms / 246 ms |
| 2 (low jitter) | 56.23 Mbps | 62.46 Mbps | 232 ms | 237 ms / 234 ms |

Run 1 is the peak observed on that path. Run 2 is the repeat with the smallest
change under load: +5 ms down and +2 ms up over idle, so the queue stayed short.
Both are two observations on one node and one client, not a rate to promise;
repeat the test on your own link.

### Memory and CPU under load

The container sat at about **113.4 MiB** RSS (`memory-current`) while serving
those runs, at roughly **0.7%** router CPU. That is the reason the older
96 MiB ceiling throttled `sing-box` under real traffic: 256 MiB leaves ample
headroom, and the router is nowhere near its CPU limit.

## CHR (x86_64) install test — 1.3.34

A clean install test on a current CHR, not a throughput claim: the point was
whether the released `linux/amd64` image installs and tunnels on x86 RouterOS
at all. Device: CHR 7.25.2 on Hyper-V, x86_64, AMD 2 vCPU, 1536 MiB RAM. The
CHR system disk stays 89.2 MiB (CHR only auto-grows the system partition on
its very first boot), so the install used a second, formatted 1 GiB virtual
disk mounted as `sata2` (`MikDisk "sata2"`).

Two CHR-specific prerequisites showed up here and are worth knowing before
any fresh install:

- A fresh CHR has `container: no` in device-mode (advanced mode still
  disables containers). Enabling it is a physical-confirmation change:
  `/system device-mode update container=yes`, then stop and start the VM
  (a guest reboot cancels it) within the activation timeout. Without it the
  import fails at `/container/add` with "not allowed by device-mode".
- If the first import aborts after creating objects (as above), a later
  re-import with a corrected `MikDisk` must also repoint the
  `MOUNT_MIK_DATA` mount: the mount created by the aborted import kept the
  old disk name and the container failed with "prepare root dir" until the
  mount `src` was corrected by hand. The import now repoints the mount when
  its `src` differs from the current data dir.
- Uninstall on this CHR stopped at the veth removal: with the container
  already removed, `/interface veth remove` kept answering "in use by
  container" (even disabled) — a reboot is what releases it. The uninstall
  now retries the removal and then warns and continues, so the DNS restore
  and the `MikMode` reset are no longer skipped when the veth sticks. The
  leftover `veth-mik` was removed after a reboot.

Results on this CHR, image `ghcr.io/zebka/v2raymik:1.3.34`:

| Check | Result |
| --- | --- |
| Import with `MikDisk` on the second disk | completes; pull from GHCR, container starts |
| Disk use after install (`sata2`, 1 GiB) | 14% used, 876 826 624 bytes free |
| Panel on `:8081` | HTTP 200; `state` reports version 1.3.34 |
| Subscription load through the panel | 1 hysteria2 entry parsed |
| Node test (10 MB, panel) | code 204, exit country US, sing-box |
| Connect | ok; `tun` up, live probe 204 in 446 ms, DNS via tunnel |
| RouterOS healthcheck | `good` |
| Update check | current = latest = 1.3.34, no update offered |

RouterOS `free-memory` fell to 148.7 MiB with the tunnel up (the container
runs under its 256 MiB `memory-high` ceiling); CPU load was 4% at idle after
the connect.

### Download test on the Turkey direct node — 1.3.34

A second run on the same CHR used a provider subscription with a direct
Turkey node (`Tr-Direct`, VLESS via the **Xray** engine — the first Xray-path
run on hardware, and a clean install from `main`, mount renamed to `sata1`
after the reboot in between; CHR disk mount names are not stable across
reboots, hence the validation list in the import error). Panel download
tests, one sequential run per size on the same node, exit country TR each
time; the panel reports the effective rate over the whole download, which
is why the bigger sizes read higher:

| Size | Result (panel) |
| --- | --- |
| 10 MB | 53.6 Mbps |
| 50 MB | 70.9 Mbps |
| 99 MB | 124.3 Mbps |

After connecting that node, three consecutive light-state probes through
the tunnel answered 204 in 420 ms, 284 ms and 346 ms, with DNS via tunnel
and no reported problem. These are single-run panel numbers on one node
from one host network — order-of-magnitude evidence for the CHR/x86 path,
not a rate to promise. Upload and multi-stream were not measured here; the
hAP ax3 section above remains the throughput reference.

## Latency

| Test | Result |
| --- | --- |
| ICMP 8.8.8.8 through the tunnel | TBD |
| ICMP 1.1.1.1 through the tunnel | TBD |
| RTT to the exit server, direct | TBD |

## How to reproduce

```
# on the server
iperf3 -s

# through the tunnel, from a client behind the router
iperf3 -c <server> -P 1 -t 20
iperf3 -c <server> -P 4 -t 20
iperf3 -c <server> -P 1 -t 20 -R
```

Note the RouterOS version and the image tag with every run; a RouterOS change can
move these numbers more than the image can.
