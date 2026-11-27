#!/bin/sh
# native SteamOS 에서 sudo 로 실행: 최고 성능 모드(on-max)를 지금 적용 + 부팅 때마다 자동
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_max.sh
# on-max = on(CPU 2016MHz 고정, GPU 최대, zram 추가, IO) + CPU 깊은 절전(cpu-sleep-0) 끄기
# 추가: THP(투명 대용량 페이지)를 madvise 로 -> 메모리 압축 때문에 생기는 순간 끊김 감소
# 되돌리기: sudo sed -i 's#unoq_perf.sh on-max#unoq_perf.sh on#' /etc/systemd/system/unoq-perf.service && sudo systemctl daemon-reload
set -u
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }
P=/mnt/homepart/unoq-steam/setup/unoq_perf.sh
U=/etc/systemd/system/unoq-perf.service

echo "== 1. 지금 적용: on-max"
sh "$P" on-max 2>&1 | sed -n '1,6p' | sed 's/^/  /'
echo "== 2. THP madvise"
echo madvise > /sys/kernel/mm/transparent_hugepage/enabled
echo "  THP: $(cat /sys/kernel/mm/transparent_hugepage/enabled)"
echo "== 3. 부팅 때마다 on-max + THP madvise"
cp -p "$U" "$U.bak"
sed -i 's#unoq_perf.sh on$#unoq_perf.sh on-max#' "$U"
grep -q transparent_hugepage "$U" || sed -i '/^ExecStart=/a ExecStartPost=/bin/sh -c "echo madvise > /sys/kernel/mm/transparent_hugepage/enabled"' "$U"
systemctl daemon-reload
grep '^Exec' "$U" | sed 's/^/  /'
echo "== 확인"
sh "$P" status 2>/dev/null | sed -n '1,4p' | sed 's/^/  /'
sync
