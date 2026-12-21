if ! ssh -F /dev/null -S "$STATE/tunnel" -O check ubuntu@127.0.0.1 2>/dev/null; then
    ip=$(hub 'sudo microk8s kubectl -n unimore get svc proxy-public -o jsonpath="{.spec.clusterIP}"')
    [[ $ip =~ ^10\.[0-9]+\.[0-9]+\.[0-9]+$ ]]
    hub -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -fNM -S "$STATE/tunnel" -L "127.0.0.1:$HTTP_PORT:$ip:80"
fi
echo "http://127.0.0.1:$HTTP_PORT"
