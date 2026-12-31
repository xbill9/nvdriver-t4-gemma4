#!/bin/bash
# First light on whichever driver holds the card: nvidia-smi, a verified CUDA kernel, kernel log errors.
set -euo pipefail
. "$(dirname "$0")/common.sh"
D=$(bound); CUDA=libcuda.so.1
case $D in nvidia_rs) rs_env; CUDA=$LIBDIR/libcuda.so.1 ;; nvidia) ;; *) die "no NVIDIA driver holds the card (${D:-none})" ;; esac
echo "driver module: $D"
nvidia-smi --query-gpu=name,driver_version,pstate,clocks.max.sm,clocks.max.mem,power.limit,memory.total --format=csv
O=$(python3 "$ROOT/scripts/cudatest.py" "$CUDA") || die "CUDA check failed: $O"
echo "$O"
grep -q 'mismatches: 0$' <<<"$O" || die "CUDA check found wrong results"
E=$(sudo dmesg | grep -iE 'xid|oops|BUG:|mmu fault' || true)
[ -z "$E" ] || { echo "$E"; die "GPU errors in the kernel log"; }
echo "kernel log: no GPU errors"
