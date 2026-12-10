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

Released images: `linux/arm64` (ARMv8 MikroTik) and `linux/amd64` (x86 / CHR).
Any RouterOS 7.24+ device with the **container** package and a disk should
work; below are the devices actually tested. Reports from other models —
with RouterOS version and architecture — are welcome.

### Tested devices

| Device | Arch | RouterOS | Tested |
| --- | --- | --- | --- |
| hAP ax3 | arm64 | 7.25.1 | Full tunnel (`list` scope); up to 127 Mbps down / 81 Mbps up, ~113 MiB RSS under load |
| L009UiGS | arm64 | 7.25.2 | Manual-scope install beside existing containers; panel, tunnel connect, downloads 34–69 Mbps by node |
| CHR (Hyper-V VM) | x86_64 | 7.25.2 | End-to-end install on a second disk; panel downloads up to 124 Mbps |

Full numbers and caveats: [benchmarks](docs/benchmarks.md).

**Experimental:** ARMv7 and ARMv5 images are built from the `port/armv5`
branch (`ghcr.io/zebka/v2raymik-armtest`) and are not part of a production
release yet; EN7562CT hardware validation is still pending.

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
