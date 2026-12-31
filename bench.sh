#!/bin/zsh
# Плавность листания: ./bench.sh (окно откроется на 8 секунд)
D=$(mktemp -d); W=$(pgrep -x WindowServer)
t() { ps -o time= -p $W | awk -F: '{print $1*60+$2}' }
LAUNCHPAD_DIR=$D LAUNCHPAD_STAY=1 "${0:A:h}/${APP:-dist/Polka.app}/Contents/MacOS/Polka" --bench | while read l; do
  [[ $l == BEGIN ]] && a=$(t) || { b=$(t); echo "${l#END }, WindowServer $(( (b-a)*20 ))%"; }
done; rm -rf $D
