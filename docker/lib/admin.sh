# Admin UI helpers. Sourced by the entrypoint and by every CGI.
#
# The panel has no password. It is meant for the LAN, where the only exposure
# is the dst-nat in the router script (src-address-list=mik-private). Anyone on the
# LAN can use the panel; do not expose it anywhere else.
#
# State lives in the persistent root-dir, never in the image:
#   $DATA_DIR/state.json   the active outbound
#   $DATA_DIR/sub.txt      the cached subscription payload
#   $DATA_DIR/lock.d/      the "a test is running" lock

DATA_DIR=${DATA_DIR:-/data}
WEB_ROOT=${WEB_ROOT:-/app/web}
ADMIN_PORT=${ADMIN_PORT:-8080}
ADMIN_LOCK_TTL=${ADMIN_LOCK_TTL:-120}

admin_log() { echo "v2raymik: $*" >&2; }

# start_admin — serve the page, or explain why not and keep running.
start_admin() {
  if [ ! -x "$(command -v httpd 2>/dev/null || true)" ]; then
    admin_log "admin-disabled: busybox httpd not found"
    return 0
  fi
  if [ ! -d "$WEB_ROOT" ]; then
    admin_log "admin-disabled: $WEB_ROOT missing"
    return 0
  fi
  mkdir -p "$DATA_DIR"
  httpd -f -p "$ADMIN_PORT" -h "$WEB_ROOT" &
  ADMIN_PID=$!
  admin_log "admin listening on :${ADMIN_PORT} (reachable only through the router's dst-nat, no password)"
}

# json_escape <string> — escaped contents, without the surrounding quotes.
json_escape() {
  printf '%s' "$1" \
    | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' \
          -e 's/\r/\\r/g' -e 's/\t/\\t/g' \
    | awk 'BEGIN{ORS=""} {if (NR>1) printf "\\n"; printf "%s", $0}'
}

# gen_of <file> — short fingerprint of the cached subscription.
gen_of() {
  [ -f "$1" ] || { printf ''; return 0; }
  md5sum "$1" 2>/dev/null | cut -d' ' -f1
}

# read_body — POST body from stdin, capped.
read_body() {
  len=${CONTENT_LENGTH:-0}
  case "$len" in ''|*[!0-9]*) len=0 ;; esac
  [ "$len" -gt 8192 ] && len=8192
  dd bs=1 count="$len" 2>/dev/null
}

url_decode() {
  # %XX decoding happens in awk, not with `printf %b`: BusyBox ash understands
  # \xHH in %b and dash (the Debian armv5 base) does not, so a %b decoder works
  # on Alpine and silently leaves `\x2F` in paths and labels everywhere else.
  # A literal backslash stays a backslash, `+` becomes a space, a malformed %
  # is left alone.
  printf '%s' "$1" | awk '
    BEGIN { for (i = 0; i < 256; i++) hex[sprintf("%02x", i)] = i }
    {
      if (NR > 1) printf "\n"
      out = ""
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (c == "%" && i + 2 <= n) {
          h = tolower(substr($0, i + 1, 2))
          # %00 would pass NUL to sprintf("%c", 0); some awk builds truncate
          # the C string there, dropping the rest of a path or password. Keep
          # the escape literal instead of ever producing a NUL byte.
          if (h == "00") { out = out "%00"; i += 2; continue }
          if (h in hex) { out = out sprintf("%c", hex[h]); i += 2; continue }
        }
        if (c == "+") { out = out " " } else { out = out c }
      }
      printf "%s", out
    }'
}

# form_get <body> <key> — last value wins.
form_get() {
  body=$1
  want=$2
  out=""
  rest=$body
  while [ -n "$rest" ]; do
    pair=${rest%%&*}
    case "$rest" in *"&"*) rest=${rest#*&} ;; *) rest="" ;; esac
    k=${pair%%=*}
    v=${pair#*=}
    [ "$v" = "$pair" ] && v=""
    if [ "$(url_decode "$k")" = "$want" ]; then
      out=$(url_decode "$v")
    fi
  done
  printf '%s' "$out"
}

lock_try() {
  mkdir -p "$DATA_DIR"
  if mkdir "$DATA_DIR/lock.d" 2>/dev/null; then
    printf '%s' "$$" > "$DATA_DIR/lock.d/pid"
    return 0
  fi
  # stale lock: the request that took it has exited (for example, the page was
  # reloaded while a test ran), or it has run past the time limit
  owner=$(cat "$DATA_DIR/lock.d/pid" 2>/dev/null)
  if [ -z "$owner" ] || ! kill -0 "$owner" 2>/dev/null \
     || [ -n "$(find "$DATA_DIR/lock.d" -mmin +$((ADMIN_LOCK_TTL / 60 + 1)) 2>/dev/null)" ]; then
    rm -rf "$DATA_DIR/lock.d"
    mkdir "$DATA_DIR/lock.d" 2>/dev/null && { printf '%s' "$$" > "$DATA_DIR/lock.d/pid"; return 0; }
  fi
  return 1
}

lock_held() { [ -d "$DATA_DIR/lock.d" ]; }

lock_release() {
  [ "$(cat "$DATA_DIR/lock.d/pid" 2>/dev/null)" = "$$" ] && rm -rf "$DATA_DIR/lock.d"
  return 0
}

# Optional panel password (MikAdminToken on the router, or ADMIN_TOKEN in the
# environment). Unset/empty means no password, which is the documented default:
# anyone on the LAN can use the panel. When set, every CGI (state included)
# requires the X-Admin-Token header; the panel sends it from localStorage.
# The environment value wins; a token file in the data dir is the fallback for
# setups that manage the password without touching the RouterOS env list.
admin_token() {
  if [ -n "${ADMIN_TOKEN:-}" ]; then
    printf '%s' "$ADMIN_TOKEN"
    return 0
  fi
  f=${ADMIN_TOKEN_FILE:-$DATA_DIR/admin-token}
  [ -f "$f" ] && tr -d ' \r\n\t' < "$f" 2>/dev/null
  return 0
}

admin_auth_ok() {
  want=$(admin_token)
  [ -n "$want" ] || return 0
  [ "${HTTP_X_ADMIN_TOKEN:-}" = "$want" ]
}
