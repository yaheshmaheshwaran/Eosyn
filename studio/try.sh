#!/bin/bash
# try.sh <name> ...   Quick far and mid test renders, laid out like the page, with a colour comparison.
S=$(cat ~/Library/Caches/eosyn-studio/scratch); H=$(cd "$(dirname "$0")" && pwd); P=~/Library/Caches/eosyn-studio/venv/bin/python; n=$1; shift
"$H/r.sh" $S/${n}_far.png view=far box=-300,-12,720,418 px=2 spp=24 "$@"; "$H/r.sh" $S/${n}_mid.png view=mid px=7 spp=40 "$@"
$P "$H/over.py" $S/ref/d_far.png far $S/${n}_far.png -300,-12,720,418 $S/o_far.png plain; $P "$H/over.py" $S/ref/d_mid.png mid $S/${n}_mid.png -90,-24,280,176 $S/o_mid.png plain
$P "$H/colour.py" $S/ref/d_far.png $S/o_far.png $S/ref/d_mid.png $S/o_mid.png
