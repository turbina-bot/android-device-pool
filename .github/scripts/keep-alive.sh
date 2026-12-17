#!/usr/bin/env bash
# keep-alive.sh boot|keys|link|watch: start the emulator, allow remote adb keys, publish
# the adb port, and keep everything running until MINUTES pass. Restarts the emulator
# if it dies or stops answering.
set -u
LOG=/tmp/emulator.log
A="adb -s emulator-5554"

start() {
  nohup emulator -avd dev -port 5554 -no-window -no-audio -no-boot-anim -no-snapshot \
    -gpu swiftshader_indirect -camera-back none -camera-front none >> "$LOG" 2>&1 &
  adb start-server > /dev/null
  for _ in $(seq 1 120); do
    booted && break
    sleep 3
  done
  booted || { tail -30 "$LOG"; return 1; }
  for c in "settings put global window_animation_scale 0" "settings put global transition_animation_scale 0" \
    "settings put global animator_duration_scale 0" "settings put system screen_off_timeout 2147483647" \
    "svc power stayon true" "input keyevent KEYCODE_WAKEUP" "wm dismiss-keyguard"; do
    $A shell "$c" > /dev/null 2>&1
  done
  echo "booted after ${SECONDS}s"
}

keys() {
  [ -s /tmp/adb_keys ] || return 0
  $A root > /dev/null; sleep 3; $A wait-for-device
  $A push /tmp/adb_keys /data/local/tmp/extra_keys > /dev/null
  $A shell 'cat /data/local/tmp/extra_keys >> /data/misc/adb/adb_keys; chmod 640 /data/misc/adb/adb_keys; chown system:shell /data/misc/adb/adb_keys; rm /data/local/tmp/extra_keys'
  $A unroot > /dev/null; sleep 3; $A wait-for-device
  echo "adb keys: $($A shell 'wc -l < /data/misc/adb/adb_keys' 2>/dev/null | tr -d '\r') (needs root to read, may be empty)"
}

# Keeps a reverse forward LINK_BIND:16000+SLOT on LINK_HOST to the emulator's adb port.
link() {
  . /tmp/link.env
  local port=$((16000 + SLOT))
  nohup bash -c "while :; do ssh -i ~/.ssh/link -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 \
    -o ServerAliveCountMax=3 -o BatchMode=yes -N -R $LINK_BIND:$port:127.0.0.1:5555 $LINK_HOST; sleep 5; done" \
    > /tmp/link.log 2>&1 &
  sleep 6
  pgrep -f "ssh -i .*/.ssh/link" > /dev/null && echo "adb port $port published"
}

booted() { [ "$(timeout 20 $A shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; }

watch() {
  local end=$(( $(date +%s) + ${MINUTES:-340} * 60 )) bad=0
  while [ "$(date +%s)" -lt "$end" ]; do
    sleep 30
    if booted; then bad=0; continue; fi
    bad=$((bad + 1))
    echo "$(date -u +%T) emulator not answering ($bad)"
    [ "$bad" -lt 3 ] && continue
    pkill -f qemu-system; sleep 5
    start && keys && bad=0
  done
  echo "time is up"
}

case "${1:-}" in
  boot) start ;;
  keys) keys ;;
  link) link ;;
  watch) watch ;;
  *) echo "usage: $0 boot|keys|link|watch" >&2; exit 2 ;;
esac
