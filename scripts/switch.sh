#!/bin/bash
# Hand the T4 to one kernel driver, in the same boot.
#   switch.sh stock|rs|status
# Nothing is installed: a reboot always returns to the VM's own NVIDIA driver.
set -euo pipefail
. "$(dirname "$0")/common.sh"
SERVICES=(nvidia-persistenced google-cloud-ops-agent-opentelemetry-collector)   # both keep the card open
GPU=$(gpu)
loaded() { [ -d "/sys/module/$1" ]; }
remove() { for _ in $(seq 20); do loaded "$1" || return 0; sudo rmmod "$1" 2>/dev/null || sleep 1; done; loaded "$1" && die "$1 is still in use"; return 0; }
free_card() {
  local s h
  for s in "${SERVICES[@]}"; do sudo systemctl stop "$s" 2>/dev/null || true; done
  # Report other programs and stop here: they are not ours to end.
  h=$(sudo sh -c 'fuser /dev/nvidia* /dev/nvidia-rs* 2>/dev/null' || true)
  [ -z "${h// /}" ] || { ps -o pid,user,args -p "$(xargs <<<"$h" | tr ' ' ',')"; die "the programs above are using the GPU"; }
}
down() {
  local m
  free_card
  if loaded nvidia_rs; then
    sudo bash "$SRC/tools/bind_dev_nodes.sh" --unbind >/dev/null
    [ -e "/sys/bus/pci/drivers/nvidia_rs/$GPU" ] && echo "$GPU" | sudo timeout 60 tee /sys/bus/pci/drivers/nvidia_rs/unbind >/dev/null
    remove nvidia_rs
  fi
  # nvidia_rs can expose a compatibility link named nvidia_uvm, so it is unloaded first.
  for m in nvidia_uvm nvidia_drm nvidia_modeset nvidia; do remove "$m"; done
}
case "${1:-}" in
  stock)
    down
    sudo modprobe -a nvidia nvidia_uvm nvidia_modeset nvidia_drm
    for s in "${SERVICES[@]}"; do sudo systemctl start "$s" 2>/dev/null || true; done ;;
  rs)
    [ -f "$SRC/kernel-open/nvidia_rs.ko" ] || die "build first: scripts/setup.sh driver"
    [ -f "/lib/firmware/nvidia/$NV_LIBS/gsp_tu10x.bin" ] || die "firmware missing: scripts/setup.sh libs"
    # udev would load the stock driver again as soon as the card is free.
    sudo udevadm settle --timeout=10 || true
    sudo udevadm control --stop-exec-queue; trap 'sudo udevadm control --start-exec-queue' EXIT
    down
    H=$SRC/kernel-open/nvidia_rs_dma_retention.ko     # separate helper module in newer nvdriver trees
    if [ -f "$H" ] && ! loaded nvidia_rs_dma_retention; then sudo insmod "$H"; fi
    sudo insmod "$SRC/kernel-open/nvidia_rs.ko" pci_target="$GPU" runtime_engines=1 ga10x_gsp=1 \
      driver_version="$NV_LIBS" uvm_sysfs_compat=1 disable_cuda_p2="$P2"
    sudo bash "$SRC/tools/bind_dev_nodes.sh" --bind >/dev/null ;;
  status) ;;
  *) die "usage: $0 stock|rs|status" ;;
esac
echo "$GPU driver: $(bound)"
