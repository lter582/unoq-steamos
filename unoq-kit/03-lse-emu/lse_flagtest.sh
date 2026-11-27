#!/bin/sh
# LDSMAX 플래그 수정 확인: 원본/수정본 x 트랩/패치 모드 (sudo 없음, lse_build_test.sh 다음)
. "$HOME/unoq-steam/tools/toolchain.env"
cd "$HOME/unoq-steam/lse-emu" || exit 1
gcc -O2 -march=armv8.1-a -pthread -o lse_test lse_test.c
for v in orig fixed; do
  so=./liblse_emu.so; [ $v = orig ] && so=./liblse_emu_orig.so
  for mode in trap patch; do
    p=0; [ $mode = patch ] && p=1
    echo "--- $v / $mode"
    LSE_EMU=1 LSE_EMU_PATCH=$p LSE_EMU_STATS=1 LD_PRELOAD=$so ./lse_test 2>&1
    echo "    exit=$?"
  done
done
