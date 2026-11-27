# 제3자 고지

이 저장소의 스크립트와 문서는 MIT 라이선스([LICENSE](LICENSE))입니다. 아래는 그 예외로, 다른 사람의 코드라 원래 라이선스를 따릅니다.

## LSE-Emu

- 파일: `unoq-kit/03-lse-emu/lse_emu.orig.c` (원본 그대로, 커밋 `8bc9548ac6fd`), 이 원본을 고치는 `patch_lse.py`, `patch_lse_auto.py`, `patch_lse_rt.py`
- 저작권: Copyright (C) 2026 SildurFX
- 라이선스: GPL-3.0-or-later (원본 첫 줄의 SPDX 표기). 고친 소스와 빌드한 라이브러리도 같은 라이선스입니다. 전문: [LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)
- 출처: <https://github.com/SildurFX/LSE-Emu>
- 바꾼 점: LDSMAX/LDSMIN/LDUMAX/LDUMIN 플래그 손상 수정, `dlsym@GLIBC_2.17` 고정, 자동 활성 변형, Steam 런타임 컨테이너용 변형. 빌드한 라이브러리를 다른 사람에게 줄 때는 원본과 패치 스크립트를 함께 주어야 합니다.

## Linux 커널 binfmt_misc

- 파일: `unoq-kit/02-kmod/unoq_binfmt.patch`, `unoq-kit/02-kmod/patch_binfmt.py`
- 내용: Linux 커널 `fs/binfmt_misc.c`에 대한 패치 (외부 모듈로 빌드)
- 라이선스: GPL-2.0 (Linux 커널). 전문: [LICENSES/GPL-2.0.txt](LICENSES/GPL-2.0.txt). 커널 소스는 저장소에 없고 `kernel_src_fetch.sh`가 받습니다.

## taste-skill

- 파일: `site/assets/` (페이지가 실제로 불러오는 파일만 남긴 일부)
- 저작권: Copyright (c) 2026 Leonxlnx
- 라이선스: MIT. 전문: `site/assets/LICENSE-taste-skill.txt`
- 출처: <https://github.com/Leonxlnx/taste-skill> (v2.5.1)

## 글꼴

Instrument Sans, DM Mono, Noto Sans KR (SIL Open Font License 1.1)은 Google Fonts에서 불러오며 저장소에 넣지 않았습니다.

## 저장소에 없는 것

SteamOS 이미지, Steam 클라이언트, Proton, FEX, DXVK, gamescope, Mesa 바이너리는 저장소에 넣지 않았습니다. 스크립트가 각 배포처에서 받거나 보드에 이미 있는 것을 씁니다.
