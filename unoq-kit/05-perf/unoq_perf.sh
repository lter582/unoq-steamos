#!/bin/sh
# UNO Q 최고 성능 모드 (실측값 기준: QRB2210, Debian 13, 커널 6.16.7)
#   sudo sh unoq_perf.sh on       CPU/GPU 최대 클럭 고정, zram 스왑 추가(zstd 우선), 메모리/IO 조정, fwupd·ModemManager 중지
#   sudo sh unoq_perf.sh on-max   on + CPU 깊은 절전(cpu-sleep-0) 끄기 + docker·containerd·arduino-app-cli·arduino-router(-serial) 중지
#                                 (on-max 동안 Arduino App Lab / MCU 라우터 동작 안 함)
#   sudo sh unoq_perf.sh off      켜기 전 상태로 복원
#        sh unoq_perf.sh status   현재 상태 (sudo 불필요)
# 모든 변경은 실행 중에만 유효(설정 파일 수정 없음). 재부팅하면 기본값으로 돌아감.
# 발열 보호(thermal trip 90/95/110°C)는 건드리지 않음. 뜨거워지면 커널이 알아서 클럭을 내림.
umask 022
set -u
ST=/run/unoq-perf
CPUF=/sys/devices/system/cpu/cpufreq
GPU=/sys/class/devfreq/5900000.gpu
SVC_ON="fwupd.service ModemManager.service"
SVC_MAX="docker.socket docker.service containerd.service arduino-app-cli.service arduino-router.service arduino-router-serial.service"
SWAPPINESS=150
READ_AHEAD=512

w() { # 경로 값
  if echo "$2" > "$1" 2>/dev/null; then return 0; fi
  echo "  (실패) $1 <- $2"; return 1
}
need_root() { [ "$(id -u)" = 0 ] || { echo "sudo 로 실행하세요: sudo sh $0 $1"; exit 1; }; }
mnt_loop() { findmnt -no SOURCE /mnt/steamos 2>/dev/null | sed -n 's#^/dev/\(loop[0-9]*\)$#\1#p'; }
wifi_dev() { for n in /sys/class/net/*/wireless; do [ -d "$n" ] && basename "$(dirname "$n")" && return; done; }

save_state() {
  [ -f $ST/saved ] && return 0
  mkdir -p $ST
  for p in $CPUF/policy*; do echo "$p $(cat $p/scaling_governor)"; done > $ST/cpu_gov
  for s in /sys/devices/system/cpu/cpu[0-9]*/cpuidle/state[1-9]*; do
    [ -f "$s/disable" ] && echo "$s $(cat $s/disable)"
  done > $ST/cpuidle
  [ -d $GPU ] && echo "$(cat $GPU/min_freq)" > $ST/gpu_min
  echo "swappiness $(cat /proc/sys/vm/swappiness)" > $ST/vm
  echo "page-cluster $(cat /proc/sys/vm/page-cluster)" >> $ST/vm
  : > $ST/ra
  for b in mmcblk0 $(mnt_loop); do
    f=/sys/block/$b/queue/read_ahead_kb; [ -f $f ] && echo "$f $(cat $f)" >> $ST/ra
  done
  : > $ST/services
  touch $ST/saved
}

cpu_on() {
  for p in $CPUF/policy*; do w $p/scaling_governor performance; done
  echo "  CPU: performance ($(cat $CPUF/policy0/scaling_max_freq) kHz 고정)"
}

gpu_on() {
  [ -d $GPU ] || { echo "  GPU devfreq 없음 - 건너뜀"; return; }
  max=$(tr ' ' '\n' < $GPU/available_frequencies | grep -E '^[0-9]+$' | sort -n | tail -1)
  w $GPU/max_freq "$max"; w $GPU/min_freq "$max"
  echo "  GPU: 최소=최대=$max Hz (현재 $(cat $GPU/cur_freq))"
}

cpuidle_off() {
  for s in /sys/devices/system/cpu/cpu[0-9]*/cpuidle/state[1-9]*; do
    [ -f "$s/disable" ] && w "$s/disable" 1
  done
  echo "  cpuidle: WFI 외 절전 상태 끔 (깨어나는 지연 666us 제거, 대기 전력/발열 증가)"
}

