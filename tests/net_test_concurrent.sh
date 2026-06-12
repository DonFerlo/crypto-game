#!/bin/bash
# Concurrent-matches e2e: one headless server, four bot clients pairing into
# TWO simultaneous duels in isolated physics worlds (NetMatchPool).
# PASS iff all 4 clients report a RESULT, exactly 2 report "win", and the
# server log shows both matches running before either finishes.
set -u
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
PORT=9070
cd "$(dirname "$0")/.."

"$GODOT" --headless --path . -- --netserver $PORT > /tmp/dv_conc_server.log 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null' EXIT
sleep 3

PIDS=()
for i in 1 2; do
  DUELVERSE_NET_PORT=$PORT "$GODOT" --headless --path . res://tests/net_client_bot.tscn \
    -- --netbot host > /tmp/dv_conc_h$i.log 2>&1 &
  PIDS+=($!)
  sleep 2
  DUELVERSE_NET_PORT=$PORT "$GODOT" --headless --path . res://tests/net_client_bot.tscn \
    -- --netbot join > /tmp/dv_conc_j$i.log 2>&1 &
  PIDS+=($!)
  sleep 2
done

RC=0
for pid in "${PIDS[@]}"; do
  wait "$pid" || RC=1
done

echo "--- server tail ---"; tail -6 /tmp/dv_conc_server.log
for f in /tmp/dv_conc_h1.log /tmp/dv_conc_j1.log /tmp/dv_conc_h2.log /tmp/dv_conc_j2.log; do
  echo "--- $(basename "$f") ---"; tail -1 "$f"
done

RESULTS=$(grep -h "RESULT" /tmp/dv_conc_[hj]*.log | wc -l | tr -d ' ')
WINS=$(grep -h "RESULT win" /tmp/dv_conc_[hj]*.log | wc -l | tr -d ' ')
# Both matches must have STARTED before the first one ENDED (true overlap)
OVERLAP=$(awk '/\[match\] started/{s++} /\[match\] over/{if (s>=2 && !o) print "yes"; o=1}' \
  /tmp/dv_conc_server.log)

if [ "$RC" = 0 ] && [ "$RESULTS" = 4 ] && [ "$WINS" = 2 ] && [ "$OVERLAP" = "yes" ]; then
  echo "[conctest] PASS"
  exit 0
fi
echo "[conctest] FAIL (rc=$RC results=$RESULTS wins=$WINS overlap=${OVERLAP:-no})"
exit 1
