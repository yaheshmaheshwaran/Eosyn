#!/bin/bash
# r.sh <output> key=value ...   Runs one render and prints only what matters.
C=~/Library/Caches/eosyn-studio; H=$(cd "$(dirname "$0")" && pwd); o=$1; shift
[ "$(df -k / | awk 'END{print $4}')" -lt 3145728 ] && { echo "Error: less than 3 GB free, stopped"; exit 1; }
$C/Blender.app/Contents/MacOS/Blender -b --factory-startup -P "$H/scene.py" -- art=$C/tex mat=$C/mat out=$o "$@" 2>&1 | /usr/bin/grep -E "POINTS|CAMERA|WALL|TOOK|Error|error|line [0-9]|Warning: .*(fail|miss)"
