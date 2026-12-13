#!/bin/sh
# Task 5: split routes and endpoint handling.
set -eu
. "$(dirname "$0")/../lib/assert.sh"
. ${APP_DIR:-/app}/lib/links.sh
. ${APP_DIR:-/app}/lib/routes.sh

out=$(plan_routes 203.0.113.9 tun0 eth0)
assert_eq "$(printf '%s\n' "$out" | sed -n 1p)" "ip route replace 203.0.113.9/32 dev eth0" "first route"
assert_eq "$(printf '%s\n' "$out" | sed -n 2p)" "ip route replace 0.0.0.0/1 dev tun0" "second route"
assert_eq "$(printf '%s\n' "$out" | sed -n 3p)" "ip route replace 128.0.0.0/1 dev tun0" "third route"
assert_eq "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "3" "exactly three routes"

# the endpoint bypass must go via the gateway: `dev eth0` alone makes an
# off-subnet host on-link and the container ARPs for nothing
out=$(plan_routes 203.0.113.9 tun0 veth-v2raymik 172.17.0.1)
assert_eq "$(printf '%s\n' "$out" | sed -n 1p)" \
  "ip route replace 203.0.113.9/32 via 172.17.0.1 dev veth-v2raymik" "route via gateway"

# the container's NIC is named after the veth, not eth0
mkdir -p /tmp/fakeip
cat > /tmp/fakeip/ip <<'EOF'
#!/bin/sh
# the real table, with a default dev tun0 listed first — the shape that broke
# detect_egress on the router
echo "0.0.0.0/1 dev tun0 scope link"
echo "default via 172.17.0.1 dev tun0"
echo "default via 172.17.0.1 dev veth-v2raymik"
echo "198.18.0.0/15 dev tun0 scope link"
EOF
chmod +x /tmp/fakeip/ip
out=$(PATH=/tmp/fakeip:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; detect_egress')
assert_eq "$out" "veth-v2raymik" "egress skips tun0"
out=$(PATH=/tmp/fakeip:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; detect_gateway')
assert_eq "$out" "172.17.0.1" "gateway detected from the default route"

# An admin fetch must be able to leave a dead tunnel. Binding the container IP
# matches the entrypoint's table 100 bypass; binding DNS to the same NIC stops a
# resolver query from taking tun0 and hanging with the node.
mkdir -p /tmp/fakeadmin
cat > /tmp/fakeadmin/ip <<'EOF'
#!/bin/sh
case "$*" in
  "route show"*) echo "0.0.0.0/1 dev tun0 scope link"; echo "default via 172.17.0.1 dev veth-v2raymik" ;;
  "-4 addr show dev veth-v2raymik") echo "    inet 172.17.0.2/24 scope global veth-v2raymik" ;;
esac
EOF
chmod +x /tmp/fakeadmin/ip
cat > /tmp/fakeadmin/curl <<'EOF'
#!/bin/sh
# Accept the DNS-bind options and fail at connect time, like a c-ares build.
case "$*" in
  *--dns-interface*) exit 7 ;;
esac
exit 0
EOF
chmod +x /tmp/fakeadmin/curl
out=$(PATH=/tmp/fakeadmin:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; admin_fetch_args')
assert_eq "$out" "--interface 172.17.0.2 --dns-interface veth-v2raymik --dns-servers 1.1.1.1" \
  "admin fetch binds the direct egress"

# The Debian armv5 libcurl uses the threaded resolver: it lists --dns-interface
# in --help but exits 2 when given it. Passing it unconditionally would break
# every fallback fetch there, so the options are probed first.
mkdir -p /tmp/fakeadmin2
cp /tmp/fakeadmin/ip /tmp/fakeadmin2/ip
cat > /tmp/fakeadmin2/curl <<'EOF'
#!/bin/sh
case "$*" in
  *--dns-interface*) exit 2 ;;
