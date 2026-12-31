# Changelog

*[English version](CHANGELOG.md) | Italiano*

Tutte le modifiche rilevanti al progetto sono documentate in questo file.

## [2.33.0]

### Modificato
- Riepilogo finale: aggiunta la colonna `TTL` (ultimo ricevuto, in arancione se diverso dal riferimento) e colonne nello stesso ordine e con le stesse larghezze della dashboard. Il jitter non è più in fondo.

## [2.32.0]

### Aggiunto
- Il TTL viene evidenziato in arancione quando è diverso dal primo ricevuto da quell'host, e STATO riporta il valore di riferimento (`[TTL era 57]`). Torna normale se il TTL torna al riferimento; il tasto `R` prende come riferimento il valore attuale. Nei log lo stato non cambia: il TTL ha già la sua colonna.

## [2.31.0]

### Aggiunto
- Colonna `TTL` nella dashboard: il TTL dell'ultima risposta ricevuta. Un cambio indica di solito un percorso diverso o un altro dispositivo che risponde. Anche nei log: ultima colonna `Ttl` nel CSV, campo `ttl` nel JSON. Solo con ICMP e solo su Windows, perché su Linux/macOS .NET non restituisce il TTL ricevuto. Continuando un CSV iniziato da una versione precedente si mantiene il vecchio formato.

## [2.30.2]

### Corretto
- HTTP/HTTPS/TCP: ogni host mostrava il tempo di risposta del più lento del ciclo. Ora il tempo di ciascuno viene misurato quando la sua richiesta finisce.

## [2.30.1]

### Corretto
- ICMP: un host che non risponde veniva registrato con RTT 0, a schermo e nei log, falsando anche il jitter. Ora l'RTT resta vuoto (`-` a schermo). I log scritti dalle versioni precedenti contengono ancora gli zeri: per le medie considera solo le righe con stato `Success`.

## [2.30.0]

### Modificato
- Annunci di ripristino in coda, con una sola voce: gli host che risalgono entro circa 3 secondi hanno un unico annuncio, quelli che risalgono mentre la voce parla vengono annunciati subito dopo. Oltre 10 host si dice solo quanti sono. Un host ricaduto prima dell'annuncio non viene annunciato. Il tasto `A` zittisce subito la voce e svuota la coda. Prima ogni host creava la propria voce e parlavano tutte insieme.

## [2.29.0]

### Aggiunto
- Riga sempre visibile con il filtro attivo (tasto `F`): grigia per tutti, verde per solo attivi, rossa per solo inattivi.

## [2.28.0]

### Aggiunto
- Il commento della sessione viene scritto nei log: ultima colonna `Comment` nel CSV, campo `comment` nel JSON. Continuando un CSV iniziato da una versione precedente si mantiene il vecchio formato, senza commento.

### Corretto
- CSV: uno stato contenente virgole spostava le colonne; ora viene racchiuso tra virgolette.

## [2.27.0]

### Aggiunto
- Parametro `-Comment` e tasto `C`: commento facoltativo della sessione, mostrato nell'intestazione e nel riepilogo finale. Dal vivo: Invio salva, Esc annulla, testo vuoto rimuove. Il ping continua durante la scrittura.

## [2.26.0]

### Aggiunto
- Pagine: si disegnano solo gli host che entrano nella finestra, gli altri si scorrono con PagSu/PagGiù o frecce sinistra/destra. Le pagine si ricalcolano quando la finestra cambia dimensione.
- Riga di stato con pagina, host inattivi e quanti di questi sono fuori schermo. Sostituisce l'avviso sui troppi host.

### Corretto
- Con più host di quante righe ha la finestra, anche in `-Summary`, lo schermo scorreva e gli host si sovrascrivevano.
- `-DisplayFilter DownOnly` con tutti gli host attivi lasciava le righe su "in attesa...".

## [2.25.1]

### Corretto
- Righe a capo e disallineate nelle finestre sotto 61 colonne e dopo aver ristretto la finestra nella vista completa. A ogni ridimensionamento lo schermo viene ridisegnato per intero.

## [2.25.0]

### Aggiunto
- Completamento con Tab per `-ListName`: premendo Tab dopo `-ListName` si scorrono le liste salvate, Shift+Tab torna indietro, Ctrl+Space le mostra tutte in un menu con numero di host e commento come tooltip. Prima vengono le liste che iniziano con il testo digitato, poi quelle che lo contengono (es. `Nord` trova anche `Sedi Nord`). I nomi con spazi o caratteri speciali vengono quotati automaticamente. Funziona sia lanciando lo script come `.\Sping.ps1`, sia con percorso completo, sia come `sping` dal PATH, e legge `lists.json` dalla stessa posizione usata dallo script (`SpingData` accanto allo script, altrimenti `%APPDATA%\SM-Script\Sping`).
- Quando si usa una lista salvata (`-ListName`), l'intestazione della dashboard mostra ora una riga `Lista: <nome> - <commento>`, anche in modalità `-Summary`, così è chiaro quale lista si sta monitorando. Se a riga di comando vengono passati anche host aggiuntivi, accanto compare il loro numero (`+N da riga di comando`). La riga viene troncata alla larghezza della console come le altre.
- `tools/New-SpingSiteLists.ps1`: genera il CSV di import massivo (`ListName,Host,Comment`) da una tabella sedi/subnet e da uno schema fisso di posizioni host (`-Offsets`), per molte sedi con indirizzamento diverso. Supporta più subnet per sede e offset per singola riga, e si ferma con l'elenco completo degli errori invece di scrivere un file parziale. Incluso nello ZIP della release in `tools\`.

