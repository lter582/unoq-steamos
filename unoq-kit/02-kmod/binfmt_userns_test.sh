#!/bin/sh
# 비특권 사용자 네임스페이스에서 binfmt_misc 마운트가 거부되는지 확인 (sudo 없음)
D=$(mktemp -d /tmp/bmtest.XXXXXX)
unshare -r -m sh -c "mount -t binfmt_misc binfmt_misc '$D' 2>&1; echo \"mount 종료 코드=\$?\"; mountpoint -q '$D' && echo '마운트됨(문제)' || echo '마운트 안 됨(정상)'"
rmdir "$D"
echo "--- 호스트 binfmt_misc 상태 그대로인지"
cat /proc/sys/fs/binfmt_misc/status
ls /proc/sys/fs/binfmt_misc
journalctl -k --since "-2 min" --no-pager 2>/dev/null | grep -iE 'binfmt|WARNING|BUG' | tail -5 || true
