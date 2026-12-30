#!/bin/bash
# Renders every picture the homepage needs into the cache folder's out/, or a quick rough set into draft/ with DRAFT=1. Skips what is already there.
H=$(cd "$(dirname "$0")" && pwd); C=~/Library/Caches/eosyn-studio; O=$C/out; [ -n "$DRAFT" ] && O=$C/draft; mkdir -p $O
r() { n=$1; px=$2; spp=$3; shift 3; [ -n "$ONLY" ] && [[ ! " $ONLY " == *" $n "* ]] && return; { [ -f "$O/$n.png" ] || [ -f "$O/${n}_00.png" ]; } && return
  [ -n "$DRAFT" ] && { px=$(echo "$px*.45" | bc); spp=24; }; echo "$n $("$H/r.sh" "$O/$n${png-.png}" px=$px spp=$spp "$@")"; }
MID="box=-95,-24,287,156"; NEAR="box=-22,-14,190,96"; ONE="box=-300,-60,760,470"; FAR="box=-560,-60,1230,470"; PFAR="turn=0 box=-184,-50,468,506"; PMID="turn=0 box=-14,-14,132,132"
r room_wide 1 200 $FAR part=room; r room_phone 1.6 200 $PFAR part=room
r far 3.5 220 $ONE; r mid_sharp 10 220 $MID; r mid_soft 10 220 $MID dof=1.2; r mid_mask 10 24 $MID part=mask
r near_sharp 16 220 $NEAR; r near_soft 16 220 $NEAR dof=4; r near_mask 16 24 $NEAR part=mask
r phone_far 2.9 220 $PFAR; r phone_mid 10 240 $PMID; r far_wide 2.8 220 $FAR
r room 2 160 $ONE part=room; r bare 3 160 $ONE part=desk; r bare_phone 3 160 $PFAR part=desk
# The lid: what is behind it, and its shadow every two degrees
O=$C/lid; mkdir -p $O; LID="box=-14,-14,344,130"; ANGLES=$(seq -s, -38 2 28 | sed 's/,$//')
r plate 5 200 $LID part=plate; r low 1.6 128 $LID part=plate; png= r s 1.6 128 $LID part=opening angles=$ANGLES
r phone_plate 3 200 $LID turn=0 part=plate; r phone_low 1.6 128 $LID turn=0 part=plate; png= r phone_s 1.6 128 $LID turn=0 part=opening angles=$ANGLES; O=$C/out
r tile 1 128 part=tile frame=0 sun=.08 soft=1.1
echo done