## [2.24.0]

### Risolto
- **Sintassi subnet mask completamente rotta** (`10.0.0.0/255.255.254.0`, documentata nell'help di `-ComputerName`): ogni mask valida veniva rifiutata con "la subnet mask non è valida (i bit non sono contigui)". Causa: il letterale esadecimale `0x80000000` viene interpretato da PowerShell come Int32 con segno (bit di segno attivo = -2147483648) prima del cast esplicito a `[uint32]`, e quel cast controlla il valore reale (non il semplice pattern di bit) quindi falliva, in silenzio (nessun `$ErrorActionPreference = 'Stop'` impostato), lasciando il ciclo di conteggio del prefisso senza mai girare. Trovato dai nuovi test Pester (vedi sotto) al primo utilizzo.
- `PathTraceProgress` (la riga di avanzamento live di `-PathTrace`) era definita solo nella tabella stringhe italiana, mai in quella inglese - con `-Language en` la riga restava silenziosamente vuota invece di mostrare l'avanzamento del tracciamento.
- Quando il DNS non risolve un host, la colonna IP ora mostra "Non risolto" invece del laconico `N/D`, e STATO mostra "DNS non risolto (tentativi falliti: N)" con un conteggio dei fallimenti di risoluzione consecutivi, invece di un messaggio di eccezione .NET grezzo e spesso in inglese (es. "No such host is known").

### Modificato
- Prestazioni di `-MacMonitor`: una sola chiamata `Get-NetNeighbor` per ciclo (indicizzata in memoria per IP) sostituisce una chiamata separata per ogni host monitorato - notevolmente più economico quando si monitorano molti host sullo stesso segmento.
- `settings.json` e `lists.json` ora vengono scritti in modo atomico (file temporaneo + rinomina) così un crash o un kill a metà salvataggio non può mai lasciare uno dei due file troncato o corrotto.
- Viene mostrato un avviso quando il totale degli host combinando più range/liste supera il limite di sicurezza per singolo range (`-MaxRangeHosts`), anche se ogni singolo range era sotto soglia - il limite proteggeva solo una singola voce, non la somma di più voci.
- Il tasto `R` (azzera contatori) ora azzera anche il nuovo contatore dei fallimenti DNS, coerentemente con come già azzera i fallimenti ping consecutivi.
- Aggiunta una validazione di base sul range di diversi parametri numerici (`-Count`, `-Port`, `-CertWarningDays`, `-TimeToLive`, `-TimeoutMillis`, `-IntervalMillis`, `-ResumeThreshold`): un valore fuori range ora fallisce subito con un errore chiaro invece di produrre un comportamento poco chiaro.
- I log CSV/JSON ora registrano anche il contatore dei fallimenti DNS (colonna `DnsFailCount` / campo `dnsFailCount`), utile per vedere dai log storici per quanto tempo un host è rimasto non risolvibile.
- L'avvio ora è molto più veloce con molti host FQDN: la risoluzione DNS iniziale avveniva un hostname alla volta, in modo bloccante; ora risolve tutti gli host in parallelo (stesso approccio asincrono già usato per i cicli di ping), con un tetto di `max(TimeoutMillis, 2000)` ms totali invece che per singolo host.
- Il tasto `F` (cambia filtro visualizzazione: Tutti / Solo attivi / Solo inattivi) ora funziona anche in modalità `-Summary`: la griglia viene ricostruita mostrando solo gli host che superano il filtro, con lo stesso debounce usato altrove per evitare sfarfallio su reti instabili. In precedenza il tasto funzionava solo nella dashboard completa e veniva silenziosamente ignorato in `-Summary`.
- Rinominati tre parametri per coerenza con la convenzione nome-poi-azione già usata altrove (vedi 2.20.0): `-SaveList` → `-ListSave`, `-RemoveList` → `-ListRemove`, `-ShowLists` → `-ListShow`. **Modifica non retrocompatibile**: i nomi precedenti non sono più validi, nessun alias mantenuto - aggiornare eventuali script o attività pianificate che li usano.

### Aggiunto
- Una suite di test Pester (`Tests/Sping.Tests.ps1`) che copre le funzioni pure e isolate: calcoli IP/CIDR, parsing di range/mask, helper delle liste salvate, e coerenza delle chiavi tra le tabelle stringhe inglese/italiana. Eseguita in CI a ogni push/PR (nuovo workflow `pester.yml`). Dato che Sping.ps1 è uno script singolo e portabile (nessun modulo, per scelta), i test estraggono solo le definizioni delle funzioni interessate tramite il parser AST di PowerShell invece di duplicarne il codice o eseguire l'intero script.

## [2.23.0]

### Aggiunto
- Parametro `-ImportFile`: importa gli host di una lista da un file CSV invece di scriverli a riga di comando, con rilevamento automatico del separatore (virgola o punto e virgola). Due modalità: singola (`-ListName` + CSV con colonna `Host`) o massiva (CSV con colonna `ListName`, una lista per ogni valore distinto, `-ListName` va omesso a riga di comando).
- Parametro `-ListComment`: descrizione libera salvata insieme a una lista, mostrata da `-ShowLists`. Anche supportato dentro l'import massivo tramite una colonna `Comment` nel CSV (primo valore non vuoto per lista).
- Due controlli di conflitto con errore esplicito: `-ImportFile` insieme a `-ComputerName` (da dove arriverebbero gli host?), e `-ImportFile` con CSV in modalità massiva insieme a `-ListName` esplicito (il nome lista è già nel file).

### Modificato
- Formato di `lists.json`: da un semplice elenco di host per lista a un oggetto con `Hosts` e `Comment`. Le liste salvate da versioni precedenti (semplice array) continuano a funzionare senza modifiche, si aggiornano automaticamente al nuovo formato al primo salvataggio successivo.

## [2.22.0]

### Rimosso
- Parametro `-SummaryColumns`: con il calcolo automatico delle colonne introdotto in 2.21.0, un valore manuale non aveva più senso e restava solo come fonte di confusione (era la causa esatta per cui la modalità automatica non si attivava per chi aveva un valore salvato da prima). **Cambio con rottura di compatibilità**: chi lo usava in script o comandi salvati deve toglierlo, la griglia `-Summary` ora è sempre automatica.

## [2.21.0]

### Aggiunto
- `-SaveAsDefault` usato da solo, senza host, ora salva le impostazioni ed esce pulito invece di dare l'errore "nessun host da pingare".
- Tasto `T`: attiva/disattiva `-TraceOnFailure` a caldo durante il monitoraggio (bloccato oltre 10 host, per evitare una raffica di tracert tutti insieme). Attivandolo mentre un host è già giù, tenta subito una traccia per lui (non aspetta un nuovo passaggio su→giù). Più host che avviano la traccia nello stesso giro compaiono sulla stessa riga, separati da virgola, invece di sovrascriversi a vicenda. La traccia parte solo quando l'host raggiunge `ResumeThreshold` (confermato giù), non al primo pacchetto perso.
- Avviso a schermo se la cartella dei log supera 10 MB (controllo leggero ogni 20 cicli, una volta a sessione).
- Help da riga di comando arricchito con sezioni `.NOTES` e `.LINK` (requisiti, dove trovare changelog/readme, repository). `-Help` mostra ora la vista sintetica standard di PowerShell; per tutto (incluse le note) si usa `Get-Help -Full` a parte.
- Scorciatoia range: errore esplicito se l'ultimo numero supera 255, invece di un comportamento indefinito.
- Colonna STATO spostata in **fondo** alla riga (dopo TTLEXP, CERT, colonne MAC): testo libero senza larghezza fissa, non spinge più le altre colonne fuori allineamento se lungo.
- `-Summary` ora calcola automaticamente il numero di colonne dalla larghezza della finestra quando non specifichi `-SummaryColumns` (né a riga di comando né come default salvato), aggiornandosi anche **durante l'esecuzione** al ridimensionamento (controllo per polling con debounce). **Limite noto**: con trascinamenti molto rapidi e continui del bordo finestra può restare qualche frammento visivo residuo in casi rari; l'uso normale (avvio, ridimensionamento singolo) funziona correttamente.
- Al primo avvio, propone di aggiungere la cartella dello script al PATH utente di Windows (richiede conferma esplicita S/N), così il comando è richiamabile da qualsiasi cartella. Richiede una nuova finestra PowerShell per avere effetto.

### Corretto
- Bug preesistente in `-TraceOnFailure`: la lista dei processi di traccia attivi veniva convertita in un array a dimensione fissa ad ogni controllo del limite di tracce simultanee, rompendo silenziosamente ogni tentativo successivo di avviarne di nuove.
- La larghezza usata per riempire/troncare le righe (`$consoleWidth`) restava fissa al valore dell'avvio e non si aggiornava mai al ridimensionamento della finestra.

## [2.20.0]

### Modificato
- Quattro parametri rinominati per coerenza con i loro "parenti" (nome del soggetto prima, non l'azione): `-MonitorMacAddress` → `-MacMonitor` (come `-MacHistoryDepth`), `-TracePathChanges` → `-PathTrace` (come `-PathTraceIntervalMinutes`/`-PathTraceMaxHops`), `-MaxConcurrentTraces` → `-TraceMaxConcurrent` (come `-TraceOnFailure`/`-TraceCooldownMinutes`), `-IgnoreCertificateErrors` → `-CertIgnoreErrors` (come `-CertWarningDays`). **Cambio con rottura di compatibilità**: i nomi precedenti non sono più validi, nessun alias mantenuto - aggiorna eventuali script o task pianificati che li usano.

## [2.19.0]

### Modificato
- La riga "Sping vX.Y.Z" è ora la primissima stampata, con "Avvisi: ON/OFF" subito sotto (era il contrario).
- Aggiunta una riga dedicata "Log: ON/OFF" subito sotto Avvisi, che si aggiorna immediatamente premendo `L` - prima lo stato del log era visibile solo nel titolo della finestra.

## [2.18.1]

### Aggiunto
- `en.json`/`it.json` ora vengono marcati con la versione dello script che li ha generati. Quando la versione in esecuzione differisce da quella nel file, viene rigenerato automaticamente con il testo incorporato più recente (con avviso a schermo), invece di restare bloccato per sempre al testo del momento in cui è stato creato - la causa esatta per cui titolo/istruzioni erano rimasti col testo vecchio dopo precedenti aggiornamenti. Un file di lingua per una lingua non incorporata (es. `fr.json`) non viene mai toccato automaticamente.

## [2.18.0]

### Aggiunto
- Tasto `L`: attiva/disattiva la scrittura del log durante il monitoraggio, senza dover interrompere e rilanciare lo script. Se il logging era spento all'avvio, la prima attivazione determina lo stesso percorso predefinito che avrebbe usato `-Log`; le attivazioni successive nella stessa sessione riprendono sullo stesso file. Lo stato attuale (ON/OFF) è visibile in tempo reale nel titolo della finestra, insieme ad avvisi e filtro host.

### Modificato
- Semplificata l'intestazione iniziale: rimossa la riga statica sullo stato del log (ora ingannevole, dato che può cambiare durante la sessione) - lo stato attuale si vede nel titolo della finestra.

## [2.17.0]

### Aggiunto
- Tasto `H`: mostra/nasconde un pannello con l'elenco di tutti i comandi disponibili, sotto la dashboard, senza toccare le righe fisse degli host. Sostituisce la riga di istruzioni all'avvio che cresceva a ogni nuova funzionalità (e soffriva dello stesso problema di cache della lingua già risolto altrove): ora la riga iniziale rimanda semplicemente a `H`.

## [2.16.0]

### Aggiunto
- Parametro `-LogRetentionDays`: se impostato, cancella una sola volta all'avvio (non durante la sessione) i file più vecchi di N giorni da tutte le sottocartelle di `SpingData` che accumulano file nel tempo, non solo i log CSV/JSON ma anche traceroute, tracciamento percorsi e cambi MAC. Disattivato di default, persiste con `-SaveAsDefault` come le altre impostazioni di flusso di lavoro.

## [2.15.0]

### Modificato
- `-MonitorMacAddress` non usa più `SendARP` (P/Invoke): il MAC risolto non corrispondeva a quello reale mostrato da `arp -a`, molto probabilmente perché `SendARP` con sorgente non specificata sceglie l'interfaccia di rete in autonomia, e su un PC con più adattatori (VMware, VPN) può scegliere quella sbagliata, restituendo il MAC di un dispositivo estraneo. Sostituito con `Get-NetNeighbor`, che legge la tabella di vicinato già popolata correttamente dal ping stesso (che passa necessariamente dall'interfaccia giusta), eliminando l'ambiguità alla radice - e nessun codice C# compilato da mantenere. Per host irraggiungibili, ora non viene più mostrato un MAC inventato.

## [2.14.5]

### Corretto
- Il MAC risolto correttamente da ARP non arrivava mai sulla colonna MAC1: la condizione per salvare il primissimo indirizzo controllava la "verità" della lista `MacHistory` invece che la sua esistenza. In PowerShell una collezione vuota viene valutata come falsa in un contesto booleano, anche se l'oggetto esiste ed è valido: la lista, essendo vuota al primo ciclo, falliva quel controllo proprio nel caso che doveva gestire, un cortocircuito logico che impediva per sempre il primo inserimento. Corretto controllando esplicitamente che non sia `$null`, invece di affidarsi alla verità implicita della collezione. Sistemato lo stesso schema anche nel confronto dei percorsi di `-TracePathChanges`, dove il rischio pratico era più basso ma la correzione va applicata comunque per coerenza.

## [2.14.2]

### Corretto
- Il MAC risultava sempre `-` anche per host confermati sullo stesso segmento di rete locale (es. il gateway): `SendARP` riceveva un indirizzo IP sbagliato per un problema di ordine dei byte. `IPAddress.GetAddressBytes()` restituisce i byte in network byte order, ma `BitConverter.ToUInt32()` su un PC Windows (little-endian) li interpreta al contrario senza un'inversione esplicita, la stessa correzione già applicata altrove nello script per l'espansione dei range CIDR, dimenticata nel nuovo codice C# per l'ARP.

## [2.14.1]

### Corretto
- Intestazioni MAC1/MAC2/MAC3 mostravano tutte "MAC1": il formato delle colonne era costruito ripetendo una stringa con `* $MacHistoryDepth`, che in PowerShell ripete lo stesso segnaposto `{0}` invece di generare `{0}{1}{2}`. Corretto costruendo il formato con indici crescenti.
- Colonne MAC appiccicate alla colonna precedente senza spazio (es. "TTLEXPMAC1"): la colonna numerica precedente, allineata a destra, non lasciava margine finale. Aggiunto un distacco esplicito prima delle colonne MAC in tutti i punti in cui vengono disegnate (intestazione, placeholder, riga live, riepilogo finale).

## [2.14.0]

### Aggiunto
- `-MonitorMacAddress` ora mostra l'indirizzo MAC direttamente in dashboard invece di limitarsi a un avviso: colonne MAC1..MACn (numero riservato all'avvio, mai aggiunte a metà sessione per evitare di dover ricalcolare intestazione e layout mentre gira il monitoraggio, un rischio che avevamo già imparato a evitare con la colonna CERT). MAC1 è il primo indirizzo visto per l'host, sempre verde; ogni indirizzo diverso successivo riempie la colonna successiva in rosso, segnalando una deviazione dalla base. Presente anche nel riepilogo finale.
- Parametro `-MacHistoryDepth` (default 3) per decidere quante colonne riservare. Se i cambi superano lo spazio riservato, il dettaglio completo resta comunque nei file di log sotto `SpingData\macchanges`.

