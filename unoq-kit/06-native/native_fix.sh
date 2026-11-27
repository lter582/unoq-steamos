#!/bin/sh
# native SteamOS 안에서 sudo 로 실행 (Debian 에는 영향 없음, 결과는 native/upper 에 남아 다음 SteamOS 부팅에도 유지)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_fix.sh [시간대, 기본 Asia/Seoul]   예) ... native_fix.sh Europe/Berlin
# 1) 이 보드에 맞지 않는 SteamOS 유닛 끄기  2) 시간대  3) USB(adb) 살리기
set -u
umask 022
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }

echo "== 1. 이 보드에 맞지 않는 SteamOS 유닛 끄기"
# etc.mount: Frame 의 /etc overlay (여기선 루트 overlay 가 이미 쓰기 가능)
# systemd-repart: SteamOS 파티션 늘리기 (이 보드엔 SteamOS 파티션이 없음)
# adbd*/usb-gadget*: Frame 커널 전용 ffs 'ready' 파일을 무한 대기 -> 부팅이 starting 에 멈춤
for u in adbd-post.service adbd.service adbd-pre.service usb-gadget.service usb-gadget-init.service \
         'dev-usb\x2dffs-adb.mount' etc.mount systemd-repart.service; do
  systemctl stop "$u" 2>/dev/null
  systemctl mask "$u" >/dev/null 2>&1 && echo "  mask: $u"
done

TZN=${1:-Asia/Seoul}
echo "== 2. 시간대 $TZN"
if [ -f "/usr/share/zoneinfo/$TZN" ]; then ln -sf "../usr/share/zoneinfo/$TZN" /etc/localtime; else echo "  없는 시간대: $TZN (바꾸지 않음)"; fi
echo "  $(date)"

echo "== 3. USB(adb): Debian 가젯 스크립트 + SteamOS adbd (셸은 steamos 사용자, adb root 금지)"
install -d /usr/local/bin
cat > /usr/local/bin/unoq-adb-gadget <<'EOF'
#!/bin/sh
# 남아 있는 g1 가젯을 지운 뒤 Debian 의 adbd-usb-gadget 으로 다시 만든다
G=/sys/kernel/config/usb_gadget/g1
S=/mnt/debian/usr/lib/android-sdk/platform-tools/adbd-usb-gadget
case "$1" in
  setup)
    if [ -d "$G" ]; then
      echo "" > "$G/UDC" 2>/dev/null
      for l in "$G"/configs/*/*; do [ -L "$l" ] && rm -f "$l"; done
      mountpoint -q /dev/usb-ffs/adb && umount /dev/usb-ffs/adb
      for d in "$G"/configs/*/strings/*; do [ -d "$d" ] && rmdir "$d"; done
      for d in "$G"/configs/*; do [ -d "$d" ] && rmdir "$d"; done
      for d in "$G"/functions/*; do [ -d "$d" ] && rmdir "$d"; done
      for d in "$G"/strings/*; do [ -d "$d" ] && rmdir "$d"; done
      rmdir "$G" 2>/dev/null
    fi
    mountpoint -q /dev/usb-ffs/adb && umount /dev/usb-ffs/adb
    exec /bin/sh "$S" setup ;;
  activate|reset) exec /bin/sh "$S" "$1" ;;
  *) echo "사용법: $0 setup|activate|reset"; exit 1 ;;
esac
EOF
chmod 755 /usr/local/bin/unoq-adb-gadget
cat > /etc/systemd/system/unoq-adbd.service <<'EOF'
[Unit]
Description=ADB over USB (UNO Q: Debian gadget script + SteamOS adbd)
Wants=sys-kernel-config.mount
After=sys-kernel-config.mount local-fs.target
[Service]
Type=notify
Environment=ADB_USER=steamos
Environment=ADB_ALLOW_ROOT=false
ExecStartPre=/usr/local/bin/unoq-adb-gadget setup
ExecStart=/usr/lib/android-sdk/platform-tools/adbd
ExecStartPost=/usr/local/bin/unoq-adb-gadget activate
ExecStopPost=-/usr/local/bin/unoq-adb-gadget reset
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable unoq-adbd.service >/dev/null 2>&1 && echo "  unoq-adbd 켬 (부팅 때 자동)"
systemctl restart unoq-adbd.service
sleep 3
systemctl --no-pager --lines=0 status unoq-adbd.service | sed -n '1,4p'
echo "  USB 장치 상태: $(cat /sys/class/udc/*/state 2>/dev/null)"
sync
echo "== 시스템 상태: $(systemctl is-system-running 2>&1)"
systemctl --failed --no-legend 2>/dev/null | head -5
