#!/bin/sh
# SteamOS 직접 부팅용 initramfs 를 "따로" 만든다 (sudo 없이 시도).
# Debian 의 /etc/initramfs-tools 와 /boot 의 기본 initramfs 는 전혀 바꾸지 않는다 (-d 로 별도 설정 폴더 사용).
set -e
umask 022
KIT=$HOME/unoq-steam/native-kit
C=$KIT/initramfs-conf
OUT=$KIT/out
KV=$(uname -r)
export PATH=/usr/sbin:/sbin:$PATH
rm -rf "$C"; mkdir -p "$C" "$OUT"
cp -a /etc/initramfs-tools/. "$C/"
mkdir -p "$C/hooks" "$C/scripts/local-bottom" "$C/scripts/local-premount"
install -m 755 "$KIT/initramfs/hooks/unoq-steamos" "$C/hooks/unoq-steamos"
install -m 755 "$KIT/initramfs/scripts/local-bottom/unoq-steamos" "$C/scripts/local-bottom/unoq-steamos"
install -m 755 "$KIT/initramfs/scripts/local-premount/unoq-oneshot" "$C/scripts/local-premount/unoq-oneshot"
printf 'btrfs\noverlay\n' >> "$C/modules"
echo "--- mkinitramfs ($KV)"
mkinitramfs -d "$C" -o "$OUT/initrd-steamos.img.new" "$KV"
mv -f "$OUT/initrd-steamos.img.new" "$OUT/initrd-steamos.img"
ls -l "$OUT/initrd-steamos.img" "/boot/initrd.img-$KV"
echo "--- 들어갔는지 확인"
lsinitramfs "$OUT/initrd-steamos.img" | grep -E "scripts/local-bottom/unoq-steamos|scripts/local-premount/unoq-oneshot|/btrfs\.ko|/overlay\.ko|losetup|/busybox$|/zstd" | sort
sha256sum "$OUT/initrd-steamos.img"
