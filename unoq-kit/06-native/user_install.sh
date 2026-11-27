#!/bin/sh
# native SteamOS, steamos 사용자로 실행 (sudo 없음): user/ 폴더의 세션 스크립트와 사용자 서비스 설치
#   sh /mnt/homepart/unoq-steam/native-kit/user_install.sh
# native_display.sh(sudo) 다음, native_mode.sh(sudo) 앞에 실행. 내용이 다른 기존 파일은 .bak 로 남김
#   ~/unoq-session-desktop.sh   gamescope + Steam 게임 모드 (백엔드, 갱신 빈도, 필터는 변수로)
#   ~/unoq-launch-steam.sh      steam.service 환경을 이 보드에 맞게 옮김
#   ~/unoq-display.sh, ~/unoq-display-watch.sh   모니터 연결에 따라 출력 켜고 끄기 (desktop 모드)
#   ~/unoq-vibrance0.sh         Steam 의 Color Vibrance 를 0 으로 유지 (색이 진해지는 문제)
#   ~/.config/systemd/user/     unoq-steam, unoq-display-watch, unoq-vibrance0 서비스
#   unoq-steam.service.d/unoq-nomango.conf   성능 오버레이(mangoapp) 끔
set -u
umask 022
[ "$(id -u)" != 0 ] || { echo "sudo 없이 steamos 사용자로 실행하세요"; exit 1; }
KIT=$(cd "$(dirname "$0")" && pwd)
U=$HOME/.config/systemd/user
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
[ -d "$KIT/user/systemd" ] || { echo "오류: $KIT/user 없음"; exit 2; }
mkdir -p "$U/unoq-steam.service.d"
put() { if [ -f "$2" ] && ! cmp -s "$1" "$2"; then cp -p "$2" "$2.bak"; fi; cp "$1" "$2"; }
echo "== 1. 세션 스크립트"
for f in unoq-session-desktop.sh unoq-launch-steam.sh unoq-display.sh unoq-display-watch.sh unoq-vibrance0.sh; do
  put "$KIT/user/$f" "$HOME/$f" && chmod 755 "$HOME/$f" && echo "  $HOME/$f"
done
echo "== 2. 사용자 서비스"
for f in unoq-steam.service unoq-display-watch.service unoq-vibrance0.service; do
  put "$KIT/user/systemd/$f" "$U/$f" && echo "  $U/$f"
done
printf '[Service]\n# UNO Q: no mangoapp overlay (saves GPU composition)\nEnvironment=UNOQ_MANGOAPP=0\n' > "$U/unoq-steam.service.d/unoq-nomango.conf"
echo "  $U/unoq-steam.service.d/unoq-nomango.conf"
echo "== 3. 켜기"
systemctl --user daemon-reload
systemctl --user enable unoq-steam.service unoq-display-watch.service unoq-vibrance0.service 2>&1 | sed 's/^/  /'
echo "끝. 지금 시작: systemctl --user start unoq-steam   (다음 단계: sudo sh $KIT/native_mode.sh boot-game)"
