# Install guide

Not sure about your disk name, port, or registry? Build the setup block in the
browser first: <https://zebka.github.io/V2rayMik/>. It only writes `:global`
lines; nothing is sent to a server. See `docs/generator.md`.

## Install the RouterOS file

One command on the router downloads the import file and runs it. Nothing to
copy by hand:

```rsc
/tool fetch url="https://raw.githubusercontent.com/zebka/V2rayMik/main/router/v2raymik.rsc" dst-path=v2raymik.rsc; /import file-name=v2raymik.rsc
```

Re-running the same line is the upgrade path: objects are created only when
missing, so an existing install is left running. Re-importing also rebuilds the
mode-sensitive rules (see "Choose a scope"), so a scope change takes effect
without reinstalling the container.

**Containers must be enabled in device-mode first.** On a fresh device the
container feature is off (`/system device-mode print` shows
`container: no`, even in advanced mode) and the import then fails at
`/container/add` with "not allowed by device-mode". Enable it and confirm
with physical access — a button press on hardware, or stop/start the VM on
CHR (a guest reboot cancels the request):

```rsc
/system device-mode update container=yes
```

Then run the import below. This was measured on a fresh CHR 7.25.2; the
[benchmarks](benchmarks.md) CHR section records the details.

## Choose a scope

`:global MikScope` decides what this install is allowed to route. The import
defaults to `all` so an existing 1.3.x install never changes on re-import. Set
it in the same terminal session **before** the import:

| Scope | What is tunneled | Router output / management | `/ip dns` |
| --- | --- | --- | --- |
| `all` | every non-local, non-private destination, from LAN and router | marked (1.3.x behaviour) | changed |
| `lan` | every RFC1918 LAN client, except the container | untouched — Winbox, SSH, WireGuard stay direct | untouched |
| `list` | only the IPs in address-list `v2raymik-clients` | untouched | untouched |
| `manual` | nothing automatically — you write the mangle rules | untouched | untouched |

