#!/bin/sh
# Task 4: subscription decoding and listing.
set -eu
. "$(dirname "$0")/../lib/assert.sh"
. ${APP_DIR:-/app}/lib/admin.sh
. ${APP_DIR:-/app}/lib/links.sh
. ${APP_DIR:-/app}/lib/xray.sh
. ${APP_DIR:-/app}/lib/subs.sh

D=/tmp/substest
rm -rf "$D"; mkdir -p "$D"

# --- base64 payload, three links --------------------------------------------
printf '%s\n%s\n%s\n' \
  'vless://11111111-1111-4111-8111-111111111111@203.0.113.9:443?security=tls&type=tcp&sni=a.test#Node%20A' \
  'trojan://pw@198.51.100.7:8443?security=tls&sni=b.test#Node%20B' \
  'ss://YWVzLTI1Ni1nY206cGFzcw==@192.0.2.5:8388#Node%20C' \
  | base64 > "$D/b64.txt"

assert_eq "$(subs_decode "$D/b64.txt" | wc -l | tr -d ' ')" "3" "base64 decodes to three links"

# --- plain payload with blanks and garbage ----------------------------------
{ printf '%s\n' \
  'vless://11111111-1111-4111-8111-111111111111@203.0.113.9:443?security=tls&type=tcp#Good'; \
  printf '\n'; \
  printf '%s\n' 'this is not a link'; \
  printf '%s\n' 'trojan://pw@198.51.100.7:3001?security=tls#Blocked'; } > "$D/plain.txt"

assert_eq "$(subs_decode "$D/plain.txt" | wc -l | tr -d ' ')" "3" "plain keeps non-blank lines"

row=$(subs_entry 'vless://11111111-1111-4111-8111-111111111111@203.0.113.9:443?security=tls&type=tcp#Node%20A')
assert_eq "$row" "Node A|vless|203.0.113.9|443" "label decoded from the fragment"

subs_entry 'garbage' >/dev/null 2>&1 && fail "garbage parsed as a link"

# --- JSON list ---------------------------------------------------------------
# No port allowlist since 1.3.0: a port the panel would have called "blocked"
# (3001) is a normal entry now, and no entry carries port_ok at all.
out=$(subs_list "$D/plain.txt")
echo "$out" | jq -e '.entries | length == 2' >/dev/null || fail "list should have 2 usable entries"
echo "$out" | jq -e '.entries[0].label == "Good"' >/dev/null || fail "first label"
echo "$out" | jq -e '.entries[0].port == "443"' >/dev/null || fail "443 is listed"
echo "$out" | jq -e '.entries[1].port == "3001"' >/dev/null || fail "3001 is listed, no allowlist"
echo "$out" | jq -e 'all(.entries[]; has("port_ok") | not)' >/dev/null || fail "port_ok is gone"
echo "$out" | jq -e '.entries[0].host == "203.0.113.9"' >/dev/null || fail "host"
# the index is the raw line number, so /cgi-bin/test's sed lands on the same line
echo "$out" | jq -e '.entries[1].i == 2' >/dev/null || fail "index must be the raw line number"
# no secrets in the list
echo "$out" | grep -q '11111111' && fail "list leaked a UUID"

# a subscription often carries placeholder rows that point at localhost
printf '%s\n' 'ss://YWVzLTI1Ni1nY206cGFzcw==@127.0.0.1:1080#stats' > "$D/placeholder.txt"
assert_eq "$(subs_list "$D/placeholder.txt" | jq '.entries | length')" "0" "loopback placeholder dropped"
assert_eq "$(subs_count "$D/placeholder.txt")" "0" "loopback placeholder not counted"

assert_eq "$(subs_count "$D/plain.txt")" "2" "count counts usable links"
assert_eq "$(subs_count "$D/missing.txt")" "0" "missing file counts zero"

# --- list cache --------------------------------------------------------------
# Parsing used to run on every state poll (two full passes: count + list),
# which pegged jq on slow CPUs. The panel subscription is parsed once into
# $DATA_DIR/sub-list.json keyed by md5; count and list then read the cache.
export DATA_DIR="$D/data"
mkdir -p "$DATA_DIR"
printf '%s\n' \
  'vless://u@203.0.113.9:443?type=xhttp&path=/x&security=reality&sni=r.test&pbk=pub&sid=abcd#Rly' \
  'vless://11111111-1111-4111-8111-111111111111@203.0.113.9:443?type=tcp&security=tls&sni=s.test#Plain' \
  'hy2://pw@198.51.100.7:22001?sni=h.test#HY2' \
  'tuic://abc:def@192.0.2.5:10443?sni=t.test#TUIC' \
  > "$DATA_DIR/sub.txt"
