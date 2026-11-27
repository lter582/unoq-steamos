#!/usr/bin/bash
# UNO Q: gamescope + Steam 게임 모드 (native SteamOS)
#   UNOQ_BACKEND=sdl (기본): Xorg :0 창 안에서 실행. 원격 화면(noVNC) 가능. Xorg 표시 경로가 느림(평균 ~20fps)
#   UNOQ_BACKEND=drm       : Xorg 없이 gamescope 가 모니터를 직접 구동 (native_mode.sh game 으로 전환, sudo)
#   UNOQ_BACKEND=headless  : 화면 출력 없음 (시험용; 측정상 평균 27fps)
#   UNOQ_REFRESH : gamescope 갱신 주기 (sdl 기본 30, drm 은 60 권장. 게임 30fps 고정은 DXVK maxFrameRate)
#   UNOQ_FILTER  : 업스케일 필터 (기본 "-F sgsr -S fit")
#   UNOQ_GS_EXTRA: gamescope 추가 인자 (drm 예: "-O DP-1 --generate-drm-mode cvt")
#   UNOQ_MANGOAPP=1 이면 mangoapp 오버레이
# sdl: 모니터 없는 Xorg 는 가짜 vblank 가 1Hz -> gamescope 출력만 mailbox (자식에게는 상속 안 함)
echo "[session] $(date) start backend=${UNOQ_BACKEND:-sdl} DISPLAY=${DISPLAY:-}"
EXTRA=""
[ "${UNOQ_MANGOAPP:-0}" = 1 ] && EXTRA="--mangoapp"
BACKEND=${UNOQ_BACKEND:-sdl}
if [ "$BACKEND" = sdl ]; then
  set -- env MESA_VK_WSI_PRESENT_MODE=mailbox gamescope --backend sdl -f
else
  set -- gamescope --backend "$BACKEND"
fi
exec dbus-run-session -- "$@" -W 1280 -H 720 -w 1280 -h 720 -r ${UNOQ_REFRESH:-30} \
  ${UNOQ_FILTER--F sgsr -S fit} --rt $EXTRA ${UNOQ_GS_EXTRA:-} -e -- \
  env -u MESA_VK_WSI_PRESENT_MODE /home/steamos/unoq-launch-steam.sh
