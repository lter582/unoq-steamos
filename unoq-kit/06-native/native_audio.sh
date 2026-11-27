#!/bin/sh
# native SteamOS, steamos 사용자로 실행 (sudo 없음): 모니터(USB-C 독 -> HDMI/DP) 소리 켜기
#   sh /mnt/homepart/unoq-steam/native-kit/native_audio.sh        적용
#   sh /mnt/homepart/unoq-steam/native-kit/native_audio.sh off    되돌리기
# 원인 1) SteamOS 에 이 보드(qcm2290, 카드 "Arduino-Imola-HPH-LOUT") 용 ALSA UCM 이 없어
#         PipeWire 출력이 auto_null(가짜) 뿐 -> Debian(Arduino) UCM 5개 + SteamOS ucm2 사본을 홈에 두고
#         WirePlumber 만 ALSA_CONFIG_UCM2 로 그걸 쓰게 함. HDMI 는 SEC_MI2S_RX <- MultiMedia4 = hw:0,3
# 원인 2) SteamOS /etc/wireplumber/scripts/microphone-tracker.lua 가 기본 입력(마이크)이 없으면
#         Json.Raw(nil) 로 WirePlumber 를 SIGSEGV 시킴 -> 사용자 설정으로 그 컴포넌트만 끔 (의존하는 것 없음)
umask 022
set -u
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
U=/mnt/debian/usr/share/alsa/ucm2
T=$HOME/.local/share/alsa/ucm2
D=$HOME/.config/systemd/user/wireplumber.service.d
C=$HOME/.config/wireplumber/wireplumber.conf.d

if [ "${1:-}" = off ]; then
  rm -f "$D/unoq-ucm.conf" "$C/90-unoq-no-mic-tracker.conf"
  systemctl --user daemon-reload; systemctl --user restart wireplumber
  echo "되돌림 (UCM 사본 $T 는 남겨 둠)"; exit 0
fi
[ "$(id -u)" != 0 ] || { echo "sudo 없이 steamos 사용자로 실행하세요"; exit 1; }
[ -f "$U/Qualcomm/qcm2290/HDMI.conf" ] || { echo "오류: Debian 쪽 Arduino UCM 없음 ($U)"; exit 2; }

echo "== 1. UCM 사본 (SteamOS ucm2 + Arduino qcm2290)"
rm -rf "$T" && mkdir -p "${T%/*}" && cp -a /usr/share/alsa/ucm2 "$T"
mkdir -p "$T/conf.d/qcm2290" "$T/Qualcomm/qcm2290"
cp "$U/conf.d/qcm2290/qcm2290.conf" "$T/conf.d/qcm2290/"
for f in qcm2290.conf Arduino-Imola.conf HiFi.conf HDMI.conf; do cp "$U/Qualcomm/qcm2290/$f" "$T/Qualcomm/qcm2290/"; done
ALSA_CONFIG_UCM2="$T" alsaucm -c hw:0 list _verbs 2>&1 | grep -E '^\s+[0-9]:' | sed 's/^/  /'

echo "== 2. WirePlumber 설정"
mkdir -p "$D" "$C"
printf '[Service]\n# UNO Q: Arduino qcm2290 UCM (HiFi/HDMI) is not in SteamOS -> user copy incl. Arduino board files\nEnvironment=ALSA_CONFIG_UCM2=%%h/.local/share/alsa/ucm2\n' > "$D/unoq-ucm.conf"
cat > "$C/90-unoq-no-mic-tracker.conf" <<'CONF'
# UNO Q: SteamOS /etc/wireplumber/scripts/microphone-tracker.lua calls Json.Raw(nil) and
# crashes WirePlumber (SIGSEGV) when there is no default audio source/sink (this board has
# no microphone). Disable only that component; it has no dependents.
wireplumber.profiles = {
  main = {
    "steamos.microphone-tracker" = "disabled"
  }
}
CONF
sync
systemctl --user daemon-reload && systemctl --user restart wireplumber
T0=$(date +%s); sleep 20

echo "== 3. 확인"
echo "  WirePlumber 크래시(20초): $(journalctl --user -u wireplumber --since "@$T0" --no-pager -o cat 2>/dev/null | grep -c SEGV) (0이어야 함)"
echo "  기본 출력: $(pactl get-default-sink 2>/dev/null)"
pactl list cards 2>/dev/null | grep 'Active Profile' | sed 's/^\s*/  /'
echo "끝. 시험음: ffmpeg -f lavfi -i sine=frequency=440:duration=3 -ac 2 -ar 48000 /tmp/t.wav && paplay /tmp/t.wav"
