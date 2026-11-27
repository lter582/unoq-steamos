#!/bin/sh
# native SteamOS (sudo): 부팅 카운트 안전장치 복구 - SteamOS 부팅이 3번 연속 실패하면 Debian 으로 복귀
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_bootcount.sh        복구
#   sudo sh /mnt/homepart/unoq-steam/native-kit/native_bootcount.sh status 확인만
# 원인: SteamOS 의 systemd-bless-boot 가 부팅 직후 카운터를 지워(unoq-steamos+2-1.conf -> unoq-steamos.conf) 확정해 버림.
#       그래서 unoq-boot-ok(부팅 90초 뒤, 화면까지 확인)가 판단하도록:
#   1) systemd-bless-boot.service mask  2) unoq-steamos.conf -> unoq-steamos+3.conf  3) unoq-boot-ok 가 카운터 없는 항목도 다시 켬
# 주의: SteamOS 로 부팅 후 90초 안에 끄는 일이 3번 연속이면 Debian 으로 넘어감 (steamos_default.sh 로 되돌림)
set -u
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0 ${1:-}"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = unoq-steamos ] || { echo "native SteamOS 에서만 실행하세요"; exit 2; }
E=/efi/loader/entries; T=""
ls "$E" >/dev/null 2>&1 || { T=/run/unoq-esp; mkdir -p "$T"; mount -t vfat -o umask=0077 UUID=9F56-533D "$T" || { echo "ESP 마운트 실패"; exit 3; }; E=$T/loader/entries; }
show() { echo "  항목: $(ls "$E" | tr '\n' ' ')"; echo "  bless-boot: $(systemctl is-enabled systemd-bless-boot.service 2>&1)"; }
echo "== 현재"; show
if [ "${1:-}" != status ]; then
  echo "== 1. systemd-bless-boot 막기"; systemctl mask systemd-bless-boot.service 2>&1 | tail -1
  echo "== 2. 카운터 다시 켜기"
  if ls "$E"/unoq-steamos+*.conf >/dev/null 2>&1; then echo "  이미 카운터 있음"
  elif [ -f "$E/unoq-steamos.conf" ]; then cp -p "$E/unoq-steamos.conf" "/root/unoq-steamos.conf.bak-$(date +%m%d%H%M)"; mv "$E/unoq-steamos.conf" "$E/unoq-steamos+3.conf"; sync; echo "  unoq-steamos.conf -> unoq-steamos+3.conf"
  else echo "  오류: unoq-steamos 항목을 찾지 못함 - 바꾸지 않음"; fi
  echo "== 3. unoq-boot-ok 보강 (카운터 없는 항목도 다시 켬)"
  B=/usr/local/bin/unoq-boot-ok
  if grep -q '카운터 다시 켬' "$B"; then echo "  이미 보강됨"
  else
    cp -p "$B" "$B.bak-$(date +%m%d%H%M)"
    python3 - "$B" <<'PY' || exit 4
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = 'if [ -z "$CUR" ]; then echo "카운터 없는 항목 (기본 부팅 아님) -> 할 일 없음"\n'
new = ('if [ -z "$CUR" ]; then\n'
       '  if [ -f "$E/unoq-steamos.conf" ]; then mv "$E/unoq-steamos.conf" "$E/unoq-steamos+3.conf"; sync; echo "카운터 다시 켬 (unoq-steamos.conf -> +3)"\n'
       '  else echo "카운터 없는 항목 (기본 부팅 아님) -> 할 일 없음"; fi\n')
if t.count(old) != 1:
    sys.exit("unoq-boot-ok: expected line not found exactly once - not changed")
open(p, "w", encoding="utf-8").write(t.replace(old, new))
PY
    sh -n "$B" || { echo "  오류: 수정본 문법 오류 -> 원본 복구"; cp -p "$(ls -t "$B".bak-* | head -1)" "$B"; exit 4; }
    echo "  보강됨"
  fi
  echo "== 결과"; show
fi
bootctl list --no-pager 2>/dev/null | grep -E 'title|id:|tries|default|selected' | head -16 | sed 's/^/  /'
[ -n "$T" ] && umount "$T"
exit 0
