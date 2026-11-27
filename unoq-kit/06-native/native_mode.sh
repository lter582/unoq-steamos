#!/bin/sh
# native SteamOS: 표시 모드 전환 (sudo 필요 - Xorg 시스템 서비스와 부팅 설정을 다루기 때문)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_mode.sh game          지금 바로 game 모드 (Xorg 끄고 gamescope 가 모니터 직접 구동, DRM)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_mode.sh desktop       지금 바로 desktop 모드 (Xorg + noVNC 원격 화면 + gamescope 창)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_mode.sh boot-game     부팅 기본 = game (모니터가 없으면 자동으로 desktop)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_mode.sh boot-desktop  부팅 기본 = desktop (원래대로)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_mode.sh status
# game 모드에서 화면이 안 나오면 SSH 로 desktop (또는 boot-desktop) 을 실행해 되돌리면 됨.
# boot-game 은 부팅 성공 확인(unoq-boot-ok)을 "Xorg 또는 gamescope 가 떠 있으면 정상" 으로 바꿈.
#   (바꾸지 않으면 Xorg 가 없는 부팅을 실패로 보고 3회 후 Debian 으로 복귀하기 때문). 원본은 .bak 로 남김.
set -u
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0 ${1:-status}"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }
U=steamos; UID_=$(id -u $U)
UD=/home/$U/.config/systemd/user/unoq-steam.service.d
DROP=$UD/unoq-drm.conf
WD=/home/$U/.config/systemd/user/unoq-display-watch.service.d
FLAG=/run/unoq/drm-mode
SYS="unoq-novnc unoq-x11vnc unoq-xorg"
KIT=$(cd "$(dirname "$0")" && pwd)
EB=$KIT/tools/edid-1280x720.bin
EBS=/usr/local/share/unoq/edid-1280x720.bin
uctl() { runuser -u $U -- env XDG_RUNTIME_DIR=/run/user/$UID_ DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$UID_/bus systemctl --user "$@"; }

# game 모드 gamescope 설정 (사용자 unoq-steam 의 drop-in). 부팅 스크립트도 같은 내용을 씀
drop_content() {
  cat <<'EOF'
[Service]
# UNO Q game mode: gamescope DRM backend (no Xorg). Reverse: native_mode.sh desktop
ExecStartPre=
UnsetEnvironment=DISPLAY XAUTHORITY
Environment=UNOQ_BACKEND=drm
Environment=UNOQ_REFRESH=60
Environment=UNOQ_FILTER=
Environment=LIBSEAT_BACKEND=noop
Environment="UNOQ_GS_EXTRA=-O DP-1 -C 1500"
EOF
}
# game 모드에서는 Xorg 용 모니터 감시(unoq-display-watch) 를 띄우지 않음
watch_dropin() {
  mkdir -p "$WD"
  printf '[Unit]\n# UNO Q: not needed in game (DRM) mode\nConditionPathExists=!%s\n' "$FLAG" > "$WD/unoq-drm.conf"
  chown -R $U: "$WD"
}

