#!/bin/bash
set -euo pipefail
[[ $(hostname) == lab-compute && $EUID = 0 ]]
export DEBIAN_FRONTEND=noninteractive
apt-get -o Acquire::ForceIPv4=true update
apt-get -o Acquire::ForceIPv4=true install --no-install-recommends -y munge slurm-wlm mariadb-server slurmdbd
slurmd -C
install -m644 slurm.conf cgroup.conf /etc/slurm/
install -d -o slurm -g slurm -m 755 /var/lib/slurm/slurmctld
install -d -m755 /var/lib/slurm/slurmd
systemctl enable --now munge slurmctld slurmd
if ! id pilot >/dev/null 2>&1; then useradd -m -s /bin/bash pilot; fi
install -d -m700 -o pilot -g pilot /scratch/pilot /home/pilot/.ssh
bash accounting.sh
