# Admin UI helpers. Sourced by the entrypoint and by every CGI.
#
# The panel has no password. It is meant for the LAN, where the only exposure
# is the dst-nat in the router script (src-address-list=v2raymik-private). Anyone on the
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
  # Portable %XX decoding in awk: BusyBox ash expands \xHH in printf %b, but
  # dash (Debian armv5) does not, and mawk's sprintf("%c")/hex-table handling
  # differs from gawk/BusyBox awk. Decode byte-by-byte with explicit hex
  # digit values instead, so the result is identical on Alpine and Debian.
  # %00 stays literal (never emit a NUL byte into a shell variable).
  printf '%s' "$1" | awk '
    BEGIN {
      hd = "0123456789abcdef"
      for (i = 1; i <= 16; i++) hv[substr(hd, i, 1)] = i - 1
    }
    {
      if (NR > 1) printf "\n"
      out = ""
      len = length($0)
      for (i = 1; i <= len; i++) {
        c = substr($0, i, 1)
        if (c == "%" && i + 2 <= len) {
          h1 = tolower(substr($0, i + 1, 1))
          h2 = tolower(substr($0, i + 2, 1))
          if (h1 in hv && h2 in hv) {
            v = hv[h1] * 16 + hv[h2]
            if (v == 0) out = out "%00"
            else out = out substr("\001\002\003\004\005\006\007\010\011\012\013\014\015\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\040\041\042\043\044\045\046\047\050\051\052\053\054\055\056\057\060\061\062\063\064\065\066\067\070\071\072\073\074\075\076\077\100\101\102\103\104\105\106\107\110\111\112\113\114\115\116\117\120\121\122\123\124\125\126\127\130\131\132\133\134\135\136\137\140\141\142\143\144\145\146\147\150\151\152\153\154\155\156\157\160\161\162\163\164\165\166\167\170\171\172\173\174\175\176\177\200\201\202\203\204\205\206\207\210\211\212\213\214\215\216\217\220\221\222\223\224\225\226\227\230\231\232\233\234\235\236\237\240\241\242\243\244\245\246\247\250\251\252\253\254\255\256\257\260\261\262\263\264\265\266\267\270\271\272\273\274\275\276\277\300\301\302\303\304\305\306\307\310\311\312\313\314\315\316\317\320\321\322\323\324\325\326\327\330\331\332\333\334\335\336\337\340\341\342\343\344\345\346\347\350\351\352\353\354\355\356\357\360\361\362\363\364\365\366\367\370\371\372\373\374\375\376\377", v, 1)
            i += 2
            continue
          }
        }
        if (c == "+") out = out " "
        else out = out c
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
