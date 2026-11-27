#!/bin/sh
# native SteamOS, steamos 사용자 (sudo 없음): Direct3D 9 게임을 DXVK 로 돌리기 위한 설치 (A702 / UNO Q)
#   sh dxvk_setup.sh <appid>      예) sh dxvk_setup.sh 899970   (NEKOPARA Extra 로 확인)
# 1) Vulkan 레이어 unoq_fake_features: DXVK 가 요구하지만 D3D9 가 쓰지 않는 기능 4개를 '있음'으로 보고
#    (depthBiasClamp, geometryShader, multiViewport, textureCompressionBC). UNOQ_FAKE_FEATURES=1 일 때만 켜짐
# 2) DXVK 설정 파일: tilerMode, 게임 쪽 vsync 대기 없음, d3d9.maxFrameRate=30
# 3) Steam 게임별 실행 옵션(localconfig.vdf LaunchOptions): wined3d 해제 + 레이어 + gamescope WSI 끔 + 설정 파일
#    gamescope WSI 레이어는 이 보드에서 CPU/GPU 를 직렬화시켜 느려짐(16 -> 20fps 확인). Steam 은 잠시 멈췄다 다시 켬
umask 022
set -u
APP=${1:?사용법: sh dxvk_setup.sh <Steam appid>}
KIT=$(cd "$(dirname "$0")" && pwd)
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
L=$HOME/.local/lib/unoq-vk; J=$HOME/.local/share/vulkan/implicit_layer.d
C=$HOME/.config/unoq-dxvk/app-$APP.conf

echo "== 1. Vulkan 레이어"
mkdir -p "$L" "$J"
gcc -shared -fPIC -O2 -Wall -march=armv8-a -mno-outline-atomics -o "$L/libunoq_fake_features.so" "$KIT/tools/unoq_fake_features.c" || exit 3
cat > "$J/unoq_fake_features.json" <<JSON
{
  "file_format_version": "1.2.0",
  "layer": {
    "name": "VK_LAYER_UNOQ_fake_features",
    "type": "GLOBAL",
    "library_path": "$L/libunoq_fake_features.so",
    "api_version": "1.4.0",
    "implementation_version": "1",
    "description": "UNO Q A702: report D3D9-irrelevant features so DXVK accepts the GPU",
    "functions": { "vkNegotiateLoaderLayerInterfaceVersion": "vkNegotiateLoaderLayerInterfaceVersion" },
    "enable_environment": { "UNOQ_FAKE_FEATURES": "1" },
    "disable_environment": { "UNOQ_FAKE_FEATURES_DISABLE": "1" }
  }
}
JSON
UNOQ_FAKE_FEATURES=1 vulkaninfo 2>/dev/null </dev/null | sed -n '/^VkPhysicalDeviceFeatures:/,/^$/p' | grep -E 'depthBiasClamp|textureCompressionBC' | sed 's/^/  /'

echo "== 2. DXVK 설정 $C"
mkdir -p "${C%/*}"
cat > "$C" <<'CONF'
# UNO Q (DXVK d3d9): tile GPU 최적화, 게임 쪽 vsync 대기 없음, 30fps 상한
dxvk.tilerMode = True
d3d9.presentInterval = 0
d3d9.maxFrameRate = 30
CONF

echo "== 3. Steam 게임별 실행 옵션 (Steam 잠시 정지)"
V=$(ls -d "$HOME"/.local/share/Steam/userdata/*/config/localconfig.vdf 2>/dev/null | head -1)
[ -f "$V" ] || { echo "오류: localconfig.vdf 없음"; exit 4; }
OPTS="PROTON_USE_WINED3D=0 UNOQ_FAKE_FEATURES=1 ENABLE_GAMESCOPE_WSI=0 DXVK_CONFIG_FILE=$C %command%"
systemctl --user stop unoq-steam; sleep 5
cp -p "$V" "$V.unoq-bak-$(date +%m%d%H%M)"
python3 - "$V" "$APP" "$OPTS" <<'PY'
import sys
p, app, opts = sys.argv[1], sys.argv[2], sys.argv[3]
t = open(p, encoding="utf-8").read()
i = t.find('"%s"' % app)
if i == -1:
    sys.exit("app %s not in localconfig (start the game once first)" % app)
j = t.find("{", i); k = t.find("}", j); seg = t[j:k]
line_end = t.find("\n", j)
indent = t[line_end + 1:].split('"', 1)[0]
new = indent + '"LaunchOptions"\t\t"' + opts + '"\n'
if '"LaunchOptions"' in seg:
    s = t.find('"LaunchOptions"', j); e = t.find("\n", s)
    ls = t.rfind("\n", 0, s) + 1
    t = t[:ls] + new + t[e + 1:]
else:
    t = t[:line_end + 1] + new + t[line_end + 1:]
open(p, "w", encoding="utf-8").write(t)
print("  LaunchOptions:", opts)
PY
sync
systemctl --user start unoq-steam && echo "끝. Steam 다시 시작됨. 되돌리기: localconfig.vdf.unoq-bak-* 로 복원(Steam 정지 상태에서)"
