#!/usr/bin/env bash
# Runs inside the Android emulator (CI): the phone app against a real released
# Core host, through a real relay, both started here on the runner. The relay
# is reached at 127.0.0.1:8787 from the host and (adb reverse) from the phone.
#
# Needs E2E_BUBBLEPAW and E2E_RELAY (paths of the released binaries). Logs and
# one screenshot per E2E-STEP of the test go to $E2E_OUT (default e2e-out/).
set -u
: "${E2E_BUBBLEPAW:?path of the bubblepaw binary}"
: "${E2E_RELAY:?path of the bubblepaw-relay binary}"
out=${E2E_OUT:-e2e-out}
mkdir -p "$out/shots"
work=$(mktemp -d)
mkdir -p "$work/data" "$work/workspace"
relay_url=ws://127.0.0.1:8787

cat > "$work/config.toml" <<TOML
[remote]
enabled = true
mode = "relay"
relay = "$relay_url"
TOML

# The demo provider needs no key. --confirm makes the host wait for a person
# before its write and exec calls, so the phone gets approval prompts.
bp() {
  "$E2E_BUBBLEPAW" --config "$work/config.toml" --data-dir "$work/data" \
    --workspace "$work/workspace" --provider demo --confirm write,exec "$@"
}

cleanup() {
  adb logcat -d > "$out/logcat.txt" 2>&1
  adb exec-out screencap -p > "$out/shots/99-end.png" 2>/dev/null
  bp remote devices > "$out/devices.txt" 2>&1
  kill $(jobs -p) 2>/dev/null
  exec 3>&- 2>/dev/null
}
trap cleanup EXIT

fail() { echo "e2e: $*"; echo "$*" > "$out/FAILED"; exit 1; }

"$E2E_RELAY" 127.0.0.1:8787 > "$out/relay.log" 2>&1 &
sleep 2
kill -0 $! 2>/dev/null || { cat "$out/relay.log"; fail "the relay did not start"; }
adb reverse tcp:8787 tcp:8787 || fail "adb reverse failed"

bp remote serve > "$out/host.log" 2>&1 &
serve=$!
for _ in $(seq 1 30); do
  [ -d "$work/data/remote/control" ] && break
  kill -0 $serve 2>/dev/null || { cat "$out/host.log"; fail "remote serve exited"; }
  sleep 1
done
sleep 2

# The host asks [y/N] on stdin after the phone shows the number; a fifo held
# open on fd 3 lets this script answer when the test reports the number.
mkfifo "$work/pair.in"
exec 3<>"$work/pair.in"
bp remote pair --profile full --json <&3 > "$out/pair.log" 2> "$out/pair.err" &
payload=
for _ in $(seq 1 30); do
  payload=$(python3 - "$out/pair.log" <<'PY'
import json, sys
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    try:
        d = json.loads(line)
    except ValueError:
        continue
    p = d.get("payload")
    if p is not None:
        print(p if isinstance(p, str) else json.dumps(p, separators=(",", ":")))
        break
PY
)
  [ -n "$payload" ] && break
  sleep 1
done
[ -n "$payload" ] || { cat "$out/pair.log" "$out/pair.err" "$out/host.log"; fail "no pairing offer"; }
b64=$(printf '%s' "$payload" | base64 -w0)

# The host's own check number, from its `request` event.
host_number() {
  python3 - "$out/pair.log" <<'PY'
import json, re, sys
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    try:
        d = json.loads(line)
    except ValueError:
        continue
    if "comparison" in d:
        print(re.sub(r"\D", "", str(d["comparison"])))
        break
PY
}

confirm() {
  local phone=$1 host=
  for _ in $(seq 1 60); do
    host=$(host_number)
    [ -n "$host" ] && break
    sleep 0.5
  done
  echo "e2e: phone shows $phone, host shows ${host:-nothing}"
  if [ "$host" = "$phone" ]; then
    echo y >&3
  else
    echo "numbers differ: phone $phone host ${host:-none}" > "$out/FAILED"
  fi
}

# A fresh app and data directory.
adb uninstall cc.breadcat.bubblepaw_desktop > /dev/null 2>&1
adb logcat -c

# `flutter test` hands the app's prints over late, so the markers are read from
# logcat, where debugPrint lands at once.
(
  n=0
  adb logcat -v brief 'flutter:I' '*:S' | while IFS= read -r line; do
    case "$line" in
      *E2E-NUMBER*) confirm "$(printf %s "${line##*E2E-NUMBER }" | tr -dc 0-9)" ;;
      *E2E-STEP*)
        n=$((n + 1))
        name=${line##*E2E-STEP }
        adb exec-out screencap -p > "$out/shots/$(printf '%02d' $n)-$(printf %s "$name" | tr -dc 'a-zA-Z0-9_-').png"
        ;;
    esac
  done
) &

flutter test integration_test/phone_e2e_test.dart -d emulator-5554   --dart-define=PAIR_LINK_B64="$b64" 2>&1 | tee "$out/test.log"
status=${PIPESTATUS[0]}
sleep 2
[ -f "$out/FAILED" ] && { cat "$out/FAILED"; exit 1; }
exit "$status"
