#!/bin/bash
# film.sh <frames folder> <mix.wav> <out.mp4> <fps> [4k|web|draft]   Puts finished frames and sound together.
P=~/Library/Caches/eosyn-film/venv/bin/python; FF=$($P -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())')
C="-vf scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"; V="-c:v libx264 -crf 18 -preset medium"
[ "$5" = 4k ] && V="-c:v libx265 -crf 17 -preset medium -tag:v hvc1 -x265-params log-level=error" && C="-vf scale=out_color_matrix=bt709:out_range=tv,format=yuv420p10le"
[ "$5" = web ] && C="-vf scale=1920:1080:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv420p"
"$FF" -y -v error -framerate "$4" -pattern_type glob -i "$1/*.png" -i "$2" $C $V -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:a aac -b:a 320k -movflags +faststart -shortest "$3" && ls -lh "$3" | awk '{print $5}'
