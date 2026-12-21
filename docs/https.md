# Accesso al portale

## Tre modalità distinte

1. **Browser sulla workstation**. `bash lab open` crea un tunnel SSH su loopback verso il servizio ClusterIP del guest. La porta predefinita è 18088.
2. **Browser su un altro computer autorizzato**. Se la workstation offre già SSH, usare un inoltro locale dal client. Impostare HOST_SSH con la destinazione autorizzata, verificare la chiave host attraverso un canale fidato e mantenere il terminale aperto. Non usare la chiave dei guest per accedere alla workstation.
3. **HTTPS su IP pubblico**. Opzionale e limitato nel tempo, da eseguire dopo i test locali. Non serve un nome DNS. L'operatore deve essere autorizzato alla pubblicazione temporanea, all'uso della CA e all'installazione di Certbot.

Per la seconda modalità, con porte predefinite, usare nel client

```bash
ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:18089:127.0.0.1:18088 "${HOST_SSH:?Impostare la destinazione SSH}"
```

Aprire [il login inoltrato](http://127.0.0.1:18089). Il comando non cambia il firewall.

## HTTPS temporaneo per una singola sorgente

La procedura è destinata a una workstation Ubuntu dedicata con systemd, Snap e un IPv4 pubblico assegnato direttamente alla scheda di rete. Richiede un accesso SSH diretto da un altro IPv4 pubblico, senza jump host o proxy intermedi. Verificare che TCP 80 sia raggiungibile dalla CA per HTTP-01 e TCP 443 dal client di prova. Il ping non verifica queste condizioni. Non disabilitare il firewall. Non esporre porte SSH dei guest o porte dei servizi Kubernetes, Slurm e database.

1. Dalla workstation eseguire `bash lab https-check`. Verificare l'esito del login locale con certificato effimero. La porta 18443 deve essere libera. Il certificato locale non va importato nel browser.
2. Accedere via SSH da un client autorizzato. Entrare nel clone e impostare LAB_STATE. Dal terminale remoto, senza scrivere l'indirizzo nel repository, eseguire

```bash
read -r -p 'IPv4 pubblico della propria workstation: ' PUBLIC_IPV4
export PUBLIC_IPV4
CONFIRM_PUBLIC_TEST=yes bash lab https-start
```

3. L'operatore esamina eventuali condizioni della CA direttamente nel terminale. Lo script usa sudo, installa lo snap ufficiale Certbot se assente e richiede un [certificato IP a breve durata](https://letsencrypt.org/2026/03/11/shorter-certs-certbot/). I certificati pubblici implicano la registrazione pubblica dell'IP. L'emissione avviene solo nel percorso esterno. Il materiale di Certbot resta sul computer. Nessuna regola di firewall viene aggiunta.
4. Dopo la conferma di avvio, aprire dal browser del client l'URL HTTPS stampato dal comando. Controllare il certificato, accedere e aprire il notebook della home. Verificare l'esecuzione di una cella per collaudare anche WebSocket. Se il certificato non è valido, interrompere la prova.
5. Il servizio transitorio Nginx inoltra al tunnel locale e accetta le richieste HTTP dall'indirizzo SSH di origine e dalla workstation. L'allowlist IP non identifica una persona. Dispositivi dietro lo stesso NAT potrebbero vedere il login. Il certificato TLS è presentato prima del controllo HTTP. Non usare questa configurazione per gestire utenti reali.
6. La prova termina dopo un'ora. Per fermarla prima eseguire `sudo systemctl stop lab-ip-trial.service`. Verificare con `systemctl is-active lab-ip-trial.service` e `ss -ltn`. Questa operazione non arresta le VM. Il timer non rimuove Certbot né i certificati. Lo script non predispone rinnovo automatico per la propria directory separata.

Se Certbot non valida l'IP, verificare con l'amministratore instradamento, porte, NAT e blocchi di rete. Se il browser riceve 403, verificare se l'IP sorgente è cambiato. Se riceve 502, controllare il tunnel locale e `bash lab status`. Non usare indirizzi o certificati di altre installazioni.
