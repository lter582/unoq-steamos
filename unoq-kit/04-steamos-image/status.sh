#!/bin/sh
# SteamOS 이미지 조립 진행 상태 (읽기 전용)
S=$HOME/unoq-steam/steamos
python3 -c 'import hashlib; print("sha512_256 지원:", hashlib.new("sha512_256", b"x").hexdigest()[:16])' 2>&1
P=$(cat "$S/extract.pid" 2>/dev/null)
if [ -n "$P" ] && kill -0 "$P" 2>/dev/null; then echo "PID $P 실행 중"; else echo "PID ${P:-?} 종료됨"; fi
echo "완료 청크: $(wc -l < "$S/rootfs.done" 2>/dev/null || echo 0) / 62010 (BUILD 20261104.6131433 기준)"
echo "이미지 겉보기 크기: $(du -h --apparent-size "$S/rootfs.img" 2>/dev/null | cut -f1), 실사용: $(du -h "$S/rootfs.img" 2>/dev/null | cut -f1)"
df -h "$HOME" | tail -1
echo "--- extract.log (끝 6줄)"
tail -6 "$S/extract.log"