## [2.13.0]

### Aggiunto
- Parametro `-MonitorMacAddress`: risolve via ARP (API nativa `SendARP`, nessun parsing di testo dipendente dalla lingua come `arp -a`) l'indirizzo MAC di ogni host a ogni ciclo, segnalando un cambiamento rispetto al precedente (possibile conflitto IP, dispositivo sostituito, o ARP spoofing) con un marcatore su STATO, una notifica live su riga dedicata, e un file di dettaglio sotto `SpingData\macchanges`. Funziona solo per host sullo stesso segmento di rete locale: l'ARP non attraversa i router.

## [2.12.3]

### Corretto
- `-DisplayFilter UpOnly`/`DownOnly` non filtrava correttamente (in alcuni casi zero host risultavano corrispondere, in altri tutti): la causa era uno `switch` annidato dentro un blocco `Where-Object`, che ridefinisce silenziosamente `$_` al valore su cui sta facendo lo switch (la stringa del filtro) invece di lasciarlo riferito all'host corrente della pipeline - un'insidia nota ma sottile di PowerShell. Sostituito con un semplice `if`/`elseif` che non tocca `$_`.

## [2.12.1]

### Corretto
- Le etichette nuove aggiunte in una versione più recente (es. quelle del filtro host) risultavano in inglese anche con lingua italiana attiva, se il file `SpingData\lang\it.json` era stato generato da una versione precedente dello script e non conteneva ancora quelle chiavi. Il merge ora parte dal dizionario italiano incorporato invece che da quello inglese, quindi le chiavi mancanti dal file cache ripiegano sull'italiano più recente. Le chiavi già presenti nel file (anche con testo superato) restano invariate per non sovrascrivere personalizzazioni: per un riallineamento completo, cancella `SpingData\lang\it.json` (e `en.json`) così si rigenerano da zero al prossimo avvio.

