#!/bin/sh
# 사용자 영역 툴체인 준비 (Debian 공식 패키지를 /home에 풀기, sudo 없음)
set -e
sec() { echo; echo "===== $1 ====="; }
T=$HOME/unoq-steam/tools; R=$T/root
mkdir -p "$T/debs-tc" "$R"

sec "1. 툴체인 패키지 받기"
cd "$T/debs-tc"
PKGS=$(apt-get -s install --no-install-recommends gcc make flex bison m4 libc6-dev 2>/dev/null | awk '/^Inst /{print $2}')
echo "대상($(echo $PKGS | wc -w)개): $(echo $PKGS | tr '\n' ' ')"
apt-get download $PKGS 2>&1 | tail -1
ls -l *.deb | awk '{s+=$5} END{print "debs 합계 bytes:", s}'
for f in *.deb; do dpkg-deb -x "$f" "$R"; done
du -sh "$R"

sec "2. libc.so 링커 스크립트 경로 수정 (tools/root 안의 사본만)"
for f in "$R/usr/lib/aarch64-linux-gnu/libc.so" "$R/usr/lib/aarch64-linux-gnu/libm.so"; do
  [ -f "$f" ] || continue
  grep -q "$R" "$f" || sed -i "s#/usr/lib/aarch64-linux-gnu/\(lib[a-z_]*nonshared\.a\)#$R/usr/lib/aarch64-linux-gnu/\1#g" "$f"
  echo "--- $f"; grep -v '^/\*' "$f" | grep -v '^\s*$' | grep -v '^\s*\*'
done

sec "3. 환경 파일 작성 (toolchain.env)"
cat > "$T/toolchain.env" <<EOF
# . ~/unoq-steam/tools/toolchain.env 로 불러서 사용
R=$R
export PATH="\$R/usr/bin:\$R/usr/sbin:\$PATH"
export LD_LIBRARY_PATH="\$R/usr/lib/aarch64-linux-gnu:\$R/lib/aarch64-linux-gnu"
export CPATH="\$R/usr/include/aarch64-linux-gnu:\$R/usr/include"
export LIBRARY_PATH="\$R/usr/lib/aarch64-linux-gnu"
export BISON_PKGDATADIR="\$R/usr/share/bison"
export M4="\$R/usr/bin/m4"
export PYTHONPATH="\$R/usr/lib/python3/dist-packages"
EOF
cat "$T/toolchain.env"
. "$T/toolchain.env"

sec "4. 동작 확인"
for t in gcc make flex bison m4 as ld; do printf '  %-6s ' "$t"; command -v $t || echo "(없음)"; done
gcc --version | head -1
echo "cc1: $(gcc -print-prog-name=cc1)"
mkdir -p "$T/test"; cd "$T/test"
cat > hello.c <<'EOF'
#include <stdio.h>
#include <string.h>
int main(void){ printf("hello from user-space gcc, strlen=%zu\n", strlen("unoq")); return 0; }
EOF
gcc -O2 -o hello hello.c && ./hello
echo '%%' > t.l; echo 'int main(void){return 0;}' >> t.l; flex -o t.c t.l && echo "flex OK"
printf '%%%%\ns: ;\n%%%%\n' > t.y; bison -o t.tab.c t.y && echo "bison OK"
make --version | head -1
