#!/bin/sh
# Arduino 커널 소스(실행 중인 커널과 같은 커밋) 받기 + 풀기. sudo 없음.
K=$HOME/unoq-steam/kernel
SHA=0dd6551ae96b78024086e72339fefbef6fcc604b
mkdir -p "$K"; cd "$K" || exit 1
echo "[start] $(date)"
if [ ! -f src.tar.gz.ok ]; then
  curl -fL --retry 5 --retry-delay 10 -o "linux-qcom-$SHA.tar.gz" \
    "https://codeload.github.com/arduino/linux-qcom/tar.gz/$SHA" && touch src.tar.gz.ok
fi
[ -f src.tar.gz.ok ] || { echo "[error] 다운로드 실패"; exit 1; }
ls -l "linux-qcom-$SHA.tar.gz"
sha256sum "linux-qcom-$SHA.tar.gz"
if [ ! -f src.extracted.ok ]; then
  tar xzf "linux-qcom-$SHA.tar.gz" && touch src.extracted.ok
fi
[ -f src.extracted.ok ] || { echo "[error] 압축 해제 실패"; exit 1; }
du -sh "linux-qcom-$SHA"
head -5 "linux-qcom-$SHA/Makefile"
echo "[done] $(date)"
