#!/bin/bash
# Nel pod di test, dopo lo scambio delle chiavi pubbliche.
set -eu
verdi computer setup -n -L unimore-cluster -H unimore-cluster -T core.ssh -S core.slurm \
  --mpiprocs-per-machine 4 -m 'srun -n {tot_num_mpiprocs}' -w '/scratch/{username}/aiida'
verdi computer configure core.ssh -n unimore-cluster --username pilot \
  --key-filename /home/jovyan/.ssh/id_rsa --no-allow-agent --no-look-for-keys \
  --load-system-host-keys --key-policy RejectPolicy --safe-interval 2
verdi computer test unimore-cluster