out=$(subs_list_cached "$DATA_DIR/sub.txt")
printf '%s' "$out" | jq -e '.entries | length == 4' >/dev/null || fail "cached list must have 4 entries"
[ -s "$DATA_DIR/sub-list.json" ] || fail "cache file was not written"
[ -s "$DATA_DIR/sub-list.json.gen" ] || fail "cache gen file was not written"
assert_eq "$(subs_count "$DATA_DIR/sub.txt")" "4" "cached count"
assert_eq "$(subs_list_cached "$DATA_DIR/sub.txt")" "$out" "second read hits the cache unchanged"
# Corrupt gen -> rebuild still returns the right list.
printf 'stale\n0\n' > "$DATA_DIR/sub-list.json.gen"
out2=$(subs_list_cached "$DATA_DIR/sub.txt")
printf '%s' "$out2" | jq -e '.entries | length == 4' >/dev/null || fail "stale gen must rebuild the cache"
# Changed payload invalidates by md5.
cp "$D/plain.txt" "$DATA_DIR/sub.txt"
assert_eq "$(subs_count "$DATA_DIR/sub.txt")" "2" "count follows a changed payload"

# --- why a payload was rejected ----------------------------------------------
# The operator has to be able to tell a dead provider from a wrong URL, so the
# wording is part of the interface.
printf '%s\n' '<html><body>login</body></html>' > "$D/page.html"
assert_match "$(subs_reject_reason "$D/page.html")" "web page" "an HTML answer is named"

# --- sing-box JSON profile ---------------------------------------------------
# A provider's sing-box JSON subscription is translated to share links here,
# because the rest of the panel (test/connect by line index) is link-based.
cat > "$D/good.json" <<'JSON'
{
  "outbounds": [
    { "type": "vless", "tag": "JSON VLESS", "server": "203.0.113.9", "server_port": 443,
      "uuid": "11111111-1111-4111-8111-111111111111",
      "tls": { "enabled": true, "server_name": "json.test", "insecure": false,
               "utls": { "enabled": true, "fingerprint": "firefox" } },
      "transport": { "type": "ws", "path": "/wsx", "headers": { "Host": ["cdn.test"] } } },
    { "type": "shadowsocks", "tag": "JSON SS", "server": "198.51.100.7", "server_port": 8388,
      "method": "aes-256-gcm", "password": "pw" },
    { "type": "direct", "tag": "direct" }
  ],
  "route": { "final": "proxy" }
}
JSON
assert_eq "$(subs_decode "$D/good.json" | wc -l | tr -d ' ')" "2" "JSON profile yields its usable outbounds only"
out=$(subs_list "$D/good.json")
printf '%s' "$out" | jq -e '.entries | length == 2' >/dev/null || fail "JSON list must have 2 entries"
printf '%s' "$out" | jq -e '.entries[0].label == "JSON VLESS"' >/dev/null || fail "JSON label from the tag"
printf '%s' "$out" | jq -e '.entries[0].proto == "vless"' >/dev/null || fail "JSON vless proto"
printf '%s' "$out" | grep -q '11111111' && fail "JSON list leaked a UUID"
# the translated link must come back through the normal parser intact
jlink=$(subs_decode "$D/good.json" | sed -n 1p)
assert_eq "$(link_to_outbound "$jlink" | jq -r '.transport.path')" "/wsx" "JSON ws path survives translation"
assert_eq "$(link_to_outbound "$jlink" | jq -r '.tls.utls.fingerprint')" "firefox" "JSON fingerprint survives translation"

# a profile whose outbounds have no credentials yields nothing, and the
# rejection message names the JSON instead of blaming the provider.
cat > "$D/profile.json" <<'JSON'
{
  "dns": { "final": "local-dns" },
  "inbounds": [ { "type": "tun" } ],
  "outbounds": [ { "type": "vless", "server": "203.0.113.9", "server_port": 443 } ]
}
JSON
assert_eq "$(subs_count "$D/profile.json")" "0" "credentialless JSON profile yields nothing"
assert_match "$(subs_reject_reason "$D/profile.json")" "sing-box JSON profile" \
  "an unusable sing-box profile is named, not called broken"

