#!/bin/sh
# SteamOS 직접 부팅 준비 (sudo 로 실행). Debian 기본 부팅·Debian 루트는 바꾸지 않는다.
#   sudo sh native_prepare.sh            쓰기 층(native/upper) 설정 + ESP 에 "시험용" 부팅 항목 추가
#   sudo sh native_prepare.sh remove     ESP 의 시험용 항목·initrd 제거 (native/ 폴더는 남김)
# 전제: SteamOS 이미지가 /mnt/steamos 에 마운트돼 있고, make_initrd.sh 로 initrd 를 만들어 둠.
#       steam_home_prepare.sh 로 SteamOS 의 /home(Steam 클라이언트 포함)을 만들어 둠.
# 한 번만 SteamOS 로 부팅: sudo sh steamos_once.sh  (이 보드는 EFI 변수 쓰기가 막혀 systemctl --boot-loader-entry 가 안 됨)
#   (그 다음 부팅·전원 재투입은 다시 Debian. 조립 실패 시 initramfs 가 자동으로 Debian 으로 계속 부팅)
set -eu
umask 022
[ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0"; exit 1; }
H=/home/arduino/unoq-steam
KIT=$H/native-kit
N=$H/native
IMGMNT=/mnt/steamos
M=/mnt/sos-native
ESP=/boot/efi
ESPD=$ESP/unoq-steamos
ENTRY=$ESP/loader/entries/unoq-steamos.conf
KV=$(uname -r)

if [ "${1:-}" = remove ]; then
  rm -f "$ENTRY"; rm -rf "$ESPD"; echo "ESP 의 시험용 항목·initrd 제거함 ($N 는 남김)"; exit 0
fi
mountpoint -q "$IMGMNT" || { echo "먼저 이미지를 마운트: sudo mount -o loop,ro,noatime $H/steamos/rootfs.img $IMGMNT"; exit 2; }
[ -s "$KIT/out/initrd-steamos.img" ] || { echo "initrd 없음: sh $KIT/make_initrd.sh 먼저"; exit 2; }
[ -x "$H/steamos/state/home/steamos/.local/share/Steam/RUNSTEAM_unoq.sh" ] || { echo "Steam 홈 없음: sh $KIT/steam_home_prepare.sh 먼저 (sudo 없이)"; exit 2; }
DEBENTRY=$(ls $ESP/loader/entries/*-"$KV".conf 2>/dev/null | head -1)
[ -n "$DEBENTRY" ] || { echo "Debian 부팅 항목을 못 찾음"; exit 2; }

echo "== 1. 쓰기 층 마운트 ($N/upper 위에 overlay 를 $M 로)"
mkdir -p "$N/upper" "$N/work" "$M"
chown root:root "$N" "$N/upper" "$N/work"; chmod 755 "$N" "$N/upper"
mountpoint -q "$M" && umount "$M"
mount -t overlay overlay -o "lowerdir=$IMGMNT,upperdir=$N/upper,workdir=$N/work" "$M"
trap 'umount "$M" 2>/dev/null || true' EXIT

echo "== 2. 기본 설정: fstab, hostname, LSE 에뮬레이션"
cat > "$M/etc/fstab" <<'EOF'
# UNO Q native SteamOS: / 는 initramfs 가 이미지+overlay 로 구성, /home 은 Steam 데이터 bind.
# SteamOS 전용 파티션셋(by-partsets) 항목은 이 보드에 없으므로 비움.
EOF
echo unoq-steamos > "$M/etc/hostname"
# machine-id 를 미리 만들어 "첫 부팅" 처리(systemd-firstboot 의 콘솔 입력 대기 등)를 피함
systemd-machine-id-setup --root="$M" >/dev/null 2>&1 || true
[ -s "$M/etc/machine-id" ] && ! grep -q uninitialized "$M/etc/machine-id" || { od -An -N16 -tx1 /dev/urandom | tr -d ' \n' > "$M/etc/machine-id"; echo >> "$M/etc/machine-id"; }
echo "  machine-id: $(cat "$M/etc/machine-id")"
systemctl --root="$M" mask systemd-firstboot.service >/dev/null 2>&1 || true
install -d -m 755 "$M/etc/unoq-lse"
install -m 755 "$H/lse-emu/liblse_emu_auto.so" "$M/etc/unoq-lse/liblse_emu.so"
echo /etc/unoq-lse/liblse_emu.so > "$M/etc/ld.so.preload"

echo "== 3. Wi-Fi: Debian 연결 설정 복사 (비밀번호가 필요한데 저장 안 된 설정은 제외)"
install -d -m 700 "$M/etc/NetworkManager/system-connections"
for f in /etc/NetworkManager/system-connections/*.nmconnection; do
  [ -f "$f" ] || continue
  if grep -q '^key-mgmt=wpa-psk' "$f" && ! grep -q '^psk=' "$f"; then
    echo "  건너뜀(비밀번호 없음): $(basename "$f")"; continue
  fi
  install -m 600 "$f" "$M/etc/NetworkManager/system-connections/"
  echo "  복사: $(basename "$f")"
done

echo "== 4. Qualcomm 보조 서비스 (모뎀 DSP·Wi-Fi 에 필요: rmtfs, tqftpserv) - Debian 바이너리 + libqrtr"
install -d "$M/usr/local/bin" "$M/usr/local/lib/unoq"
install -m 755 /usr/bin/rmtfs /usr/bin/tqftpserv "$M/usr/local/bin/"
cp -a /usr/lib/aarch64-linux-gnu/libqrtr.so.1* "$M/usr/local/lib/unoq/"
cat > "$M/etc/systemd/system/unoq-rmtfs.service" <<'EOF'
[Unit]
Description=Qualcomm remotefs service (Debian rmtfs, UNO Q)
Before=NetworkManager.service
[Service]
Environment=LD_LIBRARY_PATH=/usr/local/lib/unoq
ExecStart=/usr/local/bin/rmtfs -r -P -s
Restart=always
RestartSec=1
[Install]
WantedBy=multi-user.target
EOF
cat > "$M/etc/systemd/system/unoq-tqftpserv.service" <<'EOF'
[Unit]
Description=QRTR TFTP service (Debian tqftpserv, UNO Q)
[Service]
Environment=LD_LIBRARY_PATH=/usr/local/lib/unoq
ExecStart=/usr/local/bin/tqftpserv
Restart=always
[Install]
WantedBy=multi-user.target
EOF
systemctl --root="$M" enable unoq-rmtfs.service unoq-tqftpserv.service

echo "== 5. 보드 전용 커널 모듈 (binfmt_misc 패치판, ntsync) 자동 로드"
cat > "$M/etc/systemd/system/unoq-kmods.service" <<'EOF'
[Unit]
Description=Load UNO Q out-of-tree modules (binfmt_misc, ntsync)
DefaultDependencies=no
After=local-fs.target
Before=sysinit.target proc-sys-fs-binfmt_misc.automount proc-sys-fs-binfmt_misc.mount systemd-binfmt.service
ConditionPathExists=/mnt/homepart/unoq-steam/kmod
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=-/usr/bin/insmod /mnt/homepart/unoq-steam/kmod/binfmt_misc/binfmt_misc.ko
ExecStart=-/usr/bin/insmod /mnt/homepart/unoq-steam/kmod/ntsync/ntsync.ko
[Install]
WantedBy=sysinit.target
EOF
systemctl --root="$M" enable unoq-kmods.service

echo "== 6. SSH (키 로그인만, Debian 과 같은 호스트 키 -> 같은 보드로 인식)"
install -d -m 755 "$M/etc/ssh/sshd_config.d"
cat > "$M/etc/ssh/sshd_config.d/10-unoq.conf" <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
for k in /etc/ssh/ssh_host_*_key; do install -m 600 "$k" "$M/etc/ssh/"; install -m 644 "$k.pub" "$M/etc/ssh/"; done
systemctl --root="$M" enable sshd.service

echo "== 7. Steam Frame·VR 전용 서비스 끄기 (이 보드에 없는 하드웨어)"
for u in deckard-charger deckard-power-monitor deckard-audio-setup deckard-boot-images deckard-fan-control \
         deckard-fpga deckard-fpga-resume deckard-led-control deckard-typec-logger dsp_service gpu-trace \
         iris-driver-rebind setubootenv softapmanager steam-video-codec-setup steamvr-program-ble \
         steamvr-set-kernel-thread-priorities steamvr-v4l2loopback steamos-boot firewalld; do
  systemctl --root="$M" mask "$u.service" >/dev/null 2>&1 && echo "  mask: $u" || true
done

echo "== 8. steamos 사용자 비밀번호 (native 에서 sudo 에 사용, 직접 입력)"
if grep -q '^steamos:[!*]*:' "$M/etc/shadow"; then
  HASH=$(openssl passwd -6) || { echo "  비밀번호 설정 건너뜀"; HASH=""; }
  if [ -n "$HASH" ]; then
    awk -F: -v OFS=: -v h="$HASH" '$1=="steamos"{$2=h} {print}' "$M/etc/shadow" > "$M/etc/shadow.new"
    chmod 600 "$M/etc/shadow.new"; mv -f "$M/etc/shadow.new" "$M/etc/shadow"; echo "  설정함"
  fi
else
  echo "  이미 비밀번호가 있음 (바꾸지 않음)"
fi

echo "== 9. ESP 에 시험용 부팅 항목 (기본 부팅은 Debian 그대로)"
LINUX=$(awk '$1=="linux"{print $2}' "$DEBENTRY")
OPTS=$(awk '$1=="options"{$1=""; print}' "$DEBENTRY" | sed 's/systemd\.machine_id=[^ ]*//')
install -d "$ESPD"
install -m 644 "$KIT/out/initrd-steamos.img" "$ESPD/initrd-steamos.img"
cat > "$ENTRY" <<EOF
title      SteamOS native (UNO Q test)
version    $KV
sort-key   zz-unoq-steamos
options    $OPTS unoq.steamos=1 init=/usr/lib/systemd/systemd systemd.unit=multi-user.target
linux      $LINUX
initrd     /unoq-steamos/initrd-steamos.img
EOF
sed -i 's/  */ /g' "$ENTRY"
cat "$ENTRY"
echo "기본 항목: $(grep '^default' $ESP/loader/loader.conf)"
bootctl list --no-pager 2>/dev/null | grep -E "title|id:" | head -8 || true
sync
echo
echo "준비 끝. 한 번만 SteamOS 로 부팅하려면:"
echo "  sudo sh $KIT/steamos_once.sh"
echo "되돌리기: sudo sh $0 remove   (native/upper 를 지우려면: sudo rm -rf $N)"
