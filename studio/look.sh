#!/bin/bash
# look.sh <name> [key=value ...]   Two quick test pictures side by side in the cache folder: the desk and the Mac.
C=~/Library/Caches/eosyn-studio; H=$(cd "$(dirname "$0")" && pwd); n=$1; shift; mkdir -p $C/t
"$H/r.sh" $C/t/$n-f.png box=-300,-60,760,470 px=1.6 spp=40 "$@"; "$H/r.sh" $C/t/$n-m.png view=mid box=-95,-24,287,156 px=5 spp=40 "$@"
$C/venv/bin/python -c "
from PIL import Image
a=[Image.open('$C/t/$n-'+k+'.png').convert('RGB') for k in 'fm']; a=[i.resize((1500,round(i.height*1500/i.width))) for i in a]; s=Image.new('RGB',(1500,sum(i.height for i in a))); s.paste(a[0],(0,0)); s.paste(a[1],(0,a[0].height)); s.save('$C/t/$n.jpg',quality=90)"
