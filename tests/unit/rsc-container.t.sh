#!/bin/sh
# The RouterOS import file: the tun MTU and the container healthcheck.
set -eu
. "$(dirname "$0")/../lib/assert.sh"

root=$(cd "$(dirname "$0")/../.." && pwd)
rsc="$root/router/v2raymik.rsc"

has() { grep -qF -- "$1" "$rsc" && echo yes || echo no; }

# The MTU the tunnel uses. 1400, not 1500: a Hysteria2 packet carries its own
# header, so a 1500-byte inner packet does not fit a 1500-byte WAN MTU and is
# dropped or fragmented. The router's MSS clamp covers TCP that enters from
# the LAN; it does not cover UDP inside the tunnel.
assert_eq "$(has ':global MikTunMtu "1400"')" "yes" "default tun MTU is 1400"
assert_eq "$(has 'key=TUN_MTU')" "yes" "TUN_MTU is set on the container"
assert_eq "$(has 'value=$MikTunMtu')" "yes" "TUN_MTU takes the knob's value"

# The healthcheck must make a real request. Checking only that tun0 exists
# says the process is alive, not that the tunnel carries anything.
assert_eq "$(has 'generate_204')" "yes" "healthcheck makes a real request"
assert_eq "$(has 'healthcheck-cmd=')" "yes" "healthcheck is set"

# A dead node must not cost the user the panel: stop-on-unhealthy plus
# restart-policy=always restarted the container forever (183 times in one
# incident) and the panel lives inside it. The probe still marks the container
# unhealthy; it just does not stop it.
assert_eq "$(has 'stop-on-unhealthy=no')" "yes" "a dead node does not stop the panel"

# Before a node is configured the probe must pass, or RouterOS counts failed
# tries and restarts the container while the user is still in the panel.
assert_eq "$(has '/data/state.json')" "yes" "the configured-node check is present"
assert_eq "$(has 'exit 0; fi;')" "yes" "an unconfigured container passes the healthcheck"
assert_eq "$(has '! env | grep -q ^NODE_LINK=.')" "yes" "the environment node link is checked too"
assert_eq "$(has '/etc/sing-box/outbound.json')" "yes" "the outbound file is checked too"

# The panel password is opt-in: empty by default (no password), and when set it
# reaches the container as ADMIN_TOKEN. Clearing it removes the env again so
# an install can go back to the documented no-password mode.
assert_eq "$(has ':global MikAdminToken ""')" "yes" "the panel password is empty by default"
assert_eq "$(has 'key=ADMIN_TOKEN')" "yes" "ADMIN_TOKEN is set on the container when configured"
assert_eq "$(has 'value=$MikAdminToken')" "yes" "ADMIN_TOKEN takes the knob's value"

# If the disk mount is renamed between imports (re-enumeration after reboot,
# or MikDisk corrected after a failed first import), the stale mount src
# points at a path that no longer resolves and the container cannot start.
# The import must repoint it at the current data dir. Measured on CHR.
assert_eq "$(has '/container mounts set ')" "yes" "a changed data dir repoints the mount"
assert_eq "$(has 'src=$dataDir')" "yes" "the mount src is corrected to the current data dir"

# Uninstall must not abort on a stuck veth: on CHR 7.25.2 the veth remove
# kept answering "in use by container" after the container was already gone
# (until a reboot), and aborting there skipped the DNS restore. Retry, then
# warn and continue.
assert_eq "$(has 'vethRemoved')" "yes" "uninstall retries the veth remove"
assert_eq "$(has 'still in use by a container?')" "yes" "uninstall warns instead of aborting on a stuck veth"
