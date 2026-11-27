#!/bin/sh
# 모듈 로드 후 확인 (sudo 없음, 읽기 전용 + ntsync 기능 시험)
KO=$HOME/unoq-steam/kmod
echo "--- lsmod"; lsmod | grep -E '^(ntsync|binfmt_misc) ' || echo "(로드 안 됨)"
echo "--- /dev/ntsync"; ls -l /dev/ntsync 2>&1
echo "--- binfmt_misc"; mount | grep binfmt_misc || echo "(마운트 안 됨)"
ls /proc/sys/fs/binfmt_misc 2>&1
printf 'status: '; cat /proc/sys/fs/binfmt_misc/status 2>&1
echo "--- taint: $(cat /proc/sys/kernel/tainted) (4096=외부 모듈 O 플래그만이면 정상)"
echo "--- 커널 로그 (최근 15분)"
journalctl -k --since "-15 min" --no-pager 2>/dev/null | grep -iE 'ntsync|binfmt|taint|oops|BUG:|WARNING:|Call trace' | tail -15 || true
echo "--- ntsync 기능 시험"
[ -x "$KO/test/ntsync_test" ] && "$KO/test/ntsync_test" || echo "(시험 프로그램 없음)"