assert_eq "$(subs_reject_reason "$D/missing.txt")" "the subscription was empty" \
  "a missing file is called empty"
: > "$D/empty.txt"
assert_eq "$(subs_reject_reason "$D/empty.txt")" "the subscription was empty" \
  "an empty file is called empty"

printf '%s\n' 'nothing here' > "$D/junk.txt"
assert_match "$(subs_reject_reason "$D/junk.txt")" "bytes" \
  "an unknown payload reports its size"
# --- dual engine in one list ---------------------------------------------
{ printf '%s\n' 'vless://u@203.0.113.9:443?type=xhttp&path=/x&security=reality&sni=r.test&pbk=pub&sid=abcd#Rly';
  printf '%s\n' 'vless://11111111-1111-4111-8111-111111111111@203.0.113.9:443?type=tcp&security=tls&sni=s.test#Plain';
  printf '%s\n' 'vless://22222222-2222-4222-8222-222222222222@192.0.2.5:8443?type=tcp&security=reality&pbk=pub2&sid=ef01&sni=r2.test&fp=chrome#RlyTcp';
  printf '%s\n' 'hy2://pw@198.51.100.7:22001?sni=h.test#HY2';
  printf '%s\n' 'tuic://abc:def@192.0.2.5:10443?sni=t.test#TUIC'; } > "$D/mixed.txt"
out=$(subs_list "$D/mixed.txt")
printf '%s' "$out" | jq -e '.entries | length == 5' >/dev/null || fail 'mixed list must keep all five rows'
printf '%s' "$out" | jq -e '.entries[0].engine == "xray"' >/dev/null || fail 'xhttp row must be tagged xray'
printf '%s' "$out" | jq -e '.entries[1].engine == "sing-box"' >/dev/null || fail 'vless/tcp row must be tagged sing-box'
printf '%s' "$out" | jq -e '.entries[2].engine == "xray"' >/dev/null || fail 'plain reality row must be tagged xray'
printf '%s' "$out" | jq -e '.entries[3].engine == "sing-box"' >/dev/null || fail 'hysteria2 row must be tagged sing-box'

# --- Clash YAML --------------------------------------------------------------
cat > "$D/clash.yaml" <<'YAML'
mixed-port: 7890
proxies:
  - name: Clash VLESS
    type: vless
    server: 203.0.113.9
    port: 443
    uuid: 11111111-1111-4111-8111-111111111111
    network: ws
    tls: true
    servername: clash.test
    client-fingerprint: chrome
    ws-opts:
      path: /clashws
      headers:
        Host: cdn.test
  - name: "Clash HY2"
    type: hysteria2
    server: 198.51.100.7
    port: 22001
    password: secret
    sni: hy.test
    skip-cert-verify: true
    obfs: salamander
    obfs-password: guard
  - name: Clash Reality
    type: vless
    server: 192.0.2.5
    port: 8443
    uuid: 22222222-2222-4222-8222-222222222222
    network: tcp
    tls: true
    reality-opts:
      public-key: pubkey123
      short-id: ab12
proxy-groups:
  - name: Proxy
    type: select
YAML
assert_eq "$(subs_decode "$D/clash.yaml" | wc -l | tr -d ' ')" "3" "Clash yields its proxies only"
out=$(subs_list "$D/clash.yaml")
printf '%s' "$out" | jq -e '.entries | length == 3' >/dev/null || fail "Clash list must have 3 entries"
printf '%s' "$out" | jq -e '.entries[0].label == "Clash VLESS"' >/dev/null || fail "Clash label"
printf '%s' "$out" | jq -e '.entries[1].proto == "hysteria2"' >/dev/null || fail "Clash hy2 proto"
clink=$(subs_decode "$D/clash.yaml" | sed -n 1p)
assert_eq "$(link_to_outbound "$clink" | jq -r '.transport.headers.Host[0]')" "cdn.test" "Clash ws Host survives"
assert_eq "$(link_to_outbound "$clink" | jq -r '.tls.utls.fingerprint')" "chrome" "Clash fingerprint survives"
rlink=$(subs_decode "$D/clash.yaml" | sed -n 3p)
assert_eq "$(link_to_outbound "$rlink" | jq -r '.tls.reality.public_key')" "pubkey123" "Clash reality key survives"
hlink=$(subs_decode "$D/clash.yaml" | sed -n 2p)
assert_eq "$(link_to_outbound "$hlink" | jq -r '.obfs.password')" "guard" "Clash obfs password survives"
