#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# LSE-Emu (Copyright (C) 2026 SildurFX) 를 고치는 패치. 원본과 같은 라이선스.
"""수정본 lse_emu.c -> 자동 활성 변형 (컨테이너 /etc/ld.so.preload 용).
LSE_EMU=0 이면 끄고, 그 외에는 항상 켠다. LSE_EMU_PATCH=0 이면 패치를 끈다."""
import re, sys
src, dst = sys.argv[1], sys.argv[2]
t = open(src, encoding="utf-8").read()
def once(pat, rep, s):
    new, n = re.subn(pat, lambda m: rep, s)
    if n != 1:
        raise SystemExit(f"[patch] 일치 {n}회: {pat}")
    return new
t = once(r"if \(!emu_env \|\| emu_env\[0\] != '1'\) \{\n\s*return; \n\s*\}",
         "if (emu_env && emu_env[0] == '0') {   /* UNO Q auto: on unless LSE_EMU=0 */\n        return;\n    }", t)
t = once(r"if \(p && p\[0\] == '1' && !skipped\(\)\) \{",
         "if (!(p && p[0] == '0') && !skipped()) {   /* UNO Q auto: patch unless LSE_EMU_PATCH=0 */", t)
open(dst, "w", encoding="utf-8").write(t)
print("[patch] OK ->", dst)