# 독 너머 모니터의 EDID 를 못 읽어 커널 모드가 1024x768 이하뿐 -> gamescope 가 640x480 을 고름.
# 1280x720@60 을 기본으로 담은 EDID 를 debugfs 로 덮어씀 (이번 부팅에만, desktop 에서 reset)
EO=$(ls -d /sys/kernel/debug/dri/*/DP-1/edid_override 2>/dev/null | head -1)
edid_720p() {
  if [ -n "$EO" ] && [ -f "$EB" ]; then
    cat "$EB" > "$EO" && echo detect > /sys/class/drm/card0-DP-1/status
    sleep 1; echo "== EDID 덮어쓰기: DP-1 모드 = $(tr '\n' ' ' < /sys/class/drm/card0-DP-1/modes)"
  else
    echo "== EDID 덮어쓰기 불가 (override=${EO:-없음}, blob=$EB)"
  fi
}

to_game() {
  # unoq-boot-ok 가 부팅 90초 뒤 화면 서비스를 확인하므로 그 전에는 바꾸지 않음
  up=$(cut -d. -f1 /proc/uptime)
  if [ "$up" -lt 120 ]; then echo "부팅 확인(unoq-boot-ok) 끝날 때까지 $((120 - up))초 대기"; sleep $((120 - up)); fi
  echo "== Steam/gamescope 정지"; uctl stop unoq-steam unoq-display-watch
  echo "== Xorg/원격 화면 정지"; systemctl stop $SYS
  mkdir -p "$UD" /run/unoq; drop_content > "$DROP"; chown -R $U: "$UD"; touch "$FLAG"; watch_dropin
  uctl daemon-reload
  edid_720p
  echo "== gamescope(DRM) 시작"; uctl start unoq-steam
  sleep 20; uctl is-active unoq-steam | sed 's/^/  unoq-steam: /'
  runuser -u $U -- journalctl --user -u unoq-steam --since "-30s" --no-pager -o cat | grep -E 'selecting (connector|mode)|Error' | grep -v drmModeRmFB | head -6
}

to_desktop() {
  echo "== Steam/gamescope 정지"; uctl stop unoq-steam
  rm -f "$DROP" "$FLAG"; uctl daemon-reload
  [ -n "$EO" ] && { echo reset > "$EO"; echo detect > /sys/class/drm/card0-DP-1/status; }
  echo "== Xorg/원격 화면 시작"; systemctl start $SYS
  uctl start unoq-display-watch unoq-steam
  sleep 5; systemctl is-active $SYS | tr '\n' ' '; echo; uctl is-active unoq-steam
}

boot_game() {
  [ -f "$EB" ] || { echo "오류: EDID 파일 없음 $EB"; exit 3; }
  B=/usr/local/bin/unoq-boot-ok
  echo "== 1. 부팅 성공 확인 수정: Xorg 또는 gamescope(DRM) 이면 정상"
  if grep -q 'gamescope-wl' "$B"; then echo "  이미 수정됨"
  else
    cp -p "$B" "$B.bak-$(date +%m%d%H%M)"
    python3 - "$B" <<'PY' || exit 4
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = ('for u in sshd unoq-adbd unoq-xorg; do\n'
       '  systemctl is-active --quiet "$u" || { echo "정상 아님: $u -> 카운터 그대로"; exit 1; }\n'
       'done\n')
new = ('for u in sshd unoq-adbd; do\n'
       '  systemctl is-active --quiet "$u" || { echo "정상 아님: $u -> 카운터 그대로"; exit 1; }\n'
       'done\n'
       '# 화면: desktop 모드면 Xorg, game 모드면 gamescope(DRM) 가 떠 있어야 정상\n'
       'if systemctl is-active --quiet unoq-xorg; then echo "화면: Xorg"\n'
       'elif pgrep -x gamescope-wl >/dev/null; then echo "화면: gamescope(DRM)"\n'
       'else echo "정상 아님: 화면(Xorg/gamescope) 없음 -> 카운터 그대로"; exit 1; fi\n')
if t.count(old) != 1:
    sys.exit("unoq-boot-ok: expected block not found exactly once - not changed")
open(p, "w", encoding="utf-8").write(t.replace(old, new))
PY
    sh -n "$B" || { echo "오류: 수정본 문법 오류 -> 원본 복구"; cp -p "$(ls -t "$B".bak-* | head -1)" "$B"; exit 4; }
    sed -n '3,12p' "$B" | sed 's/^/  /'
  fi
  echo "== 2. 부팅 표시 모드 서비스 (모니터 있으면 game, 없으면 desktop)"
  mkdir -p "${EBS%/*}"; cp "$EB" "$EBS"
  {
    echo '#!/bin/sh'
    echo '# UNO Q: 부팅 때 표시 모드 결정 (native_mode.sh boot-game 이 설치, boot-desktop 으로 해제)'
    echo '#   모니터(DP-1) 연결 -> game: EDID 1280x720 덮어쓰기 + gamescope DRM (Xorg 없음)'
    echo '#   모니터 없음      -> desktop: Xorg + noVNC + gamescope 창'
    echo "U=$U; UD=$UD; DROP=$DROP; FLAG=$FLAG; EBS=$EBS"
    echo 'mkdir -p /run/unoq'
    echo 'st() { cat /sys/class/drm/card0-DP-1/status 2>/dev/null; }'
    echo 'for i in $(seq 1 20); do [ "$(st)" = connected ] && break; sleep 1; done'
    echo 'if [ "$(st)" = connected ]; then'
    echo '  EO=$(ls -d /sys/kernel/debug/dri/*/DP-1/edid_override 2>/dev/null | head -1)'
    echo '  [ -n "$EO" ] && cat "$EBS" > "$EO" && echo detect > /sys/class/drm/card0-DP-1/status'
    echo '  mkdir -p "$UD"; cat > "$DROP" <<'"'"'EOF'"'"''
    drop_content
    echo 'EOF'
    echo '  chown -R $U: "$UD"; touch "$FLAG"'
    echo '  echo "game 모드 (DRM). DP-1 모드: $(tr "\n" " " < /sys/class/drm/card0-DP-1/modes)"'
    echo 'else'
    echo '  rm -f "$DROP" "$FLAG"'
    echo '  systemctl --no-block start unoq-xorg unoq-x11vnc unoq-novnc'
    echo '  echo "desktop 모드 (모니터 없음)"'
    echo 'fi'
  } > /usr/local/bin/unoq-display-mode
  chmod 755 /usr/local/bin/unoq-display-mode
  sh -n /usr/local/bin/unoq-display-mode || { echo "오류: 부팅 스크립트 문법 오류"; exit 5; }
  cat > /etc/systemd/system/unoq-display-mode.service <<EOF
