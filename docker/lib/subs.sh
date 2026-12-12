# Subscription handling: decode a payload, turn links into list rows.
# Depends on links.sh and xray.sh (link_to_outbound, link_to_xray_outbound)
# being sourced first.
#
# The row parser knows which engine built the outbound, but the engine string
# is resolved again per link in subs_list via engine_of_link, which is a
# lightweight query scan (no decode except for vmess).

# subs_entry <link> — "label|protocol|host|port", or non-zero if unparseable.
# One jq per outbound: on slow CPUs (EN7562CT) process startup dominates, and
# this used to cost three jq runs per link, twice per row (usable + entry).
subs_entry() {
  link=$1
  if ob=$(link_to_outbound "$link" 2>/dev/null) && [ -n "$ob" ]; then
    row=$(printf '%s' "$ob" | jq -r '[.type // "", .server // "", (.server_port // "")] | @tsv' 2>/dev/null)
  elif ob=$(link_to_xray_outbound "$link" 2>/dev/null) && [ -n "$ob" ]; then
    row=$(printf '%s' "$ob" | jq -r '[.protocol // "", (.settings.vnext[0].address // .settings.servers[0].address // ""), ((.settings.vnext[0].port // .settings.servers[0].port) // "")] | @tsv' 2>/dev/null)
  else
    return 1
  fi
  oldifs=$IFS
  IFS=$(printf '\t')
  # shellcheck disable=SC2086
  set -- $row
  IFS=$oldifs
  proto=$1; addr=$2; port=$3
  [ -n "$proto" ] && [ -n "$addr" ] && [ -n "$port" ] || return 1

  label=""
  case "$link" in
    *"#"*) label=$(urldecode "${link##*#}") ;;
  esac
  [ -n "$label" ] || label="$proto $addr:$port"
  printf '%s|%s|%s|%s' "$label" "$proto" "$addr" "$port"
}

