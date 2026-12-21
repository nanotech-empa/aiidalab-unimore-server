# Sourced by lab. Local check is unprivileged. External mode requires explicit consent.
unit=lab-ip-trial.service
ng="$STATE/root/usr/sbin/nginx"
le=/var/snap/certbot/common/lab-ip-trial
live=$le/config/live/lab-ip-trial
cred=/run/credentials/$unit
source "$REPO/lib/open.sh"
wget -q --timeout=8 -O- "http://127.0.0.1:$HTTP_PORT/hub/login" | grep UNIMORE >/dev/null
if [[ $1 == https-check ]]; then
    ip=127.0.0.1
    client=$ip
    local_rule=''
    listen=$ip:18443
    cred=$(mktemp -d "$STATE/tls.XXXXXX")
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
        -subj '/CN=localhost' -addext "subjectAltName=IP:$ip" \
        -keyout "$cred/privkey.pem" -out "$cred/fullchain.pem"
    config=loopback.conf
else
    [[ $1 == https-start && ${CONFIRM_PUBLIC_TEST:-} == yes ]] || exit 2
    read -r client _ ip _ <<< "${SSH_CONNECTION:?Use a direct authorised SSH session}"
    python3 - "$client" "$ip" <<'PYIP'
import sys, ipaddress
for address in sys.argv[1:]:
    ip = ipaddress.IPv4Address(address)
    if not ip.is_global or ip.is_multicast:
        sys.exit("Public unicast IPv4 required")
PYIP
    [[ $ip == "${PUBLIC_IPV4:?Confirm the actual public IPv4}" ]] || exit 2
    [[ $client != "$ip" ]] || exit 2
    local_rule="allow $ip;"
    listen=$ip:443
    config=external.conf
    if systemctl is-active --quiet "$unit" || [[ -n $(ss -H -ltn 'sport = :443') ]]; then
        echo 'A proxy or HTTPS service already exists. Leaving it unchanged.' >&2
        exit 1
    fi
fi
cat > "$config" <<CFG
pid $PWD/$config.pid;
error_log stderr crit;
events { worker_connections 512; }
http {
    access_log off;
    server_tokens off;
    client_body_temp_path $PWD/body;
    proxy_temp_path $PWD/proxy;
    fastcgi_temp_path $PWD/fcgi;
    uwsgi_temp_path $PWD/uwsgi;
    scgi_temp_path $PWD/scgi;
    map \$http_upgrade \$connection_upgrade { default upgrade; '' close; }
    limit_req_zone \$binary_remote_addr zone=perip:1m rate=30r/s;
    server {
        listen $listen ssl;
        server_name $ip;
        ssl_certificate $cred/fullchain.pem;
        ssl_certificate_key $cred/privkey.pem;
        ssl_protocols TLSv1.2 TLSv1.3;
        if (\$host != $ip) { return 421; }
        allow $client;
        $local_rule
        deny all;
        limit_req zone=perip burst=100 nodelay;
        limit_req_status 429;
        client_max_body_size 100m;
        add_header Referrer-Policy same-origin always;
        location / {
            proxy_pass http://127.0.0.1:$HTTP_PORT;
            proxy_http_version 1.1;
            proxy_set_header Host $ip;
            proxy_set_header X-Forwarded-Host $ip;
            proxy_set_header X-Forwarded-Proto https;
            proxy_set_header X-Scheme https;
            proxy_set_header X-Forwarded-Port 443;
            proxy_set_header X-Forwarded-For \$remote_addr;
            proxy_set_header X-Real-IP \$remote_addr;
            proxy_set_header Forwarded "";
            proxy_set_header Upgrade \$http_upgrade;
            proxy_set_header Connection \$connection_upgrade;
            proxy_buffering off;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
        }
    }
}
CFG
if [[ $1 == https-check ]]; then
    "$ng" -p "$STATE" -e stderr -c "$STATE/$config" -t
    "$ng" -p "$STATE" -e stderr -c "$STATE/$config" -g 'daemon off;' &
    proxy=$!
    trap 'kill -QUIT "$proxy" 2>/dev/null || true; wait "$proxy" || true' EXIT
    sleep 1
    kill -0 "$proxy"
    python3 - "$cred/fullchain.pem" <<'PYSSL'
import sys, requests
s = requests.Session()
s.trust_env = False
r = s.get("https://127.0.0.1:18443/hub/login", timeout=10, verify=sys.argv[1])
r.raise_for_status()
if "UNIMORE" not in r.text or "password" not in r.text:
    sys.exit("Missing login form")
print("Local TLS proxy OK")
PYSSL
    exit 0
fi
echo "Prova di un'ora. Autorizzati sul proxy solo l'IP della sessione SSH ($client) e l'host locale."
echo "Certificato pubblico Let's Encrypt per $ip tramite la porta 80. Nessuna modifica al firewall."
sudo -v
if ! snap list certbot >/dev/null 2>&1; then sudo snap install --classic certbot; fi
if ! sudo test -s "$live/fullchain.pem" || ! sudo openssl x509 -in "$live/fullchain.pem" -noout -checkend 3800; then
  [[ -z $(ss -H -ltn 'sport = :80') ]] || { echo 'Porta 80 già in uso.'; exit 1; }
  sudo /snap/bin/certbot certonly --standalone --preferred-profile shortlived \
    --ip-address "$ip" --cert-name lab-ip-trial --http-01-address "$ip" \
    --config-dir "$le/config" --work-dir "$le/work" --logs-dir "$le/logs"
fi
sudo systemd-run --collect --unit="$unit" --uid="$(id -u)" --gid="$(id -g)" \
  -p Type=exec -p RuntimeMaxSec=1h -p NoNewPrivileges=yes -p UMask=0077 \
  -p AmbientCapabilities=CAP_NET_BIND_SERVICE -p CapabilityBoundingSet=CAP_NET_BIND_SERVICE \
  -p "LoadCredential=fullchain.pem:$live/fullchain.pem" \
  -p "LoadCredential=privkey.pem:$live/privkey.pem" \
  "$ng" -p "$PWD" -e stderr -c "$PWD/$config" -g 'daemon off;'
sleep 1
if ! wget -q --timeout=8 -O- "https://$ip/hub/login" | grep UNIMORE >/dev/null; then
  sudo journalctl -u "$unit" -n 10 --no-pager
  sudo systemctl stop "$unit" || true
  echo 'Test HTTPS fallito. Controllare i messaggi precedenti.'; exit 1
fi
echo "Prova attiva su https://$ip/ per 60 minuti. Arresto anticipato: sudo systemctl stop $unit"
