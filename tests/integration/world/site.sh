#!/usr/bin/env bash
# One computer's part of a world spread over several computers (SCALE.md,
# "Run the test"). Every computer runs the same three steps, as root:
#
#   site.sh up WORLD SITE [-r REV] [-S IP]
#       Start this computer's devices. Archive the lab a previous run left,
#       tear it down, apply topologies/WORLD-site-SITE.json (mDNS dropped
#       and a delay on its Internet links), start every qauld and switch the
#       servers' LAN off.
#       On a home computer: give each device that dials the public computer
#       a way out to it (egress.sh), and ping the public computer from each.
#       On the public computer: give each device the others dial a link to
#       the host and a public port, open only to the addresses in the
#       firewall set inet qaul_scale homes (SCALE.md, step 5; hostlink.sh).
#       It warns when memory or disk look short for the devices, and starts
#       recording this computer's load every 30 s, until finish
#       (results/site-load-WORLD-SITE-v2.txt).
#       -r REV   refuse unless the checkout is at REV (a commit's start)
#       -S IP    the public computer's address (default: from the world)
#   site.sh dial WORLD SITE HH:MM [-s SECS] [-w SECS] [-m N]
#       Wait for the agreed time (UTC, today; "now" to go at once), dial
#       this computer's Internet links, wait up to -w SECS for every link to
#       and from it to come up, then check its devices with check.py: links,
#       gateway role, spheres, containment, and every gateway's directory
#       against the whole world, re-read for up to -s SECS after the agreed
#       time. Defaults: -w 300 -s 600; for a world over 200 devices -w 600
#       -s 1800.
#       Then messages (scale_traffic.py): at the agreed time + SECS + 5
#       minutes, when every computer's check is over, this computer does its
#       half of every pair: N messages each (default 5; -m 0: none). Every
#       computer must give the same -s, so they all start together.
#       This computer's bytes over the real Internet are noted at the dial,
#       after the check, around the messages and at finish
#       (results/site-bytes-WORLD-SITE-v2.txt). The lab keeps running.
#   site.sh finish
#       Archive every device's log and this run's results, scan them for
#       sphere crossings and rejected routing messages, take everything
#       down, and pack the archive into one file to send back.
#   site.sh admit IP
#       On the public computer: let a home computer whose address changed
#       back in, also while a run is going (its devices redial within 10 s).
#       Adds IP to the list (inet qaul_scale homes) and to the running lab's
#       forwarding.
#   site.sh status
#
# Every computer of a world must start `dial` at the same time; their clocks
# must be right (NTP). The public computer must be up before that time; a
# home computer that dials early is fine: qaul redials every 10 s.
#
# Settings: MESHNET_LAB (default ~/meshnet-lab of the user running sudo);
# QAUL_ROUTING_V2 and RUST_LOG default to what measure.sh uses.
set -uo pipefail

SUITE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INT="$(dirname "$SUITE")"
USER_HOME="$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)"
LAB="${MESHNET_LAB:-$USER_HOME/meshnet-lab}"
RESULTS="${RESULTS:-$INT/results}"
RUNS="${RUNS:-$INT/runs}"
MARKER=/tmp/qaul_lab_run.env
LOAD_PID=/tmp/qaul_site_load.pid
EGRESS_NET=198.18.0.0/16   # egress.sh's NET
LINK_CMD="$SUITE/link_filter.sh {action} {ifname} {internet_only} {delay}"
export MESHNET_LAB="$LAB"
export QAUL_ROUTING_V2="${QAUL_ROUTING_V2:-1}"
export RUST_LOG="${RUST_LOG:-libqaul::router_v2=debug,libqaul=info}"
export PATH="/usr/local/bin:$PATH"

