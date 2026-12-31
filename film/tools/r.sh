#!/bin/bash
# r.sh out=<folder> frames=.. ...   One Blender at a time: waits while another one is working.
H=$(cd "$(dirname "$0")/.." && pwd); B=~/Library/Caches/eosyn-studio/Blender.app/Contents/MacOS/Blender
while pgrep -f "MacOS/Blender -b" >/dev/null; do echo "waiting for another render"; sleep 15; done
S=film.py; [ "$1" = bench ] && { S=bench.py; shift; }
caffeinate -i "$B" -b --factory-startup -P "$H/scene/$S" -- "$@" 2>&1 | /usr/bin/grep --line-buffered -E "FRAME|POINTS|Error|error|line [0-9]|Traceback|Warning: .*(fail|miss)"
