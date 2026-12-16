# Changelog
## 1.4.2 - 2026-12-16

### Changed

- **Every router object now carries the full project name.** Comments are
  `v2raymik: ...` instead of `mik: ...`, the routing table is
  `v2raymik-tunnel` (was `mik-tunnel`), the address lists are
  `v2raymik-private` / `v2raymik-clients`, the connection mark is
  `v2raymik-conn`, the mount list is `MOUNT_V2RAYMIK_DATA`, the tmp dir is
  `v2raymik-tmp`, and the default veth is `veth-v2raymik`. No behaviour
  changes: same rules, same scope logic, same panel.

### Upgrade

- Nothing to do. Re-importing the new `v2raymik.rsc` on a 1.4.1 install
  migrates the names in place: the old table routes move to
  `v2raymik-tunnel`, user entries in `mik-clients` are folded into
  `v2raymik-clients`, the old mount list is folded into
  `MOUNT_V2RAYMIK_DATA`, the container is repointed at the new mount list
  and `veth-v2raymik` (two short stops, about 3 s), the old `mik:` rules,
  lists, veth and tmp dir are removed, and the rebuilt rules carry the new
  comments. The container keeps its root-dir, `/data` and chosen node.
  `MikMode "uninstall"` removes both the new and the old names. If you
  changed the objects by hand (a custom `$MikVeth`, container name or your
  own rules pointing at `mik-tunnel` / `mik-private`), update those
  references to the `v2raymik-*` names after the re-import.

## 1.4.1 - 2026-12-12

### Added

- **All four architectures in one release manifest** (`linux/amd64`,
  `linux/arm64`, `linux/arm/v7`, `linux/arm/v5`): the EN7562CT (`armel`)
  build from `port/armv5` is merged and ships alongside the Alpine builds
  under the same `<version>`/`latest` tags on GHCR and Docker Hub.
  Intermediate per-build tags (`<version>-alpine`, `<version>-armv5`) also
  exist in each registry; they are assembly inputs for the manifest, not
  separate releases.
