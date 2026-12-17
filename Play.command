#!/bin/zsh
cd "${0:A:h}" || exit 1
engine="$HOME/Applications/CubeWars/Godot.app/Contents/MacOS/Godot"
for pid in $(pgrep -x -f "$engine --path $PWD"); do
  kill -TERM "$pid"
  for attempt in {1..50}; do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  if kill -0 "$pid" 2>/dev/null; then
    echo "Previous game still running."
    exit 1
  fi
done
exec "$engine" --path "$PWD"
