#!/usr/bin/bash
# steam.service 환경을 UNO Q 에 맞게 옮김 (VR, CPU 고정 0xf8 제외)
# systemd Restart/SuccessExitStatus=42 흉내: 업데이트 후 종료 코드 42 면 다시 실행
export STEAM_CEF_USE_AUTOMATIC_PROXY=0
export STEAM_DEBUGCEF_FAKEUI=1
export STEAM_COMPAT_TOOL_MAPPINGS="546560 100 steamrt4-any"
export STEAM_LAUNCH_WRAPPER_AUDIO_NAMESPACE=0
export STEAM_EXTRA_ARGS="-no-cef-sandbox -cef-disable-sandbox"
# 기본은 WineD3D(DirectX->OpenGL, zink). A702 에 geometry shader·BC 텍스처가 없어 DXVK 를 그대로는 못 씀.
# D3D9 게임은 dxvk_setup.sh 로 게임마다 DXVK 를 켬 (DXVK 가 찾는 기능을 Vulkan 레이어가 '있음'으로 알림)
export PROTON_USE_WINED3D=1
mkdir -p "${XDG_RUNTIME_DIR}/steam/env"
cp -f /usr/share/deckard/steam_launch_wrapper_env_defaults.txt "${XDG_RUNTIME_DIR}/steam/env/gfx.txt"
cd "${HOME}/.local/share/Steam"
for i in 1 2 3 4 5; do
  ./RUNSTEAM_unoq.sh; rc=$?
  echo "[unoq-launch] steam 종료 코드 $rc ($(date +%T))"
  [ "$rc" -eq 42 ] || exit $rc
done
