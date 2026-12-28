#!/bin/sh
# 메모리 하한선 실험: 같은 서버에서 v1.0 / v1.1 / 최소 앱(Swift, ObjC, 아이콘 방식별)을 측정
set -e
sw_vers
sh build.sh >/dev/null
clang -O2 exp/fp.c -o /tmp/fp
mkdir -p /tmp/shots /tmp/src/v10 /tmp/src/fs
SW="swiftc -Osize -Xlinker -dead_strip"
git show c9b664a:main.swift > /tmp/src/v10/main.swift
cp exp/floor.swift /tmp/src/fs/main.swift
$SW /tmp/src/v10/main.swift -o /tmp/v10
$SW main.swift -o /tmp/v11
$SW /tmp/src/fs/main.swift -o /tmp/fs
clang -Os -fobjc-arc -framework Cocoa exp/floor.m -o /tmp/fo
clang -Os -fobjc-arc -framework Cocoa -DIMG exp/floor.m -o /tmp/foi
clang -Os -fobjc-arc -framework Cocoa -DVEC exp/floor.m -o /tmp/fov
mkapp() { # 이름 바이너리 [nonano]
  a=/tmp/$1.app; rm -rf $a; cp -R LidAwake.app $a; cp "$2" $a/Contents/MacOS/LidAwake; strip -x $a/Contents/MacOS/LidAwake
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier exp.$1" $a/Contents/Info.plist
  if [ "$3" = nonano ]; then /usr/libexec/PlistBuddy -c "Delete :LSEnvironment" $a/Contents/Info.plist; fi
  codesign --force --sign - $a 2>/dev/null
}
mkapp v10 /tmp/v10; mkapp v11 /tmp/v11; mkapp floor-swift /tmp/fs; mkapp floor-objc /tmp/fo
mkapp floor-objc-nonano /tmp/fo nonano; mkapp floor-objc-png /tmp/foi; mkapp floor-objc-vec /tmp/fov
ls -l /tmp/v10 /tmp/v11 /tmp/fs /tmp/fo | awk '{print $5, $9}'

echo "== IOKit에서 SleepDisabled를 직접 읽을 수 있는지"
k() { ioreg -r -c IOPMrootDomain -d 1 | grep -E '"SleepDisabled"|System Power Settings' | cut -c1-300 || echo "(키 없음)"; }
k; sudo pmset -a disablesleep 1; k; pmset -g | grep -i sleepdis || true; sudo pmset -a disablesleep 0; k

echo "== 메뉴 막대 화면 캡처 가능 여부"
open -n /tmp/floor-objc-png.app; sleep 3
screencapture -x /tmp/shots/menubar.png && echo "screencapture ok" || echo "screencapture 실패"
pkill -f /tmp/floor-objc-png.app || true; sleep 1

measure() {
  open -n /tmp/$1.app; sleep 4
  pid=$(pgrep -f "/tmp/$1.app/Contents/MacOS/LidAwake") || { echo "$1 실행 안 됨"; return 0; }
  /tmp/fp $pid "$1 t=4"; sleep 4; /tmp/fp $pid "$1 t=8"
  echo "  threads $(ps -M -p $pid | tail -n +2 | wc -l)"
  kill $pid; sleep 1
}
for r in 1 2; do
  echo "== 측정 $r"
  for v in v10 v11 floor-swift floor-objc floor-objc-nonano floor-objc-png floor-objc-vec; do measure $v; done
done
