# shellcheck shell=bash
# Sourced by the other scripts.
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=../rig.env
. "$ROOT/rig.env"
export PATH="$PATH:/usr/sbin:/sbin"     # modinfo, rmmod and shutdown on Debian
# shellcheck disable=SC2034  # used by the scripts that source this file
SRC=$WORK/nvdriver; LIBDIR=$WORK/lib-$NV_LIBS; RUNDIR=$WORK/$NV_LIBS
die() { echo "error: $*" >&2; exit 1; }
gpu() {  # full PCI address of the Tesla T4
  local a; a=$(lspci -Dn -d 10de:1eb8 | awk '{print $1}')
  [ "$(wc -w <<<"$a")" = 1 ] || die "expected one Tesla T4 (10de:1eb8), found: ${a:-none}"
  echo "$a"
}
bound() { basename "$(readlink "/sys/bus/pci/devices/$(gpu)/driver" 2>/dev/null)" 2>/dev/null; }
rs_env() { export PATH="$RUNDIR:$PATH" LD_LIBRARY_PATH="$LIBDIR"; }   # NVIDIA's 580 tools and libraries