[Unit]
Description=UNO Q display mode at boot (monitor -> gamescope DRM, none -> Xorg)
After=sys-kernel-debug.mount systemd-modules-load.service systemd-udevd.service
Before=user@$UID_.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/unoq-display-mode

[Install]
WantedBy=multi-user.target
EOF
  watch_dropin
  systemctl daemon-reload
  systemctl enable unoq-display-mode.service 2>&1 | tail -1
  echo "== 3. Xorg/원격 화면은 부팅 때 자동 시작 안 함 (모니터 없을 때만 위 서비스가 켬)"
  systemctl disable $SYS 2>&1 | tail -1
  echo "끝. 부팅 기본 = game. 재부팅해서 확인: sudo systemctl reboot   (되돌리기: sudo sh $0 boot-desktop)"
}

boot_desktop() {
  systemctl disable unoq-display-mode.service 2>&1 | tail -1
  systemctl enable $SYS 2>&1 | tail -1
  rm -f "$DROP" "$FLAG" "$WD/unoq-drm.conf"; uctl daemon-reload
  echo "끝. 부팅 기본 = desktop (unoq-boot-ok 수정본은 Xorg 도 정상으로 보므로 그대로 둠)"
}

case "${1:-status}" in
  game) to_game ;;
  desktop) to_desktop ;;
  boot-game) boot_game ;;
  boot-desktop) boot_desktop ;;
  status)
    echo "부팅 기본: $(systemctl is-enabled unoq-display-mode 2>/dev/null | grep -q '^enabled' && echo 'game (모니터 없으면 desktop)' || echo desktop)"
    echo "Xorg: $(systemctl is-active unoq-xorg)"
    [ -f "$DROP" ] && echo "gamescope: drm (game 모드)" || echo "gamescope: sdl (desktop 모드)"
    uctl is-active unoq-steam ;;
  *) echo "사용법: sudo sh $0 game|desktop|boot-game|boot-desktop|status"; exit 2 ;;
esac
