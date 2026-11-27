#!/bin/sh
# 모니터를 꽂거나 빼면(3초마다 확인) unoq-display.sh 를 다시 실행
prev=""
while :; do
  s=$(cat /sys/class/drm/card0-DP-1/status 2>/dev/null)
  if [ "$s" != "$prev" ]; then
    /usr/bin/xrandr >/dev/null 2>&1 && { "$HOME/unoq-display.sh"; prev=$s; }
  fi
  sleep 3
done
