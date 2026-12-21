source "$REPO/lib/open.sh"
web spawn
for i in {1..120}; do
    if hub 'sudo microk8s kubectl -n unimore get pod jupyter-pilot' >/dev/null 2>&1; then break; fi
    sleep 3
done
hub 'sudo microk8s kubectl -n unimore wait --for=condition=Ready pod/jupyter-pilot --timeout=900s'
web check
pod <<'POD'
python -V
python -m pip check
python -c "from importlib.metadata import version; print({x:version(x) for x in ('aiida-core','aiidalab','ipywidgets')})"
test "$(cat /sys/fs/cgroup/memory.max)" = 8589934592
awk '$1 != 2*$2 { exit 1 }' /sys/fs/cgroup/cpu.max
verdi status
POD
if [[ ! -f connected ]]; then
    # The image generates this key on first start. Only its public part crosses VMs.
    pod <<'POD' >hub/pilot.pub
cat "$HOME/.ssh/id_rsa.pub"
POD
    ssh-keygen -lf hub/pilot.pub >/dev/null
    awk 'NR!=1 || $1!="ssh-rsa" || $2 !~ /^[A-Za-z0-9+\/=]+$/ {exit 1}' hub/pilot.pub
    awk '{print "restrict,from=\"192.168.241.1\" " $1 " " $2}' hub/pilot.pub |
        compute 'sudo -u pilot sh -c '\''umask 077; cd /home/pilot/.ssh; read -r line; if [ -e authorized_keys ]; then grep -qxF "$line" authorized_keys; else printf "%s\n" "$line" > authorized_keys; fi'\'''
    # Pin the host key generated inside private lab state. Never trust a network scan.
    {
        printf 'echo "unimore-cluster,192.168.241.2 %s" >> "$HOME/.ssh/known_hosts"\n' "$(cut -d' ' -f1,2 compute/hostkey.pub)"
        cat "$REPO/guest/configure-pilot.sh"
    } | pod
    touch connected
else
    echo 'verdi computer test unimore-cluster' | pod
fi
