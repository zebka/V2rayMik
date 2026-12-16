# Moving from 1.0.x to 1.2.x

<!-- old-name-start -->
The 1.2.x series renames and restructures everything: the five import files
became one `router/v2raymik.rsc`, the `iran-ips` split is gone, the panel is
passwordless, and the engine is sing-box (with Xray for the nodes sing-box
cannot speak).

## Steps

1. `:global MikMode "uninstall"`, then import the *new* `router/v2raymik.rsc`.
   Its uninstall also removes the objects the old scripts created (table
   `to-world`, routes `mik-world`/`mik-fallback`, the old MSS rules, the
   `iran-ips` address-list entries in `router-direct`, `MOUNT_MIK_DATA`).
   You do not need the old scripts.
2. Open a new terminal (`MikMode` stays `uninstall` in that one), then
   `/import file-name=v2raymik.rsc` installs the new shape.
3. The old `state.json` is not carried over; pick the node again in the
   panel.

The old `/usb2/xray-gw` and `/usb2/xray-data` directories are not touched.
<!-- old-name-end -->

## What changed

- The image is now **sing-box + Xray**, not sing-box alone.
- The `iran-ips` address-list is gone. The tunnel carries everything.
- `MikFailOpen` / `MikFallbackGw` are gone: when the tunnel is down, traffic
  is dropped (fail-closed).
- The LAN panel has no password — anyone on the LAN can switch the node.
- `MikTable`, `MikRefreshRouterDirect` are gone (table name is fixed:
  `v2raymik-tunnel`).
- The auto-route scheduler and `cgi-bin/health` are gone.
- `ADMIN_PASSWORD` / `MikAdminPassword` are gone; sessions, cookies and the
  login page are gone.
- The `v2raymik.rsc` file installs and uninstalls in one import.
- `MikScope` selects how much traffic is routed. The import still defaults to
  `all`, which is the behaviour of the 1.3.x releases. Re-importing with a
  different scope only rebuilds rules; the container and the selected node are
  kept. Existing connections keep their old route until closed.

The full list of changes is in `CHANGELOG.md`.

## Renamed objects (pre-1.4.2 -> 1.4.2)

Every RouterOS object this project creates now carries the full project name:

| Before | After |
|---|---|
| comments `mik: ...` | `v2raymik: ...` |
| routing table `mik-tunnel` | `v2raymik-tunnel` |
| lists `mik-private`, `mik-clients` | `v2raymik-private`, `v2raymik-clients` |
| connection mark `mik-conn` | `v2raymik-conn` |
| mount list `MOUNT_MIK_DATA` | `MOUNT_V2RAYMIK_DATA` |
| tmp dir `<disk>/tmp` | `<disk>/v2raymik-tmp` |
| default veth `veth-mik` | `veth-v2raymik` |

Re-importing the 1.4.2 `router/v2raymik.rsc` (with the same `:global` block
as before) migrates a 1.4.1 install in place: the container is repointed at
the new mount list and veth (two short stops, ~3 s), the old routes, lists,
rules, veth and tmp dir are removed, and the container keeps its root-dir,
`/data` and chosen node. A custom `$MikVeth` set by hand is left alone.
`MikMode "uninstall"` removes both the new and the old names.
