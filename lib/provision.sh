# Executed only in a freshly created environment.
[[ ! -e provisioned ]] || { echo 'Already provisioned'; exit 0; }
tar -cf - -C "$REPO/guest" compute.sh accounting.sh slurm.conf cgroup.conf |
    compute 'tar xf - && sudo bash compute.sh' >compute/install.log 2>&1 &
job=$!
tar -cf - jupyterhub-4.5.0.tgz -C "$REPO/guest" values.yaml hub.sh |
    hub 'tar xf - && sudo bash hub.sh' >hub/install.log 2>&1 ||
    { echo 'See hub/install.log'; wait "$job"; exit 1; }
wait "$job" || { echo 'See compute/install.log'; exit 1; }
if [[ ! -s hub/pilot-password ]]; then
    openssl rand -hex 24 | tr -d '\n' >hub/pilot-password
fi
hub 'sudo microk8s kubectl -n unimore get secret unimore-test >/dev/null 2>&1 ||
    sudo microk8s kubectl -n unimore create secret generic unimore-test --from-file=password=/dev/stdin' <hub/pilot-password
hub 'sudo microk8s helm3 upgrade --install unimore ./jupyterhub-4.5.0.tgz -n unimore -f values.yaml --timeout 12m --wait' >>hub/install.log 2>&1
touch provisioned
echo 'Hub and Slurm installed'
