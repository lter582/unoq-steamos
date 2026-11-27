#!/bin/sh
# native SteamOS 에서 sudo 로 실행: 성능 모드를 SteamOS 로 켤 때마다 자동 적용
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_persist.sh
# 끄기: sudo systemctl disable --now unoq-perf
set -u
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }

cat > /etc/systemd/system/unoq-perf.service <<'EOF'
[Unit]
Description=UNO Q performance mode at boot (CPU/GPU max clock, zram, I/O)
After=local-fs.target
ConditionPathExists=/mnt/homepart/unoq-steam/setup/unoq_perf.sh
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh /mnt/homepart/unoq-steam/setup/unoq_perf.sh on
ExecStop=/bin/sh /mnt/homepart/unoq-steam/setup/unoq_perf.sh off
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable unoq-perf.service 2>&1 | tail -1
echo "부팅 시 자동: $(systemctl is-enabled unoq-perf)"
echo "지금 성능 모드: $(cat /run/unoq-perf/mode 2>/dev/null || echo 꺼짐) (이미 켜져 있으면 다음 부팅부터 서비스가 켬)"
sync
