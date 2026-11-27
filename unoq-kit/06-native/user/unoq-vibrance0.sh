#!/bin/sh
# UNO Q: Steam 의 Color Vibrance(= gamescope SDR gamut wideness) 를 0 으로 유지
# Steam 은 시작할 때 GAMESCOPE_COLOR_SDR_GAMUT_WIDENESS 를 0.5 로 씀 -> gamescope 가 GPU 합성할 때만 색역을 넓혀 색이 진해짐
# (DRM 모드: 마우스 커서가 보일 때만 색이 바뀜 / SDL 모드: 항상). 이 기기의 Steam 설정 화면에는 슬라이더가 없음.
# gamescope 의 Xwayland 디스플레이는 Steam 프로세스 환경에서 찾음 (DRM 모드 :0, SDL 모드 :1)
A=GAMESCOPE_COLOR_SDR_GAMUT_WIDENESS
while :; do
  S=$(pgrep -u "$(id -u)" -f 'steamrtarm64/steam ' | head -1)
  D=$([ -n "$S" ] && tr '\0' '\n' < "/proc/$S/environ" 2>/dev/null | sed -n 's/^DISPLAY=//p')
  if [ -n "$D" ] && DISPLAY=$D xprop -root >/dev/null 2>&1; then
    # -spy: 지금 값과 이후 바뀔 때마다 한 줄씩 출력. gamescope 가 끝나면 xprop 도 끝남 -> 다시 찾음
    DISPLAY=$D xprop -root -spy $A 2>/dev/null | while IFS= read -r l; do
      case "$l" in
        *"= 0") ;;
        *) DISPLAY=$D xprop -root -f $A 32c -set $A 0 && echo "$(date +%T) $D: $l -> 0" ;;
      esac
    done
  fi
  sleep 5
done
