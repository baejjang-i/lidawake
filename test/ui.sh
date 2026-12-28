#!/bin/sh
# CI 전용: 빌드한 LidAwake.app을 실제 클릭으로 조작하며 메모리·CPU 깨움·기능 유지를 검사 (sh build.sh 뒤에 실행)
# 한도는 macOS 26 실측(대기 9.4MB, 메뉴 사용 후 재실행 9.8MB, 30초간 깨움 2~9회)에 여유를 둔 값
set -e
LIMIT_KB=11000 LIMIT_WAKEUPS=40
clang -O2 test/fp.c -o /tmp/fp
mkdir -p /tmp/shots
ax() { osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"com.spear.lidawake\") to $1"; }
mouse() { osascript -l JavaScript test/mouse.js "$@"; }
pid() { pgrep -x LidAwake; }
kb() { /tmp/fp $(pid) | cut -d' ' -f1; }
wakeups() { /tmp/fp $(pid) | cut -d' ' -f2; }
state() { echo "$(pmset -g | awk '/SleepDisabled/ {print $2}') $(pmset -g assertions | grep -c LidAwake)"; }  # "절전방지 화면방지"
fail() { echo "실패: $1"; screencapture -x /tmp/shots/fail.png; pkill -x LidAwake; sudo pmset -a disablesleep 0; exit 1; }
expect() { [ "$(state)" = "$1" ] || fail "$2: 상태 $(state), 기대 $1"; }

defaults delete com.spear.lidawake 2>/dev/null || true  # 기본 설정(두 기능 모두 선택)에서 시작
mouse 300 400 move
open ./LidAwake.app; sleep 10
p1=$(pid); w1=$(wakeups); sleep 30
idle=$(kb); w=$(( $(wakeups) - w1 ))
echo "대기 메모리 ${idle}KB, 30초간 CPU 깨움 ${w}회"
[ "$idle" -lt $LIMIT_KB ] || fail "대기 메모리 초과"
[ "$w" -lt $LIMIT_WAKEUPS ] || fail "대기 중 CPU 깨움 초과"

pos=$(ax "get {position, size} of menu bar item 1 of menu bar 1" | awk -F', ' '{print $1+$3/2, $2+$4/2}')
mouse $pos move; sleep 4; mouse 300 400 move
echo "마우스를 올린 뒤 $(kb)KB"
[ $(( $(kb) - idle )) -lt 500 ] || fail "마우스를 올리면 메모리가 늘어남"

ax "click menu bar item 1 of menu bar 1" >/dev/null; sleep 3
expect "1 1" "좌클릭(켬)"; screencapture -x /tmp/shots/1-on.png

mouse $pos; sleep 2
echo "메뉴 열림 $(kb)KB"; screencapture -x /tmp/shots/2-menu.png
ax 'click menu item "화면 잠금 방지 (덮개를 연 동안)" of menu 1 of menu bar item 1 of menu bar 1' >/dev/null
mouse 300 400 move; sleep 6
[ "$(pid)" != "$p1" ] || fail "메뉴를 닫은 뒤 재실행되지 않음"
[ "$(pid | wc -l)" -eq 1 ] || fail "프로세스가 1개가 아님"
ax "exists menu bar item 1 of menu bar 1" | grep -q true || fail "재실행 뒤 아이콘이 없음"
expect "1 0" "화면 잠금 방지 해제 + 재실행"
echo "메뉴 사용 후 $(kb)KB"; screencapture -x /tmp/shots/3-relaunched.png
[ "$(kb)" -lt $LIMIT_KB ] || fail "메뉴 사용 후 메모리 초과"

ax "click menu bar item 1 of menu bar 1" >/dev/null; sleep 3
expect "0 0" "좌클릭(끔)"
pkill -x LidAwake; defaults delete com.spear.lidawake
echo "UI TEST OK"
