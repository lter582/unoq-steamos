#!/bin/sh
# cc1 링크 추가 + 툴체인 재확인 (tools/root 안에서만)
T=$HOME/unoq-steam/tools; R=$T/root
dpkg-query -W -f='${Package} ${Version}\n' 'cpp-14*' 2>/dev/null
ls "$R/usr/share/doc" | grep -E '^gcc-14' | head -3
apt-cache show gcc-14-aarch64-linux-gnu=14.2.0-19 2>/dev/null | grep -m1 '^Depends' | tr ',' '\n' | grep -i cpp
D=$R/usr/libexec/gcc/aarch64-linux-gnu/14
[ -e "$D/cc1" ] || ln -s /usr/libexec/gcc/aarch64-linux-gnu/14/cc1 "$D/cc1"
ls -l "$D/cc1"
. "$T/toolchain.env"
cd "$T/test"
echo "cc1: $(gcc -print-prog-name=cc1)"
gcc -O2 -o hello hello.c && ./hello
echo "--- 커널 소스 다운로드 상태"
K=$HOME/unoq-steam/kernel
ls -l "$K"/*.tar.gz 2>/dev/null
ls "$K"/*.ok 2>/dev/null || echo "(아직 진행 중)"
