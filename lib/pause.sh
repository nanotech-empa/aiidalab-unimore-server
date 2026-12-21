# A stop discards unsaved work. Never use as an unattended idle culler.
[[ ${CONFIRM_DISPOSABLE:-} == yes ]] || { echo 'Read the stop instructions first'; exit 1; }
source "$REPO/lib/open.sh"
[[ -z $(compute 'squeue -h' || echo unknown) ]] || exit 1
[[ -z $(echo 'verdi process list --raw -P process_state --limit 1' | pod || echo unknown) ]] || exit 1
web stop
for i in {1..60}; do
    if [[ -z $(hub 'sudo microk8s kubectl -n unimore get pod jupyter-pilot --ignore-not-found -o name' || echo unknown) ]]; then
        echo 'Pilot user server stopped'
        return 0
    fi
    sleep 2
done
echo 'Timed out waiting for the user server to stop' >&2
exit 1
