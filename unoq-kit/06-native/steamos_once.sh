#!/bin/sh
# SteamOS 를 "한 번만" 부팅 (sudo). 이 보드는 EFI 변수 쓰기가 막혀 systemctl --boot-loader-entry 가 안 됨.
# 그래서 loader.conf 기본값을 잠시 SteamOS 로 바꾸고, SteamOS 용 initramfs 가 부팅 초기(루트 마운트 전)에
# 백업으로 Debian 기본값을 되돌린다 -> 다음 부팅·전원 재투입은 Debian.
#   sudo sh steamos_once.sh          준비 후 10초 뒤 재부팅
#   sudo sh steamos_once.sh cancel   재부팅 전에 취소 (기본값을 Debian 으로 복원)
set -eu
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
ESP=/boot/efi
L=$ESP/loader/loader.conf
B=$L.unoq-debian
KIT=/home/arduino/unoq-steam/native-kit

if [ "${1:-}" = cancel ]; then
  if [ -f "$B" ]; then cp "$B" "$L"; rm -f "$B"; fi
  sync; echo "취소함. 현재 loader.conf:"; cat "$L"; exit 0
fi
[ -f "$ESP/loader/entries/unoq-steamos.conf" ] || { echo "시험용 부팅 항목 없음 (native_prepare.sh 먼저)"; exit 2; }
grep -q '^default ' "$L" || { echo "loader.conf 에 default 줄이 없음 - 중단"; exit 2; }

echo "== 최신 SteamOS initramfs 를 ESP 에 반영 (한 번만 부팅 복원 기능 포함)"
install -m 644 "$KIT/out/initrd-steamos.img" "$ESP/unoq-steamos/initrd-steamos.img"
cmp "$KIT/out/initrd-steamos.img" "$ESP/unoq-steamos/initrd-steamos.img" && echo "  복사 확인"

echo "== loader.conf 백업 후 이번 한 번만 SteamOS 기본"
[ -f "$B" ] || cp "$L" "$B"
grep -v '^default ' "$B" > "$L.new"
echo "default unoq-steamos.conf" >> "$L.new"
mv -f "$L.new" "$L"
sync
echo "--- 지금 loader.conf"; cat "$L"
echo "--- 백업 (부팅 초기에 이것으로 되돌림)"; cat "$B"
echo
echo "10초 뒤 재부팅합니다. 취소하려면 Ctrl+C 를 누른 뒤:  sudo sh $0 cancel"
sleep 10
systemctl reboot
