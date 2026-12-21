# Guida operativa

## Matrice di riferimento

| Componente | Riferimento del pilota | Cosa può cambiare |
|---|---|---|
| Host | Ubuntu 24.04 amd64, KVM, cgroup v2 | Kernel e pacchetti di sicurezza |
| Guest | Ubuntu Noble cloud amd64, cloud-init NoCloud, QEMU 8.2.2 | L'immagine current viene verificata con GPG e SHA-256 a ogni nuovo ambiente |
| MicroK8s | snap classic 1.35/stable, osservato 1.35.6 | Patch del canale e addon |
| Portale | chart JupyterHub 4.5.0, Hub 5.5.5, KubeSpawner 7.2.1 | Chart verificato con SHA-256 da lib/prepare.sh |
| Pod | aiidalab/full-stack 2026.1034, Python 3.12.11, AiiDA 2.9.4, AiiDAlab 26.10.0, ipywidgets 8.1.9 | Digest dell'indice OCI verificato da guest/hub.sh |
| Servizi personali | PostgreSQL 15, RabbitMQ 3.10.25, daemon AiiDA | Seguono l'immagine utente |
| Calcolo | Slurm 23.11.4, MariaDB 10.11, Munge | Pacchetti Ubuntu Noble |
| Prova esterna originale | Nginx 1.24, Certbot 5.12.1 | Snap e CA pubblica |

La procedura mira allo stesso comportamento con pacchetti supportati. Non è una build bit per bit. La base cloud osservata aveva SHA-256 `8b30889c4dd7210ebb9a875fb57ea0a678064afcbeea2c73fc921352dacf8757`. Salvare localmente i digest del nuovo ambiente. Se la verifica fallisce, controllare origine, chiave e release prima di aggiornare un riferimento.

## Come funzionano i servizi

- **QEMU.** LAB_STATE contiene base firmata, dischi overlay, ISO NoCloud, chiavi, configurazioni, log e socket. La VM portale funge da server della rete privata QEMU su socket Unix. La rete di laboratorio 192.168.241.0/30 è definita solo tra ospiti, senza bridge fisico. Il portale ha il primo indirizzo utile, il calcolo il secondo. Le interfacce NAT distinte permettono download. La rete interna va mantenuta coerente in lib/vm.sh, lib/connect.sh e guest/values.yaml.
- **Hub.** Il servizio proxy-public è ClusterIP. Il tunnel SSH locale termina nel guest portale. Non c'è NodePort, Ingress o load balancer. La password casuale di prova viene creata con OpenSSL e fornita a Kubernetes tramite stdin. Il Secret è leggibile da chi amministra il cluster. Non aggiungere utenti a SharedPasswordAuthenticator.
- **Archiviazione.** MicroK8s hostpath-storage crea il PVC del database SQLite di Hub e un PVC per la home del pod. La home contiene profilo AiiDA, database PostgreSQL, repository di oggetti e materiale SSH. Hub mantiene il PVC quando si ferma il server. Hostpath non fa rispettare le quote e dipende dal singolo nodo. Controllare spazio fisico dell'host e filesystem del guest. La scratch Slurm risiede sul secondo disco virtuale.
- **AiiDA.** Il profilo predefinito e localhost arrivano dall'immagine. Il test limita il valore MPI predefinito di localhost a 2. L'account Linux del calcolo è dedicato alla prova. La chiave privata del pod resta nella home. La chiave pubblica remota è vincolata al primo indirizzo utile del link e non consente forwarding. Il collegamento verifica la chiave host. Il trasporto core.ssh è ancora disponibile in questa versione e segnala la futura rimozione.
- **Slurm.** guest/slurm.conf è il bootstrap. guest/accounting.sh abilita successivamente SlurmDBD su MariaDB tramite autenticazione Unix locale, crea l'associazione utente e riavvia i demoni. Lo scheduler usa cgroup per CPU, memoria e dispositivi. La partizione cpu ha un limite di un'ora. Il test usa una sola task, senza MPI.

## Uso quotidiano

Impostare LAB_STATE come nella prima installazione, entrare nel clone e usare i comandi seguenti.

| Comando | Effetto |
|---|---|
| `bash lab status` | Stato di nodi, pod, PVC, coda e contabilità recente |
| `bash lab open` | Riapre il solo tunnel locale e stampa l'URL |
| `bash lab close` | Chiude il tunnel locale. Non usare durante una prova HTTPS |
| `bash lab connect` | Verifica login, avvia o ritrova il pod, ricontrolla i servizi e SSH |
| `bash lab test` | Invia un nuovo calcolo, attende il risultato e interroga sacct |
| `bash lab stop` | Chiede lo spegnimento delle VM solo senza pod utente e senza job in coda |
| `bash lab start` | Riavvia le VM esistenti senza rigenerare chiavi o dischi |

