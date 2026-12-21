# Destructive to in-memory state. Execute only on an unused disposable pilot.
[[ ${CONFIRM_DISPOSABLE:-} == yes && -s last-uuid ]] || {
    echo 'Only after test, on a fresh lab with CONFIRM_DISPOSABLE=yes.'; exit 1; }
source "$REPO/lib/open.sh"
[[ -z $(compute 'squeue -h' || echo unknown) ]] || exit 1
[[ -z $(echo 'verdi process list --raw -P process_state --limit 1' | pod || echo unknown) ]] || exit 1
uid() { hub 'sudo microk8s kubectl -n unimore get pod jupyter-pilot -o jsonpath="{.metadata.uid}"'; }
volume() { hub 'sudo microk8s kubectl -n unimore get pvc claim-pilot -o jsonpath="{.spec.volumeName}"'; }
previous=$(uid)
disk=$(volume)
[[ -n $previous && -n $disk ]]
web stop
for i in {1..60}; do
    if [[ -z $(hub 'sudo microk8s kubectl -n unimore get pod jupyter-pilot --ignore-not-found -o name' || echo unknown) ]]; then break; fi
    sleep 2
done
bash "$REPO/lab" connect
[[ $(uid) != "$previous" && $(volume) == "$disk" ]]
uuid=$(cat last-uuid)
[[ $uuid =~ ^[a-f0-9-]{36}$ ]]
echo "verdi process show $uuid" | pod | grep -F 'Finished [0]'
echo 'New pod, same volume, original process and SSH access verified'
bash "$REPO/lab" test
