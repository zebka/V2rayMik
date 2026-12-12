# V2rayMik

**sing-box** and **Xray** gateway for MikroTik RouterOS. One container, one LAN panel, and no Winbox needed to switch nodes.

[![build](https://github.com/zebka/V2rayMik/actions/workflows/build.yml/badge.svg)](https://github.com/zebka/V2rayMik/actions/workflows/build.yml)
[![Docker Hub](https://img.shields.io/docker/pulls/azebka/v2raymik)](https://hub.docker.com/r/azebka/v2raymik)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![فارسی](https://img.shields.io/badge/readme-%D9%81%D8%A7%D8%B1%D8%B3%DB%8C-0a7)](README.fa.md)

![Packet flow: LAN device → RouterOS → v2raymik container → your node → Internet, with selected traffic sent to the fail-closed mik-tunnel table](docs/images/overview.jpg)

## Quick Install

**Start with the Setup Generator: <https://zebka.github.io/V2rayMik/>**

1. Open the generator, choose a scope (`lan`, `list`, `all`, or `manual`) and your disk/registry options.
2. Copy the generated commands into the RouterOS Terminal and run the import.
3. Open `http://<router>:8081/` on a LAN device, paste a subscription or link, press **Test**, then **Connect**.

The generator only writes `:global` lines, nothing is sent to a server. Re-running the import is the upgrade path.

Requires RouterOS 7.24+ with the **container** package, an external disk, and a node you already run.

## Scope

| Scope | Tunneled traffic | Router management |
| --- | --- | --- |
| `lan` (recommended) | all private LAN clients, with DNS redirected into the tunnel | stays on the main table |
| `list` | only the IPs in `mik-clients` (editable live in Winbox) | stays on the main table |
| `all` | LAN and router output, the 1.3.x default | tunneled |
| `manual` | nothing automatically, you write your own rules | untouched |

## Uninstall

Set the mode to `uninstall` and re-import. The script removes the container, veth, table, routes and rules it created, then resets `MikMode` so a fresh install works in the same terminal.

```rsc
:global MikMode "uninstall"
/import file-name=v2raymik.rsc
```

## Supported hardware

This project is built for **ARM64 (armv8)** and **AMD64 (x86_64)**. **ARMv7**
and **ARMv5** builds (the EN7562CT CPU) exist as experimental test images
only. Devices we have actually tested carry a ✅.

> 🧪 **ARMv5 / EN7562CT is experimental.** Before installing on any ARMv5
> device, read the [benchmarks](docs/benchmarks.md) section for the hAP ax S
> run — CPU behaviour, the SIM-uplink caveat, and what did and did not work
> are recorded there. Running it on a borrowed or production router is your
> responsibility.

All four architectures need USB or microSD storage for the container
layers and `/data`; devices without an expansion slot (⚠️ above) cannot run
this project even when the CPU matches an image.

| Architecture | MikroTik devices | Status |
| --- | --- | --- |
| **ARMv8 (arm64)** | ✅ hAP ax3, ✅ L009UiGS, Chateau ax, RB5009, CCR2004, CCR2116, ⚠️ hAP ax2, ⚠️ cAP ax, ⚠️ wAP ax | **Supported** — released image |
| **ARMv7 (arm32v7)** | hAP ac2, hAP ac3, RB450Gx4, RB3011, RB4011, ⚠️ hAP ax lite, ⚠️ Audience, ⚠️ wAP ac, ⚠️ cAP ac | Experimental — test images from the `port/armv5` branch (`ghcr.io/zebka/v2raymik-armtest`) |
| 🧪 **ARMv5 (armel, EN7562CT)** | ✅ hAP ax S, hEX Refresh, hEX S (2025) | Experimental — test images only; first hardware run done (install, panel, Xray tunnel over a SIM uplink; sing-box REALITY nodes failed) — **read [benchmarks](docs/benchmarks.md) first** |

⚠️ = no USB/microSD expansion slot. Those models cannot take the external
disk this project needs, so they are not suitable here even though their CPU
architecture matches an image.

CHR (x86_64) needs no row: tested end-to-end on CHR 7.25.2 (Hyper-V) —
install, panel and tunnel with panel downloads up to 124 Mbps; full numbers
in [benchmarks](docs/benchmarks.md).

## Versions and protocols

| Engine | Version | Protocols |
| --- | --- | --- |
| sing-box | 1.14.4 | VLESS, VMess, Trojan, Shadowsocks, Hysteria2, TUIC, AnyTLS |
| Xray | 26.11.9 | VLESS, VMess, Trojan for links that need `xhttp`/`splithttp` or VLESS `encryption=…` |

Transports: TCP, WebSocket, gRPC, HTTPUpgrade; `xhttp`/`splithttp` run through Xray. TLS and REALITY work on both engines. One node is active at a time and the panel picks the engine from the link. These are the versions pinned in the current release ([`build.yml`](.github/workflows/build.yml)); [architecture](docs/architecture.md) explains which link goes to which engine.

## Docs

- [Install, upgrade, mirrors, rollback](docs/install.md)
- [LAN panel: subscriptions, testing, switching](docs/panel.md)
- [Packet flow and engines](docs/architecture.md)
- [Troubleshooting](docs/troubleshooting.md)

## License

MIT.
