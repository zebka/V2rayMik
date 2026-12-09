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

# The Go heap ceiling follows the container ceiling on small devices, and an
# explicit value wins over both. On the default 256 MiB container the env is
# removed so entrypoint.sh applies its own 80MiB default.
assert_eq "$(has ':global MikGoMemLimit ""')" "yes" "Go memory limit is opt-in"
assert_eq "$(has 'key=GOMEMLIMIT')" "yes" "GOMEMLIMIT is passed to the container"
assert_eq "$(has 'value=$goMemLimit')" "yes" "GOMEMLIMIT takes the effective value"
assert_eq "$(has '[:tonum $MikMemoryHigh] <= 167772160')" "yes" "small-device threshold"
assert_eq "$(has ':set goMemLimit "48MiB"')" "yes" "small-device Go ceiling"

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
