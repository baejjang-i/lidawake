#!/bin/sh
# 실험 4: 메뉴를 열 때 드는 메모리의 하한선 + 메뉴를 닫은 뒤 자기 재실행으로 복귀하는지 (실제 클릭)
set -e
sw_vers | sed -n 2p
sh build.sh > /tmp/build.log 2>&1 || { grep -B2 -A6 -E 'error' /tmp/build.log | cut -c1-300; exit 1; }
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots
swiftc -Osize -Xlinker -dead_strip main.swift -o /tmp/new &
clang -Os -fobjc-arc -framework Cocoa -DIMG -DMENU=1 exp/floor.m -o /tmp/menu1 &
clang -Os -fobjc-arc -framework Cocoa -DIMG -DMENU=2 exp/floor.m -o /tmp/menu2 &
wait
mkapp() {
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp /tmp/$1 $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  codesign --force --sign - $a 2>/dev/null
}
mkapp new; mkapp menu1; mkapp menu2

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
  pos=$(ax $1 "get {position, size} of menu bar item 1 of menu bar 1")
  osascript -l JavaScript exp/rclick.js $(echo "$pos" | awk -F', ' '{print $1+$3/2, $2+$4/2}') >> /tmp/shots/ax.log 2>&1
}
pick() { ax $1 "click menu item \"$2\" of menu 1 of menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log; }
pidof() { pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake"; }
state() { echo "    $(pmset -g | grep -i sleepdis | tr -s '\t ' ' ') / 화면 assertion $(pmset -g assertions | grep -c 'LidAwake')개 / pid $(pidof $1)"; }
table() { vmmap --summary $1 2>/dev/null | sed -n '/^REGION TYPE/,/^TOTAL/p' | cut -c1-76; }

floorseq() {
  echo "== 메뉴 하한선: $1"
  open -n /tmp/$1.app; sleep 5; p=$(pidof $1); /tmp/fp $p "실행 직후"
  [ "$2" = table ] && table $p > /tmp/before.txt
  click $1; sleep 3; /tmp/fp $p "메뉴 열림"
  osascript -e 'tell application "System Events" to key code 53' >> /tmp/shots/ax.log 2>&1; sleep 2; /tmp/fp $p "메뉴 닫음"
  sleep 20; /tmp/fp $p "20초 뒤"
  if [ "$2" = table ]; then table $p > /tmp/after.txt; echo "-- 메뉴 전/후 영역별 (변한 줄만)"; diff /tmp/before.txt /tmp/after.txt | grep '^[<>]'; fi
  sudo sysctl kern.memorypressure_manual_trigger=2 >/dev/null; sleep 5; /tmp/fp $p "메모리 부족 경고 뒤"
  sudo sysctl kern.memorypressure_manual_trigger=4 >/dev/null; sleep 5; /tmp/fp $p "메모리 부족 심각 뒤"
  sudo sysctl kern.memorypressure_manual_trigger=1 >/dev/null
  kill $p; sleep 1
}
floorseq menu1 table
floorseq menu2

echo "== 후보: 우클릭 메뉴 → 선택 → 재실행"
D="화면 잠금 방지 (덮개를 연 동안)"
open -n /tmp/new.app; sleep 5; /tmp/fp $(pidof new) "실행 직후"; state new
click new; sleep 3; /tmp/fp $(pidof new) "좌클릭 (켬)"; state new
rclick new; sleep 2; echo "    메뉴 열림? $(ax new 'exists menu 1 of menu bar item 1 of menu bar 1')"
/tmp/fp $(pidof new) "우클릭 메뉴 열림"; screencapture -x /tmp/shots/1-menu-on.png
pick new "$D"; sleep 4; /tmp/fp $(pidof new) "화면 해제 선택 뒤"; state new; screencapture -x /tmp/shots/2-after-relaunch.png
rclick new; sleep 2; screencapture -x /tmp/shots/3-menu-sleep-only.png
pick new "$D"; sleep 4; /tmp/fp $(pidof new) "화면 다시 선택 뒤"; state new
click new; sleep 3; /tmp/fp $(pidof new) "좌클릭 (끔)"; state new; screencapture -x /tmp/shots/4-off.png
rclick new; sleep 2; screencapture -x /tmp/shots/5-menu-off.png
osascript -e 'tell application "System Events" to key code 53' >> /tmp/shots/ax.log 2>&1; sleep 4; /tmp/fp $(pidof new) "메뉴만 열고 닫은 뒤"; state new
sleep 20; /tmp/fp $(pidof new) "20초 뒤"
echo "    설정: $(defaults read exp.new 2>&1 | tr -d '\n')"
kill $(pidof new); defaults delete exp.new; sudo pmset -a disablesleep 0
cat /tmp/shots/ax.log
