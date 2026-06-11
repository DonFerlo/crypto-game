#!/bin/bash
# Lobby smoke test: headless server + one headless client.
set -u
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
cd "$(dirname "$0")/.."

"$GODOT" --headless --path . -- --netserver > /tmp/dv_netsmoke_server.log 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null' EXIT
sleep 3

"$GODOT" --headless --path . res://tests/net_smoke_client.tscn
RC=$?
echo "--- server log ---"
cat /tmp/dv_netsmoke_server.log
exit $RC
