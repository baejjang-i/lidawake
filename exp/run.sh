#!/bin/sh
# 실험 5: 메뉴를 닫은 뒤 새 프로세스로 다시 띄우는 두 방식(direct: 실행 파일 직접, open: open -n) 검증
set -e
sw_vers | sed -n 2p
sh build.sh > /tmp/build.log 2>&1 || { grep -B2 -A6 -E 'error' /tmp/build.log | cut -c1-300; exit 1; }
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots
SW="swiftc -Osize -Xlinker -dead_strip"
$SW main.swift -o /tmp/direct &
$SW -D OPENRELAUNCH main.swift -o /tmp/open &
wait
mkapp() {
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp /tmp/$1 $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  codesign --force --sign - $a 2>/dev/null
}
mkapp direct; mkapp open

echo "== self test"
cp -R LidAwake.app /tmp/SelfTest.app
swiftc -D SELFTEST main.swift -o /tmp/SelfTest.app/Contents/MacOS/LidAwake
/tmp/SelfTest.app/Contents/MacOS/LidAwake > /tmp/st.log || { cat /tmp/st.log; exit 1; }
grep -E "footprint|SELFTEST" /tmp/st.log

set +e
SE='tell application "System Events" to tell (first process whose bundle identifier is'
ax() { osascript -e "$SE \"exp.$1\") to $2" 2>&1; }
click() { ax $1 "click menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log & }
rclick() {
  pos=$(ax $1 "get {position, size} of menu bar item 1 of menu bar 1"); echo "pos $pos" >> /tmp/shots/ax.log
  osascript -l JavaScript exp/rclick.js $(echo "$pos" | awk -F', ' '{print $1+$3/2, $2+$4/2}') >> /tmp/shots/ax.log 2>&1
}
pick() { ax $1 "click menu item \"$2\" of menu 1 of menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log; }
pidof() { pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake" | tr '\n' ' '; }
state() { echo "    $(pmset -g | grep -i sleepdis | tr -s '\t ' ' ') / 화면 assertion $(pmset -g assertions | grep -c 'LidAwake')개 / pid $(pidof $1)"; }
D="화면 잠금 방지 (덮개를 연 동안)"
seq5() {
  echo "== 방식: $1"
  open -n /tmp/$1.app; sleep 5; /tmp/fp $(pidof $1) "실행 직후"; state $1
  click $1; sleep 3; /tmp/fp $(pidof $1) "좌클릭 (켬)"; state $1
  rclick $1; sleep 2; /tmp/fp $(pidof $1) "우클릭 메뉴 열림"; screencapture -x /tmp/shots/$1-1-menu-on.png
  pick $1 "$D"; sleep 4; /tmp/fp $(pidof $1) "화면 해제 선택 뒤"; state $1; screencapture -x /tmp/shots/$1-2-relaunched.png
  rclick $1; sleep 2; screencapture -x /tmp/shots/$1-3-menu-sleep-only.png
  pick $1 "$D"; sleep 4; /tmp/fp $(pidof $1) "화면 다시 선택 뒤"; state $1
  rclick $1; sleep 2
  osascript -e 'tell application "System Events" to key code 53' >> /tmp/shots/ax.log 2>&1; sleep 4
  /tmp/fp $(pidof $1) "메뉴만 열고 닫은 뒤"; state $1; screencapture -x /tmp/shots/$1-4-after-esc.png
  sleep 30; /tmp/fp $(pidof $1) "30초 뒤"
  click $1; sleep 3; /tmp/fp $(pidof $1) "좌클릭 (끔)"; state $1; screencapture -x /tmp/shots/$1-5-off.png
  echo "    설정: $(defaults read exp.$1 2>&1 | tr -d '\n')"
  pkill -f "/tmp/$1.app/Contents/MacOS/LidAwake"; defaults delete exp.$1; sudo pmset -a disablesleep 0; sleep 1
}
seq5 direct
seq5 open
cat /tmp/shots/ax.log
