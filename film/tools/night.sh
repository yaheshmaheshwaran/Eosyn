#!/bin/bash
# night.sh <frames folder>   Renders the whole film: 3D at 720p, with more light samples for the calm ending, where flicker would show.
# Finished frames are kept; after any stop (little disk space, a crash) it waits and goes on. Every fourth frame comes first, so problems show up early.
H=$(cd "$(dirname "$0")/.." && pwd); mkdir -p "$1"; L="$1.log"; N=1224
for round in $(seq 1 40); do
  for step in 4 1; do
    "$H/tools/r.sh" out="$1" frames=0-935 step=$step w=1280 h=720 spp=20 >> "$L" 2>&1
    "$H/tools/r.sh" out="$1" frames=936-1223 step=$step w=1280 h=720 spp=56 thr=.008 >> "$L" 2>&1
  done
  n=$(ls "$1" | grep -c '\.exr$'); echo "$(date '+%H:%M') round $round: $n of $N frames" >> "$L"; [ "$n" -ge "$N" ] && exit 0
  sleep 120
done; exit 1
