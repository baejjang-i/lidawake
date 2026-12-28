#!/bin/sh
# 실험 3: 사용 후 메모리(실제 클릭) — v1.1과 후보를 같은 순서로 조작하며 측정 + 화면 캡처
set -e
sw_vers | sed -n 2p
sh build.sh >/dev/null 2>&1
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots /tmp/src/v11
SW="swiftc -Osize -Xlinker -dead_strip"
git show 36b0eef:main.swift > /tmp/src/v11/main.swift
$SW /tmp/src/v11/main.swift -o /tmp/v11 &
$SW main.swift -o /tmp/new &
wait
mkapp() {
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp /tmp/$1 $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  codesign --force --sign - $a 2>/dev/null
}
mkapp v11; mkapp new

echo "== self test"
cp -R LidAwake.app /tmp/SelfTest.app
swiftc -D SELFTEST main.swift -o /tmp/SelfTest.app/Contents/MacOS/LidAwake
/tmp/SelfTest.app/Contents/MacOS/LidAwake > /tmp/st.log || { cat /tmp/st.log; exit 1; }
grep -E "footprint|SELFTEST" /tmp/st.log

set +e
click() { osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"exp.$1\") to click menu bar item 1 of menu bar 1" >> /tmp/shots/ax.log 2>&1 & }
state() { echo "    $(pmset -g | grep -i sleepdis | tr -s '\t ' ' ') / 화면 assertion $(pmset -g assertions | grep -c 'LidAwake')개"; }
usage() {
  echo "== 실제 클릭: $1"
  open -n /tmp/$1.app; sleep 5; p=$(pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake")
  /tmp/fp $p "실행 직후"; screencapture -x /tmp/shots/$1-1-off.png
  click $1; sleep 3; /tmp/fp $p "클릭 1 (켬)"; state; screencapture -x /tmp/shots/$1-2-on.png
  click $1; sleep 3; /tmp/fp $p "클릭 2 (끔)"; state
  click $1; sleep 3; click $1; sleep 3; click $1; sleep 3; click $1; sleep 3; /tmp/fp $p "클릭 6"; state
  defaults write exp.$1 preventSleep -bool false; defaults write exp.$1 preventDisplaySleep -bool false; sleep 2
  click $1; sleep 3; /tmp/fp $p "메뉴 열림"; screencapture -x /tmp/shots/$1-3-menu.png
  osascript -e 'tell application "System Events" to key code 53' >> /tmp/shots/ax.log 2>&1; sleep 2; /tmp/fp $p "메뉴 닫음"
  sleep 20; /tmp/fp $p "20초 뒤"
  kill $p; defaults delete exp.$1; sudo pmset -a disablesleep 0; sleep 1
}
usage v11
usage new
cat /tmp/shots/ax.log
