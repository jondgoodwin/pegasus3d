#!/bin/bash
# usage: shots.sh LETTER DIR   -> C:\src\knight-inspector\shots\sectionings\LETTER-<n>-<view>.png
export PATH="$PATH:/c/libs/SDL3-3.4.16/lib/x64"
cd /c/src/pegasus3d-wt-w273/pegasus
L=$1; D=$2
out=/c/src/knight-inspector/shots/sectionings
for view in "6-face-join-wire:45,128,-28,0,112,-88,32" "1-final-surface:90,150,-50,0,130,-120,45"; do
  vn=${view%%:*}; vv=${view#*:}
  for lay in "surface:1" "surface-wire:3" "pieces:8" "sections:65"; do
    ln=${lay%%:*}; lv=${lay#*:}
    f=$out/$L-$vn-$ln
    ./build/release/pegasus.exe --inspect "$D" --inspect-layers $lv --inspect-stage final --shot $f.bmp --shot-after 300 --shot-view $vv --world tools/knight-inspector/inspect-room.ddd --no-audio > /dev/null 2>&1
    python C:/src/zz-w273/topng.py $f.bmp $f.png
  done
done
echo finished $L
