#!/bin/bash
# Solo nella VM di prova UNIMORE, subito dopo l'installazione di MariaDB e slurmdbd.
set -eu
test "$(hostname)" = lab-compute
test "$(id -u)" -eq 0
cat > /etc/mysql/mariadb.conf.d/90-unimore.cnf <<'SQL'
[mariadb]
innodb_buffer_pool_size=1024M
innodb_lock_wait_timeout=900
SQL
systemctl enable mariadb
systemctl restart mariadb
mariadb <<'SQL'
CREATE DATABASE IF NOT EXISTS slurm_acct_db;
CREATE USER IF NOT EXISTS 'slurm'@'localhost' IDENTIFIED VIA unix_socket;
GRANT ALL ON slurm_acct_db.* TO 'slurm'@'localhost';
SQL
runuser -u slurm -- mariadb slurm_acct_db -e 'select current_user()'
install -o slurm -g slurm -m 600 /dev/null /etc/slurm/slurmdbd.conf
cat >/etc/slurm/slurmdbd.conf <<'CFG'
AuthType=auth/munge
DbdHost=localhost
DbdAddr=127.0.0.1
SlurmUser=slurm
PidFile=/var/lib/slurm/slurmctld/slurmdbd.pid
StorageType=accounting_storage/mysql
StorageHost=localhost
StorageLoc=slurm_acct_db
StorageUser=slurm
CFG
sed -i 's|^AccountingStorageType=accounting_storage/none$|AccountingStorageType=accounting_storage/slurmdbd\nAccountingStorageHost=localhost|' /etc/slurm/slurm.conf
systemctl enable slurmdbd
systemctl restart slurmdbd
for i in {1..20}; do sacctmgr -n list cluster >/dev/null 2>&1 && break; sleep 1; done
sacctmgr -i add cluster unimore
sacctmgr -i add account laboratorio Cluster=unimore Description=Pilota Organization=UNIMORE
sacctmgr -i add user pilot Account=laboratorio Cluster=unimore
systemctl restart slurmctld
systemctl restart slurmd
sinfo
sacctmgr -n list assoc format=Cluster,Account,User
