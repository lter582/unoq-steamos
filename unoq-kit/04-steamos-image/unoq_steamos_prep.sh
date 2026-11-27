#!/bin/sh
# SteamOS 이미지 받기와 조립 시작 (sudo 없음, ~/unoq-steam 아래에서만). 조립은 백그라운드, 진행은 status.sh
set -e
sec() { echo; echo "===== $1 ====="; }
B=$HOME/unoq-steam; S=$B/steamos; T=$B/tools
mkdir -p "$S" "$T/debs" "$T/root"

sec "1. 도구 패키지 받기 (apt-get download, 설치 안 함)"
cd "$T/debs"
PKGS=$(apt-get -s install --no-install-recommends squashfs-tools btrfs-progs binutils python3-zstandard 2>/dev/null | awk '/^Inst /{print $2}')
echo "대상: $PKGS"
apt-get download $PKGS 2>&1 | tail -1
ls -l *.deb | awk '{s+=$5} END{print "debs 합계 bytes:", s}'
for f in *.deb; do dpkg-deb -x "$f" "$T/root"; done
du -sh "$T/root"

export PATH="$T/root/usr/bin:$T/root/usr/sbin:$T/root/sbin:$PATH"
export LD_LIBRARY_PATH="$T/root/usr/lib/aarch64-linux-gnu:$T/root/lib/aarch64-linux-gnu"
export PYTHONPATH="$T/root/usr/lib/python3/dist-packages"
for b in unsquashfs btrfs objdump; do
  p=$(command -v $b || true); echo "$b -> ${p:-없음}"
  [ -n "$p" ] && { ldd "$p" | grep 'not found' || echo "   (라이브러리 누락 없음)"; }
done
python3 -c 'import zstandard, requests; print("python zstandard", zstandard.__version__, "/ requests", requests.__version__)'

sec "2. RAUC 번들 받기 및 열기"
cd "$S"
# 확인한 빌드. 다른 빌드를 받으려면 BUILD 와 VER 을 그 빌드의 값으로 바꿈
BUILD=20261104.6131433; VER=0.6.0
# SteamOS(Frame) 이미지 배포 주소는 저장소에 넣지 않음: STEAMOS_IMAGE_BASE 로 지정
URL=${STEAMOS_IMAGE_BASE:?SteamOS 이미지 배포 주소를 STEAMOS_IMAGE_BASE 로 지정}/$BUILD
BUNDLE=deckard-$BUILD-$VER
[ -f "$BUNDLE.raucb" ] || curl -fsSL --retry 3 -o "$BUNDLE.raucb" "$URL/$BUNDLE.raucb"
ls -l "$BUNDLE.raucb"; sha256sum "$BUNDLE.raucb"
rm -rf bundle
unsquashfs -q -no-xattrs -d bundle "$BUNDLE.raucb" >/dev/null
ls -l bundle
echo "--- manifest.raucm"; cat bundle/manifest.raucm
SHA=$(awk -F= '/^\[image\.rootfs\]/{f=1;next} /^\[/{f=0} f&&$1=="sha256"{print $2}' bundle/manifest.raucm)
echo "rootfs sha256(manifest): $SHA"
python3 "$S/extract_steamos.py" --caibx bundle/rootfs.img.caibx --info

sec "3. 디스크 여유 확인"
df -h "$HOME" | tail -1
AVAIL_KB=$(df -k --output=avail "$HOME" | tail -1)
[ "$AVAIL_KB" -gt 12000000 ] || { echo "여유 공간 12GB 미만: 조립 중단"; exit 1; }

sec "4. 이미지 조립 백그라운드 시작"
if [ -f extract.pid ] && kill -0 "$(cat extract.pid)" 2>/dev/null; then
  echo "이미 실행 중: PID $(cat extract.pid)"
else
  nohup setsid python3 -u "$S/extract_steamos.py" \
    --caibx bundle/rootfs.img.caibx --out "$S/rootfs.img" \
    --store "$URL/$BUNDLE.castr" --store "$STEAMOS_IMAGE_BASE/chunks.castr" \
    --done "$S/rootfs.done" --sha256 "$SHA" --threads 8 \
    > "$S/extract.log" 2>&1 < /dev/null &
  echo $! > extract.pid
  echo "시작 PID: $(cat extract.pid)"
fi
sleep 20
echo "--- extract.log (20초 후)"; cat "$S/extract.log"
