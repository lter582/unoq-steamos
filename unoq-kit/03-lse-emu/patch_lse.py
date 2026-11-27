#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# LSE-Emu (Copyright (C) 2026 SildurFX) 를 고치는 패치. 원본과 같은 라이선스.
"""LSE-Emu (commit 8bc9548ac6fd) 수정본 생성.
1) LDSMAX/LDSMIN/LDUMAX/LDUMIN 은 스텁 패치 대상에서 제외 (스텁의 cmp 가 NZCV 를 덮어씀).
   이 명령들은 SIGILL 경로(emulate)에서 처리되며, 커널이 플래그를 복원한다.
2) dlsym 을 GLIBC_2.17 버전에 묶어 glibc 2.34 미만 런타임 컨테이너에서도 로드되게 한다.
"""
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding="utf-8").read()


def once(pat, rep, s):
    new, n = re.subn(pat, lambda m: rep, s)
    if n != 1:
        raise SystemExit(f"[patch] 일치 {n}회 (1이어야 함): {pat}")
    return new


t = once(r'#include <sys/syscall.h>\n',
         '#include <sys/syscall.h>\n\n'
         '/* UNO Q: bind to the baseline symbol version so the library also loads\n'
         ' * inside older (glibc < 2.34) Steam runtime containers. */\n'
         '__asm__(".symver dlsym,dlsym@GLIBC_2.17");\n', t)

t = once(r'else if \(!o3\) \{ kind = 4; op = opc; \}[^\n]*\n',
         'else if (!o3) return 0;                          '
         '// UNO Q: min/max stub would clobber NZCV; keep LDSMAX/LDSMIN/LDUMAX/LDUMIN on the trap path\n', t)

open(dst, "w", encoding="utf-8").write(t)
print("[patch] OK ->", dst)
