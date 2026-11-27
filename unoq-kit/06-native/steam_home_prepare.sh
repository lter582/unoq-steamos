#!/bin/sh
umask 022
# Debian, 일반 사용자 (sudo 없음): SteamOS 의 /home 이 될 폴더와 Steam 클라이언트 준비
#   sh ~/unoq-steam/native-kit/steam_home_prepare.sh
# 전제: SteamOS 이미지가 /mnt/steamos 에 마운트돼 있음 (sudo mount -o loop,ro,noatime ~/unoq-steam/steamos/rootfs.img /mnt/steamos)
# 직접 부팅 때 initramfs 가 ~/unoq-steam/steamos/state/home 을 SteamOS 의 /home 으로 연결하므로, 그 안에
#   steamos 사용자 홈 + Steam 클라이언트 + RUNSTEAM_unoq.sh 가 있어야 함.
# (컨테이너 방식의 Steam 설치 스크립트에 있던 단계. 명령은 같음)
set -u
S=$HOME/unoq-steam/steamos; H=$S/state/home/steamos; SR=$H/.local/share/Steam
mountpoint -q /mnt/steamos || { echo "오류: /mnt/steamos 미마운트 (sudo mount -o loop,ro,noatime $S/rootfs.img /mnt/steamos)"; exit 2; }
command -v zstd >/dev/null 2>&1 || { echo "오류: zstd 없음 (sudo apt install zstd)"; exit 2; }
mkdir -p "$H"

echo "== 1. Steam 클라이언트 풀기"
# 완료 표시 파일로 판단: 풀다가 끊기면 표시가 없으니 다시 풀어 덮어씀 (중간 상태를 완료로 오인하지 않음)
if [ ! -f "$SR/.unoq_extract_ok" ]; then
  mkdir -p "$SR"
  zstd -dc /mnt/steamos/usr/lib/steam/steam.tar.zst | tar -x -C "$SR" || { echo "오류: Steam 풀기 실패"; exit 1; }
  sync; touch "$SR/.unoq_extract_ok"; sync
fi
du -sh "$SR"; ls -l "$SR/steamrtarm64/steam"

echo "== 2. RUNSTEAM_unoq.sh (Steam Frame 전용 -deckard / -vrgamepadui 인자 제거)"
sed -e '/^[[:space:]]*-deckard[[:space:]]*$/d' -e '/^[[:space:]]*-vrgamepadui[[:space:]]*$/d' \
    /mnt/steamos/usr/share/deckard/RUNSTEAM.sh > "$SR/RUNSTEAM_unoq.sh"
chmod +x "$SR/RUNSTEAM_unoq.sh"
diff /mnt/steamos/usr/share/deckard/RUNSTEAM.sh "$SR/RUNSTEAM_unoq.sh" || true
echo "끝. 다음: sudo sh $HOME/unoq-steam/native-kit/native_prepare.sh"
