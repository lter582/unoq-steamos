#!/bin/sh
# native SteamOS, steamos 사용자로 실행 (sudo 없음, Steam 재시작 불필요)
# Steam 게임 컨테이너(Steam Linux Runtime) 안에도 LSE-Emu 를 넣어 SIGILL 로 꺼지는 문제 해결
#   sh /mnt/homepart/unoq-steam/native-kit/steam_game_lse.sh        빌드 + 시험 + 적용
#   sh /mnt/homepart/unoq-steam/native-kit/steam_game_lse.sh off    되돌리기 (gfx.txt 의 LD_PRELOAD 줄만 삭제)
# 원리: steam-launch-wrapper 는 게임 시작 때마다 ~/.config/steam/env/gfx.txt 를 읽어 환경 변수를 덮어씀.
#       LD_PRELOAD=오버레이:LSE-Emu 순서로 둬야 LSE-Emu 가 먼저 초기화됨 (나중에 로드된 것이 먼저 초기화).
umask 022
set -u
KIT=$(cd "$(dirname "$0")" && pwd)
SRC=/mnt/homepart/unoq-steam/lse-emu
LIBDIR=$HOME/.local/lib/unoq-lse
RT=$LIBDIR/liblse_emu_rt.so
S=$HOME/.local/share/Steam
OV=$S/steamrtarm64/gameoverlayrenderer.so
R=$S/steamapps/common/SteamLinuxRuntime_4-arm64
CONF=$HOME/.config/steam/env/gfx.txt
MARK="# unoq-lse: LSE-Emu in Steam runtime containers (steam_game_lse.sh)"
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}

drop_conf() { [ -f "$CONF" ] && sed -i -e "\|^$MARK\$|d" -e '/^LD_PRELOAD=/d' "$CONF"; }

if [ "${1:-}" = off ]; then
  drop_conf; echo "되돌림: $CONF 에서 LD_PRELOAD 줄 삭제 (다음 게임 실행부터 적용)"; exit 0
fi
[ "$(id -u)" != 0 ] || { echo "sudo 없이 steamos 사용자로 실행하세요"; exit 1; }
[ -f "$SRC/lse_emu_auto.c" ] || { echo "오류: $SRC/lse_emu_auto.c 없음"; exit 2; }
[ -f "$OV" ] || { echo "오류: Steam ARM64 오버레이 없음: $OV"; exit 2; }
[ -x "$R/_v2-entry-point" ] || { echo "오류: Steam Linux Runtime 4 (arm64) 미설치"; exit 2; }

echo "== 1. 빌드 (컨테이너용 변형: 호스트에선 가만히, 컨테이너에선 켜짐)"
PRT=$KIT/patch_lse_rt.py; [ -f "$PRT" ] || PRT=$SRC/patch_lse_rt.py   # 03-lse-emu 를 lse-emu 폴더에 둔 경우
python3 "$PRT" "$SRC/lse_emu_auto.c" "$SRC/lse_emu_rt.c" || exit 3
gcc -shared -fPIC -march=armv8-a -mno-outline-atomics -O2 -Wall -Wextra -Wno-unused-parameter \
    -Wl,-z,now,-z,max-page-size=65536 -o "$SRC/liblse_emu_rt.so" "$SRC/lse_emu_rt.c" -ldl 2>&1 | grep -v '^\s*$' | head -5
[ -f "$SRC/liblse_emu_rt.so" ] || { echo "오류: 빌드 실패"; exit 3; }
RE='^(cas|swp|ld(add|clr|eor|set|smax|smin|umax|umin)|st(add|clr|eor|set|smax|smin|umax|umin)|ldapr)'
n=$(objdump -d --no-show-raw-insn "$SRC/liblse_emu_rt.so" | awk -F'\t' 'NF>=2{print $2}' | grep -cE "$RE")
v=$(objdump -T "$SRC/liblse_emu_rt.so" | grep -oE 'GLIBC_[0-9.]+' | sort -u | tr '\n' ' ')
echo "  자체 LSE 명령 ${n}개 (0이어야 함), 필요 glibc: $v"
[ "$n" = 0 ] || { echo "오류: 라이브러리 자체에 LSE 명령이 있음"; exit 3; }
mkdir -p "$LIBDIR"
cp "$SRC/liblse_emu_rt.so" "$RT.new" && mv -f "$RT.new" "$RT"
rm -f "$LIBDIR/liblse_emu.so"   # 이전 시험용 사본 정리
sha256sum "$RT" | cut -c1-16

echo "== 2. 시험: 호스트에서는 /etc 사본만 동작해야 함"
c=$(LSE_EMU_STATS=1 LD_PRELOAD="$RT" /usr/bin/true 2>&1 | grep -c 'lse_emu: pid')
echo "  동작 중인 LSE-Emu 수: $c (1이어야 함)"
if [ -x "$SRC/lse_test" ]; then
  LD_PRELOAD="$RT" "$SRC/lse_test" >/dev/null 2>&1; echo "  LSE 시험 프로그램(호스트): exit=$? (0이어야 함)"
fi

echo "== 3. 시험: 컨테이너 안 (오버레이 + LSE-Emu)"
cp "$SRC/lse_test" "$LIBDIR/lse_test" 2>/dev/null
cd /tmp
LD_PRELOAD="$OV:$RT" timeout 180 "$R/_v2-entry-point" --verb=run -- /usr/bin/env true
rc=$?; echo "  env true: rc=$rc (0이어야 함, 132=SIGILL)"
if [ -x "$LIBDIR/lse_test" ]; then
  LD_PRELOAD="$OV:$RT" timeout 180 "$R/_v2-entry-point" --verb=run -- "$LIBDIR/lse_test" >/dev/null 2>&1
  echo "  LSE 시험 프로그램(컨테이너): exit=$? (0이어야 함)"
  rm -f "$LIBDIR/lse_test"
fi
[ "$rc" = 0 ] || { echo "오류: 컨테이너 시험 실패 -> 적용하지 않음"; exit 4; }

echo "== 4. 적용: $CONF"
mkdir -p "${CONF%/*}"
drop_conf
printf '%s\nLD_PRELOAD=%s:%s\n' "$MARK" "$OV" "$RT" >> "$CONF"
cat "$CONF" | sed 's/^/  /'
sync
echo "끝. Steam 재시작 필요 없음 (다음 게임 실행부터 적용). 되돌리기: sh $0 off"
