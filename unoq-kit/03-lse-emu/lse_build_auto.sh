#!/bin/sh
umask 022
# LSE-Emu 자동 활성 변형 빌드 + A53 시험 (sudo 없음). lse_build_test.sh 다음에 실행.
#   sh ~/unoq-steam/lse-emu/lse_build_auto.sh
# 만드는 것: lse_emu_auto.c, liblse_emu_auto.so
#   - native_prepare.sh 가 liblse_emu_auto.so 를 SteamOS 의 /etc/unoq-lse/liblse_emu.so 로 설치 (ld.so.preload)
#   - steam_game_lse.sh 가 lse_emu_auto.c 로 게임 컨테이너용 변형을 만듦
# (이전에는 컨테이너 준비 스크립트 안에 있던 단계. 내용은 같음)
set -e
. "$HOME/unoq-steam/tools/toolchain.env"
L=$HOME/unoq-steam/lse-emu
cd "$L"
[ -f lse_emu.c ] && [ -x lse_test ] || { echo "lse_emu.c 또는 lse_test 없음: lse_build_test.sh 먼저 실행"; exit 1; }
python3 patch_lse_auto.py lse_emu.c lse_emu_auto.c
gcc -shared -fPIC -march=armv8-a -mno-outline-atomics -O2 -Wall -Wextra -Wno-unused-parameter \
    -Wl,-z,now,-z,max-page-size=65536 -o liblse_emu_auto.so lse_emu_auto.c -ldl
echo "필요 glibc: $(objdump -T liblse_emu_auto.so | grep -oE 'GLIBC_[0-9.]+' | sort -u | tr '\n' ' ')"
echo "--- 환경변수 없이 (자동 활성 → 통과해야 함)"
rc=0; env -u LSE_EMU -u LSE_EMU_PATCH LSE_EMU_STATS=1 LD_PRELOAD=./liblse_emu_auto.so ./lse_test 2>&1 || rc=$?; echo "  exit=$rc"
echo "--- LSE_EMU=0 (꺼짐 → SIGILL 이어야 함)"
rc=0; LSE_EMU=0 LD_PRELOAD=./liblse_emu_auto.so ./lse_test >/dev/null 2>&1 || rc=$?; echo "  exit=$rc (132=SIGILL)"