vm_on() {
  w /proc/sys/vm/swappiness $SWAPPINESS
  w /proc/sys/vm/page-cluster 0
  echo "  메모리: swappiness=$SWAPPINESS page-cluster=0 (zram 에 맞춤)"
}

zram_on() {
  if [ -f $ST/zram_dev ]; then echo "  zram: 이미 추가됨 ($(cat $ST/zram_dev))"; return; fi
  [ -e /sys/class/zram-control/hot_add ] || { echo "  zram hot_add 없음 - 건너뜀"; return; }
  id=$(cat /sys/class/zram-control/hot_add) || { echo "  zram 장치 추가 실패"; return; }
  d=/sys/block/zram$id
  alg=""
  avail=$(tr -d '[]' < $d/comp_algorithm)
  for want in zstd lz4 lzo-rle lzo; do
    for a in $avail; do [ "$a" = "$want" ] && { alg=$a; break 2; }; done
  done
  [ -n "$alg" ] && w $d/comp_algorithm "$alg"
  w $d/disksize "$(awk '/^MemTotal/{print $2*1024}' /proc/meminfo)"
  i=0; while [ ! -b /dev/zram$id ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
  if mkswap /dev/zram$id >/dev/null 2>&1 && swapon -p 32767 /dev/zram$id; then
    echo "zram$id" > $ST/zram_dev
    echo "  zram: zram$id 추가 ($alg, 디스크 크기 $(($(cat $d/disksize)/1048576))MiB, 우선순위 최고) / 사용 가능 알고리즘: $avail"
  else
    echo "  zram: zram$id 스왑 켜기 실패 - 제거"; echo "$id" > /sys/class/zram-control/hot_remove 2>/dev/null
  fi
}

ra_on() {
  for b in mmcblk0 $(mnt_loop); do
    f=/sys/block/$b/queue/read_ahead_kb; [ -f $f ] && w $f $READ_AHEAD
  done
  echo "  IO: read_ahead_kb=$READ_AHEAD (mmcblk0 $(mnt_loop))"
}

wifi_on() {
  command -v iw >/dev/null 2>&1 || { echo "  Wi-Fi: iw 없음 - 절전 설정 건너뜀"; return; }
  dev=$(wifi_dev); [ -n "$dev" ] || return
  if iw dev "$dev" get power_save 2>/dev/null | grep -q ': on'; then
    iw dev "$dev" set power_save off && echo "$dev" > $ST/wifi_ps && echo "  Wi-Fi: $dev 절전 끔 (다운로드/스트리밍 지연 감소)"
  else
    echo "  Wi-Fi: $dev 절전 이미 꺼짐"
  fi
}

svc_stop() {
  for s in $1; do
    if systemctl is-active --quiet "$s"; then
      systemctl stop "$s" && echo "$s" >> $ST/services && echo "  서비스 중지: $s"
    fi
  done
}

do_on() { # on | on-max
  need_root "$1"
  if [ -f $ST/mode ]; then
    if [ "$(cat $ST/mode)" = on ] && [ "$1" = on-max ]; then
      echo "===== on -> on-max 올리기 ====="
      cpuidle_off; svc_stop "$SVC_MAX"
      echo on-max > $ST/mode
      echo; do_status; exit 0
    fi
    echo "이미 $(cat $ST/mode) 상태입니다. 바꾸려면: sudo sh $0 off 후 다시 실행"; exit 1
  fi
  save_state
  echo "===== $1 켜기 ====="
  cpu_on; gpu_on; vm_on; zram_on; ra_on; wifi_on
  svc_stop "$SVC_ON"
  if [ "$1" = on-max ]; then cpuidle_off; svc_stop "$SVC_MAX"; fi
  echo "$1" > $ST/mode
  echo; do_status
}

do_off() {
  need_root off
  [ -f $ST/saved ] || { echo "켜진 적 없음 (또는 재부팅으로 이미 기본값)"; exit 0; }
  echo "===== 복원 ====="
  keep=0
  for s in $(tac $ST/services 2>/dev/null); do systemctl start "$s" && echo "  서비스 시작: $s"; done
  if [ -f $ST/zram_dev ]; then
    z=$(cat $ST/zram_dev)
    if swapoff /dev/$z; then echo "${z#zram}" > /sys/class/zram-control/hot_remove; rm -f $ST/zram_dev; echo "  zram: $z 제거"
    else keep=1; echo "  zram: $z 스왑 끄기 실패(메모리 부족?) - 남겨둠. 메모리 여유 생기면 다시 off"; fi
  fi
  [ -f $ST/wifi_ps ] && iw dev "$(cat $ST/wifi_ps)" set power_save on && echo "  Wi-Fi: 절전 다시 켬"
  while read -r k v; do w /proc/sys/vm/$k "$v"; done < $ST/vm
  while read -r f v; do w "$f" "$v"; done < $ST/ra
  [ -f $ST/gpu_min ] && w $GPU/min_freq "$(cat $ST/gpu_min)"
  while read -r s v; do w "$s/disable" "$v"; done < $ST/cpuidle
  while read -r p g; do w "$p/scaling_governor" "$g"; done < $ST/cpu_gov
  if [ $keep = 1 ]; then rm -f $ST/mode $ST/services $ST/wifi_ps; echo "  나머지는 복원됨 (zram 기록만 남김)"; exit 1; fi
  rm -rf $ST
  echo "  완료"; echo; do_status
}

do_status() {
  echo "===== 상태: $(cat $ST/mode 2>/dev/null || echo 기본) ====="
  for p in $CPUF/policy*; do
    echo "CPU $(basename $p) [$(cat $p/related_cpus)]: $(cat $p/scaling_governor) 현재 $(cat $p/scaling_cur_freq) / 최대 $(cat $p/scaling_max_freq) kHz"
  done
  printf 'cpuidle 끔 여부(cpu0..):'; for s in /sys/devices/system/cpu/cpu[0-9]*/cpuidle/state1/disable; do [ -f "$s" ] && printf ' %s' "$(cat $s)"; done; echo
  [ -d $GPU ] && echo "GPU: $(cat $GPU/governor) 최소 $(cat $GPU/min_freq) 현재 $(cat $GPU/cur_freq) 최대 $(cat $GPU/max_freq)"
  printf '온도:'; for z in /sys/class/thermal/thermal_zone*; do
    t=$(cat $z/temp 2>/dev/null) || continue; printf ' %s=%s' "$(cat $z/type)" "$((t/1000))"; done; echo " (°C)"
  printf '냉각(스로틀) 단계:'; for c in /sys/class/thermal/cooling_device*; do printf ' %s=%s/%s' "$(cat $c/type)" "$(cat $c/cur_state)" "$(cat $c/max_state)"; done 2>/dev/null; echo
  echo "메모리: swappiness=$(cat /proc/sys/vm/swappiness) page-cluster=$(cat /proc/sys/vm/page-cluster)"
  awk 'NR>1{printf "  스왑 %s %dMiB 사용 %dMiB 우선순위 %s\n", $1, $3/1024, $4/1024, $5}' /proc/swaps
  for z in /sys/block/zram*; do [ -f $z/comp_algorithm ] && echo "  $(basename $z): $(cat $z/comp_algorithm)"; done
  echo "read_ahead_kb: mmcblk0=$(cat /sys/block/mmcblk0/queue/read_ahead_kb)$(l=$(mnt_loop); [ -n "$l" ] && echo " $l=$(cat /sys/block/$l/queue/read_ahead_kb)")"
  printf '서비스:'; for s in $SVC_ON $SVC_MAX; do printf ' %s=%s' "${s%.service}" "$(systemctl is-active $s 2>/dev/null)"; done; echo
  free -m | awk 'NR==2{print "RAM: 사용 " $3 "MiB / 가용 " $7 "MiB / 전체 " $2 "MiB"}'
}

case "${1:-status}" in
  on|on-max) do_on "$1" ;;
  off) do_off ;;
  status) do_status ;;
  *) echo "사용법: sudo sh $0 {on|on-max|off|status}"; exit 1 ;;
esac
