# Route planning and container bring-up. Sourced by entrypoint.sh.

# detect_egress — the container's real interface name. RouterOS names the
# container's NIC after the veth (veth-v2raymik), not eth0, so this must never be
# hard-coded. It must also skip `tun0`: once the engine is up, a `default dev tun0`
# can appear before the real one, and a /32 bypass installed through the tunnel
# is a loop.
detect_egress() {
  ip route show 2>/dev/null | awk -v t="${TUN_NAME:-tun0}" '
    $1 == "default" {
      for (i = 1; i <= NF; i++) if ($i == "dev") { d = $(i + 1); if (d != t) { print d; exit } }
    }'
}

# detect_gateway — the default gateway inside the container (172.17.0.1).
detect_gateway() {
  ip route show 2>/dev/null | awk '
    $1 == "default" {
      for (i = 1; i <= NF; i++) if ($i == "via") { print $(i + 1); exit }
    }'
}

# admin_fetch_args — curl arguments that send an admin fetch out the direct
# egress. The panel must keep working when the active node is dead: detect_egress
# skips tun0, and the container IP is the source the entrypoint's
# `ip rule ... lookup 100` bypass table matches. The resolver is bound to the
# same NIC when the image's curl implements --dns-interface (see below). Empty
# output means no direct path was found; the caller then leaves curl on its
# normal routes.
admin_fetch_args() {
  eth=$(detect_egress 2>/dev/null || true)
  [ -n "$eth" ] || return 0
  cip=$(ip -4 addr show dev "$eth" 2>/dev/null \
        | awk '/inet /{print $2}' | cut -d/ -f1 | head -n 1)
  [ -n "$cip" ] || return 0
  args="--interface $cip"
  # --interface does not apply to DNS: with c-ares, curl looks up the name from
  # whatever route the main table gives, which is tun0 once the tunnel is up.
  # Binding the resolver to the direct NIC is the fix (--dns-interface) and
  # --dns-servers pins a resolver reachable that way. The threaded-resolver
  # build (Debian armv5) does not implement either option and exits 2 with
  # "the installed libcurl version doesn't support this" instead of ignoring
  # it, so only add them when the running curl accepts them. An unsupported
  # build still gets the connection out directly; only a hostname lookup can
  # then fail, and the CGI's own max-time bounds that.
  if curl_dns_bindable; then
    args="$args --dns-interface $eth --dns-servers ${ADMIN_DNS:-1.1.1.1}"
  fi
  printf '%s' "$args"
}

# curl_dns_bindable — true when this curl implements the DNS bind options.
# The probe URL is an IP literal, so no lookup runs; unsupported options make
# curl fail at option time (status 2) instead of reaching the connect (7).
curl_dns_bindable() {
  curl --dns-interface lo --dns-servers 127.0.0.1 --max-time 1 \
       -s -o /dev/null http://127.0.0.1:1 2>/dev/null
  [ $? -ne 2 ]
}

# admin_tunnel_ok — true only when a real request through the tunnel answers.
# status.json says whether tun0 and its routes are installed, not whether the
# active node passes traffic: a dead node keeps .up=true, and a fetch that
# trusts it sits in the proxy until it times out.
admin_tunnel_ok() {
  ip link show dev "${TUN_NAME:-tun0}" >/dev/null 2>&1 || return 1
  code=$(curl -s -o /dev/null --max-time "${ADMIN_PROBE_TIMEOUT:-4}" \
           -w '%{http_code}' \
           "${ADMIN_PROBE_URL:-http://connectivitycheck.gstatic.com/generate_204}" \
           2>/dev/null) || true
  [ "$code" = "204" ]
}

# tunnel_probe — prints "<http-code> <ms>" for one real request through the
# tunnel (no binding: the half-default tun routes carry it). The panel's
# Health section uses it to report traffic truth instead of config intent:
# "tun0 exists" and "the node passes traffic" are different claims, and only
# the second one tells the operator whether a switch is needed.
tunnel_probe() {
  out=$(curl -s -o /dev/null --max-time "${ADMIN_PROBE_TIMEOUT:-5}" \
          -w '%{http_code} %{time_total}' \
          "${ADMIN_PROBE_URL:-http://connectivitycheck.gstatic.com/generate_204}" \
          2>/dev/null) || true
  code=${out%% *}
  secs=${out##* }
  case "$code" in ''|*[!0-9]*) code=0 ;; esac
  case "$secs" in ''|*[!0-9.]*) secs=0 ;; esac
  ms=$(awk -v s="$secs" 'BEGIN { printf "%d", s * 1000 + 0.5 }')
  printf '%s %s' "$code" "${ms:-0}"
}

