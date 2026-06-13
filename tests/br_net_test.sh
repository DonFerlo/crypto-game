#!/bin/bash
# End-to-end battle royale test: headless server (fast zone, 4-player lobby,
# short queue) + two pilot clients; server bots fill the other 2 slots.
# PASS iff both clients report a BR result and exit 0.
set -u
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
PORT=${DUELVERSE_NET_PORT:-9061}
cd "$(dirname "$0")/.."

DUELVERSE_BR_FAST=1 DUELVERSE_BR_PLAYERS=4 DUELVERSE_BR_WAIT=4 \
  "$GODOT" --headless --path . -- --netserver "$PORT" \
  > /tmp/dv_brnet_server.log 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null' EXIT
sleep 3

DUELVERSE_NET_PORT=$PORT "$GODOT" --headless --path . \
  res://tests/br_net_client.tscn -- --netbot-br > /tmp/dv_brnet_c1.log 2>&1 &
C1=$!
sleep 1
DUELVERSE_NET_PORT=$PORT "$GODOT" --headless --path . \
  res://tests/br_net_client.tscn -- --netbot-br > /tmp/dv_brnet_c2.log 2>&1 &
C2=$!

wait $C1; C1_RC=$?
wait $C2; C2_RC=$?

echo "--- c1 tail ---"; tail -3 /tmp/dv_brnet_c1.log
echo "--- c2 tail ---"; tail -3 /tmp/dv_brnet_c2.log
echo "--- server tail ---"; tail -5 /tmp/dv_brnet_server.log

RESULTS=$(grep -h "\[br-client\] result" /tmp/dv_brnet_c1.log /tmp/dv_brnet_c2.log | wc -l | tr -d ' ')

if [ "$C1_RC" = 0 ] && [ "$C2_RC" = 0 ] && [ "$RESULTS" = 2 ]; then
  echo "[brnettest] PASS"
  exit 0
fi
echo "[brnettest] FAIL (c1=$C1_RC c2=$C2_RC results=$RESULTS)"
exit 1
