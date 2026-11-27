#!/bin/sh
# ntsync 시험 프로그램 빌드 + 실행, 모듈 로드 확인 (sudo 없음, build_kmods.sh 다음)
set -e
. "$HOME/unoq-steam/tools/toolchain.env"
KO=$HOME/unoq-steam/kmod
SRC=$HOME/unoq-steam/kernel/linux-qcom-0dd6551ae96b78024086e72339fefbef6fcc604b
mkdir -p "$KO/test"
# 시스템 linux-libc-dev 대신 이 커널 소스의 uapi ntsync.h 사용
mkdir -p "$KO/test/inc/linux"
cp "$SRC/include/uapi/linux/ntsync.h" "$KO/test/inc/linux/ntsync.h"
grep -nE 'struct ntsync_sem_args|NTSYNC_IOC_CREATE_SEM|NTSYNC_IOC_SEM_RELEASE' "$KO/test/inc/linux/ntsync.h"
gcc -O2 -Wall -I"$KO/test/inc" -o "$KO/test/ntsync_test" "$KO/test/ntsync_test.c"
ls -l "$KO/test/ntsync_test"
"$KO/test/ntsync_test" || echo "(예상대로 아직 모듈 미로드)"
sed -i 's/\r$//' "$KO/verify_loaded.sh"
sh "$KO/verify_loaded.sh" | head -8
