#!/bin/sh
# The "Check for update" command must name the new image before repulling.
set -eu
. "$(dirname "$0")/../lib/assert.sh"

root=$(cd "$(dirname "$0")/../.." && pwd)
js="$root/docker/web/app.js"
doc="$root/docs/panel.md"

has() { grep -qF -- "$1" "$js" && echo yes || echo no; }

assert_eq "$(has '/container set ')" "yes" "the command sets the container"
assert_eq "$(has ' remote-image=ghcr.io/zebka/v2raymik:')" "yes" "the new image is named"
assert_eq "$(has 'azebka/v2raymik:')" "yes" "the mirror image is documented"

set_line=$(grep -nF '/container set ' "$js" | head -1 | cut -d: -f1)
pull_line=$(grep -nF '/container/repull ' "$js" | head -1 | cut -d: -f1)
[ -n "$set_line" ] && [ -n "$pull_line" ] && [ "$set_line" -lt "$pull_line" ] || \
  fail "remote-image must be set before /container/repull"

grep -qF 'A bare `/container/repull` keeps the old' "$doc" \
  || fail "docs/panel.md must explain why a bare repull is wrong"

# A release that also changes router/v2raymik.rsc must say so in the panel:
# the update CGI flags it from the release body and the panel shows the
# import line next to the repull commands.
assert_eq "$(has 'rsc_reimport')" "yes" "the panel consumes the re-import flag"
assert_eq "$(has 'router/v2raymik.rsc')" "yes" "the panel prints the import line"
assert_eq "$(has 'also changes the RouterOS script')" "yes" "the panel warns that the script changed"
root2=$(cd "$(dirname "$0")/../.." && pwd)
grep -qF 'rsc_reimport' "$root2/docker/web/cgi-bin/update" \
  || fail "cgi-bin/update must report rsc_reimport"
grep -qF 're-?import required' "$root2/docker/web/cgi-bin/update" \
  || fail "cgi-bin/update must look for the re-import marker in the release body"

# Dead-node alert (option A): the panel polls the light state every 30s and
# banners while the probe fails. It must never switch nodes on its own, and
# the light endpoint must stay cheap (no list decode in state ?light=1).
assert_eq "$(has 'deadBanner')" "yes" "the panel has the dead-node banner"
assert_eq "$(has 'setInterval(refreshHealth, 30000)')" "yes" "the panel polls every 30s"
assert_eq "$(has 'light=1')" "yes" "the poll uses the light state endpoint"
assert_eq "$(has 'requestPermission')" "yes" "notifications are opt-in"
grep -qF 'light=1' "$root2/docker/web/cgi-bin/state" \
  || fail "cgi-bin/state must support the light poll"
grep -qF 'QUERY_STRING' "$root2/docker/web/cgi-bin/state" \
  || fail "cgi-bin/state must read the light flag from the query string"
if grep -qF 'cgi-bin/connect' "$js"; then
  fail "the poll must not call connect"
fi

# Project links: the title goes to the repository, the version number to that
# release's page, so the changelog is one click from the panel.
assert_eq "$(has 'releases/tag/v')" "yes" "the version links to its release page"
grep -qF 'href="https://github.com/zebka/V2rayMik"' "$root2/docker/web/index.html" \
  || fail "the panel title must link to the project"
