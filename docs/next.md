# Stato della consegna e prossime decisioni

## Cosa è stato verificato

Il progetto è partito dal modello del [demo server AiiDAlab](https://github.com/aiidalab/aiidalab-demo-server/tree/90e2c2b597afa385a49b0a74fd5cf45d26d2a9ab). Per la workstation si usa direttamente il chart JupyterHub con [AiiDAlab full-stack](https://github.com/aiidalab/aiidalab-docker-stack). La configurazione Azure, il profilo kind, gli utenti amministratori della demo e la home effimera non sono importati. I riferimenti di sviluppo sono le [procedure AiiDA e AiiDAlab](https://github.com/nanotech-empa/aiida-aiidalab-dev/tree/0dc808addc5901bc910765d28e8622f0b75e2d86/aiida-aiidalab-dev). Non occorrono accessi a repository privati per eseguire il laboratorio.

| Livello | Evidenza | Limite |
|---|---|---|
| Pilota originale | Accesso da un secondo computer tramite SSH, login, home AppMode, profilo con localhost e computer Slurm, sei prove di connessione superate | Un solo account, nessun SSO |
| Calcolo | Somma inviata via SSH, output recuperato, poi nuovo invio tramite daemon e conferma della contabilità | Bash su CPU, nessun eseguibile scientifico qualificato |
| Persistenza | Dopo ricreazione del pod, stesso volume e primo processo ancora leggibile | Nessuna simulazione di perdita del disco |
| HTTPS originale | Certificato IP pubblico, TLS 1.3, pagina login e home autenticate verificate sulla workstation | Nessuna nuova emissione per il collaudo del repository. Non si presume verificato il browser esterno via HTTPS |
| Script pubblici | Due guest Ubuntu nuovi, JupyterHub, AiiDA, job remoto, persistenza e test TLS locale | Stesso host fisico già predisposto per KVM. Nessuna formattazione della workstation |

## Piano dopo il pilota

1. **Identità e isolamento.** Integrare SSO istituzionale con autorizzazione esplicita, account Linux e associazione Slurm per utente, chiavi individuali e revoca. Sostituire il login di prova. Testare con due identità che home, repository, scratch e risultati siano isolati. Limitare l'esecuzione lato calcolo fuori dalle allocazioni Slurm.
2. **Storage.** Inventariare dischi e proprietà dei dati con l'amministratore prima di allocare spazio. Scegliere volumi persistenti, quote effettive, gestione dello spazio scratch, backup cifrati e un ripristino verificato. Non presupporre che un dispositivo senza mount sia vuoto.
3. **Calcolo.** L'obiettivo su una macchina da 56 core fisici SMT2 e circa 503 GiB è destinare 10 core e 80 GiB ai dieci pod, 4 core e circa 23 GiB a sistema, servizi e overhead, fino a 42 core e 400 GiB al lato calcolo con due GPU da 48 GB. Misurare i margini prima di riservare le risorse. Scegliere Slurm nativo con isolamento CPU e RAM oppure VM di calcolo con passthrough dopo verifica IOMMU e uso grafico. Conservare un solo computer remoto logico. Configurare GRES GPU e controlli dei device, verificare due job indipendenti e uno a doppia GPU, oltre alla coda CPU.
4. **Software e collaudo.** Installare MPI, CUDA e gli eseguibili scientifici solo sul cluster, secondo le licenze. Valutare QE, CP2K, ORCA, SIESTA e Wannier90. Definire un catalogo UNIMORE di computer e codici, prendendo come riferimenti [setup](https://github.com/nanotech-empa/aiidalab-empa-setup) e [catalogo ALPS](https://github.com/nanotech-empa/aiidalab-alps-files). Verificare core.ssh_async per la migrazione futura da core.ssh. Qualificare le versioni delle app e lanciare workflow completi dall'interfaccia, inclusa la visualizzazione del risultato.
5. **Servizio continuo.** Avvio gestito delle VM e del proxy, rinnovo TLS con ricarica, monitoraggio e allarmi. Valutare un nome DNS. Provare dieci sessioni contemporanee. Prima di introdurre un timer di inattività controllare kernel, terminali e processi AiiDA su tutti i profili. Due ore sono un'ipotesi. Una soluzione alternativa è separare il daemon e i servizi persistenti dal pod interattivo. Validare la continuità con job lunghi e prova di ritorno dell'utente.