- **`MikMemoryHigh` / `MikGoMemLimit` knobs.** The container ceiling
  defaults to 256 MiB; set `MikMemoryHigh "134217728"` on 256 MiB routers
  (the setup generator's Router RAM selector does this), which also caps
  the Go heap at `48MiB` automatically. See `docs/install.md`.
- The generator gained a **Router RAM** selector (1 GB+ default, 512 MiB
  hint, 256 MiB → ceiling line) and both READMEs now state the USB/microSD
  requirement explicitly.

### Fixed

- **REALITY nodes route to Xray** (carried from 1.3.35): upstream sing-box
  strips `X25519MLKEM768` from the REALITY ClientHello
  (`SagerNet/sing-box#4520`), so every `security=reality` vless/trojan link
  (and any truthy `support-x25519mlkem768`) now goes to Xray with `spx`
  preserved as `spiderX`.
- **Connect no longer answers "cannot write state" on armv5**: the write
  passes the label as `--arg lbl` (jq 1.6 treats `label` as a reserved
  word) and an empty/corrupt previous `state.json` normalizes to `null`
  instead of failing `--argjson`. Covered by `connect-state.t.sh` on
  amd64 and armv5.
- Versioned subscription-list cache (`v2:<md5>`) and dash/mawk portability
  fixes from 1.3.35 are included unchanged.

### Upgrade

- If a REALITY node is already active in `/data/state.json` under `sing-box`,
  reselect/re-connect it once in the panel after updating so `state.json`
  switches it to `xray`.

## 1.3.35 - 2026-12-12

### Fixed

- **REALITY nodes route to Xray.** Upstream sing-box strips `X25519MLKEM768`
  from the REALITY ClientHello (`SagerNet/sing-box#4520`), while Xray servers
  >= 26.9.8 may require that group — plain REALITY vless links therefore
  failed with `reality verification failed` while the identical link passed
  via Xray (measured on EN7562CT hardware with the clock corrected). Every
  `security=reality` vless/trojan link, and any link with a truthy
  `support-x25519mlkem768`, now goes to Xray (including links that omit the
  flag on ML-KEM servers); `spx` is preserved as `spiderX`. Trojan REALITY
  without `pbk` now fails explicitly instead of silently downgrading to TLS.
- **Subscription-list cache is versioned (`v2:<md5>`).** Engine routing is
  part of what a cached row means, so the cache rebuilds once after this
  update instead of serving stale `sing-box` tags for links that now route
  to Xray.
- **Portable `%XX` decoding and Clash parsing on dash/mawk** (Debian armv5):
  `url_decode`/`urldecode` no longer rely on `printf %b` or awk
  `sprintf("%c")` tables, the Clash stage feeds its loop from a temp file,
  and empty decode pipelines no longer abort `set -e` callers.
- Re-imports now repoint the `/data` mount when its `src` no longer matches
  the current disk (mount renamed after a reboot, or `MikDisk` corrected
  after a failed first import). Previously the stale path made the container
  fail to prepare its root dir. Measured on a CHR 7.25.2 test install; see
  the CHR section in `docs/benchmarks.md`.
- Uninstall no longer aborts when the veth remove sticks: on CHR 7.25.2 the
  removal kept answering "in use by container" after the container was gone
  (until a reboot), which skipped the DNS restore. The uninstall retries,
  then warns and continues.

### Upgrade

- If a REALITY node is already active in `/data/state.json` under `sing-box`,
  reselect/re-connect it once in the panel after updating so `state.json`
  switches it to `xray`. Displayed engine tags and new connects pick up the
  routing change immediately; the stored outbound does not rewrite itself.

## 1.3.34 - 2026-12-09

### Added

- The panel title links to the project page (in `#3483fb`) and the container
  version links to that release's CHANGELOG page on GitHub.

## 1.3.33 - 2026-12-09

### Added

- Optional panel password. Set `MikAdminToken` on the router (empty by
  default, so existing installs do not change) and the panel asks for the
  token once per browser; every CGI then requires the `X-Admin-Token`
  header. All POSTs also require `X-Requested-With: XMLHttpRequest`, which
  stops cross-origin form posts from switching nodes. RouterOS re-import
  required to pick up the `MikAdminToken` knob (image-only update keeps the
  old no-password behaviour).
- Panel config list can be searched by name or host and filtered by protocol
  or exit country.
- Panel Health shows the pinned endpoint and one live `generate_204` probe
  through the tunnel (code and latency) instead of only "tun exists".
- Dead-node alert in the panel: it polls the light state every 30 s and,
  while the probe fails, shows a red banner, marks the tab title and offers
  one opt-in browser notification per episode. It never switches nodes
  automatically.
- sing-box JSON profiles and Clash subscriptions are accepted: both are
  translated to share links on load, so Test and Connect work unchanged.
- AnyTLS share links (`anytls://`) parse to a sing-box outbound.
- Releases whose CHANGELOG section says "re-import required" are flagged by
  the panel's update check, which then shows the RouterOS import line next
  to the repull commands. GitHub release bodies now carry the version's
  CHANGELOG section so the flag reaches the panel.

## 1.3.32 - 2026-12-09

### Fixed

- The panel can load a subscription while the active node is dead. `sub` and
  `update` used to trust `status.json` `.up`, but that only says the TUN and its
  routes are installed: a dead node keeps `.up=true`, so the fetch stayed in the
  broken tunnel until it timed out (incident 2026-12-08). Both now probe real
  traffic through the tunnel and, when it fails, fetch over the direct egress,
  binding the connection to the container's NIC (and the resolver too, where the
  image's libcurl supports `--dns-interface`). IP-literal subscription URLs like
  the one in the incident now load with the node down.
- A dead node no longer takes the panel down with it. The RouterOS healthcheck
  still marks the container unhealthy, but `stop-on-unhealthy` is off: together
  with `restart-policy=always` it restarted the container forever (183 times in
  the incident) and the panel runs inside that same container. The tunnel stays
  fail-closed (no ISP fallback); a crashed process is still restarted.

## 1.3.31 - 2026-11-26

### Fixed

- The panel's "Check for update" command now sets `remote-image` to the new
  release before running `/container/repull`. A bare repull kept the old
  `remote-image` and could restore the previous release. The Docker Hub mirror
  image is named in the same command block.

## 1.3.30 - 2026-11-26

### Fixed

- The healthcheck no longer contains escaped quotes or `$` expansions. RouterOS
  7.25.1 rewrote `\"` into commas inside `healthcheck-cmd`, which broke the
  shell with `syntax error: unterminated quoted string`. The unconfigured check
  now uses `env | grep` for `NODE_LINK` instead.
- The 256 MiB `memory-high` limit is confirmed on the hAP ax3: the container
  now runs at about 113 MiB and 0.7% CPU, so the previous 96 MiB limit was
  throttling `sing-box`.

## 1.3.29 - 2026-11-26

### Fixed

- The supervisor logs the "no usable config yet" notice once per unconfigured
  wait state instead of every 10 seconds, so it no longer fills the router's
  bounded log ring while a node is being added in the panel.
- The container healthcheck passes before a node is configured. RouterOS no
  longer counts failed tries and restarts the container and panel while the
  user is still configuring it. With a node configured, the check is unchanged:
  `tun0`, `pidof sing-box`, and a `generate_204` request.
- The generator writes `#` comments and a directly runnable import line, which
  RouterOS accepts; the DNS redirect rules use
  `in-interface=("!" . $MikVeth)` instead of the invalid `!=` argument form.

## 1.3.28 - 2026-11-26

### Added

- `MikScope` selects how much traffic the router routes: `all` (the previous
  full-tunnel behaviour and still the default), `lan`, `list` and `manual`.
  `MikSrcAddress` supplies the client IPs/CIDRs for `list`; the import writes
  them into a `mik-clients` address-list that can be edited live in Winbox.
  `MikTouchDns` overrides the DNS default with a warning.
- `lan` and `list` redirect UDP/TCP port 53 from their selected clients into
  the tunnel so DNS answers are not poisoned, without changing `/ip dns` or
  marking router output. Winbox, SSH and WireGuard stay on the main table.
- `mik: forward to container` accepts traffic to the veth above the first
  forward drop, so a strict forward chain does not make the panel unreachable.

### Changed

- Re-import normalizes every mode-sensitive rule before adding the current
  mode's rules back, so switching scope leaves no old marks or DNS redirects.
- FastTrack originals are restored property by property, using `unset` for
  values that were empty; saved DNS values now include `allow-remote-requests`.
- The browser generator defaults to `lan` and can emit `MikScope` and
  `MikSrcAddress`. Documentation recommends `lan` or `list` for routers that
  are managed remotely; the import file itself keeps `all` as its default.

## 1.3.27 - 2026-11-26

### Changed

- The healthcheck uses `pidof sing-box` instead of `pgrep`, which the image's
  busybox build does not always ship. `memory-high` is set to 256 MiB, and
  the re-import path now sets it on an existing container as well.
- Updating an existing 1.3.26 install to the 1.3.27 image needs one of two
  steps: `uninstall` then `install` again, or
  `/container set v2raymik remote-image=ghcr.io/zebka/v2raymik:1.3.27` followed
  by `/container/repull v2raymik`. A plain re-import keeps the current image.

### Fixed

- **A crashed engine is detected at once.** A dead child stays a zombie until
  it is reaped, and `kill -0` still succeeds on a zombie, so the supervisor
  kept waiting on it. It now checks the process state as well, and reaps both
  engines after each stop.
- **A bad node no longer restarts the whole container.** An invalid
  configuration from a node is logged and the supervisor keeps running, so the
  panel can roll `state.json` back to the last good node.
- **Stability on the MikroTik hAP ax3 (1 GB RAM).** The tunnel's
  `udp_timeout` is one minute, the Go runtime memory limit is 80 MiB, and
  subscription fetches fall back to the direct interface while the tunnel is
  down.

## 1.3.26 - 2026-11-17

### Changed

- The image is pinned to the version of the repository and the pull goes to
  GitHub Container Registry first. The fallback to an Iranian Docker Hub
  mirror now names the Docker Hub repository as well, because a Docker Hub
  mirror serves the Docker Hub namespace and has never heard of
  `ghcr.io/zebka/v2raymik`. A `main` build publishes the version tag only
  while it is still free, so a released tag is never overwritten by later
  unreleased code.
- A pull that dies half-way is asked for again once, before the fallback
  registry is used.
- The import prints the checks to run afterwards: the tunnel MTU, the
  connection mark, the fasttrack rule, and the connection table.

### Fixed

- **The tunnel's MTU is 1400, not 1500.** The transport adds its own header,
  so a 1500-byte inner packet no longer fits a 1500-byte WAN MTU and is
  dropped or fragmented. The router's MSS clamp only covers TCP that enters
  from the LAN; it does not cover UDP inside the tunnel, so it could not
  cover this. Small pages loaded while large downloads and speed tests hung.
  `TUN_MTU` is now set on the container and `MikTunMtu` overrides it.
- **The healthcheck makes a request.** It looked only for `tun0`, which says
  the process is alive, not that the tunnel carries anything. It now also
  fetches `http://www.gstatic.com/generate_204`. One request is not a
  throughput test — a healthy container can still be too slow for big
  downloads.
- **Fasttrack can no longer route around the tunnel.** RouterOS's
  `defconf: fasttrack` rule skipped the firewall for established connections,
  and those connections never got the routing mark, so they left through the
  WAN. The import now marks connections (`mik-conn`) and limits fasttrack to
  connections that carry no mark. Uninstall puts RouterOS's rule back the way
  it was.
- **The fallback registry really turns the certificate check off.** The log
  said it did; the container was added with `check-certificate=yes`.

## 1.3.25 - 2026-11-15

### Added

- The panel now explains the test under the size selector, as a collapsed
  "How the test works" section: per-link engine on 127.0.0.1:10800, resolver
  with private answers refused, /32 bypass, generate_204 check, the picked
  download size, and the exit country.

## 1.3.24 - 2026-11-15

### Removed

- The 100 MB and 200 MB speed-test sizes. Cloudflare's `__down` endpoint
  refuses those in one request, and offering them made the test 2–4x slower
  for little extra information over 99 MB. The choices are now 10, 50 and
  99 MB (default 50).

## 1.3.23 - 2026-11-15

### Removed

- "Test all" and "Cancel" are gone from the panel. Each config has its own
  **Test** button; testing a large list in one shot burned too much traffic
  (10 × 200 MB before).

## 1.3.22 - 2026-11-15

### Added

- 99 MB speed-test size in the panel.

### Fixed

- 100 MB and 200 MB speed tests silently reported no speed. Cloudflare
  refuses `__down` for bytes ≥ 100,000,000 with a 403 (a 1-byte body), so the
  measured rate was ~0 and the panel showed only the delay. Sizes at or above
  100 MB are now downloaded in 99,999,000-byte chunks and the rate is the
  summed bytes over the summed time.
- The fixed 60 s speed-download limit would not have fit a 100–200 MB test.
  The limit now scales with the size (about 1 s per MB plus 30 s of ramp,
  capped at 240 s).

## 1.3.21 - 2026-11-15

### Added

- The panel now lets you pick the speed-test size: 10, 50, 100 or 200 MB
  (default 50). The choice is remembered in the browser. With a small file the
  test ends while the link is still ramping up, so the number underestimates
  the node; a larger file measures the steady rate. Bigger files use more
  traffic: `Test all` on 10 nodes at 200 MB is ~2 GB.
- The speed-download time limit now scales with the chosen size (about 1 s per
  MB plus 30 s of ramp, capped at 240 s) instead of a fixed 60 s, which a
  100–200 MB test could not finish.

## 1.3.20 - 2026-11-14

### Changed

- The speed test downloads 50 MB (was 10 MB). Set `SPEED_BYTES` to change it.
  The time limit rose from 15 s to 60 s, so slow nodes are not reported as
  failures. A 50 MB download on a 10 Mbps node takes about 40 s.

## 1.3.19 - 2026-11-14

### Fixed

- "a test is already running" stayed after a test was cut off, for example by
  reloading the page. The lock is now released when its owner has exited, and
  a test releases it on any exit.
- The endpoint resolver could pin a private address (such as `10.10.34.35`)
  from a poisoned local resolver. Private and reserved answers are now
  skipped, and the public resolvers `1.1.1.1` and `8.8.8.8` are asked too.

## 1.3.18 - 2026-11-14

### Fixed

- Long error text in a config row pushed the Test and Connect buttons out of
  place. The result now sits on its own line under the config info and wraps.

## 1.3.17 - 2026-11-14

### Changed

- Health card: removed "Up since". Tunnel up/down is shown in the status row.

## 1.3.16 - 2026-11-14

### Fixed

- Health card "Up since" stayed at `0 s ago`. The supervisor rewrites the
  status file on every step, so its timestamp was always recent. The panel now
  shows the time only while the tunnel is up.

## 1.3.15 - 2026-11-14

### Fixed

- The import fallback used `focker.ir`, which does not work for this project.
  It now uses `docker.arvancloud.ir`, which was confirmed to pull on RouterOS
  7.25.1 with certificate checks off.
- `docs/install-side-load.md` no longer lists `focker.ir`.

### Known limit

- A manual `/container/repull` does not fall back to another registry. The
  fallback only runs on a fresh import. Switch `registry-url` by hand for a
  repull.

## 1.3.14 - 2026-11-14

### Added

- **Ready-to-run update command.** When the panel finds a newer release, it
  shows `/container/repull` for the container with a Copy button. Nothing runs
  on its own.
- **Health card.** Shows how long the tunnel has been up, the last problem the
  supervisor recorded (`tun-not-ready` or `route-not-installed`), and whether
  DNS is set to go through the tunnel.

### Changed

- The panel no longer shows the "LAN only" subtitle.

## 1.3.13 - 2026-11-14

### Fixed

- **Poisoned DNS answers.** The router resolved names through its own upstream,
  outside the tunnel, so the answers could be forged and the tunnel dialed a
  wrong address. The router's DNS now uses `1.1.1.1` and `8.8.8.8`, which go
  through the tunnel, and its cache is flushed. Uninstall restores the old
  servers.
- **DNS inside the tunnel.** sing-box now answers DNS itself through the proxy
  (`hijack-dns`), so a query from a LAN client is not resolved locally.

Tested against the real sing-box 1.14.4 config check. Not yet tested on a
router.

## 1.3.12 - 2026-11-14

### Changed

- Panel header: removed the "LAN only · no password" line.

## 1.3.11 - 2026-11-14

### Changed

- Panel layout: a compact status line, a small versions line, the subscription
  form folded away under a heading, and configs as plain rows with dividers
  instead of boxed cards.

## 1.3.10 - 2026-11-14

### Fixed

- The panel's `testing...` badge no longer shows when no test is running.

## 1.3.9 - 2026-11-14

### Added

- **Versions in the panel.** The Versions card shows the container version,
  sing-box and Xray. The sing-box and Xray versions are written into the image
  at build time.
- **Check for update** in the panel. It asks GitHub for the newest release and
  says whether it is newer than the container. It only reads; update with
  `/container/repull` on the router.

### Changed

- The panel uses one card layout on desktop and phone. Configs are cards
  instead of a table.

## 1.3.8 - 2026-11-14

### Added

- **Automatic registry fallback on a fresh install.** The import pulls from the
  official registry first. If the image has not started after the wait, it
  switches to `MikRegistryFallback` (default `https://docker.arvancloud.ir`), recreates the
  container and starts it again. It only runs when you did not set
  `MikRegistryUrl` yourself and only on a fresh container. Set
  `:global MikRegistryFallback ""` to turn it off.

  Not yet tested on a router.

## 1.3.7 - 2026-11-14

### Changed

- **Waiting for a node says what to do.** Instead of `missing-config: neither
  NODE_LINK nor ... is set`, the log now reads `no node configured yet: open
  http://<router LAN address>:8081/ , add a subscription or node link, and the
  tunnel starts`. It repeats until a node is set, as before.

## 1.3.6 - 2026-11-14

### Changed

- **Uninstall removes what install created on disk:** the container's image
  store, `tmp`, the `v2raymik-data` folder (subscription and chosen node), the
  `MikDisk` global and the `v2raymik.rsc` file itself. The last one means a
  reinstall fetches the file again, which is what the install command does.

## 1.3.5 - 2026-11-14

### Fixed

- **Disks are detected by their real file type.** RouterOS lists a whole
  drive such as `pcie1` or `usb2` with type `disk`, not `directory`, so the
  auto-detect never matched it and fell back to `flash`. Both types are now
  accepted, in the detect, the explicit `MikDisk` check and the error's list
  of existing mounts.

## 1.3.4 - 2026-11-14

### Fixed

- **A PCIe or NVMe disk is detected.** Auto-detect did not know `pcie1` (and
  `pcie2`), so on a router with an M.2/PCIe disk the container, its data and
  the image landed on the small internal flash. `pcie1`/`pcie2` are now
  candidates, ahead of flash.

## 1.3.3 - 2026-11-14

### Fixed

- **Uninstall no longer aborts on a container that is still stopping.** The
  1.3.2 wait checked the container's state once and then removed it anyway.
  Uninstall now retries the removal for up to 40 seconds and stops with a
  clear message if the container never goes away.

## 1.3.2 - 2026-11-14

Reinstall works straight after an uninstall, in the same terminal.

### Fixed

- **Uninstall then install no longer fails.** `:global MikMode "uninstall"`
  stayed set in the terminal, so the next import ran the uninstall again and
  never installed. The uninstall now resets `MikMode` to `install` when it
  finishes.
- **Uninstall waits for the container to stop** before removing it. A fixed
  3-second delay was not enough, and `/container remove` refused a container
  that was still running.

## 1.3.1 - 2026-11-14

Disk detection works on partitioned USB storage and fails with the names
that are actually there.

### Fixed

- **A partitioned USB stick is now detected.** RouterOS mounts a formatted,
  partitioned drive as `usb2-part1`, not `usb2` — the auto-detect only
  matched the bare name and fell back to the small internal flash, and an
  explicit `MikDisk "usb2"` stopped the import with "does not exist" on a
  router where the stick was sitting right there. The detect now tries
  `<disk>` and `<disk>-part1` per candidate (usb1–3, sata1/2, nvme1, mmc1,
  sd1, nand1, flash, data).
- The MikDisk validation error lists the mounts that exist on the router
  (`existing mounts: usb2-part1 flash ...`), so the right name is visible
  without guessing.
- Prefer auto-detect over pinning `MikDisk` on USB storage: on some hardware
  the same stick enumerates as usb1 after a reboot and a pinned name breaks
  the next import.

## 1.3.0 - 2026-11-13

Zero-config: the import no longer names one of your interfaces, disks or
subnets, and the egress port allowlist is gone.

### Changed

- **`MikWan`, `MikLanSubnet`, `MikContainerToWanPorts`, `MikExtraWanPorts`
  are removed.** Nothing in the file needs per-router editing anymore; a
  fresh import runs unmodified on any device.
- **`MikDisk` is detected** (first existing of usb1–3, sata1/2, mmc1, sd1,
  nand1, flash, data). Setting it by hand still works and now fails with a
  clear error when the disk does not exist — `/file add name="nodisk/x"`
  silently creates junk on 7.25.1, so a silent default was worse than none.
- **The LAN is the fixed `mik-private` address list** (127/8, 10/8,
  172.16/12, 192.168/16, 169.254/16) instead of a guessed `MikLanSubnet`:
  - the "mik: router to LAN" mangle matches `dst-address-list=mik-private`,
    so the router stays reachable from every private range, not from one
    guessed subnet (on 1.2.7 the printed rule had a stale subnet);
  - the panel's `dst-nat` requires `src-address-list=mik-private` instead of
    `in-interface-list=LAN` — no interface list to have wrong or empty;
  - the container's egress is denied into private space by
    `dst-address-list=!mik-private`.
- **The container's egress is no longer filtered by port.** The accept pair
  (tcp/udp × `MikContainerToWanPorts`/`MikExtraWanPorts`) is replaced by one
  accept to any non-private destination and the existing default deny.
  Ports belong to whoever runs the node and are never knowable in advance;
  the old list failed silently (the engine redialed forever, nothing logged)
  and marked real configs `port blocked` in the panel. The trade — a
  compromised image can now reach the internet on any port, but never the
  LAN — is written down in `docs/security.md`.
- `MikAllowContainerToLan=true` now widens that single accept to everything
  and removes the deny rule, instead of adding a separate LAN rule.
- **Panel:** `ALLOWED_PORTS` is gone from the image and removed from the
  container env on re-import; rows no longer show `port blocked` and Test /
  Connect are enabled for every parseable entry.
- **A fresh install now starts the container.** After the image pull finishes,
  RouterOS leaves the just-added container `stopped` forever (7.25.1) — the
  import now waits for the pull and starts it, so a first install needs no
  manual `/container start`.
- **The container's egress is NAT'd by the project itself.** The tunnel's
  transport dial left with the container's address as source and only worked
  on routers whose whole-WAN masquerade happened to cover it; one explicit
  `src-address=$MikSubnet` masquerade (`mik: container egress`) now ships
  with the install, so the tunnel comes up on a bare firewall too.

### Upgrade

Re-import `v2raymik.rsc`: the ≤1.2.x port rules, the LAN-scoped dst-nat and
the old `ALLOWED_PORTS` env are removed by comment/key, and the new rules are
added in their place. `/container/repull` picks up the new image.

## 1.2.7 - 2026-11-13

### Fixed

- **The router was unreachable from its own LAN.** With the tunnel
  installed, the router's own replies to any LAN address were routed
  into the tunnel (as "!local" traffic), so the router never answered
  ARP-adjacent ports: SSH, Winbox, ping, DNS, anything.
  A "mik: router to LAN" accept now exempts the router's traffic to
  MikLanSubnet in the output chain before any marking.

## 1.2.6 - 2026-11-13

### Fixed

- **Uninstall did not remove the "mik: container replies (established)"
  rule** added in 1.2.4 for the panel return path on stripped-down
  configs. The uninstall filter list now includes it, so an uninstall
  leaves no project rules behind.

## 1.2.5 - 2026-11-13

### Fixed

- **Uninstall failed on a freshly-installed router.** RouterOS 7
  injects the veth's connected route into every fib table, so a
  blanket "remove every route in the table" hit a dynamic route
  owned by the system and the uninstall stopped before touching
  anything else. Routes are now removed by comment (only the ones
  this project creates), and the fib tables are removed last, after
  the veth is gone.

## 1.2.4 - 2026-11-13

### Fixed

- **The panel is unreachable on stripped-down RouterOS configs.** A LAN
  client reaches the container through the dst-nat fine, but the
  container's replies (SYN-ACK, then the rest) were dropped by
  "mik: container default deny" on any device whose forward chain had
  no stock "accept established" rule (CHR and custom exports).
  The script now inserts an explicit established/related/untracked
  accept for the container side itself, so the reply path works
  regardless of the stock rules.

## 1.2.3 - 2026-11-13

### Fixed

- **`is_json` only accepted an argument but was piped one instead**: with
  `set -u`, calling it on stdin printed "1: parameter not set" and every
  Xray outbound looked invalid. It now accepts either an argument or stdin.

### History

- 1.2.0: test fixture had one brace too many; CI stopped the release.
- 1.2.1: fixture fixed; the Xray render was empty (`jq` without `-n` runs
  zero times with no input documents); CI stopped the release again.
- 1.2.2: `-n` fixed and the release kept failing in the Xray section on
  `is_json`, the bug above. The release has still never shipped an image.

## 1.2.2 - 2026-11-13

### Fixed

- **`xray_config` rendered an empty plan, and the Xray end of the CI
  therefore always failed at "xray plan has no socks inbound".** `jq`
  without `-n` runs the filter once per input document, and there is no
  input document - the outbound arrives on stdin only for the
  validation step, not for the render. The render now uses `-n` like
  `render_config` already did, and xray-backed nodes boot.

### History

- 1.2.0 failed to ship: its Xray test fixture had one brace too many.
- 1.2.1 fixed the fixture, but the Xray render produced an empty plan
  for the reason above; CI refused the release again, so no broken image
  was ever published. Both failures were CI doing its job.

## 1.2.1 - 2026-11-13

### Fixed

- **The 1.2.0 CI refused to ship the release**, correctly. The Xray side
  rendered its config with a bare `jq -c` filter that produced no output on
  error and no diagnostics when the outbound was not JSON at all. The config
  now renders the same way the sing-box side does (outbound validated with
  `jq -e`, rendered via `--slurpfile`), so a broken Xray outbound fails with
  an error instead of an empty file.
- **The Xray unit-test fixture had one brace too many**, which is what the
  failing test actually pointed at. Balanced.

## 1.2.0 - 2026-11-13

Everything in this release went in one direction: fewer moving parts, one
file on the router, one door on the LAN — and two engines so no config range
is out of reach. If you upgrade from 1.0.x, read the migration note at the
bottom before importing.

This release also merges the parallel 1.1.x line (1.1.0–1.1.2), published
while this rework was in flight: those fixes are carried over, and the
1.1.0 Stop button is deliberately not. 1.2.0 is fail-closed with no fallback
at all - the split and the auto-route that powered Stop are gone.

### Breaking

- **The Iran/foreign split is gone.** No `iran-ips`, no address lists, no
  per-destination exceptions, no `router-direct` entries. Every IPv4
  destination except the container subnet is carried by the tunnel.
  Router-originated traffic included. The consequences are documented in
  `docs/troubleshooting.md` (MikroTik DDNS will publish the exit address now)
  and `docs/security.md`.
- **There is no fallback route, at all.** `MikFailOpen` and `MikFallbackGw`
  are gone. When the tunnel is down, marked traffic is dropped. This was a
  deliberate choice for this release: a silent fall-back to the ISP leaked
  the real address on every outage.
- **The five `.rsc` files became one.** `router/00-vars.rsc` …
  `router/05-auto-route.rsc`, `router/90-migrate-from-xray.rsc` and
  `router/99-uninstall.rsc` were replaced by `router/v2raymik.rsc`:
  `/import file-name=v2raymik.rsc` installs and upgrades,
  `:global MikMode "uninstall"` + the same import removes everything the
  project creates (including the legacy 1.x leftovers the old uninstall left
  behind: the `MSS clamp back` and `MSS clamp (router output)` rules, the
  extra transport pair, the `mik-tunnel`/`to-world` tables, `MOUNT_MIK_DATA`).
- **`MikTable`, `MikRefreshRouterDirect` are gone** (one table, fixed name
  `mik-tunnel`; nothing left to re-resolve).
- **The auto-route scheduler is gone.** `mik-auto-route` and its
  `/tool fetch` of `cgi-bin/health` are removed; `cgi-bin/health` and the
  `/ip route` toggling it did are gone with them. The route in `mik-tunnel`
  stays enabled; traffic drops while the tunnel is down.
- **The panel is passwordless.** `MikAdminPassword`, `ADMIN_PASSWORD`,
  sessions, cookies and the login page are all removed. Anyone on the LAN
  can load a subscription and switch the node; the only exposure is the same
  LAN `dst-nat` as before. If that is not acceptable, block the port on the
  bridge instead of asking for a password back — the panel is honest about
  what it is now.

### Added

- **Both engines, per node, automatically.** The image now carries sing-box
  1.14.4 and Xray v26.11.9, both downloaded with sha256 verification against
  the GitHub-reported digests (the base image is pinned by digest too).
  - **sing-box** (default): hysteria2, tuic, vless/vmess/trojan/ss, REALITY,
    ws/grpc/httpupgrade.
  - **Xray**, picked automatically for: `type=xhttp|splithttp` and vless
    `encryption=…` links. sing-box cannot speak those; Xray can.
  - For an Xray node, xray runs as a local SOCKS5 outlet on 127.0.0.1 and
    sing-box — which owns the TUN — chains to it. One TUN, both engines, no
    second container, no second route set.
  - The panel shows which engine a test or the active connection used, and
    `state.json`/`status.json` record it.
- **`MikroTik DDNS no longer silently breaks.** With nothing kept direct,
  `/ip cloud` publishes the tunnel exit; this is now documented instead of
  being handled by a special case.

### Fixed

- **`01-container.rsc` reopening used to clobber `registry-url`** back to
  `docker.io` on every re-import, silently undoing the Iranian mirror the
  docs recommend. The registry URL is a variable (`MikRegistryUrl`) now.
- **`99-uninstall.rsc` left firewall rules and a routing table behind.**
  The MSS clamp rules and the connected-route row survived every uninstall;
  the new single file removes every object it and the old scripts created.
- **`connect` could read a stale `status.json`** from the node it was just
  replacing and roll back a healthy switch. It waits for a status written
  after its own reload now.
- **Failing to decode a hysteria2 `pinSHA256` no longer drops the pin
  silently**; it says so and fails the link instead.
- **`hex_to_b64` reported success on failure** when `xxd` was missing.
- **`urldecode` turned a literal backslash into an escape**, mangling
  passwords that contained one.
- **`TUN_MTU` with a non-numeric value made the container crash-loop**; it
  falls back to 1500.
- **The test harness leaked a sing-box and a `/32` bypass** if it was killed
  mid-test; cleanup is now wired to EXIT/INT/TERM.
- **Dead code removed** (`reapply_endpoint_route`, never called).
- **The subscription fetch is hardened end to end**: a cap of 2 MB, HTTPS-only
  redirects (max 3, downgrades refused), private hosts refused, and a plain
  browser User-Agent — a "v2ray" one is dropped silently by some provider
  edges and DPI. A failed fetch names its own error instead of a bare
  "could not fetch".

### Changed

- **`index.html` no longer inlines its script**; the panel is served with a
  `Content-Security-Policy` (`default-src 'self'`).
- **CI pins every action by SHA**, and builds verify both engines run.

### Not yet verified

- The Xray path (xhttp/splithttp links, vless `encryption=…`) has no
  live-device run behind it yet; the sing-box path is unchanged. Xray nodes
  are tested by the same `xtest` harness, but treat them as experimental
  until you measure them yourself.
- The full-tunnel design has not been measured on hardware yet; the split
  design's benchmarks (docs/benchmarks.md) do not transfer automatically.

### Migration from 1.0.x

1. Import the new file in uninstall mode to remove the old install:
   `:global MikMode "uninstall"` then `/import file-name=v2raymik.rsc`.
   (The old `99-uninstall.rsc` is not needed and leaving it out is fine.)
2. Open a new terminal, `:global MikMode` is gone, and
   `/import file-name=v2raymik.rsc` installs the new shape.
3. `state.json` is not carried over; pick the node in the panel once.

### Merged from the 1.1.x line

- Everything from 1.1.2, 1.1.1 and 1.1.0 is in this release; 1.2.0 supersedes
  that line: the fetch sends a plain browser User-Agent (a v2ray-flavoured one
  is dropped by provider edges and DPI with zero bytes back), a failed test
  names curl exit and the engine last line, a failed import no longer wipes a
  cached list, and a sing-box JSON profile link is named instead of called
  broken.
- The 1.1.0 Stop button (bypass.flag, the health bypass=1 field, the
  scheduler, the ISP fallback route) is not carried over. It was a deliberate
  use-the-ISP-now switch; 1.2.0 made the opposite decision: no fallback
  exists anywhere in the design, only fail-closed drop. If that switch
  matters, it is a separate feature to debate.

## 1.1.2 — 2026-11-07

### Fixed

- **A subscription no longer hangs because of our own name.** The fetch sent
  `User-Agent: v2raymik-admin`. Measured against a real provider panel: no UA,
  `curl/x` and `clash/x` answer `200` in ~0.4 s, while `v2raymik-admin`,
  `v2raymik` and `v2rayNG/1.8.5` get **no answer at all** until the timeout —
  a User-Agent containing `v2ray` is dropped silently, by DPI or by the
  provider's edge. The panel now sends a plain browser User-Agent. Before this,
  the operator saw "the subscription does not import at all" while pasting one
  of its nodes by hand worked, which points away from the fetch.
- **A sing-box JSON profile is named instead of being called broken.** Some
  panels hand out a sing-box profile at the subscription URL. It is a valid
  subscription that this panel cannot eat (it wants links), so the message now
  says exactly that: `that link is a sing-box JSON profile, not a list of links;
  pick the v2ray/links subscription in the provider panel`. An unrecognised
  payload reports its byte size and line count, and an HTML answer is still
  named as a block or login page.

## 1.1.1 — 2026-11-07

### Fixed

- **A failed test now says why.** The panel used to answer a bare
  `{"code":0,"ms":0,"mbps":0,"country":"","error":""}` for every kind of failure —
  a dead endpoint, a refused port, a poisoned DNS answer and a node whose REALITY
  key no longer matches all looked identical, and the web page printed
  `unreachable`. `xtest` now keeps curl's exit status, reports the real elapsed
  time instead of `0` for fast failures, and appends the engine's last line with
  its terminal colour and the `using outbound/...` preamble stripped. What the
  operator sees is one sentence: `timed out after 8s`, `connection refused`,
  `the proxy could not open the connection; sing-box: reality verification
  failed`, `the check answered http 403`.
- **A failed import no longer wipes the working list.** `sub` replaced
  `/data/sub.txt` first and parsed afterwards, so a provider that answered with a
  login page or an empty payload left the panel with zero configs and nothing to
  test. The payload is now parsed in `sub.tmp`, and only a payload with at least
  one usable link replaces the cached list.
- **The subscription fetch names its own failure.** `-f` collapsed an HTTP 403, a
  bad certificate and a poisoned DNS answer into `could not fetch the
  subscription`. The fetch now reports the HTTP status (`the subscription
  answered HTTP 403`), curl's exit code and first line (`could not fetch: curl 6
  Could not resolve host: ...`), and recognises an HTML page (`the subscription
  returned a web page, not configs`), which is what a block page or an expired
  login looks like.

No behaviour changed for a config that tests fine: the check URL, the speed
measurement and the exit-country lookup are the same.

## 1.1.0 — 2026-11-07

### Added

- **Stop, from the panel.** A Stop button makes the router send traffic out
  through the ISP *on purpose*: the container writes `/data/bypass.flag` and
  `health` then answers `selected=0`, so the router's scheduler takes the branch
  it already takes for a dead node. `sing-box` is **not** killed and `tun0` stays
  up, so the container's healthcheck and `restart-policy=always` never fire —
  a deliberate stop must not look like a crash, or `stop-on-unhealthy` would
  restart exactly what was stopped. Start removes the flag and traffic returns to
  the node still recorded in `state.json`; connecting a config clears the flag
  too. The flag lives on the disk, so a stop survives a reboot.
  New endpoint: `POST /cgi-bin/power` with `state=stop|start`.
- `health` answers a fourth field, `bypass=0|1`. The router's scheduler ignores
  it (it reads `selected=`, `up=`, `live=`), so an old scheduler keeps working
  against a new image; it is there so a raw fetch says *why* a node that is up is
  not selected.

### Changed

- **The world route now follows the panel in ~10 seconds, both ways.** The
  scheduler ticks every **10 s** instead of 30 s, and **one** sample decides in
  each direction instead of three good samples before returning to the tunnel.
  This removes the damping on purpose: returning took 60–90 s, longer than a page
  load waits, and the cost of a node that wobbles is two route flips rather than a
  minute on the ISP.
- `live.cache` in `health` is valid for **5 s** instead of 20 s, so a 10 s poll
  always gets a fresh probe; the probe timeout dropped from 4 s to 3 s so the
  whole answer fits inside the router's 4 s fetch.
- `health` counts the Stop flag as "not selected". Both a stopped tunnel and a
  dead node fall back to the ISP, which is the same thing the router has to do in
  either case.

### Fixed

- **The panel says what the router is actually doing.** The world-route line was
  hard-wired to "tunnel" unless Stop was pressed, so a router with no node chosen
  or with `tun0` down claimed a tunnel that was not there. It now reads
  "ISP, no node chosen", "ISP, tunnel down", "tunnel" or
  "ISP, stopped on purpose", and the Stop button is disabled while there is
  nothing to stop.
- The "testing…" pill was visible all the time: `.pill` sets
  `display:inline-block`, which beats the browser's own `[hidden]` rule.
- The page paints its own `Canvas` background instead of relying on the browser's
  default, so it stays readable in a webview that makes the page transparent.

### Upgrading

`05-auto-route.rsc` only creates what is missing, so an existing install keeps its
30 s scheduler and its 3-sample return — and prints a warning saying so on import.
On a router that already runs it:

```
/system script remove [find where name="mik-auto-route"]
/system scheduler remove [find where name="mik-auto-route"]
/import file-name=05-auto-route.rsc
```

The image has to move too: Stop is a container change, and with a 1.0.x image the
panel has no Stop button at all. With the new image and an old router script, Stop
works but Start takes the old 60–90 s to come back.

## 1.0.1 — 2026-11-06

### Fixed

- **`01-container.rsc`, `02-routing.rsc` and `03-firewall.rsc` import again.**
  The three files shipped with a UTF-8 byte-order mark in front of the first
  `#`. RouterOS reads the first line of an imported file as a command, so
  `/import` answered `Script Error: expected command name (line 1 column 1)` and
  skipped the whole file — while the next line of the operator's paste still
  printed, so a fresh install stalled at `01-container.rsc` with nothing in the
  log to say why. The BOMs are gone, and `tests/lint-rsc.sh` now fails on a BOM
  in any router script or test script, because editors add one silently.
- **`05-auto-route.rsc` no longer raises an argument error when the world route
  is missing.** The "no `mik-world` route" branch ended in a bare `:return`,
  which on 7.25 fails with `missing value(s) of argument(s) value (:return)`:
  the closing brace is read as the missing argument. It returns an explicit value
  now. Only reachable in a half-finished install, but it wrote a script error to
  the log on every 30-second run.
- **`90-migrate-from-xray.rsc` prints a LAN subnet with its prefix.**
  `/ip address get <id> network` returns `192.168.88.0` on 7.25 — no `/24` — and
  the migration took that at face value: the printed `MikLanSubnet` had no
  prefix, and because the string was not empty the "guessed, check it" warning
  never appeared. The length is read from the address itself now, a value
  without a prefix counts as not found, and `MikFailOpen` is guessed as `true`
  (the shipped default) instead of `false`, since a hand-built install has no
  route commented `xray-fallback`.
- **`02-routing.rsc` stops warning about the route it created itself.** The
  competing-distance-1 check looked at every row in the table, so on the second
  import it found `mik: connected to container` — the row `02-routing.rsc`
  creates so the gateway is reachable — and logged "disable it or the exit is
  per-connection random". It only considers `0.0.0.0/0` now.

## 1.0.0 — 2026-11-06

### Changed

- **The project is V2rayMik.** The repository is `zebka/V2rayMik`, the image is
  `azebka/v2raymik` (also `ghcr.io/zebka/v2raymik`), the container is
  `v2raymik`, the router globals are `Mik*`, object comments start with `mik: `,
  and the persistent data lives in `/usb2/v2raymik-data`. The name matches what
  the project has been since 0.5.0 — a sing-box gateway — instead of the Xray
  name it shipped under until 0.4.x.
- **An existing install moves over with one import.**
  `router/90-migrate-from-xray.rsc` reads every value from the device, stops and
  removes the old container, removes the old veth and its `172.17.0.1/24`
  address, the old mount, env list, firewall rules, routes and scheduler, copies
  `sub.txt` to the new data directory, and prints the `:global Mik*` block to
  paste into `00-vars.rsc`. Running it twice prints "nothing to migrate" and
  changes nothing. The old root-dir and data directory are left in place as the
  rollback path. Both READMEs carry the same section.

### Breaking

- **The deprecated `XRAY_LINK`, `XRAY_OUTBOUND_JSON`, `XRAY_OUTBOUND_FILE` and
  `XRAY_LOG_LEVEL` environment names are no longer read.** They have been
  aliases since 0.5.0; `NODE_LINK`, `NODE_OUTBOUND_JSON`, `NODE_OUTBOUND_FILE`
  and `SINGBOX_LOG_LEVEL` are the names, and a set that only carries the old
  ones now falls back to the default instead of being picked up.
- **Anything that matches our object comments has to match `mik: `.** The
  firewall, mangle and route comments changed from `xray: ` to `mik: `, and the
  objects themselves are recreated under their new names.

### Fixed

- **`99-uninstall.rsc` removes the container again.** The section header comment
  and the section's `:if` had been merged onto one line, so the entire
  container-removal block was part of the comment: uninstall removed the routes
  and the firewall rules and then left the container and its plumbing behind.
- **`01-container.rsc` points the outbound file at the documented path.** The
  `NODE_OUTBOUND_FILE` entry was created with `/etc/xray/outbound.json` while
  everything else — the entrypoint's own default, the READMEs, the data
  directory the mount creates — uses `/etc/sing-box/outbound.json`. A JSON-file
  install therefore found nothing at the path it was told about. The env name is
  also `NODE_OUTBOUND_FILE` now, matching the other three.

### Docs

- Both READMEs, the Docker Hub page and every live doc use the new names; the
  build pipeline, the `Makefile` default and the published tags follow. History
  (older changelog entries, benchmark numbers, the server-side reference) keeps
  the names it was written with, and the migration section is the only place
  that still spells the old ones out.

## 0.5.1 — 2026-11-06

### Fixed

- **The panel shows the node's exit country again.** The per-node test asked
  Cloudflare for the trace over plain HTTP, and `http://1.1.1.1/cdn-cgi/trace`
  answers `301 Moved Permanently`; the redirect page contains no `loc=` line, so
  the country came back empty while the delay and the 10 MB speed were measured
  correctly. The trace is now fetched over HTTPS, follows a redirect if one
  appears, and is parsed by one small function that has its own test — a
  non-trace answer can no longer turn into a bogus country.

### Docs

- The egress allowlist section named a variable that does not exist
  (`sing-boxContainerToWanPorts`); it is `XrayContainerToWanPorts`, and
  `XrayExtraWanPorts` is the one for a single provider port.
- Documented what a hysteria2 or TUIC node actually needs: its UDP port in
  `XrayExtraWanPorts`, which feeds both the firewall rule and the container's
  `ALLOWED_PORTS` — the list the admin page compares against before it enables Test
  and Connect.

## 0.5.0 — 2026-11-06

### Changed

- **The engine is sing-box, not Xray.** One config format covers vless, vmess,
  trojan, shadowsocks, **hysteria2** and tuic, and sing-box owns the TUN itself —
  so the container still has one process in the tunnel path and RouterOS still
  owns every route. The repository and image keep their historic name.
- **Hysteria2 / TUIC nodes work**, including the `obfs=salamander` and
  `pinSHA256` options that Iranian providers hand out. The panel tests and
  connects them like any other node. Verified on the reference router: a hysteria2
  node carried a 10 MB download in 3.2 s (≈25 Mbps) while the Xray-shaped nodes
  were still in the list.
- **A stale `pinSHA256` can no longer kill a node.** When a link also says
  `insecure=1`, the provider is telling clients not to verify, so the pin is
  dropped instead of enforced. Measured on a live node: the pin named a key the
  server never presented, sing-box refused the handshake
  (`unrecognized remote public key`), while the same link was fine in the
  hysteria2 client — which honours `insecure` over the pin.
- Environment names are now engine-neutral: `NODE_LINK`, `NODE_OUTBOUND_FILE`,
  `NODE_OUTBOUND_JSON`, `SINGBOX_LOG_LEVEL`. The old `XRAY_*` names still work.
- xhttp/splithttp links are **rejected with a named error**: sing-box has no such
  transport. WebSocket, gRPC and HTTPUpgrade are supported.
- `docs/` and both READMEs were rewritten around sing-box; `docs/dockerhub.md`
  follows.

### Notes

- A hysteria2/TUIC node is UDP: its port must be in the RouterOS container
  allowlist (`XrayContainerToWanPorts`/`XrayExtraWanPorts`, which kept their names
  for compatibility). The panel marks nodes whose port is missing as
  `port blocked`.
- The image grows to ~30 MB compressed because sing-box is a bigger binary.

## 0.4.2 — 2026-11-06

### Changed

- **The image and the repository now carry the same version, enforced.** A
  `VERSION` file is the single source of truth; CI refuses to build a `v*` tag
  that disagrees with it and refuses a `VERSION` with no `CHANGELOG` section.
  The value is written to `/app/VERSION` in the image and shown in the panel
  under **Status → image**.
- **`latest` now means "newest release"**, not "whatever is on `main`". Main
  builds publish `:edge`; only tag builds publish `:latest`, so the image you
  pull and the source tag are always the same code. `make check-version` runs the
  same check locally.

## 0.4.1 — 2026-11-06

### Changed

- The Docker Hub page is now generated from `docs/dockerhub.md` by CI on every
  release, so the two never drift.
- Every tag creates a GitHub release automatically.
- README (both languages) rewritten for people who are not the author: pinned
  image tags and the Iranian mirror, the optional `05-auto-route.rsc` step, the
  panel, the ISP fallback, honest performance numbers with their methods, and a
  "getting help" section.

### Fixed

- Removed a stray browser session file (`cookies.txt`) that had been committed by
  accident, and added it to `.gitignore`.
- Internal planning notes moved out of the published tree; the admin UI design
  record now lives in `docs/design/admin-ui.md`.

## 0.4.0 — 2026-11-06

### Changed

- **The fallback is the ISP, not another tunnel.** When the panel's node is not
  live, `05-auto-route.rsc` enables the default route through the ISP gateway
  (traffic leaves from the router's own address, in its own country) and keeps
  every other default route in the table — OpenVPN, WireGuard — disabled. A VPN
  fallback hid a dead node and silently changed the exit country.
- `02-routing.rsc` only adds `xray-fallback` when nothing else in the table
  already points at the ISP gateway, instead of skipping it whenever any
  distance-2 route exists.

## 0.3.3 — 2026-11-06

### Fixed

- Every imported `.rsc` file now declares the globals it reads. RouterOS scopes
  globals per script, so `01`…`99` saw `nothing` and refused to run when imported
  one file at a time, even after `00-vars.rsc`. `tests/lint-rsc.sh` enforces it.

## 0.3.2 — 2026-11-06

### Fixed

- An empty RouterOS array is `[:toarray ""]`, not `{}`; the auto-route script
  failed to import because of it.

## 0.3.1 — 2026-11-06

### Fixed

- `05-auto-route.rsc`: `/tool fetch` needs the `ftp` policy, otherwise the
  scheduler polls the health endpoint and silently gets nothing.
- The fallback route is found by shape (every other default route in the table)
  instead of by this project's device-specific comment.

## 0.3.0 — 2026-11-06

### Fixed

- **Connect now works.** `_common` never defined `STATUS_FILE`, so `connect`'s
  wait loop tested an empty path and rolled back every successful switch after
  12 s — even on a node that was up and passing traffic. The default is now set
  next to `state.json`, the wait is 20 s, and the 204 probe gets a second try.

## 0.2.9 — 2026-11-06

### Fixed

- `cgi-bin/health` and `cgi-bin/connect` landed in the image with a UTF-8 BOM,
  so busybox httpd could not exec them and `/cgi-bin/health` answered 404. Both
  files are stripped, and `tests/unit/cgi-headers.t.sh` now fails the build if any
  CGI script loses its shebang to a BOM or gains CRLF line endings.

## 0.2.8 — 2026-11-06

### Fixed

- Admin egress is now an `ip rule from <container-ip> lookup 100` with a default
  route in table 100, instead of a `/32` bypass per resolver. The `/32` also
  captured packets forwarded from the router, which bounced back out of the veth
  and looped: every test of `1.1.1.1` timed out.

## 0.2.7 — 2026-11-06

### Fixed

- Testing the config that is already active no longer deletes its endpoint
  `/32` bypass at the end of the test. Losing that bypass made the live tunnel
  route its own server address into itself, so every request looped.

## 0.2.6 — 2026-11-06

### Added

- `cgi-bin/health`: an unauthenticated plain-text endpoint (`selected=`, `up=`,
  `live=`) so RouterOS can follow the panel's choice without credentials.
- `router/05-auto-route.rsc`: a 30-second scheduler that moves the world route to
  Xray only while the panel reports a selected, up and live node, and back to the
  OpenVPN route otherwise. This is what makes "Connect" actually move traffic.

### Changed

- The panel's first column is **real delay** (✓ ms / ✗ timeout) and a **country**
  column shows the exit country reported by Cloudflare's trace through that node.

## 0.2.5 — 2026-11-06

Connect works again: `verify_routes` probed `1.1.1.1`, which the admin plane
deliberately bypasses, so every restart looked broken and rolled back. It now
probes a neutral address. Tests also report the exit country.

## 0.2.4 — 2026-11-06

### Added

- The image is published to Docker Hub as well as GHCR (CI runs both when the
  `DOCKERHUB_USERNAME`/`DOCKERHUB_TOKEN` secrets are set), so it can be pulled
  through an Iranian Docker Hub mirror.
- `XrayCheckCertificate` in `00-vars.rsc`, because `docker.arvancloud.ir` needs
  `check-certificate=no` on RouterOS.
- `docs/install-side-load.md` documents the mirror route and which mirrors were
  actually tested.

### Verified

`azebka/mikrotik-xray-gateway:latest` pulls on a hAP ax³ from
`docker.arvancloud.ir` (`arch=arm64`, ~90 s), container starts, panel answers.

## 0.2.2 — unreleased

CI fix: Docker Hub secrets are mapped to `env` (GitHub does not allow `secrets`
in `if:`).

## 0.2.1 — 2026-11-06

Fixes found by running a real subscription through the panel:

- Config indices are the raw payload line numbers; one unparseable link no longer
  shifts every row onto the wrong node.
- The test pins the resolved endpoint address, so a CDN endpoint cannot rotate to
  an address the `/32` bypass does not cover.
- `xhttp` (path/host/mode/extra) and `alpn` are parsed instead of dropped.
- Placeholder rows that point at `127.0.0.1` are filtered out of the list.
- `XrayExtraWanPorts`: a second allowlist rule, because RouterOS caps one
  `dst-port` list at 15 entries and a subscription easily uses more.

## 0.2.0 — 2026-11-06

### Added

- A LAN-only admin page inside the same container: subscription import, per-config
  testing (204 + 10 MB download through a temporary SOCKS instance), and verified
  node switching with automatic rollback.
- `docker/lib/{admin,subs,xtest}.sh`: sessions, subscription decoding, the test
  harness.
- `router/04-admin.rsc`: the `dst-nat` that exposes the panel to the LAN only.
- `ADMIN_PASSWORD`, `ALLOWED_PORTS`, `XrayAdminPort` and `XrayAdminLanPort`.

### Changed

- The entrypoint is now a supervisor: state first, environment second, and a
  `SIGHUP` restarts only the Xray child.
- `01-container.rsc` adds missing env entries one by one instead of only when the
  env list is empty, so upgrades do not reset values the panel has changed.
- Image grows by ~2 MB (curl, busybox-extras httpd, the web root).

### Notes

- Switching nodes costs ~2–3 s of dropped connections. Nothing leaks: the world
  route keeps pointing at the container.
- Configs whose port is outside the allowlist are marked `port blocked` and
  cannot be connected from the panel.

## 0.1.0 — 2026-11-06

First release. A single Alpine container running Xray-core with its native TUN
inbound, used as the next hop for a RouterOS policy route.

### Included

- `docker/`: image (Alpine + pinned Xray 26.10.31), entrypoint, share-link
  parsing (vless/vmess/trojan/ss), route planning, endpoint pinning.
- `router/`: four importable scripts and an uninstall, idempotent, with a vars
  header.
- Tests: POSIX sh unit tests for link parsing, config rendering and routing, plus
  a RouterOS lint that enforces the invariants this design depends on.
- Docs: architecture, security (including the egress allowlist), troubleshooting,
  side-loading, benchmarks, Persian README.

### Verified on

MikroTik hAP ax³, RouterOS 7.25.1, arm64, USB storage. Router and LAN traffic
leave through the tunnel (exit in TR/DE/FI tested), ~13 Mbps single stream from
the router, 10–17 MiB container RSS.

### Things this release encodes, learned on real hardware

- The container's NIC is named after the veth, not `eth0`.
- A `/32` bypass needs `via <gateway>`, not `dev <iface>`.
- A hostname outbound deadlocks against DNS-through-the-tunnel; the address is
  pinned at start.
- A custom routing table needs a connected route for the gateway inside it.
- The router's own traffic must be masqueraded towards the veth, or it is dropped
  inside the container.
- Router-originated traffic needs its own MSS clamp in `chain=output`.
- A bridge between the router and the veth delivered ARP only on 7.25.1; the
  address lives on the veth.
- `check-gateway=ping` on the world route is unreliable here and is not used.
- RouterOS accepts at most 15 ports in one `dst-port` list.

### Known limitations

- No IPv6.
- No subscription-URL fetching, no UI, no per-user accounting.
- Multi-address (CDN) endpoints need `ENDPOINT_IP`.
- A container shares the router's kernel; see `docs/security.md`.
