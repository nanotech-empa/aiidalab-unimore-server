# AiiDAlab UNIMORE Server

Ricostruzione del pilota su Ubuntu 24.04 amd64 con MicroK8s, JupyterHub e Slurm. Il punto di arrivo è un utente di prova che apre AiiDAlab, vede due computer AiiDA e invia un calcolo a Slurm via SSH. Il test ritrova il risultato dopo la sostituzione del pod.

**Portata** — singolo utente, due VM locali, sola CPU, dati di prova. Il repository ricrea un'installazione vuota. Non contiene dischi, dati scientifici, indirizzi di macchine esterne o credenziali dell'installazione originale. Prima di cancellare una workstation occorre un [backup separato con prova di ripristino](docs/operations.md#prima-di-reinstallare).

## Architettura

```text
Browser → loopback → tunnel SSH locale → proxy JupyterHub
                                              │
      VM lab-hub · MicroK8s                    │
      Pod personale ←──────────────────────────┘
      AiiDAlab · AiiDA · PostgreSQL · RabbitMQ · daemon
      ├── localhost          core.local + core.direct
      └── unimore-cluster    core.ssh + core.slurm
                     │ SSH su rete virtuale privata
                     ▼
      VM lab-compute · utente Linux separato · scratch
      Slurm CPU · Munge · SlurmDBD · MariaDB
```

AiiDA usa il nodo di calcolo come se fosse remoto. L'alias logico resta valido se in futuro il calcolo verrà spostato altrove. Gli eseguibili scientifici andranno sul lato Slurm. Nel pilota il solo codice registrato dagli script è un test aritmetico remoto con Bash.

| Risorsa | Configurazione del pilota |
|---|---|
| Portale | 24 vCPU su 12 coppie SMT, 88 GiB RAM, disco virtuale 110 GiB |
| Ambiente personale | 2 vCPU e 8 GiB richiesti e limitati, PVC home da 8 GiB nominali |
| JupyterHub | PVC da 1 GiB, massimo 10 server, al massimo 3 avvii contemporanei, un solo account ammesso |
| Calcolo | 8 vCPU su 4 coppie SMT, 8 GiB RAM, disco virtuale 32 GiB, coda cpu con 6500 MiB configurati |
| GPU | Nessun dispositivo assegnato alle VM |

Le maschere di affinità limitano i thread utilizzabili dai processi QEMU. Non garantiscono core esclusivi. Il massimo di dieci ambienti è un obiettivo di dimensionamento ancora da provare.

## 1. Preparare una workstation pulita

Servono Ubuntu 24.04 x86-64, virtualizzazione hardware attiva, accesso utente a KVM, almeno 18 core fisici disponibili con due thread ciascuno e RAM sufficiente per 96 GiB di VM più il sistema operativo. Si consigliano 128 GiB di RAM e 160 GiB liberi su storage locale con file sparsi. Servono DNS, orologio sincronizzato e accesso in uscita agli archivi Ubuntu, Snap Store, registry dei container e repository Helm. Il pilota locale non richiede accesso in ingresso da Internet.

Un amministratore può installare i prerequisiti su Ubuntu appena installato. Eseguire i comandi successivi con l'utente normale che gestirà il pilota.

```bash
sudo apt-get update
sudo apt-get install -y git wget ca-certificates openssl openssh-client gpgv ubuntu-keyring python3 python3-requests util-linux iproute2
test -r /dev/kvm && test -w /dev/kvm && echo "KVM OK"
```

Se manca l'accesso a KVM, far verificare il gruppo kvm e la sessione utente all'amministratore. Non modificare i permessi globali del dispositivo. Per directory di stato scegliere un percorso **nuovo**, assoluto, privato, esterno al clone, senza spazi e più corto di 74 caratteri. Non usare una directory sincronizzata.

## 2. Ricostruire

```bash
git clone https://github.com/nanotech-empa/aiidalab-unimore-server.git
cd aiidalab-unimore-server
export LAB_STATE="$HOME/unimore-lab"
bash lab prepare
bash lab start
bash lab provision
bash lab connect
bash lab test
bash lab status
bash lab https-check
```

Fermarsi al primo errore. Ogni nuova shell deve impostare lo stesso `LAB_STATE`. Gli script rifiutano l'esecuzione come root. Scaricano pacchetti QEMU da APT, controllano la firma e il checksum dell'immagine cloud, verificano il chart Helm e usano dischi differenziali. Il bootstrap crea chiavi e password casuali locali. Le installazioni amministrative di Slurm e MicroK8s avvengono solo nelle VM. Non sono necessari cluster o profili AiiDA preesistenti.

- **prepare** rileva le coppie SMT e salva il layout. Si possono impostare prima di prepare le variabili LAB_HUB_PORT, LAB_COMPUTE_PORT e LAB_HTTP_PORT per evitare collisioni. I valori iniziali sono 24220, 24221 e 18088, tutti su loopback.
- **start** avvia prima il portale, poi il calcolo. Attende cloud-init su entrambi.
- **provision** configura i servizi in parallelo. I download richiedono alcuni minuti. I log restano nello stato privato.
- **connect** apre il tunnel locale, verifica il rifiuto di un nome non autorizzato, avvia il server personale e controlla la home. Installa sul nodo solo la chiave pubblica generata nel pod, vincolata alla rete interna. Fissa la chiave host del guest prima della prima connessione AiiDA.
- **test** invia 20 + 22 al daemon, verifica il risultato 42, lo stato finale di AiiDA e la registrazione COMPLETED con exit 0 in sacct. Ogni esecuzione crea una nuova voce di provenienza.
- **https-check** avvia brevemente un proxy TLS su loopback con certificato locale temporaneo, controlla il modulo di login e lo chiude. Non richiede certificati pubblici.

## 3. Aprire e verificare

Aprire [il login locale](http://127.0.0.1:18088) o l'indirizzo stampato da `bash lab open`. Il nome di prova è `pilot`. L'operatore può leggere la password generata nel file privato `$LAB_STATE/hub/pilot-password` in un terminale non registrato. Non incollarla in chat, issue o log. Il metodo di autenticazione scelto è adatto esclusivamente a questa prova con un solo account.

Nel terminale di AiiDAlab eseguire questi controlli.

```bash
verdi status
verdi computer list -a
verdi computer test unimore-cluster
```

Prima di usare il pilota per altro, verificare la persistenza **solo su un ambiente sacrificabile**, senza lavoro aperto. Il comando arresta il server personale, perde lo stato in RAM, ricrea il pod, confronta il volume, ritrova il processo precedente e invia un secondo job.

```bash
CONFIRM_DISPOSABLE=yes bash lab persistence
```

Per una prova da un browser esterno vedere [HTTPS temporaneo](docs/https.md). Per comandi di gestione, dettagli di storage, versioni e risoluzione dei problemi vedere [la guida operativa](docs/operations.md). Per riprendere il progetto vedere [risultati e piano](docs/next.md) e [istruzioni per agenti](AGENTS.md).