step() { printf '\n========== %s ==========\n' "$1"; }
die() { echo "site.sh: $*" >&2; exit 1; }
owned() { [[ -z ${SUDO_UID:-} ]] || chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$@"; }
marker() { sed -n "s/^$1=//p" "$MARKER" 2>/dev/null | head -n 1; }
env_of() { sed -n "s/^$1=//p" <<<"$SITE_ENV"; }

# This computer's load every 30 s into $1, from up to finish, in the
# background and detached from the terminal (a dropped ssh doesn't stop it).
# Columns: siteinfo.py LOAD_COLUMNS.
load_start() {
  load_stop
  { echo "# cores $(nproc)"
    echo "# utc load1 mem_avail_mb mem_total_mb qauld qauld_rss_mb tmp_free_mb disk_free_mb"
  } > "$1" && owned "$1"
  setsid bash -c '
    echo $$ > "$3"
    while :; do
      read -r l1 _ < /proc/loadavg
      mem=$(awk "/^MemAvailable:/ {a=int(\$2/1024)} /^MemTotal:/ {t=int(\$2/1024)} END {print a, t}" /proc/meminfo)
      q=$(ps -C qauld -o rss= | awk "{s+=\$1; n++} END {printf \"%d %d\", n, s/1024}")
      tmp=$(df -Pm /tmp | awk "NR==2 {print \$4}")
      disk=$(df -Pm "$2" | awk "NR==2 {print \$4}")
      echo "$(date +%s) $l1 $mem $q $tmp $disk" >> "$1"
      sleep 30
    done' load "$1" "$INT" "$LOAD_PID" </dev/null >/dev/null 2>&1 &
}
load_stop() {
  [[ -f $LOAD_PID ]] && kill "$(cat "$LOAD_PID")" 2>/dev/null
  rm -f "$LOAD_PID"
}

[[ $EUID -eq 0 ]] || { echo "run it with sudo: sudo $0 $*"; exit 1; }
# What this computer's devices have sent and got over the real Internet
# since up, appended to results/site-bytes-$1.txt as "@ $2 EPOCH SOURCE"
# and "ID UP_BYTES DOWN_BYTES" lines: a home computer's ways out to the
# public computer (egress.sh), or the public computer's links to its
# servers (hostlink.sh). Nothing to note on a computer with neither.
bytes_snapshot() {
  local f="$RESULTS/site-bytes-$1.txt" src
  if [[ -n $(marker SERVER_IP) ]]; then
    src=egress
  elif ip -br link show 2>/dev/null | grep -q '^qh-'; then
    src=hostlink
  else
    return 0
  fi
  { echo "@ $2 $(date +%s.%N) $src"; "$SUITE/$src.sh" counters; } >> "$f"
  owned "$f"
}

# Sleep until epoch $1, saying how long is left each minute and in the last
# ten seconds.
wait_until() {
  local now left
  while :; do
    now="$(date +%s)"
    (( now >= $1 )) && break
    left=$(( $1 - now ))
    (( left % 60 == 0 || left <= 10 )) && echo "  $left s"
    sleep 1
  done
}

# A fresh clone has no results folder (it is in .gitignore).
[[ -d $RESULTS ]] || { mkdir -p "$RESULTS" && owned "$RESULTS"; } || exit 1
# shellcheck source=common.sh
. "$SUITE/common.sh"

# WORLD SITE -> ROLES, TOPO, SITE_ENV; generates the world if it is missing.
load_site() {
  WORLD="$1"; SITE="$2"
  ROLES="$SUITE/topologies/$WORLD.roles.json"
  TOPO="$SUITE/topologies/$WORLD-site-$SITE.json"
  if [[ ! -f $ROLES ]]; then
    [[ -f $SUITE/worlds/$WORLD.json ]] || die "no world $WORLD (worlds/$WORLD.json)"
    "$SUITE/gen_world.py" "$SUITE/worlds/$WORLD.json" | tail -n 1 || exit 1
    owned "$SUITE/topologies/$WORLD".*json "$SUITE/topologies/$WORLD"-*.json
  fi
  SITE_ENV="$(cd "$SUITE" && ./siteinfo.py env "$ROLES" "$SITE")" || exit 1
  [[ -f $TOPO ]] || die "no $TOPO: run ./gen_world.py worlds/$WORLD.json"
}

# The public computer's IPv4 address, from -S or the world's site list.
public_ip() {
  local ip="${1:-}" name
  if [[ -z $ip ]]; then
    name="$(env_of ADDRESS)"
    [[ -n $name ]] || die "$WORLD has no public site"
    ip="$(getent ahostsv4 "$name" | awk 'NR == 1 {print $1}')"
    [[ -n $ip ]] || die "cannot resolve $name; give its address with -S"
  fi
  [[ $ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "-S wants an IPv4 address, got '$ip'"
  echo "$ip"
}

version_lines() {
  local rev rust_ct bin real
  rev="$(git -c safe.directory='*' -C "$INT" rev-parse --short HEAD 2>/dev/null)"
  git -c safe.directory='*' -C "$INT" diff --quiet HEAD 2>/dev/null || rev="$rev-dirty"
  bin="$(command -v qauld)" || die "qauld not found (SCALE.md, step 2)"
  command -v qauld-ctl >/dev/null || die "qauld-ctl not found (SCALE.md, step 2)"
  real="$(readlink -f "$bin")"
  echo "GIT_REV=$rev"
  echo "QAULD=$real"
  echo "QAULD_SHA=$(sha256sum "$real" | cut -c1-12)"
  echo "QAULD_BUILT=$(date -u -r "$real" +%FT%TZ)"
  # A binary older than the last change to rust/ was built from older code.
  rust_ct="$(git -c safe.directory='*' -C "$INT" log -1 --format=%ct -- ../../rust 2>/dev/null)"
  if [[ -n $rust_ct ]] && (( $(date -r "$real" +%s) < rust_ct )); then
    echo "QAULD_STALE=1"
  fi
  echo "ROLES_SHA=$(sha256sum "$ROLES" | cut -c1-12)"
  echo "NTP_SYNCED=$(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown)"
  local off
  off="$(chronyc tracking 2>/dev/null | sed -n 's/^System time *: //p')"
  [[ -n $off ]] || off="$(timedatectl timesync-status 2>/dev/null | sed -n 's/^ *Offset: //p')"
  echo "CLOCK_OFFSET=${off:-unknown}"
}

cmd_up() {
  [[ $# -ge 2 ]] || die "usage: site.sh up WORLD SITE [-r REV] [-S IP]"
  load_site "$1" "$2"; shift 2
  local want_rev="" addr="" opt OPTIND=1
  while getopts "r:S:" opt; do
    case "$opt" in
      r) want_rev="$OPTARG" ;;
      S) addr="$OPTARG" ;;
      *) die "unknown option; see the top of $0" ;;
    esac
  done
  [[ -x $LAB/network.py ]] || die "no meshnet-lab at $LAB (SCALE.md, step 3)"
  local PUBLIC SERVER_IP=""
  PUBLIC="$(env_of PUBLIC)"
  [[ $PUBLIC == 1 ]] || SERVER_IP="$(public_ip "$addr")" || exit 1

  step "$WORLD on $SITE: $(env_of NODES) devices"
  VERSION="$(version_lines)" || exit 1
  sed 's/^/  /' <<<"$VERSION"
  local rev; rev="$(sed -n 's/^GIT_REV=//p' <<<"$VERSION")"
  if [[ -n $want_rev && $rev != "$want_rev"* ]]; then
    die "this checkout is at $rev, not $want_rev: git pull, rebuild, and try again"
  fi
  grep -q '^QAULD_STALE=1' <<<"$VERSION" &&
    echo "  WARNING: qauld was built before the last change to rust/: rebuild it (SCALE.md, step 2)"
  grep -q '^NTP_SYNCED=yes' <<<"$VERSION" ||
    echo "  WARNING: the clock is not known to be synced (SCALE.md, step 4)"

  if pgrep -x qauld >/dev/null && ! grep -q '^SITE=' "$MARKER" 2>/dev/null; then
    echo "qauld is already running ($(pgrep -c -x qauld) processes), and not from site.sh."
    echo "This needs the computer to itself. A lab left running is removed with:"
    echo "  sudo $LAB/network.py clear; sudo pkill -x qauld"
    exit 1
  fi

  local HOMES=""
  if [[ $PUBLIC == 1 && -n $(env_of FORWARDED) ]]; then
    HOMES="$(cd "$SUITE" && ./siteinfo.py homes)" || exit 1
    [[ -n $HOMES ]] || die "the set inet qaul_scale homes is empty: add each home computer's address (SCALE.md, step 5)"
    echo "  home computers let in: $(tr ',' '\n' <<<"$HOMES" | wc -l)"
  fi

  load_stop  # before archiving, so a previous run's load file is complete
  if grep -q '^SITE=' "$MARKER" 2>/dev/null; then
    step "archive the lab a previous run left"
    archive_and_scan || echo "(that lab merged spheres at some point; see above)"
  fi
  step "teardown"
  "$SUITE/hostlink.sh" down
  teardown_lab

  # Rough needs: ~60 MB of memory a device (Test 1: 42 healthy, 77 in one
  # 250-person mesh), and room in /tmp for its log (~45 KB a minute healthy,
  # 100 times that overloaded). /tmp may itself be memory (WSL).
  local nodes avail tmpf need_mem need_tmp
  nodes="$(env_of NODES)"
  avail="$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)"
  tmpf="$(df -Pm /tmp | awk 'NR == 2 {print $4}')"
  need_mem=$(( nodes * 60 )); need_tmp=$(( nodes * 30 ))
  echo "  memory free $(( avail / 1024 )) GB; $nodes devices need about $(( need_mem / 1024 )) GB"
  echo "  /tmp free $(( tmpf / 1024 )) GB$(findmnt -n -o FSTYPE /tmp 2>/dev/null | grep -q tmpfs && echo ' (in memory)'); their logs need about $(( need_tmp / 1024 )) GB for an hour"
  (( avail < need_mem )) && echo "  WARNING: memory looks short for $nodes devices; watch site.sh status during the run"
  (( tmpf < need_tmp )) && echo "  WARNING: /tmp looks short for the logs; free some space first"

  step "network: this computer's part, mDNS dropped and a delay on Internet links"
  (cd "$LAB" && ./network.py --link-command "$LINK_CMD" apply "$TOPO") || exit 1

  # Written just before the daemons start: lab/archive_lab.sh trusts a
  # marker only if it was written shortly before the first log line. Removed
  # first: with fs.protected_regular, even root can't write to a file in /tmp
  # that another user owns, and a stale marker would misdirect dial and finish.
  rm -f "$MARKER"
  {
    echo "TAG=$WORLD-$SITE-v2"
    echo "TOPO=$WORLD-site-$SITE"
    echo "ARM=v2"
    echo "ROLES=$ROLES"
    echo "QAUL_ROUTING_V2=$QAUL_ROUTING_V2"
    echo "RUST_LOG=$RUST_LOG"
    echo "HYBRID=1"
    echo "WORLD=$WORLD"
    echo "SITE=$SITE"
    echo "PUBLIC=$PUBLIC"
    echo "SERVER_IP=$SERVER_IP"
    echo "$VERSION"
  } > "$MARKER" || die "cannot write the marker $MARKER"
  load_start "$RESULTS/site-load-$WORLD-$SITE-v2.txt"

  step "bringup"
  cd "$SUITE" || exit 1
  # wire.py checks that every far node this computer dials has an address.
  local FAR=()
  [[ -n $SERVER_IP ]] && mapfile -t FAR < <(./siteinfo.py far "$ROLES" "$SITE" "$SERVER_IP")
  ./wire.py bringup --roles "$ROLES" --hybrid --side "$SITE" "${FAR[@]}" --timeout 300 || exit 1
  step "phase 1: servers' LAN off, assert they joined no Local sphere"
  ./wire.py phase1 --roles "$ROLES" --hybrid --side "$SITE" "${FAR[@]}" || exit 1

  if [[ $PUBLIC == 1 ]]; then
    if [[ -n $(env_of FORWARDED) ]]; then
      step "host links and public ports for the devices the other computers dial"
      # shellcheck disable=SC2046
      "$SUITE/hostlink.sh" up $(env_of FORWARDED) || exit 1
      mapfile -t SPECS < <(./siteinfo.py forwards "$ROLES" "$SITE")
      [[ ${#SPECS[@]} -gt 0 ]] || die "could not read the forwarded devices' ports"
      "$SUITE/hostlink.sh" forward "$HOMES" "${SPECS[@]}" | grep -v ' -> ns-' || exit 1
      for s in "${SPECS[@]}"; do
        echo "  $(python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r["nodes"][sys.argv[2]]["name"])' \
          "$ROLES" "$(cut -d: -f2 <<<"$s")") listens on public UDP port ${s%%:*}"
      done
    fi
  elif [[ -n $(env_of EGRESS) ]]; then
    step "a way out to $SERVER_IP for the $(wc -w <<<"$(env_of EGRESS)") devices that dial it"
    # shellcheck disable=SC2046
    "$SUITE/egress.sh" up "$SERVER_IP" $(env_of EGRESS) | grep -v '^  ns-' || exit 1
    local failed
    failed="$(for id in $(env_of EGRESS); do echo "$id"; done |
      xargs -P 16 -I{} sh -c "ip netns exec ns-{} ping -c 2 -W 3 -q $SERVER_IP >/dev/null 2>&1 || echo {}")"
    if [[ -n $failed ]]; then
      echo "  no ping answer from $SERVER_IP for: $(echo $failed)"
      # A forward chain with policy drop in another table drops the traffic
      # even though egress.sh's own table accepts it (chaika, 2026-12-13).
      local drops
      drops="$(nft list ruleset 2>/dev/null | awk '/^table/ {t = $2 " " $3} /hook forward/ && /policy drop/ {print t}')"
      if [[ -n $drops ]]; then
        echo "  A firewall here drops forwarded traffic (forward policy drop in: $(echo $drops))."
        if iptables -S DOCKER-USER >/dev/null 2>&1; then
          echo "  It is Docker's. Let the test's traffic through (until the next reboot):"
          echo "    sudo iptables -I DOCKER-USER -s $EGRESS_NET -j ACCEPT"
          echo "    sudo iptables -I DOCKER-USER -d $EGRESS_NET -j ACCEPT"
        else
          echo "  Let $EGRESS_NET through it, both ways."
        fi
        die "then run site.sh up again"
      fi
      die "these devices cannot reach the public computer; is a firewall here blocking forwarded traffic?"
    fi
    echo "  every one of them pings $SERVER_IP"
    ping -c 10 -i 0.2 -W 2 -q "$SERVER_IP" 2>&1 | tail -1 | sed 's/^/  from this computer: /'
  fi

  # The site's facts, for merge_runs.py. Written after the first log line,
  # so the archive takes it with this run's results.
  python3 - "$RESULTS/site-$WORLD-$SITE.json" "$MARKER" "$HOMES" <<'EOF'
import json, sys, time
kv = dict(l.rstrip("\n").split("=", 1) for l in open(sys.argv[2]) if "=" in l)
kv["HOMES"] = len([h for h in sys.argv[3].split(",") if h])  # how many, not who
kv["UP_AT"] = time.time()
json.dump(kv, open(sys.argv[1], "w"), indent=1)
EOF
  owned "$RESULTS/site-$WORLD-$SITE.json"
  echo
  echo "up: $(env_of NODES) devices on $SITE. At the agreed time (UTC), here:"
  echo "  sudo ./site.sh dial $WORLD $SITE HH:MM"
}

cmd_dial() {
  [[ $# -ge 3 ]] || die "usage: site.sh dial WORLD SITE HH:MM [-s SECS] [-w SECS] [-m N]"
  load_site "$1" "$2"; local at="$3"; shift 3
  local settle=600 wait_links=300 messages=5 opt OPTIND=1
  if (( $(env_of WORLD_NODES) > 200 )); then settle=1800; wait_links=600; fi
  while getopts "s:w:m:" opt; do
    case "$opt" in
      s) settle="$OPTARG" ;;
      w) wait_links="$OPTARG" ;;
      m) messages="$OPTARG" ;;
      *) die "unknown option; see the top of $0" ;;
    esac
  done
  [[ $(marker SITE) == "$SITE" && $(marker WORLD) == "$WORLD" ]] ||
    die "this computer is not up as $SITE in $WORLD: run site.sh up $WORLD $SITE first"
  pgrep -x qauld >/dev/null || die "no qauld is running: run site.sh up again"

  local T0 now
  now="$(date +%s)"
  if [[ $at == now ]]; then
    T0="$now"
  else
    [[ $at =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || die "the time is HH:MM in UTC, e.g. 14:30, or now"
    T0="$(date -u -d "today $at" +%s)"
    (( T0 < now - 90 )) && die "$at UTC has passed (it is $(date -u +%H:%M) UTC now)"
    (( T0 > now + 43200 )) && die "$at UTC is more than 12 hours away; is that the right time?"
  fi
  [[ $messages =~ ^[0-9]+$ ]] || die "-m takes a number of messages, got '$messages'"
  # Every computer's check is over by T0 + settle; the margin covers its
  # last reads. A group invitation makes two people known to each other,
  # which a check still running would count as a leak.
  local MSG_AT=$(( T0 + settle + 300 ))
  step "waiting for $(date -u -d "@$T0" +%H:%M:%S) UTC"
  if (( messages > 0 )); then
    echo "  messages at $(date -u -d "@$MSG_AT" +%H:%M:%S) UTC, after every computer's check"
  fi
  wait_until "$T0"

  local FAR=() SERVER_IP
  SERVER_IP="$(marker SERVER_IP)"
  if [[ -n $SERVER_IP ]]; then
    mapfile -t FAR < <(cd "$SUITE" && ./siteinfo.py far "$ROLES" "$SITE" "$SERVER_IP")
  fi
  local TAG="$WORLD-$SITE-v2"
  cd "$SUITE" || exit 1
  rm -f "$RESULTS/site-bytes-$TAG.txt"
  bytes_snapshot "$TAG" dial
  step "phase 2: dial this computer's links at $(date -u +%T.%3N) UTC"
  ./wire.py phase2 --roles "$ROLES" --hybrid --side "$SITE" "${FAR[@]}" --settle 15 \
    --wait-links "$wait_links"
  local WIRE_RC=$?

  step "check (directory re-read for up to ${settle}s after $(date -u -d "@$T0" +%H:%M) UTC)"
  ./check.py --roles "$ROLES" --hybrid --side "$SITE" "${FAR[@]}" --poll "$settle" \
    --t0 "$T0" --json "$RESULTS/world-check-$TAG.json"
  local CHECK_RC=$?
  owned "$RESULTS/world-check-$TAG.json" 2>/dev/null

  if [[ -n $SERVER_IP ]]; then
    { echo "# id up_bytes down_bytes over the real Internet, until +$(( $(date +%s) - T0 )) s"
      "$SUITE/egress.sh" counters
    } > "$RESULTS/site-egress-$TAG.txt"
    owned "$RESULTS/site-egress-$TAG.txt"
  fi
  bytes_snapshot "$TAG" settled

  if (( messages > 0 )); then
    step "messages at $(date -u -d "@$MSG_AT" +%H:%M:%S) UTC: this computer's half of every pair"
    if (( $(date +%s) > MSG_AT )); then
      echo "  the check ended after that time: starting now (the other computers' halves wait"
      echo "  several minutes for this one's)"
    fi
    wait_until "$MSG_AT"
    bytes_snapshot "$TAG" messages-start
    ./scale_traffic.py run --roles "$ROLES" --site "$SITE" --start "$MSG_AT" --tag "m$T0" \
      --messages "$messages" --json "$RESULTS/site-messages-$TAG.json"
    owned "$RESULTS/site-messages-$TAG.json" 2>/dev/null
    bytes_snapshot "$TAG" messages-end
  fi
  echo
  echo "load since up: $(./siteinfo.py load "$RESULTS/site-load-$TAG.txt" 2>/dev/null)"
  echo
  echo "========== $SITE: dial $([[ $WIRE_RC -eq 0 ]] && echo ok || echo INCOMPLETE)," \
       "check $([[ $CHECK_RC -eq 0 ]] && echo passed || echo FAILED) =========="
  echo "The lab keeps running. Once every computer has printed this line:"
  echo "  sudo ./site.sh finish"
  [[ $WIRE_RC -eq 0 && $CHECK_RC -eq 0 ]]
}

cmd_finish() {
  local SITE WORLD
  SITE="$(marker SITE)"; WORLD="$(marker WORLD)"
  [[ -n $SITE ]] || die "nothing to finish: no site.sh run is up (see $MARKER)"
  local TAG="$WORLD-$SITE-v2"
  load_stop
  bytes_snapshot "$TAG" finish
  if [[ -n $(marker SERVER_IP) ]]; then
    { echo "# id up_bytes down_bytes over the real Internet, at finish"
      "$SUITE/egress.sh" counters
    } > "$RESULTS/site-egress-$TAG-finish.txt"
    owned "$RESULTS/site-egress-$TAG-finish.txt"
  fi

  step "archive, and scan every log for sphere crossings"
  LAST_ARCHIVE=""
  archive_and_scan
  local SCAN_RC=$?
  local A="$LAST_ARCHIVE"
  [[ -n $A ]] || die "nothing was archived (no logs under /tmp/qaul-*)"

  step "routing messages other devices rejected (decode failed)"
  local total=0 n f
  : > "$A/decode-failures.txt"
  for f in "$A"/*/qauld.err.gz; do
    n="$(zcat "$f" | grep -c 'decode failed')"
    if (( n > 0 )); then
      echo "$(basename "$(dirname "$f")") $n" >> "$A/decode-failures.txt"
      total=$(( total + n ))
    fi
  done
  echo "total $total" >> "$A/decode-failures.txt"
  owned "$A/decode-failures.txt"
  echo "  $total$([[ $total -gt 0 ]] && echo "  (per device: $A/decode-failures.txt)")"

  step "remove the host links, the way out and the lab"
  "$SUITE/hostlink.sh" down
  teardown_lab
  sed -i 's/^SITE=/FINISHED_SITE=/' "$MARKER"

  local NAME; NAME="$(basename "$A")"
  tar -C "$(dirname "$A")" -czf "$A.tgz" "$NAME" || die "could not pack $A"
  owned "$A.tgz"
  echo
  echo "========== $SITE finished: sphere scan $([[ $SCAN_RC -eq 0 ]] && echo passed || echo FAILED)," \
       "$total rejected routing message(s) =========="
  echo "Send this file back: $A.tgz ($(du -h "$A.tgz" | cut -f1))"
  [[ $SCAN_RC -eq 0 && $total -eq 0 ]]
}

cmd_admit() {
  [[ $# -eq 1 ]] || die "usage: site.sh admit IP"
  local ip="$1"
  [[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "IP must be one IPv4 address, got '$ip'"
  nft list set inet qaul_scale homes >/dev/null 2>&1 ||
    die "no list inet qaul_scale homes here: admit runs on the main server (SCALE.md, step 5)"
  nft add element inet qaul_scale homes "{ $ip }" || exit 1
  echo "added $ip to the list (inet qaul_scale homes)"
  if nft list set ip qaul_portfwd homes >/dev/null 2>&1; then
    "$SUITE/hostlink.sh" admit "$ip"
  else
    echo "no lab is forwarding now; the next site.sh up lets it in"
  fi
}

cmd_status() {
  if [[ -f $MARKER ]]; then
    echo "marker $MARKER:"; grep -E '^(TAG|SITE|FINISHED_SITE|WORLD|GIT_REV|SERVER_IP)=' "$MARKER" | sed 's/^/  /'
  else
    echo "no marker: no site.sh run here"
  fi
  echo "qauld processes: $(pgrep -c -x qauld)"
  local f
  f="$(ls -t "$RESULTS"/site-load-*.txt 2>/dev/null | head -n 1)"
  if [[ -n $f ]]; then
    echo "load ($(basename "$f"), recording: $([[ -f $LOAD_PID ]] && kill -0 "$(cat "$LOAD_PID")" 2>/dev/null && echo yes || echo no)):"
    echo "  $(cd "$SUITE" && ./siteinfo.py load "$f")"
    tail -n 1 "$f" | awk '{printf "  now: load %s, memory free %.1f GB, %d qauld using %.1f GB\n", $2, $3 / 1024, $5, $6 / 1024}'
  fi
  "$SUITE/egress.sh" status | head -n 5
  "$SUITE/hostlink.sh" status | head -n 5
}

cmd="${1:-}"; [[ $# -gt 0 ]] && shift
case "$cmd" in
  up) cmd_up "$@" ;;
  dial) cmd_dial "$@" ;;
  finish) cmd_finish ;;
  admit) cmd_admit "$@" ;;
  status) cmd_status ;;
  *) echo "usage: site.sh up WORLD SITE [-r REV] [-S IP] | dial WORLD SITE HH:MM [-s SECS] [-w SECS] [-m N] | finish | admit IP | status"
     exit 2 ;;
esac
