#!/bin/sh
# The RouterOS import file: every object carries the project name, and a
# pre-1.4.2 install (short "mik:" names) is migrated in place on re-import.
set -eu
. "$(dirname "$0")/../lib/assert.sh"

root=$(cd "$(dirname "$0")/../.." && pwd)
rsc="$root/router/v2raymik.rsc"

has() { grep -qF -- "$1" "$rsc" && echo yes || echo no; }

# The live names are the project names.
assert_eq "$(has ':local tableName "v2raymik-tunnel"')" "yes" "the routing table is v2raymik-tunnel"
assert_eq "$(has ':global MikVeth "veth-v2raymik"')" "yes" "the default veth is veth-v2raymik"
assert_eq "$(has 'list="MOUNT_V2RAYMIK_DATA"')" "yes" "the mount list is named for the project"
assert_eq "$(has 'list=MOUNT_V2RAYMIK_DATA')" "yes" "the mount is created under the project name"
assert_eq "$(has 'list="v2raymik-private"')" "yes" "the private list is v2raymik-private"
assert_eq "$(has 'new-connection-mark=v2raymik-conn')" "yes" "the connection mark is v2raymik-conn"
assert_eq "$(has 'comment="v2raymik: tunnel"')" "yes" "the tunnel route is tagged with the project name"
assert_eq "$(has 'comment="v2raymik: gateway"')" "yes" "the veth and its address are tagged with the project name"

# The old short names survive only where they migrate or uninstall them.
assert_eq "$(has 'list="mik-private"')" "yes" "uninstall/migrate knows the old private list"
assert_eq "$(has 'list="mik-clients"')" "yes" "uninstall/migrate knows the old clients list"
assert_eq "$(has 'name="mik-tunnel"')" "yes" "uninstall/migrate knows the old table"
assert_eq "$(has 'comment="mik: tunnel"')" "yes" "uninstall/migrate knows the old route tag"
assert_eq "$(has 'list="MOUNT_MIK_DATA"')" "yes" "uninstall/migrate knows the old mount list"

# A rename must not strand the container: it is repointed at the new mount
# list and veth before the old ones are removed.
assert_eq "$(has 'mountlists=MOUNT_V2RAYMIK_DATA')" "yes" "the mount migration repoints the container"
assert_eq "$(has 'interface="veth-v2raymik"')" "yes" "the veth migration repoints the container"
assert_eq "$(has '"mik: masquerade to container"')" "yes" "install migration drops the old NAT comments"
setmount=$(grep -nF 'mountlists=MOUNT_V2RAYMIK_DATA' "$rsc" | head -1 | cut -d: -f1)
rmmount=$(grep -nF 'remove [find where list="MOUNT_MIK_DATA"' "$rsc" | head -1 | cut -d: -f1)
[ -n "$rmmount" ] && [ "$setmount" -lt "$rmmount" ] || \
  fail "the container must point at the new mount list before the old mount is removed"

# A rename must not strand the container without its /data mount.
mount=$(grep -nF 'list="MOUNT_MIK_DATA"' "$rsc" | head -1 | cut -d: -f1)
newmount=$(grep -nF 'list=MOUNT_V2RAYMIK_DATA' "$rsc" | head -1 | cut -d: -f1)
[ -n "$mount" ] && [ -n "$newmount" ] && [ "$newmount" -lt "$mount" ] || \
  fail "the project mount must be created before the old mount is folded into it"
