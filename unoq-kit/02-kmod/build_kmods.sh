#!/bin/sh
# binfmt_misc(패치) / ntsync 외부 모듈 빌드 (sudo 없음)
set -e
sec() { echo; echo "===== $1 ===== $(date +%T)"; }
. "$HOME/unoq-steam/tools/toolchain.env"
export PATH="$PATH:/usr/sbin:/sbin"
K=$HOME/unoq-steam/kernel
SRC=$K/linux-qcom-0dd6551ae96b78024086e72339fefbef6fcc604b
KO=$HOME/unoq-steam/kmod
KREL=$(uname -r)
LV=-g0dd6551ae96b
MK="make -C $SRC CC=gcc HOSTCC=gcc LOCALVERSION=$LV"

sec "1. 설정 (/boot/config 그대로)"
cd "$SRC"
if [ ! -f .unoq_prepared ]; then
  cp "/boot/config-$KREL" .config
  $MK -s olddefconfig
  grep -v '^#' "/boot/config-$KREL" | grep -v '^$' | sort > /tmp/unoq_cfg_a
  grep -v '^#' .config | grep -v '^$' | sort > /tmp/unoq_cfg_b
  echo "olddefconfig 전후 차이 (없어야 정상):"
  diff /tmp/unoq_cfg_a /tmp/unoq_cfg_b || true
  rm -f /tmp/unoq_cfg_a /tmp/unoq_cfg_b

  sec "2. modules_prepare"
  $MK -j4 modules_prepare 2>&1 | tail -5
  touch .unoq_prepared
fi
echo "kernel.release: $(cat include/config/kernel.release)"
grep UTS_RELEASE include/generated/utsrelease.h
[ "$(cat include/config/kernel.release)" = "$KREL" ] || { echo "릴리스 문자열 불일치"; exit 1; }

sec "3. 소스 준비"
mkdir -p "$KO/ntsync" "$KO/binfmt_misc"
cp drivers/misc/ntsync.c "$KO/ntsync/ntsync.c"
printf 'obj-m := ntsync.o\n' > "$KO/ntsync/Kbuild"
cp fs/binfmt_misc.c "$KO/binfmt_misc/binfmt_misc.orig.c"
python3 "$KO/patch_binfmt.py" "$KO/binfmt_misc/binfmt_misc.orig.c" "$KO/binfmt_misc/binfmt_misc.c"
printf 'obj-m := binfmt_misc.o\nccflags-y := -I$(srctree)/fs\n' > "$KO/binfmt_misc/Kbuild"
diff -u "$KO/binfmt_misc/binfmt_misc.orig.c" "$KO/binfmt_misc/binfmt_misc.c" > "$KO/binfmt_misc/unoq.patch" || true
echo "패치 줄 수: $(wc -l < "$KO/binfmt_misc/unoq.patch")"

sec "4. 빌드"
for m in ntsync binfmt_misc; do
  $MK M="$KO/$m" KBUILD_MODPOST_WARN=1 modules 2>&1 | grep -vE '^\s*$' | tail -8
done

sec "5. 검증"
RUN_VM=$(modinfo -F vermagic msm)
echo "실행 중 커널 vermagic: $RUN_VM"
for m in ntsync binfmt_misc; do
  f="$KO/$m/$m.ko"
  ls -l "$f"
  vm=$(modinfo -F vermagic "$f")
  [ "$vm" = "$RUN_VM" ] && echo "  vermagic 일치: $vm" || echo "  vermagic 불일치!: $vm"
  miss=0; total=0
  for s in $(nm -u "$f" | awk '{print $2}'); do
    total=$((total+1))
    grep -qE " __ksymtab_${s}\$" /proc/kallsyms || { echo "  export 없음: $s"; miss=$((miss+1)); }
  done
  echo "  필요 심볼 ${total}개 중 export 없음 ${miss}개"
  modinfo "$f" | grep -E '^(description|license|alias|depends):'
done
sha256sum "$KO"/*/*.ko
echo "[build done] $(date +%T)"
