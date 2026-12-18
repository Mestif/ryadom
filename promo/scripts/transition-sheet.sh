#!/bin/zsh
# Contact sheet: one row per variant A–D, frames before / middle / after.
cd "${0:A:h}/../out/transitions" || exit 1
inputs=() graph="" i=0
for v in A B C D; do
  for f in 100 144 200; do inputs+=(-i $v-$f.png); done
  graph+="[$i][$((i+1))][$((i+2))]hstack=3,scale=1800:-1[r$v];"
  i=$((i+3))
done
ffmpeg -loglevel error -y $inputs -filter_complex "${graph}[rA][rB][rC][rD]vstack=4" -q:v 3 "${1:-/tmp/ry-transitions.jpg}"