# plan_routes <endpoint-ip> [tun] [eth] [gateway]
# The endpoint bypass MUST go via the default gateway. `dev <eth>` would make the
# endpoint on-link, and the container would ARP for a host that is not on its
# subnet — the route looks right and nothing works.
plan_routes() {
  ip=$1
  tun=${2:-tun0}
  eth=${3:-eth0}
  gw=${4:-}
  if [ -n "$gw" ]; then
    printf 'ip route replace %s/32 via %s dev %s\n' "$ip" "$gw" "$eth"
  else
    printf 'ip route replace %s/32 dev %s\n' "$ip" "$eth"
  fi
  printf 'ip route replace 0.0.0.0/1 dev %s\n' "$tun"
  printf 'ip route replace 128.0.0.0/1 dev %s\n' "$tun"
}

# endpoint_of <link|outbound-json> — prints host:port.
endpoint_of() {
  src=$1
  case "$src" in
    \{*) ob=$src ;;
    *) ob=$(link_to_outbound "$src") ;;
  esac
  addr=$(printf '%s' "$ob" | jq -r '.server // ""')
  port=$(printf '%s' "$ob" | jq -r '.server_port // ""')
  if [ -z "$addr" ] || [ -z "$port" ]; then
    echo "unsupported-outbound: the outbound has no server/server_port (direct, block and similar have no endpoint)" >&2
    exit 2
  fi
  printf '%s:%s\n' "$addr" "$port"
}

# is_ipv4 <string>
is_ipv4() {
  case "$1" in
    *[!0-9.]*|"") return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'
}

# resolve_endpoint <host> — prints an IPv4 address.
# ENDPOINT_IP overrides resolution (multi-A/CDN endpoints, poisoned resolvers).
# A literal IPv4 is returned as-is; busybox nslookup cannot resolve one.
resolve_endpoint() {
  host=$1
  if [ -n "${ENDPOINT_IP:-}" ]; then
    printf '%s\n' "$ENDPOINT_IP"
    return 0
  fi
  if is_ipv4 "$host"; then
    printf '%s\n' "$host"
    return 0
  fi
  i=0
  while [ "$i" -lt 10 ]; do
    # Local resolvers are sometimes poisoned: they answer with a private or
    # filter address (10.x, 172.16-31.x, 192.168.x, 100.64/10). A real node is
    # public, so those answers are skipped and the public resolvers are asked.
    for server in "" 1.1.1.1 8.8.8.8; do
      ip=$(nslookup "$host" $server 2>/dev/null \
           | awk '/^Address[ 0-9]*:/ {print $NF}' \
           | grep -E '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' \
           | grep -Ev '^(127|0|10)\.|^192\.168\.|^172\.(1[6-9]|2[0-9]|3[01])\.|^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.|^169\.254\.' \
           | head -n 1)
      if [ -n "$ip" ]; then
        printf '%s\n' "$ip"
        return 0
      fi
    done
    i=$((i + 1))
    [ "$i" -lt 10 ] && sleep 3
  done
  echo "resolve-failed: $host (set ENDPOINT_IP to skip resolution)" >&2
  exit 3
}

# wait_for_tun <name> <pid> — waits up to 10s for the interface the engine creates.
wait_for_tun() {
  name=$1
  pid=$2
  i=0
  while [ "$i" -lt 20 ]; do
    ip link show dev "$name" >/dev/null 2>&1 && return 0
    kill -0 "$pid" 2>/dev/null || return 1
    i=$((i + 1))
    sleep 0.5
  done
  return 1
}

# verify_routes <tun> — the tunnel only works if traffic really enters the TUN.
# The probe address must be one that nothing else routes out of the container
# (203.0.113.1 is TEST-NET-3, used only for this).
verify_routes() {
  tun=$1
  probe=${VERIFY_PROBE:-203.0.113.1}
  got=$(ip route get "$probe" 2>/dev/null || true)
  case "$got" in
    *"dev $tun"*) return 0 ;;
    *)
      echo "route-not-installed: 'ip route get ${probe}' says: ${got:-nothing}" >&2
      return 1
      ;;
  esac
}