# subs_json_to_links <file> — a sing-box JSON profile becomes share links, one
# per line. The panel pipeline is link-based (index = raw line number), so a
# JSON profile has to be translated to links here rather than consumed as
# objects. Only outbounds with every field the link needs survive; direct,
# block, selector and urltest entries have no server or no place in a link.
subs_json_to_links() {
  jq -r '
    def u: @uri;
    def tagof: (.tag // ((.type // "?") + " " + (.server // "")));
    def tlsq:
      (if .tls.reality.enabled then "security=reality&pbk=\(.tls.reality.public_key // "" | u)&sid=\(.tls.reality.short_id // "" | u)"
       elif .tls.enabled then "security=tls" else "security=none" end)
      + (if (.tls.server_name // "") != "" then "&sni=\(.tls.server_name | u)" else "" end)
      + (if .tls.insecure then "&insecure=1" else "" end)
      + (if (.tls.utls.fingerprint // "") != "" then "&fp=\(.tls.utls.fingerprint)" else "" end)
      + (if (.tls.alpn // null) != null then "&alpn=\(.tls.alpn | join(",") | u)" else "" end);
    def trq:
      "type=\(.transport.type // "tcp")"
      + (if (.transport.path // "") != "" then "&path=\(.transport.path | u)" else "" end)
      + (if ((.transport.host // .transport.headers.Host[0] // "") != "") then "&host=\((.transport.host // .transport.headers.Host[0]) | u)" else "" end)
      + (if (.transport.service_name // "") != "" then "&serviceName=\(.transport.service_name | u)" else "" end);
    .outbounds[]?
    | select(.server != null and .server_port != null)
    | tagof as $tag
    | if .type == "vless" and .uuid then
        "vless://\(.uuid | u)@\(.server):\(.server_port)?\(tlsq)&\(trq)&flow=\(.flow // "" | u)#\($tag | u)"
      elif .type == "vmess" and .uuid then
        "vmess://\(({v:"2", ps:$tag, add:.server, port:(.server_port | tostring), id:.uuid,
                     scy:(.security // "auto"), net:(.transport.type // "tcp"),
                     host:(.transport.host // .transport.headers.Host[0] // ""),
                     path:(.transport.path // .transport.service_name // ""),
                     tls:(if .tls.enabled or .tls.reality.enabled then "tls" else "" end),
                     sni:(.tls.server_name // ""),
                     alpn:((.tls.alpn // []) | join(","))} | @json | @base64))"
      elif .type == "trojan" and .password then
        "trojan://\(.password | u)@\(.server):\(.server_port)?\(tlsq)&\(trq)#\($tag | u)"
      elif .type == "shadowsocks" and .method and .password then
        "ss://\((.method + ":" + .password) | @base64)@\(.server):\(.server_port)#\($tag | u)"
      elif .type == "hysteria2" and .password then
        "hysteria2://\(.password | u)@\(.server):\(.server_port)?\(tlsq)"
        + (if .obfs then "&obfs=\(.obfs.type)&obfs-password=\(.obfs.password // "" | u)" else "" end)
        + "#\($tag | u)"
      elif .type == "tuic" and .uuid and .password then
        "tuic://\(.uuid | u):\(.password | u)@\(.server):\(.server_port)?\(tlsq)&congestion_control=\(.congestion_control // "bbr")#\($tag | u)"
      elif .type == "anytls" and .password then
        "anytls://\(.password | u)@\(.server):\(.server_port)?\(tlsq)#\($tag | u)"
      else empty
      end
  ' "$1" 2>/dev/null
}

# uri_enc <string> — percent-encode one field for a generated link.
uri_enc() {
  jq -rn --arg v "$1" '$v | @uri' 2>/dev/null
}

# subs_clash_to_links <file> — the common Clash `proxies:` subset becomes
# share links. This is a deliberately small line parser (the image has no YAML
# library): flat keys plus one level of reality-opts/ws-opts/grpc-opts.
# Flow-style maps and anchors are not understood and simply yield no link.
subs_clash_to_links() {
  ctmp=$(mktemp)
  awk '
    function clean(v) {
      sub(/[ \t]+$/, "", v)
      if ((substr(v,1,1) == "\"" && substr(v,length(v),1) == "\"") || \
          (substr(v,1,1) == "\047" && substr(v,length(v),1) == "\047")) v = substr(v, 2, length(v)-2)
      return v
    }
    function flush() {
      if (name != "" && type != "" && server != "" && port != "") {
        printf "%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\037%s\n", \
          name, type, server, port, uuid, password, cipher, network, servername, \
          fp, flow, tlsopt, pubkey, shortid, skip, path, hosth, svc, obfs, obfspass
      }
      name=""
    }
    function reset() {
      name=""; type=""; server=""; port=""; uuid=""; password=""; cipher=""
      network="tcp"; servername=""; fp=""; flow=""; tlsopt=""; pubkey=""; shortid=""
      skip=""; path=""; hosth=""; svc=""; obfs=""; obfspass=""; section=""; base=-1
    }
    BEGIN { inp=0; reset() }
    /^proxies:/ { inp=1; next }
    inp && /^[^ \t]/ { flush(); inp=0; next }
    !inp { next }
    /^[ \t]*-[ \t]/ {
      flush(); reset()
      # the proxy keys sit two columns right of the dash; that indent is the
      # base level everything else is measured against (usually 4 spaces)
      base=0
      while (substr($0, base+1, 1) == " ") base++
      base += 2
      line=$0
      sub(/^[ \t]*-[ \t]*/, "", line)
      if (line ~ /^[A-Za-z_-]+:/) {
        k=line; sub(/:.*/, "", k); v=line; sub(/^[^:]*:[ \t]*/, "", v); v=clean(v)
        if (k=="name") name=v; else if (k=="type") type=v; else if (k=="server") server=v
        else if (k=="port") port=v; else if (k=="uuid") uuid=v
      }
      next
    }
    {
      line=$0
      ind=0
      while (substr(line, ind+1, 1) == " ") ind++
      rest=substr(line, ind+1)
      colon=index(rest, ":")
      if (colon == 0) next
      k=substr(rest, 1, colon-1)
      v=substr(rest, colon+1)
      sub(/^[ \t]+/, "", v)
      v=clean(v)
      if (ind == base) {
        section=""
        if (k=="reality-opts" || k=="ws-opts" || k=="grpc-opts") { section=k; next }
        if (k=="name") name=v; else if (k=="type") type=v; else if (k=="server") server=v
        else if (k=="port") port=v; else if (k=="uuid") uuid=v; else if (k=="password") password=v
        else if (k=="cipher") cipher=v; else if (k=="network") network=v
        else if (k=="servername" || k=="sni") servername=v
        else if (k=="client-fingerprint") fp=v; else if (k=="flow") flow=v
        else if (k=="tls") tlsopt=v; else if (k=="skip-cert-verify") skip=v
        else if (k=="obfs") obfs=v; else if (k=="obfs-password") obfspass=v
      } else if (section=="reality-opts") {
        if (k=="public-key") pubkey=v; else if (k=="short-id") shortid=v
      } else if (section=="ws-opts") {
        if (k=="path") path=v; else if (k=="Host") hosth=v
      } else if (section=="grpc-opts") {
        if (k=="grpc-service-name") svc=v
      }
    }
    END { flush() }
  ' "$1" 2>/dev/null > "$ctmp"
  # Feed the loop from a file, not the pipe: commands inside the loop body
  # (uri_enc/jq) share the pipe's stdin under dash and can consume rows.
  while IFS="$(printf '\037')" read -r name type server port uuid password cipher network servername fp flow tlsopt pubkey shortid skip path hosth svc obfs obfspass; do
    [ -n "$server" ] && [ -n "$port" ] || continue
    label=$(uri_enc "$name")
    sni=$servername
    [ -n "$sni" ] || sni=$server
    case "$type" in
      vless)
        if [ -n "$pubkey" ]; then
          printf 'vless://%s@%s:%s?security=reality&sni=%s&pbk=%s&sid=%s&type=%s' \
            "$(uri_enc "$uuid")" "$server" "$port" "$(uri_enc "$sni")" "$(uri_enc "$pubkey")" "$(uri_enc "$shortid")" "$network"
        elif [ "$tlsopt" = "true" ]; then
          printf 'vless://%s@%s:%s?security=tls&sni=%s&type=%s' \
            "$(uri_enc "$uuid")" "$server" "$port" "$(uri_enc "$sni")" "$network"
        else
          printf 'vless://%s@%s:%s?type=%s' "$(uri_enc "$uuid")" "$server" "$port" "$network"
        fi
        [ -n "$fp" ] && printf '&fp=%s' "$(uri_enc "$fp")"
        [ -n "$flow" ] && printf '&flow=%s' "$(uri_enc "$flow")"
        [ -n "$path" ] && printf '&path=%s' "$(uri_enc "$path")"
        [ -n "$hosth" ] && printf '&host=%s' "$(uri_enc "$hosth")"
        [ -n "$svc" ] && printf '&serviceName=%s' "$(uri_enc "$svc")"
        printf '#%s\n' "$label"
        ;;
      vmess)
        jq -cn --arg ps "$name" --arg add "$server" --argjson port "$port" \
          --arg id "$uuid" --arg net "$network" --arg host "$hosth" --arg path "$path" \
          --arg tls "$tlsopt" --arg sni "$sni" \
          '{v:"2",ps:$ps,add:$add,port:($port|tostring),id:$id,scy:"auto",net:$net,host:$host,path:$path,
            tls:(if $tls=="true" then "tls" else "" end),sni:$sni,alpn:""} | @json | @base64' \
          | sed 's/^/vmess:\/\//' | tr -d '\n'
        printf '#%s\n' "$label"
        ;;
      trojan)
        printf 'trojan://%s@%s:%s?security=tls&sni=%s&type=%s' \
          "$(uri_enc "$password")" "$server" "$port" "$(uri_enc "$sni")" "$network"
        [ "$skip" = "true" ] && printf '&allowInsecure=1'
        [ -n "$path" ] && printf '&path=%s' "$(uri_enc "$path")"
        [ -n "$hosth" ] && printf '&host=%s' "$(uri_enc "$hosth")"
        [ -n "$svc" ] && printf '&serviceName=%s' "$(uri_enc "$svc")"
        printf '#%s\n' "$label"
        ;;
      ss|shadowsocks)
        printf 'ss://%s@%s:%s#%s\n' \
          "$(printf '%s:%s' "$cipher" "$password" | base64 | tr -d '\n')" "$server" "$port" "$label"
        ;;
      hysteria2|hy2)
        printf 'hysteria2://%s@%s:%s?sni=%s' "$(uri_enc "$password")" "$server" "$port" "$(uri_enc "$sni")"
        [ "$skip" = "true" ] && printf '&insecure=1'
        [ -n "$obfs" ] && printf '&obfs=%s&obfs-password=%s' "$(uri_enc "$obfs")" "$(uri_enc "$obfspass")"
        printf '#%s\n' "$label"
        ;;
      tuic)
        printf 'tuic://%s:%s@%s:%s?sni=%s' "$(uri_enc "$uuid")" "$(uri_enc "$password")" "$server" "$port" "$(uri_enc "$sni")"
        [ "$skip" = "true" ] && printf '&allow_insecure=1'
        printf '#%s\n' "$label"
        ;;
      anytls)
        printf 'anytls://%s@%s:%s?sni=%s' "$(uri_enc "$password")" "$server" "$port" "$(uri_enc "$sni")"
        [ "$skip" = "true" ] && printf '&insecure=1'
        printf '#%s\n' "$label"
        ;;
    esac
  done < "$ctmp"
  rm -f "$ctmp"
}

# subs_decode <raw-file> — one link per line, whatever the payload shape.
# Only the non-link branch is base64. That branch normalises URL-safe
# alphabets and restores missing padding, because subscription services
# routinely hand out unpadded or url-safe base64.
subs_decode() {
  raw=$1
  head=$(head -c 200 "$raw" 2>/dev/null | tr -d '\r\n')
  trimmed=$(printf '%s' "$head" | sed 's/^[[:space:]]*//')
  # JSON (sing-box profile) and Clash YAML are translated to links first; the
  # rest of the pipeline only understands one link per line.
  case "$trimmed" in
    '{'*)
      subs_json_to_links "$raw" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v '^$' || true
      return 0
      ;;
  esac
  if head -c 4000 "$raw" 2>/dev/null | grep -q '^proxies:'; then
    subs_clash_to_links "$raw" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v '^$' || true
    return 0
  fi
  case "$head" in
    *://*) cat "$raw" ;;
    *) {
      b64=$(tr -d '\r\n \t' < "$raw" | tr '_-' '/+')
      pad=$(( (4 - ${#b64} % 4) % 4 ))
      while [ "$pad" -gt 0 ]; do b64="${b64}="; pad=$((pad - 1)); done
      printf '%s' "$b64" | base64 -d 2>/dev/null || cat "$raw"
    } ;;
  esac \
    | tr -d '\r' \
    | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
    | grep -v '^$' || true
}

# subs_usable <link> — parseable and not a placeholder pointing at this host.
subs_usable() {
  row=$(subs_entry "$1" 2>/dev/null) || return 1
  host=${row#*|}; host=${host#*|}; host=${host%%|*}
  case "$host" in
    ""|127.*|0.0.0.0|localhost) return 1 ;;
  esac
  return 0
}

# subs_list <raw-file>
# Emits {"entries":[{i,label,proto,host,port,engine}]}. `i` is the raw
# line index in the decoded payload — the same number /cgi-bin/test and
# /connect use with sed. Anything else drifts the moment one line fails to
# parse.
# There is no port allowlist since 1.3.0: node ports belong to whoever runs
# the node and are never known in advance, so every parseable port is usable.
#
# Parsed once per subscription, then cached beside it: parsing runs the link
# parsers (several jq processes per link), which pegged an EN7562CT at 80%
# jq whenever the panel polled. The cache file is keyed by the payload's
# md5 (gen_of); a mismatch rebuilds. Counts come from the cache too, so
# state never re-parses. Only the count is trusted from a short/corrupt
# cache — anything else falls back to a rebuild.
#
# The stored gen carries a routing version prefix: engine routing is part of
# what a cached row means, so bumping the version forces one rebuild instead
# of serving stale sing-box tags for links that now route to Xray.
SUB_LIST_CACHE_VER=2
subs_cache_gen() {
  printf 'v%s:%s' "$SUB_LIST_CACHE_VER" "$(gen_of "$1")"
}
subs_cache() {
  cache_dir=${DATA_DIR:-/data}
  printf '%s' "${SUB_LIST_CACHE:-$cache_dir/sub-list.json}"
}

# subs_cache_path <raw-file> — the cache for this payload, or empty when the
# payload is not the panel's cached subscription (temp files in tests).
subs_cache_path() {
  raw=$1
  case "$raw" in
    "${DATA_DIR:-/data}/sub.txt"|"${SUB_FILE:-$DATA_DIR/sub.txt}")
      subs_cache
      ;;
    *) printf '' ;;
  esac
}

# subs_ensure_cache <raw-file> — writes the list cache (and count) once,
# under a mkdir lock so concurrent first polls build it once, not twice.
subs_ensure_cache() {
  raw=$1
  cache=$(subs_cache_path "$raw")
  [ -n "$cache" ] || return 0
  [ -f "$raw" ] || return 0
  gen=$(subs_cache_gen "$raw")
  mkdir -p "$(dirname "$cache")" 2>/dev/null || return 0
  # Fast path: a matching gen means the cache is fresh; no lock needed.
  _cached_gen=$(head -n 1 "$cache.gen" 2>/dev/null || true)
  [ -n "$_cached_gen" ] && [ "$_cached_gen" = "$gen" ] && [ -s "$cache" ] && return 0
  # Lock: two panels polling at once must not both rebuild into the same file.
  lockd="$cache.lock"
  tries=0
  mkdir "$lockd" 2>/dev/null || {
    # Another writer holds it; wait briefly for it to finish, then re-check.
    while [ $tries -lt 20 ] && [ -d "$lockd" ]; do
      sleep 1
      tries=$((tries + 1))
    done
    _cached_gen=$(head -n 1 "$cache.gen" 2>/dev/null || true)
    [ -n "$_cached_gen" ] && [ "$_cached_gen" = "$gen" ] && [ -s "$cache" ] && return 0
    return 0
  }
  # Re-check under the lock: the other writer may have just finished.
  _cached_gen=$(head -n 1 "$cache.gen" 2>/dev/null || true)
  [ -n "$_cached_gen" ] && [ "$_cached_gen" = "$gen" ] && [ -s "$cache" ] \
    && { rmdir "$lockd" 2>/dev/null; return 0; }
  # subs_list uses $tmp internally; keep the cache temp under its own name
  # so the nested call cannot delete this file before it is moved into place.
  ctmp=$(mktemp)
  subs_list "$raw" > "$ctmp" 2>/dev/null || { rm -f "$ctmp"; rmdir "$lockd" 2>/dev/null; return 0; }
  cnt=$(jq -r '.entries | length' "$ctmp" 2>/dev/null || printf '0')
  case "$cnt" in ''|*[!0-9]*) cnt=0 ;; esac
  mv -f "$ctmp" "$cache" 2>/dev/null || { rm -f "$ctmp"; rmdir "$lockd" 2>/dev/null; return 0; }
  printf '%s\n%s\n' "$gen" "$cnt" > "$cache.gen.tmp"
  mv -f "$cache.gen.tmp" "$cache.gen" 2>/dev/null
  rmdir "$lockd" 2>/dev/null
  return 0
}

subs_count_cached() {
  raw=$1
  cache=$(subs_cache_path "$raw")
  [ -n "$cache" ] || return 1
  subs_ensure_cache "$raw"
  [ -f "$cache.gen" ] || return 1
  _g=$(head -n 1 "$cache.gen" 2>/dev/null)
  _n=$(sed -n 2p "$cache.gen" 2>/dev/null)
  [ "$_g" = "$(subs_cache_gen "$raw")" ] || return 1
  printf '%s' "${_n:-0}"
}

subs_list_cached() {
  raw=$1
  cache=$(subs_cache_path "$raw")
  subs_ensure_cache "$raw"
  [ -n "$cache" ] && [ -f "$cache" ] && [ -s "$cache" ] \
    && [ "$(head -n 1 "$cache.gen" 2>/dev/null)" = "$(subs_cache_gen "$raw")" ] \
    && { cat "$cache"; return 0; }
  subs_list "$raw"
}

subs_list() {
  raw=$1
  printf '{"entries":['
  first=1
  n=0
  tmp=$(mktemp)
  subs_decode "$raw" > "$tmp" 2>/dev/null || true
  while IFS= read -r link; do
    idx=$n
    n=$((n + 1))
    row=$(subs_entry "$link") || continue
    label=${row%%|*}; rest=${row#*|}
    proto=${rest%%|*}; rest=${rest#*|}
    host=${rest%%|*}; port=${rest#*|}
    case "$host" in
      ""|127.*|0.0.0.0|localhost) continue ;;
    esac
    engine=$(engine_of_link "$link")
    [ "$first" -eq 1 ] || printf ','
    first=0
    printf '{"i":%s,"label":"%s","proto":"%s","host":"%s","port":"%s","engine":"%s"}' \
      "$idx" "$(json_escape "$label")" "$(json_escape "$proto")" \
      "$(json_escape "$host")" "$(json_escape "$port")" "$engine"
  done < "$tmp"
  rm -f "$tmp"
  printf ']}'
}

# subs_reject_reason <raw-file> — why a payload produced no usable links.
# The operator has to know which side to fix: the provider, the URL, or the
# panel. A sing-box JSON profile, for instance, is a valid subscription that
# this panel cannot use, and saying so is the difference between "broken" and
# "wrong link".
subs_reject_reason() {
  raw=$1
  [ -f "$raw" ] && [ -s "$raw" ] || { printf 'the subscription was empty'; return 0; }
  size=$(wc -c < "$raw" | tr -d ' ')
  head=$(head -c 400 "$raw" | tr -d '\r\n')
  case "$head" in
    '<'*)
      printf 'the subscription returned a web page, not configs (a block or login page?)'
      ;;
    *'"outbounds"'*|*'"inbounds"'*|*'"route"'*)
      printf 'that sing-box JSON profile has no outbound this panel can use (needs server, port and credentials)'
      ;;
    *proxies:*)
      printf 'that Clash subscription yielded no usable proxies'
      ;;
    *)
      lines=$(subs_decode "$raw" 2>/dev/null | grep -c '' || true)
      printf 'no usable configs in that subscription (%s bytes, %s lines)' \
        "$size" "${lines:-0}"
      ;;
  esac
}

# subs_count <raw-file> — how many usable links, robust to a missing file.
# Reads the cache when the file is the panel subscription; parses otherwise.
subs_count() {
  [ -f "$1" ] || { printf '0'; return 0; }
  if c=$(subs_count_cached "$1" 2>/dev/null) && [ -n "$c" ]; then
    printf '%s' "$c"
    return 0
  fi
  tmp=$(mktemp)
  subs_decode "$1" > "$tmp"
  n=0
  while IFS= read -r link; do
    subs_usable "$link" && n=$((n + 1))
  done < "$tmp"
  rm -f "$tmp"
  printf '%s' "$n"
}
