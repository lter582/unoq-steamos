#!/bin/sh
# 모니터(DP-1)가 연결돼 있으면 1280x720 으로 출력을 켜고, 없으면 끄고 가상 화면 1280x720 (VNC 용)
# dock 을 거치면 모니터 정보(EDID)가 안 읽혀 기본 모드만 보이므로 720p(CEA) 모드를 직접 추가
export DISPLAY=${DISPLAY:-:0} XAUTHORITY=${XAUTHORITY:-$HOME/.Xauthority}
O=DP-1; M=1280x720_60
if [ "$(cat /sys/class/drm/card0-$O/status 2>/dev/null)" = connected ]; then
  if ! xrandr 2>/dev/null | grep -q " $M "; then
    xrandr --newmode "$M" 74.25 1280 1390 1430 1650 720 725 730 750 +hsync +vsync 2>/dev/null
    xrandr --addmode $O $M 2>/dev/null
  fi
  xrandr --output $O --mode $M --pos 0x0 && echo "monitor on: $O $M"
else
  xrandr --output $O --off 2>/dev/null
  xrandr --fb 1280x720 && echo "no monitor: virtual 1280x720"
fi