`lan` and `list` redirect UDP/TCP port 53 from their selected clients to
`1.1.1.1` through the tunnel. The redirect is matched on `dst-address-type=local`
(the router's own address) and excludes the container's veth, so the engine's
own DNS is never caught. Do not add another DNS redirect above these rules.

**Recommended for a router you manage remotely:**

```rsc
:global MikScope "lan"
/tool fetch url="https://raw.githubusercontent.com/zebka/V2rayMik/main/router/v2raymik.rsc" dst-path=v2raymik.rsc; /import file-name=v2raymik.rsc
```

**Only selected clients** — the list is editable live in Winbox without a
re-import. Entries you add there are never removed by this installer:

```rsc
:global MikScope "list"
:global MikSrcAddress {"192.168.10.0/24";"10.20.30.5"}
# a comma-separated string works too: "192.168.10.0/24, 10.20.30.5"
/import file-name=v2raymik.rsc
```

`MikTouchDns` overrides the DNS default. It is `true` only in `all`; forcing it
to `true` in another scope changes DNS for the whole router and logs a warning.
`manual` installs only the container, veth, `v2raymik-tunnel` table/routes, container
NAT/isolation and the `:8081` panel — no mangle rules, no FastTrack change and
no `/ip dns` change. Point your own rules at `new-routing-mark=v2raymik-tunnel`.

Switching scope keeps the running container and the chosen node. Connections
opened before the change keep their old route until they close; clear them with
`/ip firewall connection remove [find]` if you need the new policy at once.

To pin a fixed release instead of `main`, point the URL at a tag:

```rsc
/tool fetch url="https://raw.githubusercontent.com/zebka/V2rayMik/v1.3.26/router/v2raymik.rsc" dst-path=v2raymik.rsc; /import file-name=v2raymik.rsc
```

If the router cannot reach GitHub, download `router/v2raymik.rsc` from the
release page, move it onto the router (Winbox **Files**, or `/file`), and:

```rsc
/import file-name=v2raymik.rsc
```

## Get the image

Multi-arch, on GitHub Container Registry and on Docker Hub:

```sh
docker pull ghcr.io/zebka/v2raymik:latest   # newest release
docker pull ghcr.io/zebka/v2raymik:1.3.26   # pin repo + image together
docker pull azebka/v2raymik:latest          # the same release on Docker Hub
```

`latest` is republished only when a release tag is pushed, so it always equals
the `VERSION` file and the newest release here. Commits on `main` are tested in
CI but no image is published from them.
The import pins the tag to its own version: it pulls
`ghcr.io/zebka/v2raymik:<version>`, where `<version>` is the value in `VERSION`
(1.3.26 for this release), so a router never runs a container the repository
does not describe.

In Iran the official registry is often unreachable. On a fresh install the
import pulls from GitHub Container Registry first, asks for the image again
once if the pull failed half-way, and if the container still does not start it
switches to `https://docker.arvancloud.ir` by itself, once, and logs
`trying https://docker.arvancloud.ir`. The fallback then pulls
`azebka/v2raymik:<version>` — the Docker Hub repository — because an Iranian
mirror is a Docker Hub mirror: it has never heard of `ghcr.io/zebka/v2raymik`,
so changing only the registry would pull nothing.

To use a mirror from the start, or to turn the fallback off, set the variables
before the import. A mirror needs **both** the registry and the image name:

```rsc
:global MikRegistryUrl "https://docker.arvancloud.ir"
:global MikImage "azebka/v2raymik:1.3.26"
:global MikRegistryFallback ""
/import file-name=v2raymik.rsc
```

The fallback only runs when `MikRegistryUrl` is not set and the container is
new. If the container already exists, re-importing does not pull again; use
`/container/repull` for that. Other mirrors that worked in testing:
`https://docker.iranserver.com`, and `https://docker.arvancloud.ir` (also set
`:global MikCheckCertificate "no"`, because the router does not trust its CA).

## Disks: name them correctly

The installer picks a disk on its own. The name must be one RouterOS shows.
Check it with `/file print where type=directory`, or in Winbox **Files**:

| Drive | Name on the router |
| --- | --- |
| Internal flash | `flash` |
| USB stick, partitioned | `usb1-part1`, `usb2-part1`, `usb3-part1` |
| USB stick, not partitioned | `usb1`, `usb2`, `usb3` |
| SATA | `sata1`, `sata2` |
| NVMe / M.2 | `nvme1` |
| PCIe | `pcie1`, `pcie2` |
| SD / MMC | `mmc1`, `sd1` |

The installer tries the names in that order and uses the first one found, so a
USB stick plugged in is used before the internal flash. If the wrong disk is
used, pin it once:

```rsc
:global MikDisk "pcie1"
/import file-name=v2raymik.rsc
```

If the name does not exist, the import stops and lists the names that do
exist. Pinning on USB is fragile: the same stick can get a different number
after a reboot, so prefer auto-detect there.

## Memory ceiling (`MikMemoryHigh`)

The container gets a `memory-high` ceiling — 256 MiB by default, which is
what the 1.3.x measurements used (~113 MiB RSS under load on the hAP ax3).
On a router with only 256 MiB of RAM that default is the whole machine, so
lower it before importing:

| Router RAM | `MikMemoryHigh` | `GOMEMLIMIT` (auto) |
| --- | --- | --- |
| 1 GB or more | default (256 MiB) | image default, 80 MiB |
| 512 MiB | default; lower only if other containers share the RAM | image default, 80 MiB |
| 256 MiB | `"134217728"` (128 MiB) | `48MiB` (set automatically) |

```rsc
:global MikMemoryHigh "134217728"
```

Below the ceiling threshold (≤160 MiB) the import also sets `GOMEMLIMIT`
to `48MiB` so the Go heap cannot grow into the container ceiling and OOM
the whole router; set `:global MikGoMemLimit "…"` to override. The setup
generator's **Router RAM** selector emits exactly this line for the
256 MiB class and nothing for the others. Changing the ceiling on an
existing install: set the global, re-import, restart the container once.

## Side-loading the image

`make save` produces a docker-archive tarball; see `docs/install-side-load.md`.

## The outbound

Two ways to give the container its node. Either a full sing-box outbound object:

```
<disk>/v2raymik/etc/sing-box/outbound.json
```

or a share link in the container environment:

```rsc
/container/envs/add list=v2raymik key=NODE_LINK value="hysteria2://…"
```

(or `set` on the existing entry if you already added one). Do not set both.

### The port in that link

Any port works: since 1.3.0 there is no egress allowlist. The container may
reach any public destination; private ranges stay blocked. If a provider's
port does not connect, it is the endpoint, not the router — see
"The container's egress" in `docs/security.md`.

## Full install on a device that already runs an older release

The 1.2.x file is a superset of the old 00–05 scripts. Re-importing is the
upgrade path; everything is created only when missing. See `CHANGELOG.md` and
`docs/migration.md`.

## Start the container

```rsc
/container/start [find where name="v2raymik"]
/log print where topics~"container"
```

Wait for `*** healthy`. Then open the panel from a LAN device.

## Verify from a client

```sh
curl https://ifconfig.me
```

Should print your server's address, not yours.

## The panel

Open `http://<router-lan-ip>:8081/` from any LAN device — no password, no
login page. Paste a subscription URL (or a single link), press the **Test** button on the winning row, then **Connect**.
and on the winning row press **Connect**. See `docs/panel.md`.

## Failure behaviour

Fail-closed: when the tunnel is down, marked traffic is dropped. Nothing
leaks to the ISP. Details in `docs/architecture.md`.

## Rollback / uninstall

```rsc
:global MikMode "uninstall"
/import file-name=v2raymik.rsc
```

Removes everything the project created (container, veth, table, routes,
mangle, filter, nat, mounts). The router is back to its previous state.

## Side-load reference

See `docs/install-side-load.md` for building and uploading a tarball.

## Upgrading to a newer release

```rsc
/tool fetch url="https://raw.githubusercontent.com/zebka/V2rayMik/main/router/v2raymik.rsc" dst-path=v2raymik.rsc; /import file-name=v2raymik.rsc
```

Re-importing is idempotent; existing objects are kept, missing ones are
created. The container keeps running with the same node selected.

Two cases need more than the import alone:

- **Image-only commands in the panel are not the whole update when the
  RouterOS script changed.** Releases whose CHANGELOG section says
  "re-import required" changed `router/v2raymik.rsc` behavior (for example
  the 1.3.32 healthcheck change). The panel's update check flags those and
  shows the import line next to the repull commands. Maintainers: put that
  exact phrase in the version's CHANGELOG section and it reaches the panel
  through the GitHub release body.
- **Panel password (`MikAdminToken`).** Set `:global MikAdminToken "..."`
  before importing to require a token in the panel (empty means no password,
  the default). To change or remove it later: set the global to the new value
  (or `""`), re-import `v2raymik.rsc` so the import syncs it into the
  container's `ADMIN_TOKEN` environment variable, then restart the container
  once (`/container restart v2raymik`). Do not edit the container's
  environment list by hand instead: the next import overwrites it from
  `MikAdminToken`, and an empty global removes it, returning to no-password
  mode. Browsers that saved the old token get a 401 and are asked again.
