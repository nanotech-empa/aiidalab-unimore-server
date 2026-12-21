#!/bin/bash
set -euo pipefail
[[ -w /dev/kvm && $(uname -m) == x86_64 ]] || { echo 'KVM access required'; exit 1; }
[[ ! -e hub/disk.qcow2 && ! -e compute/disk.qcow2 ]] || { echo "Existing disks: use start"; exit 1; }
if [[ ! -s layout ]]; then
python3 - <<'PY'
import os, pathlib, socket
available = os.sched_getaffinity(0)
pairs = set()
for cpu in available:
    loc = pathlib.Path(f'/sys/devices/system/cpu/cpu{cpu}/topology/thread_siblings_list')
    siblings = []
    for value in loc.read_text().strip().split(','):
        bounds = list(map(int, value.split('-')))
        siblings.extend(range(bounds[0], bounds[-1]+1))
    if len(siblings)==2 and set(siblings)<=available:
        pairs.add(tuple(siblings))
pairs = sorted(pairs)
if len(pairs)<18:
    raise SystemExit('Reference layout needs at least 18 physical SMT2 cores')
def mask(rows):
    return ','.join(str(cpu) for pair in rows for cpu in pair)
ports = [int(os.getenv(key, default)) for key,default in
         [('LAB_HUB_PORT',24220), ('LAB_COMPUTE_PORT',24221), ('LAB_HTTP_PORT',18088)]]
if len(set(ports))<3 or not all(1024<p<65536 for p in ports):
    raise SystemExit('Choose three distinct unprivileged ports')
for port in ports:
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', port))
with open('layout','x') as out:
    print(*ports, mask(pairs[:12]), mask(pairs[14:18]), file=out)
PY
fi
mkdir -p packages root
(
  cd packages
  apt-get -s --no-install-recommends install qemu-system-x86 qemu-utils genisoimage nginx > plan
  { awk '/^Inst / {print $2}' plan
    printf '%s\n' qemu-system-x86 qemu-system-common qemu-system-data qemu-utils seabios genisoimage nginx
  } | sort -u | xargs apt-get download
  for deb in *.deb; do dpkg-deb -x "$deb" ../root; done
)
LD_LIBRARY_PATH="$PWD/root/usr/lib/x86_64-linux-gnu" root/usr/bin/qemu-system-x86_64 --version
base=https://cloud-images.ubuntu.com/noble/current
img=noble-server-cloudimg-amd64.img
if [[ ! -e $img ]]; then
    for f in SHA256SUMS SHA256SUMS.gpg; do wget -nv -O "$f" "$base/$f"; done
    gpgv --keyring /usr/share/keyrings/ubuntu-cloudimage-keyring.gpg SHA256SUMS.gpg SHA256SUMS
    wget -nv -O "$img.part" "$base/$img"
    grep -F " *$img" SHA256SUMS | sed 's/$/.part/' | sha256sum --check
    mv "$img.part" "$img"
fi
gpgv --keyring /usr/share/keyrings/ubuntu-cloudimage-keyring.gpg SHA256SUMS.gpg SHA256SUMS
grep -F " *$img" SHA256SUMS | sha256sum --check
sha256sum "$img"
chart=jupyterhub-4.5.0.tgz
wget -nv -O "$chart" "https://jupyterhub.github.io/helm-chart/$chart"
echo "f8fbd92030a2d147618d8bfb8571c7a0715fc5b36ac16f185fdd99e31d7e04a1  $chart" | sha256sum -c -
touch prepared
