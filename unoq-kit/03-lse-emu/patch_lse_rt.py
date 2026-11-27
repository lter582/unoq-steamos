#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# LSE-Emu (Copyright (C) 2026 SildurFX) 를 고치는 패치. 원본과 같은 라이선스.
"""lse_emu_auto.c -> Steam 런타임 컨테이너용 변형 (lse_emu_rt.c).

문제: 게임은 Steam Linux Runtime(pressure-vessel) 컨테이너 안에서 돈다. 컨테이너는 호스트 /etc 를
공유하지 않으므로 /etc/ld.so.preload 의 LSE-Emu 가 안 들어가고, Steam 오버레이 등 LSE 명령이 든
라이브러리가 SIGILL 로 죽는다. 그래서 이 사본을 홈(컨테이너와 공유됨)에 두고 LD_PRELOAD 로 넣는다.

이 변형은 /etc/unoq-lse/liblse_emu.so 가 이미 로드된 프로세스(= 호스트)에서는 아무것도 하지 않는다
(훅은 active=0 이라 다음 라이브러리, 즉 /etc 사본으로 그대로 넘긴다). 컨테이너 안에서만 켜진다.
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


t = once(r'__asm__\("\.symver dlsym,dlsym@GLIBC_2\.17"\);\n',
         '__asm__(".symver dlsym,dlsym@GLIBC_2.17");\n'
         '__asm__(".symver dlopen,dlopen@GLIBC_2.17");\n'
         '__asm__(".symver dlclose,dlclose@GLIBC_2.17");\n', t)

t = once(r'    if \(getauxval\(AT_HWCAP\) & HWCAP_ATOMICS\) return;[^\n]*\n',
         '    if (getauxval(AT_HWCAP) & HWCAP_ATOMICS) return;     // CPU has real LSE\n'
         '    {   /* UNO Q rt: host processes already preload /etc/unoq-lse/liblse_emu.so via\n'
         '         * /etc/ld.so.preload. Stay passive there (the hooks then pass through to that\n'
         '         * copy); activate only where it is absent, i.e. inside Steam runtime containers. */\n'
         '        void *host_copy = dlopen("/etc/unoq-lse/liblse_emu.so", RTLD_LAZY | RTLD_NOLOAD);\n'
         '        if (host_copy) { dlclose(host_copy); return; }\n'
         '    }\n', t)

open(dst, "w", encoding="utf-8").write(t)
print("[patch] OK ->", dst)
