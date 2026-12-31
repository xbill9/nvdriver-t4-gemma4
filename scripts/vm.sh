#!/bin/bash
# The Compute Engine side. Run on your own machine.
#   vm.sh create     new Debian 13 N1 VM with one T4
#   vm.sh attach     turn an existing, stopped VM into an N1 with one T4
#   vm.sh start|stop|status
#   vm.sh login      open one shared SSH connection; answers OS Login two-factor once, lasts 4 hours
#   vm.sh run CMD    run a command over that connection
#   vm.sh push|pull  copy this repository to the VM | copy runs/ back
#   vm.sh guard      power the VM off after MAX_MINUTES
set -euo pipefail
. "$(dirname "$0")/common.sh"
G=(--zone "$ZONE" --project "$PROJECT"); SOCK=$HOME/.ssh/rig-$VM.sock
get() { gcloud compute instances describe "$VM" "${G[@]}" --format="value($1)"; }
up() { ssh -S "$SOCK" -O check rig 2>/dev/null || die "no shared connection: run 'make login' in a terminal first"; }
case "${1:-}" in
  create)
    gcloud compute instances create "$VM" "${G[@]}" --machine-type "$MACHINE_TYPE" \
      --accelerator type=nvidia-tesla-t4,count=1 --maintenance-policy TERMINATE \
      --image-family debian-13 --image-project debian-cloud --boot-disk-size 100GB --boot-disk-type pd-balanced \
      --no-shielded-secure-boot ;;
  attach)
    # Order matters: E2 accepts neither TERMINATE nor a GPU, so the machine type changes first.
    [ "$(get status)" = TERMINATED ] || die "$VM must be stopped"
    [ "$(get 'machineType.basename()')" = "$MACHINE_TYPE" ] || gcloud compute instances set-machine-type "$VM" "${G[@]}" --machine-type "$MACHINE_TYPE"
    gcloud compute instances set-scheduling "$VM" "${G[@]}" --maintenance-policy=TERMINATE
    curl -fsS -X POST -H "Authorization: Bearer $(gcloud auth print-access-token)" -H 'Content-Type: application/json' \
      "https://compute.googleapis.com/compute/v1/projects/$PROJECT/zones/$ZONE/instances/$VM/setMachineResources" \
      -d "{\"guestAccelerators\":[{\"acceleratorType\":\"projects/$PROJECT/zones/$ZONE/acceleratorTypes/nvidia-tesla-t4\",\"acceleratorCount\":1}]}" >/dev/null
    for _ in $(seq 20); do [[ "$(get 'guestAccelerators[].acceleratorType.basename()')" == *t4* ]] && break; sleep 2; done
    "$0" status ;;
  start|stop) gcloud compute instances "$1" "$VM" "${G[@]}" ;;
  status) get 'name,status,machineType.basename(),scheduling.onHostMaintenance,guestAccelerators[].acceleratorType.basename()' ;;
  login) gcloud compute ssh "$VM" "${G[@]}" -- -M -S "$SOCK" -o ControlPersist=4h -o ServerAliveInterval=30 -N -f; up; echo "connected" ;;
  run) shift; up; ssh -S "$SOCK" rig "$@" ;;
  push) up; tar -C "$ROOT" --exclude=.git --exclude=runs -cz . | ssh -S "$SOCK" rig 'mkdir -p ~/rig && tar -xz -C ~/rig' ;;
  pull) up; mkdir -p "$ROOT/runs"; ssh -S "$SOCK" rig 'tar -C ~/rig -cz runs' | tar -xz -C "$ROOT" ;;
  guard) up; ssh -S "$SOCK" rig "for _ in \$(seq 60); do sudo shutdown -h +$MAX_MINUTES && exit; echo 'waiting: a package upgrade blocks shutdown'; sleep 10; done; exit 1" ;;
  *) sed -n '2,11p' "$0"; exit 2 ;;
esac
