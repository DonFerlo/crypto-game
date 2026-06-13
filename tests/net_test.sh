#!/bin/bash
# End-to-end multiplayer test: headless server + two bot-piloted headless
# clients fight a real match over WebSockets.
# PASS iff both clients report a RESULT and exactly one reports "win".
set -u
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
PORT=${DUELVERSE_NET_PORT:-9050}
cd "$(dirname "$0")/.."

"$GODOT" --headless --path . -- --netserver "$PORT" > /tmp/dv_nettest_server.log 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null' EXIT
sleep 3

"$GODOT" --headless --path . res://tests/net_client_bot.tscn -- --netbot host \
  > /tmp/dv_nettest_host.log 2>&1 &
HOST=$!
sleep 2
"$GODOT" --headless --path . res://tests/net_client_bot.tscn -- --netbot join \
  > /tmp/dv_nettest_join.log 2>&1 &
JOIN=$!

wait $HOST; HOST_RC=$?
wait $JOIN; JOIN_RC=$?

echo "--- host tail ---"; tail -3 /tmp/dv_nettest_host.log
echo "--- join tail ---"; tail -3 /tmp/dv_nettest_join.log
echo "--- server tail ---"; tail -5 /tmp/dv_nettest_server.log

WINS=$(grep -h "RESULT win" /tmp/dv_nettest_host.log /tmp/dv_nettest_join.log | wc -l | tr -d ' ')
RESULTS=$(grep -h "RESULT" /tmp/dv_nettest_host.log /tmp/dv_nettest_join.log | wc -l | tr -d ' ')

if [ "$HOST_RC" = 0 ] && [ "$JOIN_RC" = 0 ] && [ "$RESULTS" = 2 ] && [ "$WINS" = 1 ]; then
  echo "[nettest] PASS"
  exit 0
fi
echo "[nettest] FAIL (host=$HOST_RC join=$JOIN_RC results=$RESULTS wins=$WINS)"
exit 1
