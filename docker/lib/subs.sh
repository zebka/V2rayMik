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

# subs_decode <raw-file> — one link per line, whatever the payload shape.
# Only the non-link branch is base64. That branch normalises URL-safe
# alphabets and restores missing padding, because subscription services
# routinely hand out unpadded or url-safe base64.
subs_decode() {
  raw=$1
  head=$(head -c 200 "$raw" 2>/dev/null | tr -d '\r\n')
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
    | grep -v '^$'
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
  gen=$(gen_of "$raw")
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
  [ "$_g" = "$(gen_of "$raw")" ] || return 1
  printf '%s' "${_n:-0}"
}

subs_list_cached() {
  raw=$1
  cache=$(subs_cache_path "$raw")
  subs_ensure_cache "$raw"
  [ -n "$cache" ] && [ -f "$cache" ] && [ -s "$cache" ] \
    && [ "$(head -n 1 "$cache.gen" 2>/dev/null)" = "$(gen_of "$raw")" ] \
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
      printf 'that link is a sing-box JSON profile, not a list of links; pick the v2ray/links subscription in the provider panel'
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
