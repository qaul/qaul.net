#!/usr/bin/env bash
# Find how many simulated devices this computer can carry (SCALE.md, step 1).
#
#   cd ~/qaul-scale/tests/integration/world
#   sudo ./measure.sh              # 100, then 200, then 300 devices
#   sudo ./measure.sh 400 500      # other sizes
#
# For each size it starts a region of villages with no Internet
# (make_measure.py), and measure.py records memory, CPU and ping times while
# the network forms and for 2 minutes after. Every device's log is kept in
# ../runs/, then everything is taken down. It stops at the first size that is
# too much, and at once if free memory falls under 10 %. One table at the end.
#
# Options:
#   -v N      people per village (default 50)
#   -f SECS   time allowed to form (default 600)
#   -s SECS   time held after forming (default 120)
#
# It needs the computer to itself: it refuses to start while any qauld runs.
set -uo pipefail

VILLAGE=50
FORM_LIMIT=600
STEADY=120
while getopts "v:f:s:" opt; do
  case "$opt" in
    v) VILLAGE="$OPTARG" ;;
    f) FORM_LIMIT="$OPTARG" ;;
    s) STEADY="$OPTARG" ;;
    *) echo "unknown option; see the top of $0"; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
SIZES=("$@")
(( ${#SIZES[@]} )) || SIZES=(100 200 300)

if [[ $EUID -ne 0 ]]; then
  echo "run it with sudo: sudo $0 $*"
  exit 1
fi

SUITE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INT="$(dirname "$SUITE")"
USER_HOME="$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)"
LAB="${MESHNET_LAB:-$USER_HOME/meshnet-lab}"
RESULTS="${RESULTS:-$INT/results}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
HOST="$(hostname -s)"
export MESHNET_LAB="$LAB"
export QAUL_ROUTING_V2="${QAUL_ROUTING_V2:-1}"
export RUST_LOG="${RUST_LOG:-libqaul::router_v2=debug,libqaul=info}"

[[ -x $LAB/network.py ]] || { echo "no meshnet-lab at $LAB (SCALE.md, step 3)"; exit 1; }
for tool in qauld qauld-ctl; do
  command -v "$tool" >/dev/null || { echo "$tool not found (SCALE.md, step 2)"; exit 1; }
done
if pgrep -x qauld >/dev/null; then
  echo "qauld is already running ($(pgrep -c -x qauld) processes). This needs the computer"
  echo "to itself. Stop them first; a lab left running is removed with:"
  echo "  sudo $LAB/network.py clear; sudo pkill -x qauld"
  exit 1
fi
mkdir -p "$RESULTS"

owned() { [[ -z ${SUDO_UID:-} ]] || chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$@"; }
step() { printf '\n========== %s ==========\n' "$1"; }

teardown() {
  (cd "$LAB" && ./network.py clear >/dev/null 2>&1)
  pkill -SIGKILL -x qauld 2>/dev/null
  rm -f /tmp/qaul-*.pid
  sleep 1
}

LAB_UP=""
finish() {
  if [[ -n $LAB_UP ]]; then
    "$INT/lab/archive_lab.sh" | grep '^archive:'
    teardown
  fi
}
trap finish EXIT
trap 'echo "interrupted"; exit 130' INT TERM

GIT_REV="$(git -c safe.directory='*' -C "$INT" rev-parse --short HEAD 2>/dev/null)"
git -c safe.directory='*' -C "$INT" diff --quiet HEAD 2>/dev/null || GIT_REV="$GIT_REV-dirty"
echo "qaul $GIT_REV on $HOST: $(nproc) cores, $(free -g | awk '/^Mem:/ {print $2}') GB memory, load $(cut -d' ' -f1 /proc/loadavg)"
echo "sizes: ${SIZES[*]} (villages of $VILLAGE)"

teardown
done_files=()
for N in "${SIZES[@]}"; do
  WORLD="measure-$N"
  [[ $VILLAGE == 50 ]] || WORLD="measure-$N-v$VILLAGE"
  ROLES="$SUITE/topologies/$WORLD.roles.json"
  OUT="$RESULTS/measure-$N-$STAMP.json"

  step "$N devices"
  if [[ ! -f $ROLES ]]; then
    "$SUITE/make_measure.py" --devices "$N" --village "$VILLAGE" --name "$WORLD" \
      > "$SUITE/worlds/$WORLD.json" || exit 1
    "$SUITE/gen_world.py" "$SUITE/worlds/$WORLD.json" | tail -n 1 || exit 1
    owned "$SUITE/worlds/$WORLD.json" "$SUITE/topologies/$WORLD".*json "$SUITE/topologies/$WORLD"-*.json
  fi

  # From the last size's memory per device: refuse a size that cannot fit.
  if (( ${#done_files[@]} )); then
    need_mb="$(python3 -c "
import json, sys
s = json.load(open(sys.argv[1]))['summary']
print(int(int(sys.argv[2]) * (s['rss_median_mb'] or 0) * 1.3))" "${done_files[-1]}" "$N")"
    free_mb="$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)"
    if (( need_mb > free_mb )); then
      echo "not starting: $N devices need about $need_mb MB, $free_mb MB is free"
      break
    fi
  fi

  (cd "$LAB" && ./network.py apply "$SUITE/topologies/$WORLD.json") || exit 1
  cat > /tmp/qaul_lab_run.env <<EOF
TAG=$WORLD-$HOST
TOPO=$WORLD
ARM=v2
ROLES=$ROLES
QAUL_ROUTING_V2=$QAUL_ROUTING_V2
RUST_LOG=$RUST_LOG
GIT_REV=$GIT_REV
EOF
  LAB_UP=1
  (cd "$SUITE" && ./measure.py run --roles "$ROLES" --json "$OUT" \
     --form-limit "$FORM_LIMIT" --steady "$STEADY")
  rc=$?
  owned "$OUT"
  [[ -f $OUT ]] && done_files+=("$OUT")

  "$INT/lab/archive_lab.sh" | grep '^archive:'
  teardown
  LAB_UP=""

  case $rc in
    0) ;;
    2) echo "stopped: memory ran low, so no bigger size"; break ;;
    3) echo "too much for this computer, so no bigger size"; break ;;
    4) echo "the network did not form: no capacity result, so no bigger size (see above)"; break ;;
    *) echo "measure.py failed (exit $rc, see above); stopping"; break ;;
  esac
done

(( ${#done_files[@]} )) || { echo "nothing measured"; exit 1; }
step "result"
(cd "$SUITE" && ./measure.py table "${done_files[@]}") | tee "$RESULTS/measure-$HOST-$STAMP.txt"
owned "$RESULTS/measure-$HOST-$STAMP.txt"
