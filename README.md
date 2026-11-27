<p align="center"><img src="site/share.jpg" alt="unoq-steamos 소개 페이지 첫 화면: 06-native 스크립트 목록과 부팅 확인 결과" width="100%"></p>

# unoq-steamos

아두이노 UNO Q 4GB에서 SteamOS를 직접 부팅해 Steam 게임을 돌리는 셸 스크립트입니다. Debian은 그대로 두고, SteamOS 부팅이 3번 연속 실패하면 Debian으로 돌아옵니다.

**v1.1.0** · 2026-11-28 · 4GB 모델 1대에서 확인 · [소개 페이지](https://lter582.github.io/unoq-steamos/)

> 비공식 개인 프로젝트이며 Arduino, Valve와 관계가 없습니다. 한 번에 끝나는 설치 프로그램이 아니라 단계별로 확인한 스크립트 모음입니다. 부팅 설정과 시스템 파일을 바꾸므로 시작 전에 Arduino 공식 복구 이미지와 플래시 도구를 준비하세요. 사용으로 생긴 문제는 [LICENSE](LICENSE)의 보증 없음 조항에 따라 책임지지 않습니다.

## 지금 되는 것

| 부분 | 상태 | 방법 |
|---|---|---|
| 부팅 | SteamOS 0.6.0이 PID 1 (systemd 257) | 이미지 파일 + overlay 쓰기 층, 별도 initramfs, systemd-boot 항목 `unoq-steamos+3.conf` |
| CPU | Steam과 Mesa 27의 LSE 원자 명령 실행 | 수정한 LSE-Emu (Steam 클라이언트에만 19,612곳) |
| 화면 | gamescope가 DP-1을 1280×720@60으로 직접 구동 | 부팅 때 EDID 덮어쓰기, 모니터가 없으면 Xorg + noVNC |
| 소리 | 모니터 HDMI | Arduino UCM 사본, WirePlumber 마이크 추적 끔 |
| Windows 게임 | D3D9 게임 1개 확인 | Proton ARM64 11.0-3 + FEX, DXVK 2.7 + 기능 표시 레이어 |
| D3D10, D3D11 게임 | 확인하지 않음 | Adreno 702에 지오메트리 셰이더와 테셀레이션이 없음 |

보드: Qualcomm QRB2210, Cortex-A53 4코어(ARMv8.0, LSE 없음), Adreno 702, 메모리 3.6GiB 사용 가능, eMMC 29GB.

## 측정

NEKOPARA Extra의 같은 장면(AUTO 재생)을 60초씩 잰 값입니다.

| 설정 | 평균 FPS | 30 fps 구간 |
|---|---:|---:|
| wined3d, Xorg 경유 | 17.2 | 0% |
| DXVK, Xorg 경유 | 20.5 | 0% |
| DXVK, gamescope DRM, vsync 켬 | 22.3~24.0 | 37~45% |
| **DXVK, gamescope DRM, 30 fps 상한 (지금 설정)** | **26.1** | **52%** |

대사가 바뀌는 순간에는 7~12 fps로 떨어집니다. 엔진의 메인 스레드 하나가 x86 번역 코드를 실행하기 때문이고, 나머지 3코어는 40~55%를 씁니다.

## 폴더와 보드에 둘 곳

스크립트는 보드 기본 사용자 `arduino`의 홈 아래 정해진 폴더에서 실행되도록 만들어졌습니다. Debian에서 아래 위치로 복사하세요. SteamOS에서는 같은 폴더가 `/mnt/homepart/unoq-steam/`으로 보입니다.

| 킷 폴더 | 보드에 둘 곳 (Debian) | 하는 일 |
|---|---|---|
| `unoq-kit/01-toolchain` | 아무 곳 | 빌드 도구를 `~/unoq-steam/tools`에 풂 |
| `unoq-kit/02-kmod` | `~/unoq-steam/kmod` | 커널 소스 받기, binfmt_misc·ntsync 모듈 빌드 |
| `unoq-kit/03-lse-emu` | `~/unoq-steam/lse-emu` | LSE-Emu 수정본과 자동 활성 변형 빌드 |
| `unoq-kit/04-steamos-image` | `~/unoq-steam/steamos` | SteamOS 이미지 받기와 조립 |
| `unoq-kit/05-perf` | `~/unoq-steam/setup` | CPU·GPU 성능 모드 |
| `unoq-kit/06-native` | `~/unoq-steam/native-kit` | 직접 부팅, Steam 홈, 화면, 소리, DXVK |

`site/`는 소개 페이지라 보드에는 필요 없습니다. 스크립트마다 첫 줄에 하는 일과 sudo 필요 여부를 적었습니다.

## 시작 전에 확인할 것

- Arduino 공식 복구 이미지와 플래시 도구, PC에서 보드로 SSH 접속. sudo 비밀번호는 실행할 때 직접 입력합니다.
- Debian 패키지: `sudo apt install zstd x11vnc novnc python3-websockify` (Steam 홈 준비와 원격 화면에 씀).
- 커널: `02-kmod`는 커널 `6.16.7-g0dd6551ae96b`의 소스 커밋을 받습니다. `uname -r`이 다르면 `kernel_src_fetch.sh`와 `build_kmods.sh`의 커밋 값을 바꾸세요. 맞지 않으면 `build_kmods.sh`가 빌드 전에 멈춥니다.
- 파티션: 부팅 스크립트에 ESP(`9F56-533D`)와 홈 파티션(`66f6d9a8-6ce3-46f6-b679-a1a1d991ba19`)의 UUID가 들어 있습니다. `lsblk -f`로 확인해 다르면 `06-native/initramfs/scripts/*/`, `steamos_default.sh`, `native_bootcount.sh`의 값을 바꾸세요. 맞지 않으면 SteamOS 조립이 실패하고 그대로 Debian으로 부팅합니다.

## 설치 순서

**1. Debian, 일반 사용자**

```sh
sh toolchain_prep.sh                              # 01-toolchain (cc1 링크가 없으면 toolchain_fix.sh)
sh ~/unoq-steam/kmod/kernel_src_fetch.sh
sh ~/unoq-steam/kmod/build_kmods.sh
sh ~/unoq-steam/lse-emu/lse_build_test.sh
sh ~/unoq-steam/lse-emu/lse_build_auto.sh
STEAMOS_IMAGE_BASE=<이미지 배포 주소> sh ~/unoq-steam/steamos/unoq_steamos_prep.sh
sh ~/unoq-steam/steamos/status.sh                 # 조립은 백그라운드로 돎. 끝날 때까지 확인
sh ~/unoq-steam/native-kit/make_initrd.sh
```

SteamOS 이미지 배포 주소는 저장소에 넣지 않았습니다. Valve가 배포하는 Steam Frame용 이미지 폴더 주소를 `STEAMOS_IMAGE_BASE`로 지정합니다.

**2. Debian: 이미지 마운트(sudo), Steam 홈 준비(일반 사용자)**

```sh
sudo mkdir -p /mnt/steamos
sudo mount -o loop,ro,noatime ~/unoq-steam/steamos/rootfs.img /mnt/steamos
sh ~/unoq-steam/native-kit/steam_home_prepare.sh    # SteamOS의 /home, Steam 클라이언트
```

**3. Debian, sudo**

```sh
sudo sh ~/unoq-steam/native-kit/native_prepare.sh   # 쓰기 층, 시험용 부팅 항목, steamos 사용자 비밀번호
sudo sh ~/unoq-steam/native-kit/steamos_once.sh     # 다음 부팅만 SteamOS, 10초 뒤 재부팅
```

**4. SteamOS, sudo** (SSH 사용자 `steamos`, `cd /mnt/homepart/unoq-steam/native-kit`)

```sh
sudo sh native_fix.sh Asia/Seoul                  # 맞지 않는 서비스 끄기, 시간대, USB adb
sudo sh native_display.sh                         # Xorg, noVNC, Steam 세션
sudo sh steamos_default.sh                        # 기본 부팅을 SteamOS로
```

**5. SteamOS, 일반 사용자**

```sh
sh user_install.sh                                # 세션 스크립트와 사용자 서비스
sh native_audio.sh                                # HDMI 소리
systemctl --user start unoq-steam                 # Steam 시작, 화면에서 로그인
sh steam_game_lse.sh                              # 게임 컨테이너 안 LSE-Emu (Steam이 런타임을 받은 뒤)
```

**6. SteamOS, sudo: game 모드와 안전장치**

```sh
sudo sh native_mode.sh boot-game                  # 모니터가 있으면 gamescope가 직접 구동
sudo sh native_bootcount.sh                       # SteamOS가 부팅 카운터를 지우지 않게
sudo sh native_persist.sh                         # 선택: 부팅마다 성능 모드 (최고 모드는 native_max.sh)
sudo systemctl reboot
```

**게임별 (선택)**: D3D9 게임은 `sh dxvk_setup.sh <appid>`로 DXVK 경로를 켭니다(Steam이 잠시 멈췄다 다시 켜짐).

**모니터 없이 보기**: desktop 모드에서는 원격 화면이 보드의 127.0.0.1에서만 열립니다. PC에서 `adb forward tcp:6080 tcp:6080`을 실행한 뒤 <http://localhost:6080/vnc.html>을 엽니다.

## 되돌리기

| 하고 싶은 것 | 명령 |
|---|---|
| 기본 부팅을 Debian으로 | `sudo sh steamos_default.sh debian` |
| game 모드 대신 desktop 모드로 부팅 | `sudo sh native_mode.sh boot-desktop` |
| 지금만 game 또는 desktop으로 | `sudo sh native_mode.sh game` / `desktop` |
| 시험용 부팅 항목 지우기 (Debian) | `sudo sh native_prepare.sh remove` |
| 소리 설정 되돌리기 | `sh native_audio.sh off` |
| 게임 컨테이너 LSE-Emu 빼기 | `sh steam_game_lse.sh off` |

`unoq-boot-ok`가 부팅 90초 뒤 SSH와 화면을 확인하고 부팅 카운터를 다시 채웁니다. SteamOS로 부팅한 뒤 90초 안에 끄는 일이 3번 연속이면 Debian으로 넘어갑니다. 모니터가 없으면 desktop 모드(Xorg + noVNC)로 부팅합니다.

## 알려진 한계

- 30 fps는 장면이 고정된 구간에서만 고정됩니다. 무거운 순간은 23~28, 대사 전환 순간은 7~12 fps입니다.
- 이 칩의 화면 레이어는 2개뿐이라, 마우스를 움직이는 동안은 GPU 합성으로 프레임이 내려갑니다. 멈추고 1.5초 뒤 커서가 숨으면 돌아옵니다.
- Steam 설정에 Color Vibrance 슬라이더가 없어, 사용자 서비스 `unoq-vibrance0`이 값을 0으로 유지합니다.
- 게임을 강제 종료하면 Steam 공유 메모리(`/dev/shm/u1000-Shm_*`, 하나에 25MB)가 남습니다. 가득 차면 Wine이 SIGBUS로 꺼지니 쓰지 않는 파일을 지우세요.
- 2GB 모델과 다른 게임은 측정하지 않았습니다. 처음부터 끝까지 새 보드에 설치해 보지는 않았습니다.

## 소개 페이지

[소개 페이지](https://lter582.github.io/unoq-steamos/)는 `site/`에 있는 정적 페이지로, [taste-skill](https://github.com/Leonxlnx/taste-skill) v2.5.1로 만들었습니다. main 브랜치의 `site/`가 바뀌면 GitHub Actions가 GitHub Pages로 다시 올립니다. 로컬에서는 모듈 스크립트 때문에 서버로 여세요.

```sh
cd site && python -m http.server 8000    # 그다음 http://127.0.0.1:8000
```

한글 문구를 바꾸면 `node site/tools/subset-font.mjs`로 글꼴 링크를 다시 만드세요. 페이지에 쓰인 글자만 받도록 한 링크입니다.

## 라이선스

이 저장소의 스크립트와 문서는 [MIT 라이선스](LICENSE)입니다. 아래는 다른 사람의 코드라 원래 라이선스를 따릅니다([THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).

- `unoq-kit/03-lse-emu/`의 LSE-Emu 원본과 패치 스크립트: GPL-3.0-or-later
- `unoq-kit/02-kmod/`의 binfmt_misc 패치: GPL-2.0
- `site/assets/` (taste-skill): MIT

GPL 전문은 [LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt), [LICENSES/GPL-2.0.txt](LICENSES/GPL-2.0.txt)에 있습니다.

Arduino, UNO Q, Steam, SteamOS, Steam Frame, Proton은 각 소유자의 상표입니다.

## 권리자 요청

Valve, Arduino 등 권리자가 이 저장소의 내용에 문제가 있다고 [GitHub 이슈](../../issues)로 알려 주시면, 확인하는 대로 해당 내용을 삭제하겠습니다.
