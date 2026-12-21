#!/bin/bash
# Pilot KVM rootless. Eseguire nella directory privata di stato, mai come root.
set -euo pipefail
umask 077
[[ $EUID -ne 0 ]]
base=$PWD
[[ -f prepared ]] || exit 1
export LD_LIBRARY_PATH="$base/root/usr/lib/x86_64-linux-gnu"
export PATH="$base/root/usr/bin:$PATH"
name=$1
case "$name" in
  hub) port=$HUB_PORT; mask=$HUB_MASK; cores=12; ram=88G; size=110G; ip=1; server=on ;;
  compute) port=$COMPUTE_PORT; mask=$COMPUTE_MASK; cores=4; ram=8G; size=32G; ip=2; server=off ;;
  *) exit 2 ;;
esac
mkdir -p "$name"; cd "$name"
case ${2:-} in
  ssh) shift 2; exec ssh -F /dev/null -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$PWD/known_hosts" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 -i admin -p "$port" ubuntu@127.0.0.1 "$@" ;;
  start) ;;
  *) echo "vm.sh {hub|compute} start oppure ssh [comando]"; exit 2 ;;
esac
if [[ -f pid ]] && kill -0 "$(cat pid)" 2>/dev/null; then echo "VM già attiva"; exit 1; fi
if [[ ! -e disk.qcow2 ]]; then
  ssh-keygen -q -t ed25519 -N '' -f admin -C pilot-admin
  ssh-keygen -q -t ed25519 -N '' -f hostkey -C unimore-"$name"
  echo "[127.0.0.1]:$port $(cat hostkey.pub)" >known_hosts
  printf 'instance-id: lab-%s-01\nlocal-hostname: lab-%s\n' "$name" "$name" >meta-data
  cat >user-data <<CFG
#cloud-config
ssh_pwauth: false
disable_root: true
ssh_authorized_keys:
 - $(cat admin.pub)
ssh_keys:
  ed25519_private: |
$(sed 's/^/    /' hostkey)
  ed25519_public: $(cat hostkey.pub)
CFG
  cat >network-config <<CFG
version: 2
ethernets:
  uplink:
    match: {macaddress: '52:54:00:ab:01:0$ip'}
    dhcp4: true
  internal:
    optional: true
    match: {macaddress: '52:54:00:ab:02:0$ip'}
    addresses: [192.168.241.$ip/30]
CFG
  genisoimage -quiet -o seed.iso -volid cidata -joliet -rock user-data meta-data network-config
  qemu-img create -q -f qcow2 -F qcow2 -b "$base/noble-server-cloudimg-amd64.img" disk.qcow2 "$size"
fi
nic="stream,id=internal,server=$server,addr.type=unix,addr.path=$base/lan"
if [[ $server == off ]]; then nic="$nic,reconnect=2"; fi
exec taskset -c "$mask" qemu-system-x86_64 -name "unimore-$name" -machine q35,accel=kvm -cpu host \
 -smp "sockets=1,cores=$cores,threads=2" -m "$ram" -display none -vga none -nodefaults \
 -L "$base/root/usr/share/qemu" -bios "$base/root/usr/share/seabios/bios-256k.bin" \
 -drive file=disk.qcow2,if=virtio,format=qcow2,discard=unmap -drive file=seed.iso,if=virtio,format=raw,readonly=on \
 -netdev "user,id=nat,hostfwd=tcp:127.0.0.1:$port-:22" -device "virtio-net-pci,netdev=nat,mac=52:54:00:ab:01:0$ip,romfile=" \
 -netdev "$nic" -device "virtio-net-pci,netdev=internal,mac=52:54:00:ab:02:0$ip,romfile=" \
 -pidfile pid -serial file:console.log -monitor none -daemonize