Prima di spegnere, controllare `verdi process list`, `squeue` sul nodo di calcolo e il lavoro interattivo. Salvare notebook e terminali, poi usare **Stop My Server** in JupyterHub. Per il solo laboratorio vuoto è disponibile `CONFIRM_DISPOSABLE=yes bash lab pause`. I controlli automatici non vedono file non salvati o processi fuori dal profilo predefinito. Il comando stop è asincrono. Attendere l'uscita di QEMU prima di riavviare. Dopo start attendere che i servizi rispondano e usare open e connect. Non ripetere prepare su dischi esistenti. Non è previsto avvio automatico dopo reboot.

La chiusura del browser non spegne il pod. Un arresto ferma anche il daemon nel pod. Un job già accettato sul nodo remoto può terminare, ma recupero risultati e passi successivi del workflow devono attendere il daemon. Il timer automatico è disabilitato.

## Diagnosi

I file privati `hub/install.log`, `compute/install.log` e i rispettivi `console.log` sono relativi a LAB_STATE. Non allegarli a issue pubbliche. Per la diagnostica manuale nelle due VM di questo laboratorio, dopo prepare e start, aprire una shell separata nella radice del clone e usare:

```bash
export STATE="$(realpath "$LAB_STATE")"
read -r HUB_PORT COMPUTE_PORT HTTP_PORT HUB_MASK COMPUTE_MASK < "$STATE/layout"
export HUB_PORT COMPUTE_PORT HTTP_PORT HUB_MASK COMPUTE_MASK
repo="$PWD"
(cd "$STATE" && bash "$repo/lib/vm.sh" hub ssh 'sudo microk8s kubectl -n unimore get events --sort-by=.lastTimestamp')
(cd "$STATE" && bash "$repo/lib/vm.sh" compute ssh 'sinfo -R; sudo sacctmgr -n list assoc; sudo systemctl is-active munge slurmctld slurmd slurmdbd mariadb')
```

| Sintomo | Verifica e intervento |
|---|---|
| KVM inaccessibile, maschera non valida | Verificare /dev/kvm, gruppi, SMT, affinità e risorse disponibili. Su topologie diverse riprogettare layout e slurm.conf prima di procedere. |
| APT 404 o firma errata | Aggiornare gli indici APT. Controllare ora e keyring. Non disabilitare i controlli. |
| Errore porta o socket | Usare una directory corta e porte libere. Non terminare processi estranei. Il layout viene salvato al primo prepare. |
| Pod Pending | Controllare PVC, eventi, CPU, RAM e spazio. Per hostpath il binding può attendere il primo consumatore. |
| Hub non pronto o 503 | Controllare DNS, download delle immagini, stato della release Helm e pod del proxy. Attendere la disponibilità prima di riprovare open e connect. |
| KubeSpawner segnala KeyError namespace | Sul pilota sono stati osservati eventi BOOKMARK con la sola resourceVersion. La configurazione disabilita gli eventi di progresso di KubeSpawner, mantiene il monitoraggio dei pod e lascia gli eventi disponibili con kubectl. Vedere [jupyterhub/kubespawner#915](https://github.com/jupyterhub/kubespawner/issues/915). |
| SSH respinto | Controllare il link tra guest, la sorgente autorizzata, il nome logico e la chiave host generata per quel guest. Non abilitare l'accettazione automatica delle chiavi. |
| Contabilità mancante | Verificare SlurmDBD, MariaDB, registrazione del cluster, associazione del pilota e configurazione riletta da slurmd. Un processo finito senza conferma di sacct non supera il test. |
| Bootstrap interrotto | Verificare i servizi prima di ripetere comandi. I passi non sono transazionali. Su un laboratorio vuoto parzialmente inizializzato è preferibile ripartire con un nuovo LAB_STATE e porte libere, dopo aver spento in sicurezza il precedente. Non cancellare i dati per risolvere un errore. |

## Prima di reinstallare

Questa guida ricrea servizi vuoti. Per conservare risultati, eseguire un backup privato distinto dal repository. Mettere in pausa le nuove sottomissioni, verificare i job, fermare i worker in modo coordinato, produrre un dump coerente dei database e salvare con esso repository AiiDA, configurazione dei profili, home, dati di Hub, scratch necessaria e contabilità Slurm. Valutare gli stati in coda e le chiavi da rigenerare. Per un backup a freddo delle VM includere la base e tutta la catena di overlay dopo l'arresto. Cifrare, conservare altrove e provare il ripristino in isolamento. Confrontare UUID, accesso agli oggetti e stato dei processi prima di cancellare l'origine. Nel pilota non è stato collaudato questo ripristino completo.
