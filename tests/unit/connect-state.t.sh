#!/bin/sh
# The Connect state write must succeed for every previous-state shape, on
# every image's jq. Two historical failures pinned here:
#   - jq 1.6 (Debian armv5) treats `label` as a reserved word, so
#     --arg label / label:$label failed to compile and every Connect on
#     armv5 answered "cannot write state".
#   - jq on a 0-byte state file exits 0 with empty output, so last_good
#     became "" and --argjson lg "" failed with "invalid JSON text".
# The write below mirrors cgi-bin/connect lines for last_good + state write.
set -eu
. "$(dirname "$0")/../lib/assert.sh"
. ${APP_DIR:-/app}/lib/admin.sh
. ${APP_DIR:-/app}/lib/links.sh
. ${APP_DIR:-/app}/lib/xray.sh
. ${APP_DIR:-/app}/lib/subs.sh

D=/tmp/connecttest
rm -rf "$D"; mkdir -p "$D"

ob='{"type":"vless","tag":"proxy","server":"203.0.113.9","server_port":443,"uuid":"u"}'
label="TestNode"; idx=0; engine="sing-box"; ipv4="203.0.113.9"

# write_state <dir> — the exact last_good extraction + jq -n write from
# cgi-bin/connect, against $1/state.json as the previous state.
write_state() {
  STATE_FILE="$1/state.json"
  last_good="null"
  if [ -f "$STATE_FILE" ]; then
    last_good=$(jq -c '{outbound:.outbound, label:.label, index:.index, engine:(.engine // "sing-box")}' "$STATE_FILE" 2>/dev/null || echo null)
    case "$last_good" in ''|null) last_good="null" ;; esac
  fi
  tmp="$STATE_FILE.tmp"
  jq -n --argjson ob "$ob" --arg lbl "$label" --argjson idx "$idx" --arg engine "$engine" \
        --argjson lg "$last_good" --arg ip "$ipv4" \
    '{outbound:$ob, "label":$lbl, index:$idx, engine:$engine, endpoint_ip:$ip, updated:(now|todate), last_good:$lg}' \
    > "$tmp"
  chmod 600 "$tmp"
  mv -f "$tmp" "$STATE_FILE"
}

check_written() {
  # $1 = dir, $2 = expected last_good kind: null | preserved
  f="$1/state.json"
  [ -s "$f" ] || fail "state file empty/missing in $1"
  assert_eq "$(jq -r '.label' "$f")" "TestNode" "written label"
  assert_eq "$(jq -r '.engine' "$f")" "sing-box" "written engine"
  assert_eq "$(jq -r '.endpoint_ip' "$f")" "203.0.113.9" "written endpoint_ip"
  if [ "$2" = "null" ]; then
    assert_eq "$(jq -c '.last_good' "$f")" "null" "last_good null in $1"
  else
    assert_eq "$(jq -r '.last_good.label' "$f")" "Prev" "preserved label in $1"
    assert_eq "$(jq -r '.last_good.engine' "$f")" "xray" "preserved engine in $1"
  fi
}

# missing previous state
mkdir -p "$D/missing"
write_state "$D/missing"
check_written "$D/missing" null

# 0-byte previous state (the empty-file trap)
mkdir -p "$D/empty"
: > "$D/empty/state.json"
write_state "$D/empty"
check_written "$D/empty" null

# corrupt previous state (partial JSON, interrupted write)
mkdir -p "$D/corrupt"
printf '{"outbound":{"type":"vless"' > "$D/corrupt/state.json"
write_state "$D/corrupt"
check_written "$D/corrupt" null

# valid previous state (rollback target must be preserved)
mkdir -p "$D/valid"
printf '%s' "$ob" | jq -n --argjson ob "$ob" '{outbound:$ob, "label":"Prev", index:3, engine:"xray", endpoint_ip:"1.2.3.4", updated:(now|todate), last_good:null}' > "$D/valid/state.json"
write_state "$D/valid"
check_written "$D/valid" preserved

# jq 1.6 guard: the write filter must not use the reserved word as a
# variable name. On jq >= 1.7 both spellings work, so pin the spelling.
connect_cgi="$(dirname "$0")/../../docker/web/cgi-bin/connect"
grep -qF -- '--arg lbl "$label"' "$connect_cgi" || fail "connect must pass the label via --arg lbl (jq 1.6 safe)"
if grep -qF -- '--arg label ' "$connect_cgi"; then
  fail "connect still uses --arg label, which fails to compile on jq 1.6"
fi
grep -qF '"label":$lbl' "$connect_cgi" || fail "connect write filter must use \$lbl"
grep -qF "case \"\$last_good\" in ''|null) last_good=\"null\" ;; esac" "$connect_cgi" \
  || fail "connect must normalize empty last_good to null"