## [2.12.0]

### Aggiunto
- `-DisplayFilter` (`UpOnly`/`DownOnly`) ora mostra una vista **compatta**, senza buchi tra gli host: quando l'insieme visibile cambia, le righe vengono ridisegnate riusando esclusivamente lo spazio già riservato all'avvio (nessun `Clear-Host`, nessun ricalcolo dell'altezza del buffer). Il ridisegno è limitato da un debounce pari a `ResumeThreshold` × `IntervalMillis`, per non sfarfallare su reti che flappano. Passare a `All` con il tasto `F` ripristina la disposizione originale di tutti gli host.
- Tasto `R` durante il monitoraggio: azzera tutti i contatori accumulati per host (inviati, ricevuti, persi, fallimenti consecutivi, jitter) senza interrompere e rilanciare lo script.

### Corretto
- Il tasto `F` non compariva nella descrizione mostrata da `-Help` (era presente solo nelle istruzioni a runtime).

## [2.11.0]

### Aggiunto
- Parametro `-DisplayFilter` (`All` default, `UpOnly`, `DownOnly`) per mostrare nella dashboard solo gli host raggiungibili o solo quelli non raggiungibili. Le righe restano nella posizione fissa assegnata all'avvio (nessun ricalcolo del layout): gli host esclusi mantengono la loro riga, semplicemente vuota, per non reintrodurre i rischi di rendering legati allo scroll del buffer che avevamo già risolto. Cambia al volo con il tasto `F` durante il monitoraggio (Tutti → Solo attivi → Solo inattivi → Tutti), con feedback nel titolo della finestra. Non disponibile in modalità `-Summary`.

## [2.10.2]

### Corretto
- La riga live del tracciamento percorso mostrava sempre lo stesso host (il primo nell'elenco che risultasse attivo), lasciando invisibili le tracce in corso su altri host se quello restava attivo più a lungo (tipico di un host irraggiungibile, con molti hop senza risposta). Ora ruota tra tutte le tracce attualmente attive, con un contatore (es. "2/4") quando ce n'è più di una.

## [2.10.1]

### Aggiunto
- Riga dedicata della dashboard che mostra live il tracciamento del percorso in corso (host, hop attuale su totale, IP scoperti finora), o quando nessuna traccia è attiva il conto alla rovescia in minuti alla prossima. Prima non c'era modo di confermare che `-TracePathChanges` stesse effettivamente lavorando quando il percorso non cambiava.

## [2.10.0]

### Aggiunto
- Parametro `-TracePathChanges`: ritraccia periodicamente il percorso di rete verso ogni host, indipendentemente dal ciclo di ping e da `-TraceOnFailure`, con una sonda nativa (nessun processo esterno, nessuna dipendenza dalla lingua di Windows) e non bloccante (un hop per ciclo, spalmato su più cicli). Segnala qualunque differenza rispetto alla traccia precedente, sia nel numero di hop sia negli hop stessi a parità di lunghezza. Un marcatore compare su STATO per quel ciclo, e il dettaglio completo prima/dopo viene salvato in un file sotto `SpingData\pathtraces`.
- Parametri `-PathTraceIntervalMinutes` (default 15) e `-PathTraceMaxHops` (default 20) per controllare frequenza e profondità del tracciamento.

## [2.9.0]

### Aggiunto
- Parametro `-LogFormat` (`Csv` di default, o `Json`): il formato JSON scrive un oggetto compatto per riga (JSON Lines/NDJSON), pensato per l'ingestione in streaming da parte di strumenti SIEM/monitoring (Splunk, ELK, Sentinel, ecc.), con più campi rispetto alle colonne fisse del CSV: protocollo, jitter, giorni alla scadenza del certificato quando disponibile. L'estensione del file di log di default segue il formato scelto (`.csv` o `.jsonl`). Persistibile con `-SaveAsDefault`.

## [Infrastruttura]

### Aggiunto
- GitHub Action con PSScriptAnalyzer (`.github/workflows/psscriptanalyzer.yml`): analisi statica automatica di `Sping.ps1` a ogni push/pull request su `main`. Fallisce solo su errori bloccanti, mostra gli avvisi come informativi; esclude `PSAvoidUsingWriteHost` (uso deliberato per la dashboard colorata in console). Badge di stato aggiunto in cima a entrambi i README.

## [2.8.4]

### Corretto
- `-IgnoreCertificateErrors` per il monitoraggio HTTPS vero e proprio (non la sonda del certificato, già corretta in 2.5.9) usava lo stesso schema poi dimostrato rotto: uno scriptblock PowerShell come callback di validazione TLS, invocato da .NET su un thread privo di Runspace. Anche un semplice `{ $true }` è comunque codice PowerShell che richiede un Runspace per eseguire, quindi il bypass rischiava di fallire silenziosamente (o far fallire l'intera connessione) esattamente come il bug già diagnosticato per il certificato. Risolto compilando una vera classe .NET con `Add-Type` (bytecode reale, nessuna dipendenza da Runspace) al posto dello scriptblock.

## [2.8.3]

### Aggiunto
- Con più di 40 host in modalità completa (senza `-Summary` già specificato), lo script ora chiede interattivamente se passare a `-Summary` invece di limitarsi ad avvisare. Basta premere Invio o rispondere "no" per restare in modalità completa.

## [2.8.2]

### Corretto
- L'avviso "troppi host, valuta -Summary" (introdotto in 2.8.1) non si vedeva mai con molti host, perché veniva stampato prima delle centinaia di righe host, finendo fuori vista quando la console scorreva per stamparle. Ora è stampato dopo, restando l'ultima riga visibile (le righe della dashboard, una volta create, si aggiornano per posizione e non ne vengono aggiunte altre).

### Aggiunto
- Parametro `-SummaryColumns` (default 4): numero di host per riga nella griglia compatta di `-Summary`, prima fisso. Persistibile con `-SaveAsDefault`.

## [2.8.1]

### Aggiunto
- Parametri `-TraceCooldownMinutes` (default 10) e `-MaxConcurrentTraces` (default 5) per `-TraceOnFailure`: evitano di ritracciare un host che flappa troppo di frequente e di esaurire le risorse di sistema quando molti host cadono insieme (es. un range CIDR ampio). I traceroute in eccesso vengono saltati, non accodati.
- Avviso live sulla riga 1 della dashboard (solo modalità completa, non `-Summary`) che mostra l'ultimo traceroute avviato o saltato e il motivo.
- Avviso quando si monitorano più di 40 host in modalità dashboard completa, suggerendo `-Summary` per una vista più compatta - utile in particolare con range/CIDR ampi (es. un `/24`).

### Modificato
- Margine di sicurezza sull'altezza del buffer console aumentato, per maggiore tranquillità con conteggi host elevati.

## [2.8.0]

### Aggiunto
- La lingua di default ora viene rilevata automaticamente dalla cultura UI di sistema al primo avvio (italiano se il sistema è in italiano, altrimenti inglese), invece di partire sempre in inglese. Il rilevamento vale solo alla creazione iniziale delle impostazioni: una volta salvata una scelta (esplicita o tramite `-SaveAsDefault`), quella resta autorevole.
- Parametro `-DisableAlerts`: avvia con l'allarme sonoro/vocale disattivato invece che attivo di default, persistibile con `-SaveAsDefault`. Resta comunque disponibile il toggle live col tasto `A` durante il monitoraggio.

## [2.7.0]

### Aggiunto
- Parametro `-TraceOnFailure`: quando un host passa da raggiungibile a non raggiungibile (o TTL scaduto), avvia `tracert` per quell'host come processo indipendente in background, con l'output salvato in un file con timestamp sotto `SpingData\traces`. Scatta una volta per episodio di down (transizione 0→1 fallimenti consecutivi), non ad ogni ciclo fallito, e non blocca in alcun modo la dashboard - nessuna cattura/interpretazione dell'output in tempo reale, l'utente legge il file quando gli serve. I file generati durante la sessione sono elencati nel riepilogo finale.

## [2.6.0]

### Aggiunto
- Ogni host in `-ComputerName` (o in una lista salvata) può ora essere un range/CIDR/subnet mask invece di un singolo indirizzo, espanso automaticamente in più host: `10.0.0.0/23`, `10.0.0.0/255.255.254.0`, `10.0.0.1-10.0.0.50`, o la scorciatoia `10.0.0.1-50` (solo ultimo ottetto). Network e broadcast esclusi automaticamente (eccetto /31 e /32). Deduplica automatica se un host compare sia esplicitamente sia dentro un range.
- Parametro `-MaxRangeHosts` (default 1024): limite di sicurezza sul numero di host generabili da un singolo range/CIDR, per evitare di monitorare per errore migliaia di host da un range troppo ampio.

### Rimosso
- Tolto il blocco diagnostico temporaneo per la colonna CERT(gg) (introdotto in 2.5.5, non più necessario dopo la correzione definitiva in 2.5.9).

## [2.5.8]

### Modificato
- La colonna CERT(gg) ora compare solo con `-Protocol Https`, invece di essere sempre presente con un `-` per ICMP/HTTP/TCP dove non ha senso.

## [2.5.5] - [2.5.7]

### Corretto
- Diagnosi e correzione, in più passaggi, della colonna CERT(gg) rimasta sempre vuota: causa finale identificata in una connessione TLS riusata dal pool del processo PowerShell (da un lancio precedente dello script), che impediva alla validazione del certificato, e quindi al nostro punto di lettura, di scattare di nuovo. Risolto forzando una connessione nuova (`KeepAlive = $false`) per la sonda dedicata, e catturando il certificato direttamente dal callback di validazione di `ServicePointManager` invece che dalla proprietà `ServicePoint.Certificate` (nota per essere inaffidabile in .NET Framework).

## [2.5.4]

### Corretto
- Colonna CERT(gg) ancora sempre `-` con monitoraggio HTTPS funzionante: la sonda apriva una connessione nuova "fredda" (handshake TCP+TLS completo) ma con lo stesso timeout stretto usato per il monitoraggio (che invece riusa connessioni gia' aperte), risultando probabilmente troppo corta su reti con latenza/ispezione significativa. Ora la sonda usa un timeout dedicato, molto piu' ampio (dato che gira una sola volta all'avvio). Aggiunto anche un fallback via `ServicePointManager.FindServicePoint` per gli scenari con proxy in cui `req.ServicePoint` potrebbe non essere l'oggetto realmente usato per la connessione.

## [2.5.3]

### Corretto
- **Regressione critica introdotta in 2.5.2**: agganciare la cattura della scadenza certificato al callback di validazione TLS delle richieste HTTPS del monitoraggio (invocato da .NET su un thread di I/O in background) poteva far fallire l'intera connessione HTTPS ("The SSL connection could not be established"), rompendo il monitoraggio vero e proprio. Rimosso quel meccanismo.
- La lettura della scadenza certificato torna a essere una chiamata separata e isolata (un suo eventuale fallimento non tocca il monitoraggio), ora basata su `HttpWebRequest`/`ServicePoint` invece della connessione TLS grezza di 2.5.0/2.5.1: rispetta automaticamente proxy e percorso di rete come il monitoraggio HTTPS reale, risolvendo il problema per cui la colonna CERT(gg) restava sempre `-` anche con host raggiungibili.

## [2.5.2]

### Corretto
- La colonna CERT(gg) mostrava sempre `-` anche con `-Protocol Https` funzionante (200 OK): la sonda dedicata apriva una connessione TLS grezza separata (`TcpClient`+`SslStream`), che in alcuni ambienti di rete (proxy aziendale non attraversato da una connessione diretta, ispezione TLS del firewall, timeout troppo stretto) falliva silenziosamente anche quando il monitoraggio HTTPS vero e proprio funzionava. Risolto catturando la scadenza del certificato direttamente dalle richieste HTTPS del monitoraggio già funzionanti (stesso `HttpClient`, stesso percorso di rete), invece di aprire una connessione aggiuntiva.

## [2.5.1]

### Modificato
- La scadenza del certificato TLS (`-Protocol Https`) ora ha una colonna dedicata CERT(gg) in dashboard e nel riepilogo finale, sempre visibile (mostra `-` per gli altri protocolli), invece di un suffisso testuale appiccicato a STATO solo quando in prossimità della scadenza. Un `!` segnala quando si rientra entro `-CertWarningDays` giorni.

## [2.5.0]

### Aggiunto
- Nuovo `-Protocol Tcp` con parametro `-Port` obbligatorio: verifica se una porta TCP specifica accetta connessioni, invece di un ping ICMP o una richiesta web.
- Controllo scadenza certificato TLS con `-Protocol Https`: letto una sola volta all'avvio per host (non ad ogni ciclo, per non aggiungere carico), la colonna STATO segnala quando la scadenza rientra entro `-CertWarningDays` giorni (default 30) o è già passata.
- Colonna JITTER(ms) in dashboard e nel riepilogo finale, calcolata con la stessa formula di RFC 3550/1889 (media mobile della variazione tra RTT consecutivi).
- La pausa minima di sicurezza contro comportamenti simili a un flood/DDoS (introdotta in 2.3.1 per Http/Https) si applica ora anche a `-Protocol Tcp`.

## [2.4.0]

### Aggiunto
- Colonna RICEVUTI nella dashboard live (prima presente solo nel riepilogo finale).
- Localizzazione dell'interfaccia tramite file JSON esterni: inglese di default, italiano selezionabile con `-Language it`, estendibile ad altre lingue copiando `SpingData\lang\en.json` come base per un nuovo `<codice>.json`.
- Percorso dati (impostazioni, liste, log, lingue) rilevato automaticamente: `SpingData` accanto allo script se scrivibile (per una cartella davvero portabile), altrimenti `%APPDATA%\SM-Script\Sping` come ripiego.
- Parametro `-Language`, persistibile con `-SaveAsDefault` come gli altri parametri comportamentali.

## [2.3.1]

### Aggiunto
- Intervallo minimo di 3000 ms imposto automaticamente con `-Protocol Http`/`Https` (anche se se ne richiede uno più basso, con avviso esplicito), per non rischiare che il monitoraggio assomigli a un flood/DDoS verso gli host controllati: una richiesta HTTP/HTTPS è molto più onerosa di un ping ICMP.

## [2.3.0]

### Aggiunto
- Tasto `A` durante il monitoraggio per attivare/disattivare l'allarme sonoro/vocale al volo, senza fermare lo script. Lo stato (ON/OFF) è visibile nel titolo della finestra della console.
- Parametro `-Protocol` (`Icmp` di default, `Http`, `Https`): con Http/Https ogni ciclo invia una richiesta web asincrona parallela a ogni host invece di un ping ICMP: successo su codice di stato 2xx/3xx, RTT(ms) è la latenza di risposta completa, STATO mostra il codice (o il motivo dell'errore/timeout).
- Parametro `-IgnoreCertificateErrors` (solo con `-Protocol Https`) per saltare la validazione del certificato TLS, utile per host interni con certificati self-signed.
- `Protocol` persistito tra le impostazioni salvabili con `-SaveAsDefault` e mostrato da `-ShowSettings`.

## [2.2.0]

### Aggiunto
- Riscrittura completa da VBScript a PowerShell.
- Ping parallelo di tutti gli host ad ogni ciclo tramite `System.Net.NetworkInformation.Ping` asincrono (al posto di WMI).
- Dashboard live in console: una riga fissa per host, aggiornata sul posto senza flicker né scroll.
- Modalità `-Summary`: riga compatta unica con simboli per host (`!!` successo, `TX` TTL Expired, `..` altro fallimento).
- Log CSV opzionale (`-Log` / `-LogFile`), disattivato di default, file aperto una sola volta all'avvio.
- Allarme sonoro/vocale (WAV + sintesi vocale, con fallback a beep) al ripristino di un host dopo la soglia di fallimenti consecutivi.
- Impostazioni e liste host salvate come JSON in `%APPDATA%\SM-Script\Sping`, non più nel registro.
- Gestione pulita dell'interruzione (`Q` o `Ctrl+C`), con riepilogo finale sempre stampato.
- Help completo via comment-based help (`-Help` o nessun parametro).
- Colori per riga nella dashboard: verde (successo), arancione (fallimento sotto soglia), rosso (fallimento da soglia `-ResumeThreshold` in su), giallo (FQDN non risolto, priorità massima). Applicati anche ai simboli della modalità `-Summary` e al riepilogo finale.
- Risoluzione DNS indipendente e asincrona ad ogni ciclo (parallela al ping), cosi' la colonna IP riflette sempre la risoluzione corrente anche se la cache DNS scade o il record cambia.
- Larghezza della colonna host calcolata dinamicamente sul nome più lungo tra quelli monitorati, per non sfasare le colonne successive con FQDN lunghi.
- Riepilogo finale riformattato con le stesse intestazioni/colori/larghezza colonna della dashboard live, al posto della tabella generica di PowerShell.

### Corretto
- Binding di più host posizionali (`ValueFromRemainingArguments`) che falliva con più di un argomento posizionale.
- Colonna IP che mostrava `0.0.0.0` sui timeout invece di conservare l'ultimo IP valido.
- Righe della dashboard che non si aggiornavano tutte (solo l'ultima) per una race condition nella lettura ripetuta di `CursorTop` su Windows Terminal/ConPTY. Risolto con una singola lettura iniziale e offset aritmetici per riga.
- Word-wrap di intestazione/righe più larghe della finestra che sfasava gli indici di riga e causava crash su `SetCursorPosition`. Risolto troncando/riempiendo ogni riga alla larghezza console.
- Righe duplicate/crash dopo esecuzioni ripetute dovuti a scroll del buffer da contenuto precedente. Risolto con `Clear-Host` a inizio di ogni sessione di monitoraggio.
- Banner con la versione dello script che spariva perché stampato prima del `Clear-Host`. Ora ristampato subito dopo.
- Errore visibile in console quando un FQDN non risolveva, causato da `Task.WaitAll` che rilanciava l'eccezione aggregata prima della gestione prevista. Risolto attendendo il completamento dei task senza propagare l'eccezione a quel punto.
- Dashboard "sballata" su console con buffer verticale ridotto (es. Windows PowerShell classica su alcuni PC): il buffer scorreva e rinumerava le righe durante la stampa iniziale, invalidando le coordinate assolute calcolate. Risolto forzando un'altezza di buffer sufficiente e troncando il messaggio di avviso larghezza finestra che andava a capo da solo consumando righe non contate.

## [1.x] - Sping.vbs (originale)

Versione VBScript originale: ping multi-host, TTL/timeout, allarme sonoro al ripristino, impostazioni e liste host nel registro di Windows.
