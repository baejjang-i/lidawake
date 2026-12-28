#!/bin/sh
# 실험 2: v1.1 / 최적화 후보 / 후보+실행 직후 힙 반환 / 빈 앱을 동시에 띄워 3회 측정 + 실제 메뉴 막대 화면 캡처
set -e
sw_vers | sed -n 2p
sh build.sh >/dev/null 2>&1
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots /tmp/src/v11
SW="swiftc -Osize -Xlinker -dead_strip"
git show 36b0eef:main.swift > /tmp/src/v11/main.swift
$SW /tmp/src/v11/main.swift -o /tmp/v11 &
$SW main.swift -o /tmp/new &
$SW -D LAUNCHRELIEF main.swift -o /tmp/newrelief &
clang -Os -fobjc-arc -framework Cocoa -DIMG exp/floor.m -o /tmp/floor &
wait
mkapp() {
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp /tmp/$1 $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  codesign --force --sign - $a 2>/dev/null
}
VARS="v11 new newrelief floor"
for v in $VARS; do mkapp $v; done

echo "== self test"
cp -R LidAwake.app /tmp/SelfTest.app
swiftc -D SELFTEST main.swift -o /tmp/SelfTest.app/Contents/MacOS/LidAwake
/tmp/SelfTest.app/Contents/MacOS/LidAwake > /tmp/st.log || { cat /tmp/st.log; exit 1; }
grep -E "footprint|SELFTEST" /tmp/st.log

pidof() { pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake"; }
for r in 1 2 3; do
  echo "== 측정 $r"
  for v in $VARS; do open -n /tmp/$v.app; done
  sleep 6;  for v in $VARS; do /tmp/fp $(pidof $v) "$v t=6"; done
  sleep 24; for v in $VARS; do p=$(pidof $v); /tmp/fp $p "$v t=30"; echo "    threads $(ps -M -p $p | tail -n +2 | wc -l)"; done
  pkill -f "/tmp/.*\.app/Contents/MacOS/LidAwake" || true; sleep 1
done

echo "== 화면 캡처 (실패해도 계속)"
set +e
click() { osascript -e 'tell application "System Events" to tell (first process whose bundle identifier is "exp.new") to click menu bar item 1 of menu bar 2' >> /tmp/shots/ax.log 2>&1 & }
open -n /tmp/new.app; sleep 3; screencapture -x /tmp/shots/1-off.png
click; sleep 3; screencapture -x /tmp/shots/2-on.png
echo "클릭 후: $(pmset -g | grep -i sleepdis) / $(pmset -g assertions | grep -c 'LidAwake')개 assertion"
click; sleep 2; echo "다시 클릭 후: $(pmset -g | grep -i sleepdis)"
pkill -f /tmp/new.app; sleep 1
defaults write exp.new preventSleep -bool false; defaults write exp.new preventDisplaySleep -bool false
open -n /tmp/new.app; sleep 3; click; sleep 3; screencapture -x /tmp/shots/3-menu.png
pkill -f /tmp/new.app; sudo pmset -a disablesleep 0
cat /tmp/shots/ax.log
