#!/bin/sh
# LSE-Emu 원본/수정본 빌드 + A53 실기 시험 (sudo 없음)
sec() { echo; echo "===== $1 ====="; }
. "$HOME/unoq-steam/tools/toolchain.env"
L=$HOME/unoq-steam/lse-emu; cd "$L" || exit 1
CF="-shared -fPIC -march=armv8-a -mno-outline-atomics -O2 -Wall -Wextra -Wno-unused-parameter -Wl,-z,now,-z,max-page-size=65536"
LSE_RE='^(cas|swp|ld(add|clr|eor|set|smax|smin|umax|umin)|st(add|clr|eor|set|smax|smin|umax|umin)|ldapr)'

sec "1. 빌드 (원본 / 수정본)"
sha256sum lse_emu.orig.c
python3 patch_lse.py lse_emu.orig.c lse_emu.c
diff -u lse_emu.orig.c lse_emu.c > unoq.patch; echo "수정 diff $(wc -l < unoq.patch)줄"
gcc $CF -o liblse_emu_orig.so lse_emu.orig.c -ldl 2>&1 | grep -v '^\s*$' | head -5
gcc $CF -o liblse_emu.so lse_emu.c -ldl 2>&1 | grep -v '^\s*$' | head -5
for so in liblse_emu_orig.so liblse_emu.so; do
  n=$(objdump -d --no-show-raw-insn "$so" | awk -F'\t' 'NF>=2{print $2}' | grep -cE "$LSE_RE")
  v=$(objdump -T "$so" | grep -oE 'GLIBC_[0-9.]+' | sort -t. -k2 -n -u | tr '\n' ' ')
  echo "  $so: 자체 LSE 명령 ${n}개, 필요 glibc 버전: $v"
done

sec "2. 시험 프로그램 (-march=armv8.1-a)"
gcc -O2 -march=armv8.1-a -pthread -o lse_test lse_test.c
echo "  시험 프로그램의 LSE 명령 수: $(objdump -d --no-show-raw-insn lse_test | awk -F'\t' 'NF>=2{print $2}' | grep -cE "$LSE_RE")"

sec "3-A. LSE-Emu 없이 (SIGILL 이어야 정상)"
./lse_test; echo "  exit=$? (132 = SIGILL)"

sec "3-B. 원본, 트랩만 (LSE_EMU=1)"
LSE_EMU=1 LSE_EMU_STATS=1 LD_PRELOAD=./liblse_emu_orig.so ./lse_test; echo "  exit=$?"

sec "3-C. 원본, 패치 모드 (LSE_EMU_PATCH=1)"
LSE_EMU=1 LSE_EMU_PATCH=1 LSE_EMU_STATS=1 LD_PRELOAD=./liblse_emu_orig.so ./lse_test; echo "  exit=$?"

sec "3-D. 수정본, 패치 모드"
s=$(date +%s%N)
LSE_EMU=1 LSE_EMU_PATCH=1 LSE_EMU_STATS=1 LD_PRELOAD=./liblse_emu.so ./lse_test; echo "  exit=$?, $(( ($(date +%s%N) - s) / 1000000 )) ms"

sec "4. 참고: 같은 시험을 ARMv8.0 (LL/SC) 로 빌드했을 때 속도"
gcc -O2 -march=armv8-a -mno-outline-atomics -pthread -o lse_test_v80 lse_test.c 2>/dev/null
s=$(date +%s%N); ./lse_test_v80 >/dev/null 2>&1; echo "  (v8.0 빌드는 LDSMAXAL 인라인 asm 때문에 SIGILL 날 수 있음: exit=$?) $(( ($(date +%s%N) - s) / 1000000 )) ms"
