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

## Supported hardware

| Platform | Status |
| --- | --- |
| ARM64 (armv8) MikroTik — e.g. hAP ax family | **Supported.** This is the released image (`linux/arm64`). Measured on a hAP ax3 with RouterOS 7.25.1, plus a manual-scope install test on an L009UiGS; see [benchmarks](docs/benchmarks.md). Any arm64 RouterOS 7.24+ device with the container package and a disk should work in principle, and reports from other models are welcome. |
| AMD64 (x86 / CHR) | Released image (`linux/amd64`) for CHR and x86 systems; tested end-to-end on CHR 7.25.2 (Hyper-V, x86_64) — see [benchmarks](docs/benchmarks.md). |
| ARMv7 and ARMv5 (armel) | **Experimental.** Test images are built from the `port/armv5` branch (`ghcr.io/zebka/v2raymik-armtest`) and are not part of a production release yet; hardware validation (EN7562CT) is still pending. |

## Uninstall

Set the mode to `uninstall` and re-import. The script removes the container, veth, table, routes and rules it created, then resets `MikMode` so a fresh install works in the same terminal.

```rsc
:global MikMode "uninstall"
/import file-name=v2raymik.rsc
```

## Scope

| Scope | Tunneled traffic | Router management |
| --- | --- | --- |
| `lan` (recommended) | all private LAN clients, with DNS redirected into the tunnel | stays on the main table |
| `list` | only the IPs in `mik-clients` (editable live in Winbox) | stays on the main table |
| `all` | LAN and router output, the 1.3.x default | tunneled |
| `manual` | nothing automatically, you write your own rules | untouched |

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