esac
exit 0
EOF
chmod +x /tmp/fakeadmin2/ip /tmp/fakeadmin2/curl
out=$(PATH=/tmp/fakeadmin2:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; admin_fetch_args')
assert_eq "$out" "--interface 172.17.0.2" \
  "a curl without DNS-bind support still leaves directly"

# The tunnel probe is a real request, not the .up flag: 204 means usable.
mkdir -p /tmp/fakeprobe
cat > /tmp/fakeprobe/ip <<'EOF'
#!/bin/sh
exit 0
EOF
cat > /tmp/fakeprobe/curl <<'EOF'
#!/bin/sh
printf '204'
EOF
chmod +x /tmp/fakeprobe/ip /tmp/fakeprobe/curl
out=$(PATH=/tmp/fakeprobe:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; admin_tunnel_ok && echo yes || echo no')
assert_eq "$out" "yes" "healthy tunnel probe"
cat > /tmp/fakeprobe/curl <<'EOF'
#!/bin/sh
printf '000'
EOF
chmod +x /tmp/fakeprobe/curl
out=$(PATH=/tmp/fakeprobe:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; admin_tunnel_ok && echo yes || echo no')
assert_eq "$out" "no" "dead tunnel probe"

# tunnel_probe reports code and milliseconds for the panel Health section:
# tun0 existing is not the claim, a 204 through it is.
cat > /tmp/fakeprobe/curl <<'EOF'
#!/bin/sh
printf '204 0.123'
EOF
chmod +x /tmp/fakeprobe/curl
out=$(PATH=/tmp/fakeprobe:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; tunnel_probe')
assert_eq "$out" "204 123" "probe reports code and ms"
cat > /tmp/fakeprobe/curl <<'EOF'
#!/bin/sh
printf '000 8.001'
EOF
chmod +x /tmp/fakeprobe/curl
out=$(PATH=/tmp/fakeprobe:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; tunnel_probe')
assert_eq "$out" "000 8001" "failed probe still reports its timing"

# The panel fetch must key off that probe, not status.json .up: .up is true as
# soon as tun0 and the routes exist, which a dead node also satisfies. The
# 2026-12-08 incident was exactly this line deciding "tunnel is up".
root=$(cd "$(dirname "$0")/../.." && pwd)
for cgi in sub update; do
  grep -qF 'admin_tunnel_ok' "$root/docker/web/cgi-bin/$cgi" \
    || fail "cgi-bin/$cgi must probe the tunnel instead of trusting .up"
  if grep -qF '.up == true' "$root/docker/web/cgi-bin/$cgi"; then
    fail "cgi-bin/$cgi still trusts status.json .up"
  fi
done

# defaults
out=$(plan_routes 198.51.100.7)
assert_eq "$(printf '%s\n' "$out" | sed -n 2p)" "ip route replace 0.0.0.0/1 dev tun0" "default tun name"

# endpoint_of from outbound JSON
json='{"type":"vless","server":"a.test","server_port":443,"uuid":"u"}'
assert_eq "$(endpoint_of "$json")" "a.test:443" "endpoint from json"

# endpoint_of from a share link
assert_eq "$(endpoint_of 'vless://u@203.0.113.9:8443?security=tls&type=tcp')" \
  "203.0.113.9:8443" "endpoint from link"

# endpoint_of knows hysteria2 (UDP endpoints have no special shape here)
assert_eq "$(endpoint_of 'hysteria2://p@203.0.113.9:22001?sni=a.test')" \
  "203.0.113.9:22001" "endpoint from a hysteria2 link"

# ENDPOINT_IP wins over resolution
out=$(ENDPOINT_IP=198.51.100.7 resolve_endpoint a.test)
assert_eq "$out" "198.51.100.7" "endpoint override"

# a literal IPv4 endpoint must not go through nslookup at all
mkdir -p /tmp/nodns
cat > /tmp/nodns/nslookup <<'EOF'
#!/bin/sh
echo "nslookup was called for $*" >&2
exit 1
EOF
chmod +x /tmp/nodns/nslookup
out=$(PATH=/tmp/nodns:$PATH sh -c '. ${APP_DIR:-/app}/lib/links.sh; . ${APP_DIR:-/app}/lib/routes.sh; resolve_endpoint 203.0.113.9' 2>/dev/null)
assert_eq "$out" "203.0.113.9" "literal ipv4 endpoint"

# an outbound with no endpoint (direct, block) is rejected, not rendered as ":"
set +e
msg=$(endpoint_of '{"type":"direct"}' 2>&1); code=$?
set -e
assert_eq "$code" "2" "endpointless outbound exit"
assert_match "$msg" "unsupported-outbound"

# verify_routes fails loudly when traffic does not enter the tun
mkdir -p /tmp/fakebin
cat > /tmp/fakebin/ip <<'EOF'
#!/bin/sh
echo "1.1.1.1 via 172.17.0.1 dev eth0 src 172.17.0.2"
EOF
chmod +x /tmp/fakebin/ip
set +e
msg=$(PATH=/tmp/fakebin:$PATH verify_routes tun0 2>&1); code=$?
set -e
assert_eq "$code" "1" "verify_routes detects a bypassed tun"
assert_match "$msg" "route-not-installed"
