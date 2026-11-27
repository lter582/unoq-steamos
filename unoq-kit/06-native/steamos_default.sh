#!/bin/sh
# SteamOS 를 기본 부팅으로 (sudo, native SteamOS 안에서 실행)
#   sudo sh steamos_default.sh            기본 = SteamOS (+ 연속 3번 부팅 실패 시 자동으로 Debian)
#   sudo sh steamos_default.sh debian     기본을 Debian 으로 되돌림 (Debian 에서도 실행 가능)
#   sudo sh steamos_default.sh status     현재 상태
# 원리: loader.conf 의 default 줄을 빼고 정렬 순서(sort-key)로 SteamOS 를 첫 번째로.
#       항목 파일 이름의 +3 은 systemd-boot 의 부팅 카운터. 부팅할 때마다 1씩 줄고, 0 이 되면 "나쁨"으로
#       목록 맨 뒤로 가서 Debian 이 켜진다. SteamOS 가 정상 부팅하면 unoq-boot-ok 가 다시 3 으로 채운다.
set -eu
umask 022
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
ESPUUID=9F56-533D
MODE=${1:-steamos}

# ESP 위치 (Debian: /boot/efi, SteamOS: /efi 또는 임시 마운트)
TMPM=""
if [ -d /boot/efi/loader ]; then ESP=/boot/efi
elif [ -d /efi/loader ]; then ESP=/efi
else TMPM=/run/unoq-esp; mkdir -p $TMPM; mount -t vfat UUID=$ESPUUID $TMPM; ESP=$TMPM; fi
cleanup() { sync; [ -n "$TMPM" ] && umount "$TMPM" 2>/dev/null || true; }
trap cleanup EXIT
E=$ESP/loader/entries
L=$ESP/loader/loader.conf
CUR=$(ls "$E"/unoq-steamos*.conf 2>/dev/null | head -1)
[ -n "$CUR" ] || { echo "SteamOS 부팅 항목이 없음"; exit 2; }

case "$MODE" in
  steamos)
    [ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "기본으로 바꾸기는 native SteamOS 안에서 실행하세요 (정상 판정 서비스 설치 때문)"; exit 2; }
    echo "== 1. 부팅 설정: default 줄 끄기 (정렬 순서로 결정), 원본 백업"
    [ -f "$L.before-steamos-default" ] || cp "$L" "$L.before-steamos-default"
    rm -f "$L.unoq-debian"
    sed -i 's/^default /#default /' "$L"
    echo "== 2. SteamOS 항목: 첫 순서 + 부팅 카운터 3"
    NEW=$E/unoq-steamos+3.conf
    [ "$CUR" = "$NEW" ] || mv "$CUR" "$NEW"
    sed -i 's/^sort-key .*/sort-key   aa-unoq-steamos/' "$NEW"
    echo "== 3. 정상 부팅 판정 서비스 (SteamOS 안)"
    grep -q "UUID=$ESPUUID" /etc/fstab || echo "UUID=$ESPUUID  /efi  vfat  defaults,nofail,umask=0077,x-systemd.automount,x-systemd.idle-timeout=30s  0 2" >> /etc/fstab
    mkdir -p /efi
    cat > /usr/local/bin/unoq-boot-ok <<'EOF'
#!/bin/sh
# 부팅 90초 뒤 핵심 서비스가 모두 살아 있으면 SteamOS 부팅 카운터를 3 으로 다시 채움
sleep 90
for u in sshd unoq-adbd unoq-xorg; do
  systemctl is-active --quiet "$u" || { echo "정상 아님: $u -> 카운터 그대로"; exit 1; }
done
E=/efi/loader/entries
T=""
if [ ! -d "$E" ]; then
  T=/run/unoq-esp; mkdir -p "$T"
  mount -t vfat -o umask=0077 UUID=9F56-533D "$T" || { echo "ESP 마운트 실패"; exit 1; }
  E=$T/loader/entries
fi
CUR=$(ls "$E"/unoq-steamos+*.conf 2>/dev/null | head -1)
if [ -z "$CUR" ]; then echo "카운터 없는 항목 (기본 부팅 아님) -> 할 일 없음"
elif [ "$CUR" != "$E/unoq-steamos+3.conf" ]; then mv "$CUR" "$E/unoq-steamos+3.conf"; sync; echo "카운터 3 으로 복구 ($(basename "$CUR") -> unoq-steamos+3.conf)"
else echo "카운터 이미 3"; fi
[ -n "$T" ] && umount "$T"
exit 0
EOF
    chmod 755 /usr/local/bin/unoq-boot-ok
    cat > /etc/systemd/system/unoq-boot-ok.service <<'EOF'
[Unit]
Description=Mark this SteamOS boot as good (reset boot counter, UNO Q)
After=multi-user.target sshd.service unoq-adbd.service unoq-xorg.service
[Service]
Type=oneshot
ExecStart=/usr/local/bin/unoq-boot-ok
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable unoq-boot-ok.service 2>&1 | tail -1
    ;;
  debian)
    echo "== 기본을 Debian 으로"
    if [ -f "$L.before-steamos-default" ]; then cp "$L.before-steamos-default" "$L"; else sed -i 's/^#default /default /' "$L"; fi
    NEW=$E/unoq-steamos.conf
    [ "$CUR" = "$NEW" ] || mv "$CUR" "$NEW"
    sed -i 's/^sort-key .*/sort-key   zz-unoq-steamos/' "$NEW"
    ;;
  status) ;;
  *) echo "사용법: sudo sh $0 [steamos|debian|status]"; exit 1 ;;
esac
sync
echo "--- loader.conf"; grep -v '^#' "$L" | grep -v '^$' || echo "(default 없음 -> 정렬 순서로 선택)"
echo "--- 부팅 항목 (위에서부터 우선)"; ls "$E"
grep -H '^sort-key' "$E"/*.conf
