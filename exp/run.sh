#!/bin/sh
# 실험 6: 툴팁이 메모리를 얼마나 쓰는지 + 마우스를 치운 상태에서 재실행 뒤 대기 수준으로 돌아오는지
set -e
sw_vers | sed -n 2p
sh build.sh > /tmp/build.log 2>&1 || { grep -B2 -A6 -E 'error' /tmp/build.log | cut -c1-300; exit 1; }
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots
SW="swiftc -Osize -Xlinker -dead_strip"
$SW main.swift -o /tmp/tip &
$SW -D NOTOOLTIP main.swift -o /tmp/notip &
wait
mkapp() {
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp /tmp/$1 $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  codesign --force --sign - $a 2>/dev/null
}
mkapp tip; mkapp notip
set +e
SE='tell application "System Events" to tell (first process whose bundle identifier is'
ax() { osascript -e "$SE \"exp.$1\") to $2" 2>&1; }
mouse() { osascript -l JavaScript exp/rclick.js "$@" >> /tmp/shots/ax.log 2>&1; }
iconpos() { ax $1 "get {position, size} of menu bar item 1 of menu bar 1" | awk -F', ' '{print $1+$3/2, $2+$4/2}'; }
pidof() { pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake" | tr '\n' ' '; }
state() { echo "    $(pmset -g | grep -i sleepdis | tr -s '\t ' ' ') / 화면 assertion $(pmset -g assertions | grep -c 'LidAwake')개 / pid $(pidof $1)"; }
D="화면 잠금 방지 (덮개를 연 동안)"
seq6() {
  echo "== $1"
  mouse 300 400 move
  open -n /tmp/$1.app; sleep 5; /tmp/fp $(pidof $1) "실행 직후"; sleep 25; /tmp/fp $(pidof $1) "30초 대기"
  pos=$(iconpos $1); /tmp/fp $(pidof $1) "위치 조회 뒤"
  mouse $pos move; sleep 4; /tmp/fp $(pidof $1) "아이콘 위 4초"; screencapture -x /tmp/shots/$1-1-hover.png
  mouse 300 400 move; sleep 5; /tmp/fp $(pidof $1) "마우스 치운 뒤"
  ax $1 "click menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log; sleep 3; /tmp/fp $(pidof $1) "좌클릭 (켬)"; state $1
  mouse $pos; sleep 2; /tmp/fp $(pidof $1) "우클릭 메뉴 열림"
  ax $1 "click menu item \"$D\" of menu 1 of menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log; mouse 300 400 move
  sleep 5; /tmp/fp $(pidof $1) "선택→재실행 뒤"; state $1; screencapture -x /tmp/shots/$1-2-relaunched.png
  sleep 25; /tmp/fp $(pidof $1) "30초 뒤"
  pkill -f "/tmp/$1.app/Contents/MacOS/LidAwake"; defaults delete exp.$1; sudo pmset -a disablesleep 0; sleep 1
}
seq6 tip
seq6 notip
seq6 tip
cat /tmp/shots/ax.log | cut -c1-200
