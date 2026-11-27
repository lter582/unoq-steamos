#!/bin/sh
# native SteamOS 에서 sudo 로 실행: 원격 화면(x11vnc) 가볍게 + (선택) 성능 모드
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_tune.sh          x11vnc 조정만
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_tune.sh perf     + CPU/GPU 성능 모드(on, 재부팅하면 해제)
set -u
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }

echo "== 1. x11vnc: 바뀐 부분만 읽기(XDAMAGE), 폴링 33ms(최대 약 30fps), 다중 코어 인코딩"
F=/etc/systemd/system/unoq-x11vnc.service
cp -p "$F" "$F.bak"
sed -i 's#^ExecStart=.*#ExecStart=/usr/bin/x11vnc -display :0 -auth /run/unoq-x/xauth -localhost -rfbport 5900 -forever -shared -repeat -nopw -wait 33 -defer 33 -threads -o /tmp/x11vnc.log#' "$F"
grep '^ExecStart' "$F" | sed 's/^/  /'
systemctl daemon-reload
systemctl restart unoq-x11vnc.service
sleep 4
echo "  x11vnc: $(systemctl is-active unoq-x11vnc)"

if [ "${1:-}" = perf ]; then
  echo "== 2. 성능 모드 (CPU 최대 클럭 고정, GPU 최소=최대) - 재부팅하면 해제"
  sh /mnt/homepart/unoq-steam/setup/unoq_perf.sh on 2>&1 | sed -n '1,12p' | sed 's/^/  /'
fi
sync
echo "끝. 되돌리기: sudo cp $F.bak $F && sudo systemctl daemon-reload && sudo systemctl restart unoq-x11vnc"
