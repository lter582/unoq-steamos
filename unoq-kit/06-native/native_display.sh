#!/bin/sh
# native SteamOS 안에서 sudo 로 실행: 모니터 없이 화면 보기 + Steam 세션 준비 (Debian 에는 영향 없음)
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_display.sh
# 구성: SteamOS Xorg(:0, GPU, 모니터 없음) <- gamescope(SDL)+Steam
#       Debian 의 x11vnc / noVNC 를 chroot(/mnt/debian) 로 실행, 127.0.0.1 에서만 열림 (USB adb forward 로 보기)
set -u
umask 022
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }

echo "== 1. steamos 사용자 매니저 상시 실행 (linger -> /run/user/1000, 사용자 서비스)"
loginctl enable-linger steamos
for i in $(seq 1 30); do [ -d /run/user/1000 ] && break; sleep 0.5; done
ls -ld /run/user/1000 2>&1 | sed 's/^/  /'

echo "== 2. Xorg (:0, 모니터 없이) - unoq-xorg.service"
install -d /usr/local/bin
cat > /usr/local/bin/unoq-xorg-start <<'EOF'
#!/bin/sh
# X 인증 쿠키를 새로 만들고 Xorg 를 :0 에 띄운다 (TCP 없음)
set -e
install -d -m 755 /run/unoq-x
rm -f /run/unoq-x/xauth
touch /run/unoq-x/xauth; chmod 600 /run/unoq-x/xauth
xauth -q -f /run/unoq-x/xauth add :0 . "$(mcookie)"
install -m 600 -o steamos -g steamos /run/unoq-x/xauth /home/steamos/.Xauthority
exec /usr/bin/Xorg :0 -nolisten tcp -auth /run/unoq-x/xauth -noreset vt7 -novtswitch
EOF
chmod 755 /usr/local/bin/unoq-xorg-start
cat > /etc/systemd/system/unoq-xorg.service <<'EOF'
[Unit]
Description=Xorg on the GPU without a monitor (UNO Q native SteamOS, for remote view)
After=systemd-user-sessions.service
[Service]
ExecStart=/usr/local/bin/unoq-xorg-start
Restart=on-failure
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF

echo "== 3. 원격 화면: Debian x11vnc / noVNC 를 chroot 로 (127.0.0.1 만)"
cat > /etc/systemd/system/unoq-x11vnc.service <<'EOF'
[Unit]
Description=x11vnc (Debian chroot) sharing :0 on 127.0.0.1:5900
Requires=unoq-xorg.service
After=unoq-xorg.service
[Service]
RootDirectory=/mnt/debian
MountAPIVFS=yes
PrivateTmp=yes
BindReadOnlyPaths=/run/unoq-x
ExecStartPre=/usr/bin/sleep 3
ExecStart=/usr/bin/x11vnc -display :0 -auth /run/unoq-x/xauth -localhost -rfbport 5900 -forever -shared -noxdamage -repeat -nopw -o /tmp/x11vnc.log
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
cat > /etc/systemd/system/unoq-novnc.service <<'EOF'
[Unit]
Description=noVNC/websockify (Debian chroot) 127.0.0.1:6080 -> 127.0.0.1:5900
After=unoq-x11vnc.service
[Service]
RootDirectory=/mnt/debian
MountAPIVFS=yes
PrivateTmp=yes
User=1000
Group=1000
ExecStart=/usr/bin/websockify --web=/usr/share/novnc 127.0.0.1:6080 127.0.0.1:5900
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF

echo "== 4. Steam 세션 (steamos 사용자 서비스, 수동 시작)"
install -d -o steamos -g steamos /home/steamos/.config /home/steamos/.config/systemd /home/steamos/.config/systemd/user
cat > /home/steamos/.config/systemd/user/unoq-steam.service <<'EOF'
[Unit]
Description=Steam game mode in gamescope (SDL on Xorg :0, UNO Q native)
[Service]
Environment=DISPLAY=:0
Environment=XAUTHORITY=%h/.Xauthority
ExecStart=%h/unoq-session-desktop.sh
EOF
chown steamos:steamos /home/steamos/.config/systemd/user/unoq-steam.service

echo "== 5. 켜기"
systemctl daemon-reload
systemctl enable --now unoq-xorg.service unoq-x11vnc.service unoq-novnc.service >/dev/null 2>&1
sleep 8
for u in unoq-xorg unoq-x11vnc unoq-novnc; do echo "  $u: $(systemctl is-active $u)"; done
echo "--- Xorg 로그 요약"
grep -E "modeset\(0\): Output|Virtual|EE\)|Screen\(s\) found|glamor" /var/log/Xorg.0.log 2>/dev/null | head -12 | sed 's/^/  /'
ss -ltn 2>/dev/null | grep -E ":(5900|6080) " | sed 's/^/  /'
sync
echo "끝. Steam 시작(steamos 사용자): XDG_RUNTIME_DIR=/run/user/1000 systemctl --user start unoq-steam"
