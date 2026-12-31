<#
.SYNOPSIS
    Sping v2.33.0 - Advanced multi-host ping monitor (PowerShell rewrite of the original Sping.vbs).

.DESCRIPTION
    Pings one or more hosts IN PARALLEL every cycle, showing a live dashboard in the console
    (one fixed row per host, updated in place - no flicker, no scrolling) and optionally writing
    a structured CSV log (opened once at start, not reopened every cycle). Plays a sound/voice
    alert when a host that was down comes back up. Settings, saved host lists and language files
    are stored as JSON in a "SpingData" folder next to the script when that location is writable
    (fully portable - copy the whole folder anywhere), otherwise under %APPDATA%\SM-Script\Sping.

    Only the hosts that fit in the window are drawn: the others are on further pages (PageUp/PageDown or
    Left/Right arrow). A status row always shows page, unreachable hosts and how many of them are off
    screen. Pages are recomputed whenever the window is resized.

    Press H at any time during monitoring for an on-screen list of every available keyboard
    shortcut (stop, alerts, host filter, counter reset, live logging toggle). Q or Ctrl+C always
    stops cleanly, with no terminating errors and a final summary always printed.

.PARAMETER ComputerName
    One or more hosts / IP addresses to ping (pinged in parallel every cycle). Besides plain
    hostnames/IPs, each entry also accepts:
      - a CIDR range: 10.0.0.0/23
      - a subnet mask range: 10.0.0.0/255.255.254.0
      - an IP range: 10.0.0.1-10.0.0.50, or the shorthand 10.0.0.1-50 (last octet only)
    Network and broadcast addresses are excluded automatically (except for /31 and /32).

.PARAMETER MaxRangeHosts
    Safety cap on how many hosts a single CIDR/mask/range entry can expand to (default 1024) - to
    avoid accidentally monitoring (and flooding) thousands of hosts from a typo or an overly broad range.

.PARAMETER TraceOnFailure
    When a host's consecutive-failure count goes from 0 to 1 (the start of a new down episode -
    unreachable or TTL expired), runs "tracert -d -h 20 -w 1000" for that host as an independent
    background process (does not block the dashboard) and saves its output to a timestamped file
    under SpingData\traces. Fires once per down episode, not on every failed cycle - subject to
    -TraceCooldownMinutes and -TraceMaxConcurrent below. A brief on-screen notice (row 1) shows the
    latest trace started or skipped.

.PARAMETER TraceCooldownMinutes
    Only relevant with -TraceOnFailure. Minimum minutes between two traceroutes for the SAME host,
    to avoid re-tracing a flapping host on every down episode. Default: 10.

.PARAMETER TraceMaxConcurrent
    Only relevant with -TraceOnFailure. Cap on how many tracert processes can be running at once
    across ALL hosts, to avoid exhausting system resources when many hosts fail together (e.g. a
    broad CIDR range going down at once). Default: 5. Extra traces are skipped, not queued.

.PARAMETER PathTrace
    Periodically re-traces the route to every host (independent of the ping cycle, and independent
    of -TraceOnFailure) using a native, non-blocking hop-by-hop probe spread across several cycles
    (one hop per cycle, never pausing the dashboard), and flags it if the route differs from the
    previous trace - different hop count, or same count with different hops. A change appends a
    brief marker to STATO for that cycle, and full before/after hop details are saved to a
    timestamped file under SpingData\pathtraces.

.PARAMETER PathTraceIntervalMinutes
    Only relevant with -PathTrace. Minutes between the end of one completed trace and the
    start of the next, per host. Default: 15.

.PARAMETER PathTraceMaxHops
    Only relevant with -PathTrace. Maximum hops to probe before giving up on reaching the
    destination. Default: 20.

.PARAMETER DisplayFilter
    Which hosts to show in the dashboard: All (default), UpOnly (only reachable hosts), or
    DownOnly (only unreachable hosts). With UpOnly/DownOnly the view is compact (no gaps),
    redrawn only when the visible set changes, using solely the row space already reserved at
    startup (no extra Clear-Host, no buffer resize). Redraws are debounced to ResumeThreshold *
    IntervalMillis to avoid flicker on flapping networks. Cycle live with the F key during
    monitoring (All -> UpOnly -> DownOnly -> All), which also restores each host's original
    position when returning to All. Also works in -Summary mode: the grid is rebuilt to show
    only the matching hosts, with the same debounce to avoid flicker on flapping networks.

.PARAMETER MacMonitor
    Reads each host's MAC address from Windows' own neighbor table (Get-NetNeighbor, requires the
    NetTCPIP module - built into Windows 8/Server 2012 and later) every cycle, flagging it if it
    changes from the previous one (possible IP conflict, replaced device, or ARP spoofing). Relies
    on the ping traffic itself having already populated a correct entry through the right network
    interface, so it only works for hosts on the same local network segment as the machine running
    the script - it does not cross routers, so this is not meaningful for hosts reachable only over
    a WAN. Adds MAC1..MACn columns to the dashboard (see -MacHistoryDepth): MAC1 is the first
    address seen (green), each later distinct one fills the next column (red). A change also
    appends a brief marker to STATO for that cycle and is logged in full to a timestamped file
    under SpingData\macchanges, regardless of how many history columns are shown.

.PARAMETER MacHistoryDepth
    Only relevant with -MacMonitor. Number of MAC-history columns shown in the dashboard
    (MAC1, MAC2, ...), reserved once at startup - never added mid-session, to avoid recomputing
    the layout while running. Default: 3. Changes beyond this many are still fully logged to
    SpingData\macchanges even though the dashboard only shows the first -MacHistoryDepth ones.

.PARAMETER ListName
    Name of a previously saved host list to ping (can be combined with -ComputerName).
    Supports Tab completion: press Tab after -ListName to cycle through saved lists (Shift+Tab goes
    back, Ctrl+Space shows them all in a menu with host count and comment). Matches lists that start
    with the typed text first, then lists that contain it. Names with spaces are quoted automatically.

.PARAMETER Comment
    Optional free text describing what this session is monitoring, shown in yellow in the dashboard header
    (like a saved list's comment) and in the final summary. It can be added, changed or removed at any time
    during monitoring with the C key (Enter saves, Esc cancels, empty text removes it). It is also written
    to the log, on every row, as it was at that moment (Comment column in Csv, or "comment" in Json). It belongs
    to this session only: it is never saved as a setting. To store a comment with a list, use -ListComment instead.

.PARAMETER Domain
    DNS suffix appended to every host (e.g. "contoso.local").

.PARAMETER Count
    Number of ping cycles to run. Default from config (999999 = effectively continuous).

.PARAMETER Protocol
    Icmp (default), Http, Https, or Tcp. With Http/Https, each cycle sends a parallel async web request
    to every host instead of an ICMP echo: success is a 2xx/3xx status code, RTT(ms) is the full
    response latency, and STATO shows the status code (or the error/timeout reason). With Tcp, each
    cycle attempts a TCP connection to -Port instead: success means the port accepted the connection.

.PARAMETER Port
    TCP port to connect to. Required with -Protocol Tcp.

.PARAMETER CertIgnoreErrors
    Only relevant with -Protocol Https. Skip TLS certificate validation (useful for internal hosts
    with self-signed certificates).

.PARAMETER CertWarningDays
    Only relevant with -Protocol Https. Once per host, at startup, the server's TLS certificate
    expiration date is read (a dedicated lightweight handshake, not repeated every cycle). If it
    expires within this many days, STATO shows a warning suffix. Default: 30.

.PARAMETER DisableAlerts
    Starts with the sound/voice alert disabled instead of the default enabled (can still be toggled
    live with the A key during monitoring). Persist with -SaveAsDefault to always start disabled.

.PARAMETER Language
    UI language code, e.g. "en" or "it". Default: auto-detected from the system's UI language on
    first run (Italian if the system is in Italian, English otherwise), then whatever was last saved.
    Reads/writes JSON files under SpingData\lang - edit an existing one or add a new "<code>.json"
    with the same keys to customize or add a language.

.PARAMETER TimeToLive
    TTL for each ping packet sent. Only relevant with -Protocol Icmp. Not to be confused with the dashboard's
    TTL column, which is the TTL of the last reply received (a change usually means a different route or a
    different device answering; shown and logged on Windows only), nor with TTLEXP, which counts the "TTL expired" errors.
    The first TTL received from a host is its reference: while the current one differs, the value is shown in
    orange and STATUS tells the reference. The R key takes the current TTL as the new reference.

.PARAMETER TimeoutMillis
    Timeout in milliseconds to wait for each reply.

.PARAMETER IntervalMillis
    Pause in milliseconds between ping cycles. With -Protocol Http/Https, un minimo di 3000ms viene imposto
    automaticamente (anche se ne chiedi uno piu' basso) per non rischiare di sembrare un flood/DDoS verso
    gli host monitorati.

.PARAMETER ResumeThreshold
    Number of consecutive failures after which a recovery triggers the sound/voice alert. Hosts that recover
    within about 3 seconds share a single announcement; hosts that recover while it is being spoken are
    announced together right after it. Above 10 hosts only their number is spoken.

.PARAMETER Summary
    Show a compact grid instead of one full row per host. Columns per row are always computed
    automatically from the current window width, adapting live if the window is resized.

.PARAMETER SoundFile
    WAV file to play when a host recovers.

.PARAMETER Log
    Enable logging to the default path (SpingData\logs next to the script, or %APPDATA%\SM-Script\Sping\logs
    as fallback - see DESCRIPTION). Off by default. Format controlled by -LogFormat. Can also be turned on
    or off live during monitoring with the L key, without restarting the session - if logging was off at
    startup, pressing L determines and uses the same default path this parameter would have.

.PARAMETER LogFile
    Enable logging to a specific path (implies -Log). Off by default.

.PARAMETER LogFormat
    Csv (default) or Json. Json writes one compact JSON object per line (JSON Lines / NDJSON,
    suitable for streaming ingestion by SIEM/monitoring tools such as Splunk, ELK, or Sentinel)
    with more fields than the fixed CSV columns: protocol, jitter, and certificate days-to-expiry
    when available. The default log filename extension matches the format (.csv or .jsonl) unless
    -LogFile sets an explicit path.

.PARAMETER LogRetentionDays
    If set, deletes files older than this many days from every SpingData subfolder that
    accumulates files over time (logs, traces, pathtraces, macchanges) once at startup - not
    continuously during the session. Disabled by default (nothing is ever deleted unless this is
    explicitly set). A brief summary of how many files were removed is shown if any were.

.PARAMETER SaveAsDefault
    Persist the numeric/behavioural parameters given on this run as the new defaults.

.PARAMETER ShowSettings
    Show current default settings and exit.

.PARAMETER ListShow
    Show all saved host lists and exit.

.PARAMETER ListSave
    Save the host source under -ListName for future reuse, then exit. Host source is either
    -ComputerName or -ImportFile (exactly one - using both is an error). With -ImportFile, if the
    CSV has a ListName column, -ListName must be omitted: every distinct value in that column
    becomes its own saved list in one pass (bulk import), and -ListComment is ignored in favor of
    the CSV's own optional Comment column (first non-empty value per list wins). Without a
    ListName column, -ListName is required and the CSV's Host column becomes that one list.

.PARAMETER ListRemove
    Delete the host list named by -ListName, then exit.

.PARAMETER ImportFile
    Only relevant with -ListSave. Path to a CSV file to read hosts from instead of -ComputerName.
    Delimiter (comma or semicolon) is auto-detected. Required column: Host (one entry per row -
    IP, hostname, range, or CIDR, same syntax as -ComputerName). Optional columns: ListName (for
    bulk import of several lists from one file - see -ListSave) and Comment (per-list
    description, only meaningful alongside ListName). Extra columns are ignored.

.PARAMETER ListComment
    Only relevant with -ListSave (and only when not bulk-importing several lists from one CSV -
    see -ImportFile). Free-text description saved alongside the list, shown by -ListShow. If
    omitted while updating an existing list, its current comment is kept.

.PARAMETER Help
    Show this full help and exit. Also shown automatically if the script is run with no parameters at all.

.EXAMPLE
    .\Sping.ps1

.EXAMPLE
    .\Sping.ps1 192.168.1.1 web-server-01 10.0.0.5 -Count 50 -TimeoutMillis 500

.EXAMPLE
    .\Sping.ps1 10.0.0.0/23 -Summary

.EXAMPLE
    .\Sping.ps1 db-server-01 web-server-02 -TraceOnFailure -Log

.EXAMPLE
    .\Sping.ps1 -ListName Core -Domain contoso.local -Summary -Log

.EXAMPLE
    .\Sping.ps1 10.0.0.1 10.0.0.2 -ListName Core -ListSave

.EXAMPLE
    .\Sping.ps1 www.contoso.local -Protocol Https -CertIgnoreErrors

.EXAMPLE
    .\Sping.ps1 db-server-01 -Protocol Tcp -Port 1433

.EXAMPLE
    .\Sping.ps1 10.0.0.1 10.0.0.2 -Comment "Router dopo cambio firmware"

.EXAMPLE
    .\Sping.ps1 -ListName Core -DisplayFilter DownOnly

.EXAMPLE
    .\Sping.ps1 192.168.1.1 192.168.1.254 -MacMonitor -MacHistoryDepth 4 -Log

.EXAMPLE
    .\Sping.ps1 -ListName Core -Log -LogRetentionDays 30 -SaveAsDefault

.EXAMPLE
    .\Sping.ps1 -ListName "Sedi Nord" -ImportFile .\sedi_nord.csv -ListComment "Router sedi Nord Italia" -ListSave

.EXAMPLE
    .\Sping.ps1 -ImportFile .\tutte_le_sedi.csv -ListSave

.EXAMPLE
    .\Sping.ps1 -ShowSettings -Language it

.NOTES
    Requires Windows PowerShell 5.1 or later (also runs on newer PowerShell). No external modules
    or dependencies - only built-in .NET classes and Windows APIs (Get-NetNeighbor requires the
    NetTCPIP module, built into Windows 8/Server 2012 and later, only needed with -MacMonitor).
    Tested on Windows 10/11 and Windows Server 2016+.

    Run with -ShowSettings to see the current saved defaults and where they're stored, or
    -ListShow to see saved host lists. See CHANGELOG.md in the repository for the full version
    history, and README.md for a fuller usage guide with more examples.

.LINK
    https://github.com/SMGK74/sping
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$ComputerName,

    # Completamento con Tab dei nomi lista salvati: premendo Tab dopo -ListName PowerShell propone le liste
    # di lists.json, e ogni Tab successivo passa alla successiva (Shift+Tab torna indietro, Ctrl+Space le
    # mostra tutte in un menu con numero host e commento). Prima le liste che INIZIANO col testo digitato,
    # poi quelle che lo CONTENGONO (es. "Nord" trova anche "Sedi Nord"). Nomi con spazi vengono quotati.
    # Il blocco gira nel contesto del completamento, non dello script: non puo' usare le funzioni o le
    # variabili dello script, quindi ricalcola da se' il percorso di lists.json (stessa logica di
    # Resolve-SpingDataDir: prima SpingData accanto allo script, poi %APPDATA%). Ogni errore viene
    # ingoiato: un completamento fallito non deve mai sporcare la riga di comando.
    [ArgumentCompleter({
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        try {
            $scriptDir = $PSScriptRoot
            if (-not $scriptDir) {
                $cmd = Get-Command -Name $commandName -CommandType ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($cmd -and $cmd.Source) { $scriptDir = Split-Path -Parent $cmd.Source }
            }
            $candidates = @()
            if ($scriptDir) { $candidates += (Join-Path (Join-Path $scriptDir 'SpingData') 'lists.json') }
            if ($env:APPDATA) { $candidates += (Join-Path $env:APPDATA 'SM-Script\Sping\lists.json') }
            $listsPath = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
            if (-not $listsPath) { return }

            $lists = Get-Content -LiteralPath $listsPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if (-not $lists) { return }

            $typed = ([string]$wordToComplete).Trim("'", '"')
            $pattern = [System.Management.Automation.WildcardPattern]::Escape($typed)
            $names = @($lists.PSObject.Properties.Name | Sort-Object)
            $startsWith = @($names | Where-Object { $_ -like "$pattern*" })
            $contains   = @($names | Where-Object { $_ -like "*$pattern*" -and $startsWith -notcontains $_ })

            foreach ($name in ($startsWith + $contains)) {
                $value = $lists.$name
                if ($value -and $value.PSObject.Properties.Name -contains 'Hosts') {
                    $hostCount = @($value.Hosts).Count
                    $comment   = [string]$value.Comment
                } else {
                    $hostCount = @($value).Count
                    $comment   = ''
                }
                $completion = if ($name -match "[\s'`"`$;,(){}@&|<>#]") { "'" + ($name -replace "'", "''") + "'" } else { $name }
                $tooltip = if ($comment) { "$name  ($hostCount host) - $comment" } else { "$name  ($hostCount host)" }
                [System.Management.Automation.CompletionResult]::new($completion, $name, 'ParameterValue', $tooltip)
            }
        } catch { }
    })]
    [string]$ListName,
    [string]$Comment = '',
    [string]$Domain = '',
    [ValidateRange(1, [int]::MaxValue)]
    [int]$Count,
    [ValidateSet('Icmp', 'Http', 'Https', 'Tcp')]
    [string]$Protocol,
    [ValidateRange(1, 65535)]
    [int]$Port,
    [int]$MaxRangeHosts,
    [switch]$TraceOnFailure,
    [int]$TraceCooldownMinutes,
    [int]$TraceMaxConcurrent,
    [switch]$PathTrace,
    [int]$PathTraceIntervalMinutes,
    [int]$PathTraceMaxHops,
    [ValidateSet('All', 'UpOnly', 'DownOnly')]
    [string]$DisplayFilter,
    [switch]$MacMonitor,
    [int]$MacHistoryDepth,
    [switch]$CertIgnoreErrors,
    [ValidateRange(0, 3650)]
    [int]$CertWarningDays,
    [switch]$DisableAlerts,
    [string]$Language,
    [ValidateRange(1, 255)]
    [int]$TimeToLive,
    [ValidateRange(1, 600000)]
    [int]$TimeoutMillis,
    [ValidateRange(1, 3600000)]
    [int]$IntervalMillis,
    [ValidateRange(1, 1000)]
    [int]$ResumeThreshold,
    [switch]$Summary,
    [string]$SoundFile,
    [switch]$Log,
    [string]$LogFile,
    [ValidateSet('Csv', 'Json')]
    [string]$LogFormat,
    [int]$LogRetentionDays,
    [switch]$SaveAsDefault,
    [switch]$ShowSettings,
    [switch]$ListShow,
    [switch]$ListSave,
    [switch]$ListRemove,
    [string]$ImportFile,
    [string]$ListComment,
    [switch]$Help
)

# Nessun parametro, oppure -Help esplicito: mostra la guida sintetica ed esci (nome, sinossi, sintassi,
# descrizione, esempi - come da prassi PowerShell). Per tutto, incluse le note, si usa Get-Help -Full a parte.
if ($Help -or $PSBoundParameters.Count -eq 0) {
    Get-Help $PSCommandPath
    return
}

$script:ScriptVersion = '2.33.0'
Write-Host "Sping v$ScriptVersion" -ForegroundColor DarkCyan

#region Paths & config -------------------------------------------------------

function Resolve-SpingDataDir {
    # Preferisce una cartella accanto allo script (SpingData), cosi' l'intera cartella e' portabile:
    # copiabile su un'altra macchina o su una chiavetta con impostazioni, liste e log al seguito.
    # Se non e' scrivibile (es. script in Program Files o percorso condiviso in sola lettura),
    # ripiega su %APPDATA%, sempre scrivibile per l'utente corrente indipendentemente da dove si trova lo script.
    $scriptDir = if ($PSCommandPath) { Split-Path -Parent $PSCommandPath } else { $PWD.Path }
    $portableDir = Join-Path $scriptDir 'SpingData'
    try {
        if (-not (Test-Path $portableDir)) { New-Item -ItemType Directory -Path $portableDir -Force -ErrorAction Stop | Out-Null }
        $testFile = Join-Path $portableDir '.writetest'
        [System.IO.File]::WriteAllText($testFile, 'ok')
        Remove-Item $testFile -Force -ErrorAction SilentlyContinue
        return $portableDir
    } catch {
        return (Join-Path $env:APPDATA 'SM-Script\Sping')
    }
}

$script:ConfigDir  = Resolve-SpingDataDir
$script:ConfigFile = Join-Path $ConfigDir 'settings.json'
$script:ListsFile  = Join-Path $ConfigDir 'lists.json'
$script:LogDir     = Join-Path $ConfigDir 'logs'
$script:LangDir    = Join-Path $ConfigDir 'lang'
$script:TraceDir   = Join-Path $ConfigDir 'traces'
$script:PathTraceDir = Join-Path $ConfigDir 'pathtraces'
$script:MacChangeDir = Join-Path $ConfigDir 'macchanges'

function Get-SpingConfig {
    # Rilevata dalla cultura UI di sistema solo alla creazione iniziale del file (primo avvio in assoluto):
    # se il sistema e' in italiano, il default parte in italiano, altrimenti in inglese. Una volta creato,
    # il file resta autorevole - questo rilevamento non sovrascrive una scelta gia' salvata in seguito.
    $detectedLanguage = if ([System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'it') { 'it' } else { 'en' }
    $defaults = [ordered]@{
        TimeToLive      = 80
        ResumeThreshold = 5
        Count           = 999999
        TimeoutMillis   = 1000
        IntervalMillis  = 1000
        Summary         = $false
        LogFormat       = 'Csv'
        LogRetentionDays = 0
        DisplayFilter   = 'All'
        SoundFile       = 'resume.wav'
        Protocol        = 'Icmp'
        Port            = 0
        CertWarningDays = 30
        Language        = $detectedLanguage
        AlertsEnabled   = $true
        PathOfferShown  = $false
    }
    if (-not (Test-Path $ConfigDir)) { New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null }
    if (-not (Test-Path $ConfigFile)) {
        $defaults | ConvertTo-Json | Set-Content -Path $ConfigFile -Encoding UTF8
        return [pscustomobject]$defaults
    }
    try {
        $cfg = Get-Content $ConfigFile -Raw | ConvertFrom-Json
        foreach ($key in $defaults.Keys) {
            if (-not ($cfg.PSObject.Properties.Name -contains $key)) {
                $cfg | Add-Member -NotePropertyName $key -NotePropertyValue $defaults[$key]
            }
        }
        return $cfg
    } catch {
        # Messaggio in inglese: a questo punto la lingua non e' ancora risolta (dipende proprio dal config
        # che qui e' corrotto), quindi resta un fallback neutro invece di dipendere da $S.
        Write-Warning "Config file corrupted, restoring defaults."
        $defaults | ConvertTo-Json | Set-Content -Path $ConfigFile -Encoding UTF8
        return [pscustomobject]$defaults
    }
}

function Save-SpingConfig {
    param($Config)
    # Scrittura atomica: si scrive prima su un file temporaneo e poi lo si rinomina sopra quello definitivo
    # con Move-Item -Force (operazione atomica sullo stesso volume). Cosi' un crash o un kill del processo
    # proprio a meta' salvataggio non puo' mai lasciare settings.json troncato o corrotto.
    $tempFile = "$ConfigFile.tmp"
    $Config | ConvertTo-Json | Set-Content -Path $tempFile -Encoding UTF8
    Move-Item -Path $tempFile -Destination $ConfigFile -Force
}

function Get-SpingLists {
    if (-not (Test-Path $ConfigDir)) { New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null }
    if (-not (Test-Path $ListsFile)) {
        '{}' | Set-Content -Path $ListsFile -Encoding UTF8
        return [pscustomobject]@{}
    }
    try {
        return Get-Content $ListsFile -Raw | ConvertFrom-Json
    } catch {
        Write-Warning "Lists file corrupted, restoring empty."
        '{}' | Set-Content -Path $ListsFile -Encoding UTF8
        return [pscustomobject]@{}
    }
}

function Save-SpingLists {
    param($Lists)
    # Stessa scrittura atomica di Save-SpingConfig (vedi commento li'): mai un lists.json corrotto a meta' salvataggio.
    $tempFile = "$ListsFile.tmp"
    $Lists | ConvertTo-Json | Set-Content -Path $tempFile -Encoding UTF8
    Move-Item -Path $tempFile -Destination $ListsFile -Force
}

function Get-SpingListHosts {
    # Le liste salvate da versioni precedenti sono un semplice array di host; quelle nuove sono un oggetto
    # {Hosts, Comment}. Questa funzione legge entrambi i formati allo stesso modo, cosi' le liste vecchie
    # continuano a funzionare senza bisogno di una migrazione esplicita.
    param($ListValue)
    if ($null -eq $ListValue) { return @() }
    if ($ListValue.PSObject.Properties.Name -contains 'Hosts') { return @($ListValue.Hosts) }
    return @($ListValue)
}

function Get-SpingListComment {
    param($ListValue)
    if ($ListValue -and $ListValue.PSObject.Properties.Name -contains 'Comment') { return $ListValue.Comment }
    return ''
}

# Stringhe integrate (fallback garantito, e base per generare i file lingua al primo avvio).
# L'inglese e' il default; l'italiano e le altre lingue sono file JSON in SpingData\lang, liberamente
# personalizzabili o duplicabili per aggiungerne di nuove (basta un file <codice>.json con le stesse chiavi).
$script:BuiltInStrings = @{
    en = @{
        CurrentSettingsHeader = "Current settings ({0}):"
        NoSavedLists          = "No saved lists."
        SavedListsHeader      = "Saved lists ({0}):"
        SpecifyListNameSave   = "Specify -ListName to save the list."
        SpecifyHostForList    = "Specify at least one host with -ComputerName to save the list '{0}'."
        ListSaved             = "List '{0}' saved with {1} hosts."
        SpecifyListNameRemove = "Specify -ListName to remove a list."
        ListRemoved           = "List '{0}' removed."
        ListNotExist          = "List '{0}' does not exist."
        ListNotExistIgnored   = "List '{0}' does not exist, it will be ignored."
        ImportFileConflictComputerName = "-ImportFile and -ComputerName can't be used together - the hosts would come from two different places."
        ImportFileNeedsListSave = "-ImportFile is only meaningful together with -ListSave."
        ImportFileConflictListName = "This CSV has a ListName column (bulk import): omit -ListName, it's read from the file for each list."
        ImportFileNotFound    = "File not found: {0}"
        ImportFileReadError   = "Could not read '{0}': {1}"
        ImportFileNoHosts     = "No usable rows found in '{0}' (missing or empty Host column?)."
        ListsImported         = "{0} list(s) imported from {1}."
        SettingsSaved         = "Settings saved as default."
        NoHostsError           = "No hosts to ping. Specify -ComputerName and/or -ListName. Use -ListShow to see saved lists."
        HttpIntervalWarning   = "With -Protocol {0} the minimum interval is {1}ms to avoid overloading the monitored hosts (requested: {2}ms)."
        AlertsOn              = "Alerts: ON"
        AlertsOff             = "Alerts: OFF"
        WidthWarning          = "Note: the window is narrower than {0} columns, some columns will be cut off. Widen the window or use -Summary."
        PageStatus            = "Page {0}/{1} | down: {2} ({3} off screen) | hosts {4}-{5} of {6}"
        PageStatusKeys        = " | PgUp/PgDn to change page"
        PageSummaryHint       = " | -Summary for a more compact view"
        WindowTooLow          = "Window too short: hosts are not visible, make it taller | down: {0}"
        ManyHostsPrompt       = "You're about to monitor {0} hosts in full dashboard mode, which likely won't fit on one screen. Switch to -Summary? [Y/n]: "
        MonitoringBanner      = "Sping - monitoring {0} hosts in parallel"
        ListBanner            = "List: {0}"
        ListBannerWithComment = "List: {0} - {1}"
        ListBannerExtraHosts  = " (+{0} from command line)"
        SessionComment        = "Comment: {0}"
        CommentPrompt         = "Comment (Enter saves, Esc cancels): "
        Instructions          = "Press H for the list of commands, Q or Ctrl+C to stop cleanly."
        ColHost               = "HOST"
        ColIp                 = "IP"
        ColStatus             = "STATUS"
        ColRtt                = "RTT(ms)"
        ColSent               = "SENT"
        ColReceived           = "RECEIVED"
        ColLost               = "LOST"
        ColLossPct            = "LOSS%"
        ColTtlExp             = "TTLEXP"
        ColTtl                = "TTL"
        TtlChangedSuffix      = "[TTL was {0}]"
        Waiting               = "waiting..."
        MonitoringEnded       = "Monitoring ended."
        LogSavedTo            = "Log saved to: {0}"
        TraceNoticesHeader    = "Traceroute started on failure (independent background process, output saved to):"
        TraceStarted          = "Traceroute started for {0}"
        TraceSkippedCooldown  = "Traceroute skipped for {0} (cooldown active)"
        TraceSkippedCap       = "Traceroute skipped for {0} (max concurrent reached)"
        PathChanged           = "Route changed for {0}"
        PathChangedSuffix     = "[ROUTE CHANGED]"
        PathChangeNoticesHeader = "Route changes detected (full before/after path saved to):"
        MacChanged            = "MAC address changed for {0}"
        MacChangedSuffix      = "[MAC CHANGED]"
        MacChangeNoticesHeader = "MAC address changes detected (possible IP conflict, saved to):"
        ColMacPrefix          = "MAC"
        LogRotationDone       = "Log rotation: removed {0} file(s) older than {1} days"
        HelpTitle             = "Available commands:"
        HelpQuit              = "  Q / Ctrl+C  Stop cleanly"
        HelpAlerts            = "  A           Toggle sound/voice alert on or off"
        HelpFilter            = "  F           Cycle which hosts are shown (All / Up only / Down only)"
        HelpComment           = "  C           Write or edit the session comment"
        HelpPage              = "  PgUp/PgDn   Previous/next page of hosts (also Left/Right arrow)"
        HelpReset             = "  R           Reset accumulated counters (sent, received, lost, jitter) and the TTL reference"
        HelpHelp              = "  H           Show/hide this help"
        HelpLog               = "  L           Toggle logging on or off (does not restart the session)"
        HelpTrace             = "  T           Toggle automatic traceroute-on-failure (only with 10 hosts or fewer)"
        LangFileRefreshed     = "Language file updated to the latest text: {0} (redo any manual customization if you had made one)"
        LogOn                 = "Log: ON"
        LogOff                = "Log: OFF"
        AutoTraceOn           = "Auto-trace: ON"
        AutoTraceOff          = "Auto-trace: OFF"
        TraceToggleTooManyHosts = "Auto-trace can only be toggled live with 10 hosts or fewer ({0} monitored) - use -TraceOnFailure at startup instead"
        LogSizeWarning        = "Log folder is now {0} MB - consider -LogRetentionDays to clean up old files"
        PathOfferPrompt       = "Add {0} to your PATH so you can run 'sping' from any folder? (Y/N)"
        PathOfferDone         = "Added to PATH. Open a new PowerShell window for it to take effect."
        PathOfferFailed       = "Could not update PATH: {0}"
        PathTraceProgress     = "Path trace {0}: hop {1}/{2} -> {3}"
        PathTraceNextIn       = "Next path trace: {0} in {1} min"
        FilterLabel           = "Filter"
        FilterKeyHint         = " (F to change)"
        FilterAll             = "All"
        FilterUpOnly          = "Up only"
        FilterDownOnly        = "Down only"
        PingError             = "Ping error"
        RequestError          = "Request error"
        Timeout               = "Timeout"
        ResumeSpeech          = "The address {0} is reachable again"
        ResumeSpeechMany      = "The addresses {0} are reachable again"
        ResumeSpeechAnd       = " and "
        ResumeSpeechCount     = "{0} addresses are reachable again"
        TcpError              = "Connection error"
        TcpOpen               = "Port {0} open"
        TcpPortRequired       = "-Port is required with -Protocol Tcp."
        ColJitter             = "JITTER(ms)"
        ColCertExp            = "CERT(d)"
        IpNotResolved         = "Not resolved"
        DnsNotResolvedStatus  = "DNS not resolved (failed attempts: {0})"
        TotalHostsWarning     = "Across all the combined ranges/lists you're about to monitor {0} hosts in total (the per-range safety cap is {1} - this total comes from adding up several entries). Make sure this is intentional before proceeding."
    }
    it = @{
        CurrentSettingsHeader = "Impostazioni correnti ({0}):"
        NoSavedLists          = "Nessuna lista salvata."
        SavedListsHeader      = "Liste salvate ({0}):"
        SpecifyListNameSave   = "Specifica -ListName per salvare la lista."
        SpecifyHostForList    = "Specifica almeno un host con -ComputerName per salvare la lista '{0}'."
        ListSaved             = "Lista '{0}' salvata con {1} host."
        SpecifyListNameRemove = "Specifica -ListName per rimuovere una lista."
        ListRemoved           = "Lista '{0}' rimossa."
        ListNotExist          = "La lista '{0}' non esiste."
        ListNotExistIgnored   = "La lista '{0}' non esiste, verra' ignorata."
        ImportFileConflictComputerName = "-ImportFile e -ComputerName non si possono usare insieme: gli host arriverebbero da due posti diversi."
        ImportFileNeedsListSave = "-ImportFile ha senso solo insieme a -ListSave."
        ImportFileConflictListName = "Questo CSV ha una colonna ListName (import massivo): non specificare -ListName, viene letto dal file per ogni lista."
        ImportFileNotFound    = "File non trovato: {0}"
        ImportFileReadError   = "Impossibile leggere '{0}': {1}"
        ImportFileNoHosts     = "Nessuna riga utilizzabile trovata in '{0}' (colonna Host mancante o vuota?)."
        ListsImported         = "{0} liste importate da {1}."
        SettingsSaved         = "Impostazioni salvate come default."
        NoHostsError           = "Nessun host da pingare. Specifica -ComputerName e/o -ListName. Usa -ListShow per vedere le liste salvate."
        HttpIntervalWarning   = "Con -Protocol {0} l'intervallo minimo e' {1}ms per non rischiare di sovraccaricare gli host monitorati (richiesto: {2}ms)."
        AlertsOn              = "Avvisi: ON"
        AlertsOff             = "Avvisi: OFF"
        WidthWarning          = "Nota: la finestra e' piu' stretta di {0} colonne, alcune colonne verranno tagliate. Allarga la finestra o usa -Summary."
        PageStatus            = "Pagina {0}/{1} | inattivi: {2} ({3} fuori schermo) | host {4}-{5} di {6}"
        PageStatusKeys        = " | PagSu/PagGiu per cambiare pagina"
        PageSummaryHint       = " | -Summary per una vista piu' compatta"
        WindowTooLow          = "Finestra troppo bassa: host non visibili, allungala | inattivi: {0}"
        ManyHostsPrompt       = "Stai per monitorare {0} host in modalita' completa, che probabilmente non entra in una schermata. Passare a -Summary? [S/n]: "
        MonitoringBanner      = "Sping - monitoraggio {0} host in parallelo"
        ListBanner            = "Lista: {0}"
        ListBannerWithComment = "Lista: {0} - {1}"
        ListBannerExtraHosts  = " (+{0} da riga di comando)"
        SessionComment        = "Commento: {0}"
        CommentPrompt         = "Commento (Invio salva, Esc annulla): "
        Instructions          = "Premi H per l'elenco dei comandi, Q oppure Ctrl+C per interrompere in modo pulito."
        ColHost               = "HOST"
        ColIp                 = "IP"
        ColStatus             = "STATO"
        ColRtt                = "RTT(ms)"
        ColSent               = "INVIATI"
        ColReceived           = "RICEVUTI"
        ColLost               = "PERSI"
        ColLossPct            = "LOSS%"
        ColTtlExp             = "TTLEXP"
        ColTtl                = "TTL"
        TtlChangedSuffix      = "[TTL era {0}]"
        Waiting               = "in attesa..."
        MonitoringEnded       = "Monitoraggio terminato."
        LogSavedTo            = "Log salvato in: {0}"
        TraceNoticesHeader    = "Traceroute avviati sui fallimenti (processo indipendente in background, output salvato in):"
        TraceStarted          = "Traceroute avviato per {0}"
        TraceSkippedCooldown  = "Traceroute saltato per {0} (cooldown attivo)"
        TraceSkippedCap       = "Traceroute saltato per {0} (limite massimo raggiunto)"
        PathChanged           = "Percorso cambiato per {0}"
        PathChangedSuffix     = "[PERCORSO CAMBIATO]"
        PathChangeNoticesHeader = "Cambi di percorso rilevati (percorso prima/dopo completo salvato in):"
        MacChanged            = "Indirizzo MAC cambiato per {0}"
        MacChangedSuffix      = "[MAC CAMBIATO]"
        MacChangeNoticesHeader = "Cambi di indirizzo MAC rilevati (possibile conflitto IP, salvato in):"
        ColMacPrefix          = "MAC"
        LogRotationDone       = "Rotazione log: rimossi {0} file più vecchi di {1} giorni"
        HelpTitle             = "Comandi disponibili:"
        HelpQuit              = "  Q / Ctrl+C  Interrompi in modo pulito"
        HelpAlerts            = "  A           Attiva/disattiva l'allarme sonoro/vocale"
        HelpFilter            = "  F           Cambia il filtro host mostrati (Tutti / Solo attivi / Solo inattivi)"
        HelpComment           = "  C           Scrivi o modifica il commento della sessione"
        HelpPage              = "  Pag Su/Giu  Pagina di host precedente/successiva (anche frecce sinistra/destra)"
        HelpReset             = "  R           Azzera i contatori accumulati (inviati, ricevuti, persi, jitter) e il TTL di riferimento"
        HelpHelp              = "  H           Mostra/nascondi questa guida"
        HelpLog               = "  L           Attiva/disattiva la scrittura del log (senza riavviare la sessione)"
        HelpTrace             = "  T           Attiva/disattiva la traccia automatica sui fallimenti (solo con 10 host o meno)"
        LangFileRefreshed     = "File lingua aggiornato all'ultimo testo: {0} (rifai eventuali personalizzazioni manuali se ne avevi fatte)"
        LogOn                 = "Log: ON"
        LogOff                = "Log: OFF"
        AutoTraceOn           = "Traccia automatica: ON"
        AutoTraceOff          = "Traccia automatica: OFF"
        TraceToggleTooManyHosts = "La traccia automatica si puo' attivare al volo solo con 10 host o meno ({0} monitorati) - usa -TraceOnFailure all'avvio"
        LogSizeWarning        = "La cartella dei log ha raggiunto {0} MB - valuta -LogRetentionDays per ripulire i file vecchi"
        PathOfferPrompt       = "Aggiungere {0} al PATH cosi' puoi lanciare 'sping' da qualsiasi cartella? (S/N)"
        PathOfferDone         = "Aggiunto al PATH. Apri una nuova finestra PowerShell perche' abbia effetto."
        PathOfferFailed       = "Non sono riuscito ad aggiornare il PATH: {0}"
        PathTraceProgress     = "Tracciamento {0}: hop {1}/{2} -> {3}"
        PathTraceNextIn       = "Prossima traccia percorso: {0} tra {1} min"
        FilterLabel           = "Filtro"
        FilterKeyHint         = " (F per cambiare)"
        FilterAll             = "Tutti"
        FilterUpOnly          = "Solo attivi"
        FilterDownOnly        = "Solo inattivi"
        PingError             = "Errore ping"
        RequestError          = "Errore richiesta"
        Timeout               = "Timeout"
        ResumeSpeech          = "L'indirizzo {0} e' di nuovo raggiungibile"
        ResumeSpeechMany      = "Gli indirizzi {0} sono di nuovo raggiungibili"
        ResumeSpeechAnd       = " e "
        ResumeSpeechCount     = "{0} indirizzi sono di nuovo raggiungibili"
        TcpError              = "Errore di connessione"
        TcpOpen               = "Porta {0} aperta"
        TcpPortRequired       = "-Port e' obbligatorio con -Protocol Tcp."
        ColJitter             = "JITTER(ms)"
        ColCertExp            = "CERT(gg)"
        IpNotResolved         = "Non risolto"
        DnsNotResolvedStatus  = "DNS non risolto (tentativi falliti: {0})"
        TotalHostsWarning     = "Sommando tutti i range/liste indicati stai per monitorare {0} host in totale (il limite di sicurezza per singolo range e' {1} - questo totale viene dalla somma di piu' voci). Assicurati che sia voluto prima di procedere."
    }
}

function Get-SpingStrings {
    param([string]$Language)

    if (-not (Test-Path $LangDir)) {
        try { New-Item -ItemType Directory -Path $LangDir -Force -ErrorAction Stop | Out-Null } catch { }
    }

    # Al primo avvio scrive i file delle lingue integrate (se assenti), cosi' l'utente puo' modificarli
    # o copiarne uno come base per aggiungere altre lingue in SpingData\lang\<codice>.json. Ogni file viene
    # marcato con la versione dello script che l'ha generato ("_GeneratedByVersion"): se una versione piu'
    # recente rileva un file piu' vecchio, lo rigenera con il testo aggiornato invece di tenere per sempre
    # etichette superate (era il problema esatto del titolo/istruzioni rimasti in inglese o col testo vecchio).
    foreach ($langCode in $script:BuiltInStrings.Keys) {
        $langFile = Join-Path $LangDir "$langCode.json"
        if (-not (Test-Path $langFile)) {
            try {
                $toWrite = $script:BuiltInStrings[$langCode].Clone()
                $toWrite['_GeneratedByVersion'] = $script:ScriptVersion
                $toWrite | ConvertTo-Json | Set-Content -Path $langFile -Encoding UTF8 -ErrorAction Stop
            } catch { }
        }
    }

    # Base del merge: il dizionario incorporato per la lingua richiesta, se nota, altrimenti l'inglese.
    # Prima usava sempre l'inglese come base: una chiave nuova assente da un file cache piu' vecchio
    # (creato da una versione precedente dello script) finiva quindi sempre in inglese anche con lingua
    # italiana attiva, invece di ripiegare sull'italiano incorporato piu' recente.
    $merged = if ($script:BuiltInStrings.ContainsKey($Language)) { $script:BuiltInStrings[$Language].Clone() } else { $script:BuiltInStrings['en'].Clone() }
    $langFile = Join-Path $LangDir "$Language.json"
    if (Test-Path $langFile) {
        try {
            $loaded = Get-Content $langFile -Raw | ConvertFrom-Json
            $fileVersion = $loaded.'_GeneratedByVersion'
            if ($script:BuiltInStrings.ContainsKey($Language) -and $fileVersion -ne $script:ScriptVersion) {
                # File generato da una versione diversa (o precedente all'introduzione del marcatore stesso):
                # rigenera da zero con il testo incorporato aggiornato. Eventuali personalizzazioni manuali
                # nel file vengono perse a questo punto - da qui l'avviso, cosi' si sa che vanno rifatte.
                $refreshed = $script:BuiltInStrings[$Language].Clone()
                $refreshed['_GeneratedByVersion'] = $script:ScriptVersion
                try {
                    $refreshed | ConvertTo-Json | Set-Content -Path $langFile -Encoding UTF8 -ErrorAction Stop
                    Write-Host ($script:BuiltInStrings[$Language]['LangFileRefreshed'] -f $langFile) -ForegroundColor DarkGray
                } catch { }
                $merged = $refreshed
            } else {
                foreach ($prop in $loaded.PSObject.Properties) {
                    if ($prop.Name -ne '_GeneratedByVersion') { $merged[$prop.Name] = $prop.Value }
                }
            }
        } catch { }
    } elseif (-not $script:BuiltInStrings.ContainsKey($Language) -and $Language -ne 'en') {
        Write-Warning "Language '$Language' not found under $LangDir, falling back to English."
    }
    return $merged
}

# Config e lingua vengono risolti subito, prima degli handler di utilita' sotto, cosi' anche i loro
# messaggi sono nella lingua scelta.
$cfg = Get-SpingConfig
$Language = if ($PSBoundParameters.ContainsKey('Language')) { $Language } elseif ($cfg.Language) { $cfg.Language } else { if ([System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'it') { 'it' } else { 'en' } }
if (-not $PSBoundParameters.ContainsKey('DisableAlerts')) { $DisableAlerts = -not [bool]$cfg.AlertsEnabled }
$script:S = Get-SpingStrings -Language $Language

#endregion

#region Handlers for the "utility" parameter sets ----------------------------

if ($ImportFile -and -not $ListSave) {
    throw $S.ImportFileNeedsListSave
}

if ($ShowSettings) {
    Write-Host ("`n" + ($S.CurrentSettingsHeader -f $ConfigFile)) -ForegroundColor Cyan
    $cfg | Format-List | Out-String | Write-Host
    return
}

if ($ListShow) {
    $lists = Get-SpingLists
    $names = $lists.PSObject.Properties.Name
    if (-not $names) {
        Write-Host $S.NoSavedLists
    } else {
        Write-Host ("`n" + ($S.SavedListsHeader -f $ListsFile)) -ForegroundColor Cyan
        foreach ($n in $names) {
            $hostsForDisplay = Get-SpingListHosts -ListValue $lists.$n
            $commentForDisplay = Get-SpingListComment -ListValue $lists.$n
            $line = "  {0}: {1}" -f $n, ($hostsForDisplay -join ', ')
            if ($commentForDisplay) { $line += "  [$commentForDisplay]" }
            Write-Host $line
        }
    }
    return
}

if ($ListSave) {
    if ($ImportFile -and $ComputerName -and $ComputerName.Count -gt 0) {
        throw $S.ImportFileConflictComputerName
    }
    if ($ImportFile) {
        # Auto-rileva il separatore: virgola o punto e virgola (Excel in italiano usa quest'ultimo, dato
        # che la virgola serve per i decimali). Riconosciuto valido solo se produce davvero una colonna Host.
        if (-not (Test-Path $ImportFile)) { throw ($S.ImportFileNotFound -f $ImportFile) }
        $csvRows = $null
        foreach ($delim in @(',', ';')) {
            try {
                $attempt = Import-Csv -Path $ImportFile -Delimiter $delim -ErrorAction Stop
                if ($attempt | Get-Member -Name 'Host' -ErrorAction SilentlyContinue) {
                    $csvRows = $attempt
                    break
                }
            } catch { }
        }
        if (-not $csvRows) {
            throw ($S.ImportFileReadError -f $ImportFile, "colonna 'Host' non trovata (provati sia virgola sia punto e virgola come separatore)")
        }
        $hasListNameColumn = [bool]($csvRows | Get-Member -Name 'ListName' -ErrorAction SilentlyContinue)
        if ($hasListNameColumn) {
            # Import massivo: ogni valore distinto di ListName diventa una lista propria in un solo passaggio.
            if ($ListName) { throw $S.ImportFileConflictListName }
            $lists = Get-SpingLists
            $grouped = $csvRows | Where-Object { $_.Host -and $_.ListName } | Group-Object -Property ListName
            if ($grouped.Count -eq 0) { throw ($S.ImportFileNoHosts -f $ImportFile) }
            foreach ($group in $grouped) {
                $hostsForList = @($group.Group | ForEach-Object { $_.Host } | Where-Object { $_ })
                if ($hostsForList.Count -eq 0) { continue }
                $existingComment = ''
                if ($lists.PSObject.Properties.Name -contains $group.Name) {
                    $existingComment = Get-SpingListComment -ListValue $lists.($group.Name)
                }
                # Primo commento non vuoto per quel nome di lista vince; non serve ripeterlo su ogni riga.
                $csvComment = ($group.Group | Where-Object { $_.PSObject.Properties.Name -contains 'Comment' -and $_.Comment } | Select-Object -First 1).Comment
                $finalComment = if ($csvComment) { $csvComment } else { $existingComment }
                $entry = [pscustomobject]@{ Hosts = $hostsForList; Comment = $finalComment }
                $lists | Add-Member -NotePropertyName $group.Name -NotePropertyValue $entry -Force
            }
            Save-SpingLists -Lists $lists
            Write-Host ($S.ListsImported -f $grouped.Count, $ImportFile) -ForegroundColor Green
            return
        } else {
            # Import singolo: tutte le righe del CSV finiscono nella lista indicata da -ListName.
            if (-not $ListName) { throw $S.SpecifyListNameSave }
            $hostsFromCsv = @($csvRows | Where-Object { $_.Host } | ForEach-Object { $_.Host })
            if ($hostsFromCsv.Count -eq 0) { throw ($S.ImportFileNoHosts -f $ImportFile) }
            $lists = Get-SpingLists
            $existingComment = ''
            if ($lists.PSObject.Properties.Name -contains $ListName) {
                $existingComment = Get-SpingListComment -ListValue $lists.$ListName
            }
            $finalComment = if ($PSBoundParameters.ContainsKey('ListComment')) { $ListComment } else { $existingComment }
            $entry = [pscustomobject]@{ Hosts = $hostsFromCsv; Comment = $finalComment }
            $lists | Add-Member -NotePropertyName $ListName -NotePropertyValue $entry -Force
            Save-SpingLists -Lists $lists
            Write-Host ($S.ListSaved -f $ListName, $hostsFromCsv.Count) -ForegroundColor Green
            return
        }
    }
    # Percorso tradizionale: host passati con -ComputerName invece che da file.
    if (-not $ListName) {
        throw $S.SpecifyListNameSave
    }
    if (-not $ComputerName -or $ComputerName.Count -eq 0) {
        throw ($S.SpecifyHostForList -f $ListName)
    }
    $lists = Get-SpingLists
    $existingComment = ''
    if ($lists.PSObject.Properties.Name -contains $ListName) {
        $existingComment = Get-SpingListComment -ListValue $lists.$ListName
    }
    $finalComment = if ($PSBoundParameters.ContainsKey('ListComment')) { $ListComment } else { $existingComment }
    $entry = [pscustomobject]@{ Hosts = $ComputerName; Comment = $finalComment }
    $lists | Add-Member -NotePropertyName $ListName -NotePropertyValue $entry -Force
    Save-SpingLists -Lists $lists
    Write-Host ($S.ListSaved -f $ListName, $ComputerName.Count) -ForegroundColor Green
    return
}

if ($ListRemove) {
    if (-not $ListName) {
        throw $S.SpecifyListNameRemove
    }
    $lists = Get-SpingLists
    if ($lists.PSObject.Properties.Name -contains $ListName) {
        $lists.PSObject.Properties.Remove($ListName)
        Save-SpingLists -Lists $lists
        Write-Host ($S.ListRemoved -f $ListName) -ForegroundColor Green
    } else {
        Write-Warning ($S.ListNotExist -f $ListName)
    }
    return
}

#endregion

#region IP range / CIDR expansion ---------------------------------------------

function ConvertTo-SpingUInt32Ip {
    param([string]$IpString)
    $addr = [System.Net.IPAddress]::Parse($IpString)
    $bytes = $addr.GetAddressBytes()
    if ($bytes.Length -ne 4) { throw "Solo indirizzi IPv4 sono supportati per range/CIDR ('$IpString')." }
    if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
    return [BitConverter]::ToUInt32($bytes, 0)
}

function ConvertFrom-SpingUInt32Ip {
    param([uint32]$Value)
    $bytes = [BitConverter]::GetBytes($Value)
    if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
    return ([System.Net.IPAddress]::new($bytes)).ToString()
}

function Expand-SpingCidr {
    param([string]$BaseIp, [int]$Prefix, [int]$MaxHosts, [string]$Original)
    if ($Prefix -lt 0 -or $Prefix -gt 32) { throw "Prefisso CIDR non valido in '$Original' (deve essere tra 0 e 32)." }
    $baseVal = ConvertTo-SpingUInt32Ip -IpString $BaseIp
    $hostBits = 32 - $Prefix
    $networkVal = if ($Prefix -eq 0) { [uint32]0 } else { $baseVal -band ([uint32]::MaxValue -shl $hostBits) }
    $totalAddresses = [uint64]1 -shl $hostBits

    if ($Prefix -ge 31) {
        # /31 (RFC 3021, coppie punto-punto) e /32 (host singolo): nessun network/broadcast da escludere.
        $firstVal = [uint64]$networkVal
        $lastVal = [uint64]$networkVal + $totalAddresses - 1
    } else {
        $firstVal = [uint64]$networkVal + 1
        $lastVal = [uint64]$networkVal + $totalAddresses - 2
    }

    $count = $lastVal - $firstVal + 1
    if ($count -gt $MaxHosts) {
        throw "'$Original' comprende $count host utilizzabili, oltre il limite di sicurezza di $MaxHosts (usa -MaxRangeHosts per alzarlo - con cautela: monitorare troppi host in parallelo puo' sovraccaricare la rete)."
    }
    $result = New-Object System.Collections.Generic.List[string]
    for ($v = $firstVal; $v -le $lastVal; $v++) { $result.Add((ConvertFrom-SpingUInt32Ip -Value ([uint32]$v))) }
    return $result.ToArray()
}

function Expand-SpingTarget {
    param([string]$Target, [int]$MaxHosts)

    # CIDR: 10.0.0.0/23
    if ($Target -match '^(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})/(\d{1,2})$') {
        return Expand-SpingCidr -BaseIp $Matches[1] -Prefix ([int]$Matches[2]) -MaxHosts $MaxHosts -Original $Target
    }

    # Subnet mask: 10.0.0.0/255.255.254.0
    if ($Target -match '^(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})/(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})$') {
        $baseIp = $Matches[1]
        $maskVal = ConvertTo-SpingUInt32Ip -IpString $Matches[2]
        $prefix = 0
        # BUG REALE TROVATO DAI TEST PESTER: "[uint32]0x80000000" sembra innocuo ma fallisce silenziosamente.
        # PowerShell analizza il letterale esadecimale 0x80000000 come Int32 PRIMA del cast (bit di segno
        # attivo = -2147483648 con la semantica Int32), e il cast esplicito a [uint32] controlla il VALORE
        # (non il semplice pattern di bit) quindi fallisce con "Cannot convert value -2147483648 to type
        # System.UInt32". Essendo un errore non bloccante (nessun $ErrorActionPreference='Stop' impostato),
        # l'assegnazione falliva in silenzio, $bit restava $null, il ciclo non girava mai e $prefix restava
        # sempre 0 - rompendo di fatto OGNI subnet mask passata con la sintassi "/255.255.254.0" (veniva
        # sempre rifiutata come "bit non contigui", anche se perfettamente valida). "[uint32]1 -shl 31" ottiene
        # lo stesso valore (2147483648) con aritmetica gia' a 32 bit senza segno, senza passare da un letterale
        # con segno.
        $bit = [uint32]1 -shl 31
        while ($bit -ne 0 -and ($maskVal -band $bit) -ne 0) { $prefix++; $bit = $bit -shr 1 }
        $expectedMask = if ($prefix -eq 0) { [uint32]0 } else { [uint32]::MaxValue -shl (32 - $prefix) }
        if ($maskVal -ne $expectedMask) { throw "La subnet mask in '$Target' non e' valida (i bit non sono contigui)." }
        return Expand-SpingCidr -BaseIp $baseIp -Prefix $prefix -MaxHosts $MaxHosts -Original $Target
    }

    # Range con trattino: 10.0.0.1-10.0.0.50, oppure scorciatoia 10.0.0.1-50 (solo ultimo ottetto)
    if ($Target -match '^(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})-(\d{1,3}(?:\.\d{1,3}\.\d{1,3}\.\d{1,3})?)$') {
        $startIp = $Matches[1]
        $endPart = $Matches[2]
        $endIp = if ($endPart -match '^\d{1,3}$') {
            if ([int]$endPart -gt 255) {
                throw "L'ultimo numero del range '$Target' supera 255 (indirizzo IP non valido)."
            }
            $octets = $startIp.Split('.')
            "$($octets[0]).$($octets[1]).$($octets[2]).$endPart"
        } else {
            $endPart
        }
        $startVal = ConvertTo-SpingUInt32Ip -IpString $startIp
        $endVal = ConvertTo-SpingUInt32Ip -IpString $endIp
        if ($endVal -lt $startVal) { throw "Nel range '$Target' l'IP finale precede quello iniziale." }
        $count = [uint64]$endVal - $startVal + 1
        if ($count -gt $MaxHosts) {
            throw "Il range '$Target' comprende $count host, oltre il limite di sicurezza di $MaxHosts (usa -MaxRangeHosts per alzarlo - con cautela: monitorare troppi host in parallelo puo' sovraccaricare la rete)."
        }
        $result = New-Object System.Collections.Generic.List[string]
        for ($v = $startVal; $v -le $endVal; $v++) { $result.Add((ConvertFrom-SpingUInt32Ip -Value $v)) }
        return $result.ToArray()
    }

    # Non e' un range/CIDR/mask: host singolo, restituito invariato.
    return @($Target)
}

#endregion

#region Build the effective monitor configuration -----------------------------

if (-not $PSBoundParameters.ContainsKey('TimeToLive'))      { $TimeToLive      = $cfg.TimeToLive }
if (-not $PSBoundParameters.ContainsKey('ResumeThreshold')) { $ResumeThreshold = $cfg.ResumeThreshold }
if (-not $PSBoundParameters.ContainsKey('Count'))            { $Count          = $cfg.Count }
if (-not $PSBoundParameters.ContainsKey('TimeoutMillis'))    { $TimeoutMillis  = $cfg.TimeoutMillis }
if (-not $PSBoundParameters.ContainsKey('IntervalMillis'))   { $IntervalMillis = $cfg.IntervalMillis }
if (-not $PSBoundParameters.ContainsKey('SoundFile'))        { $SoundFile      = $cfg.SoundFile }
if (-not $PSBoundParameters.ContainsKey('Summary'))          { $Summary        = [bool]$cfg.Summary }
if (-not $PSBoundParameters.ContainsKey('LogFormat')) { $LogFormat = if ($cfg.LogFormat) { $cfg.LogFormat } else { 'Csv' } }
if (-not $PSBoundParameters.ContainsKey('LogRetentionDays')) { $LogRetentionDays = if ($cfg.LogRetentionDays) { $cfg.LogRetentionDays } else { 0 } }
if (-not $PSBoundParameters.ContainsKey('DisplayFilter')) { $DisplayFilter = if ($cfg.DisplayFilter) { $cfg.DisplayFilter } else { 'All' } }
if (-not $PSBoundParameters.ContainsKey('Protocol'))         { $Protocol       = $cfg.Protocol }
if (-not $Protocol) { $Protocol = 'Icmp' }
if (-not $PSBoundParameters.ContainsKey('Port') -and $cfg.Port) { $Port = $cfg.Port }
if (-not $PSBoundParameters.ContainsKey('CertWarningDays'))  { $CertWarningDays = if ($cfg.CertWarningDays) { $cfg.CertWarningDays } else { 30 } }
if ($Protocol -eq 'Tcp' -and -not $Port) {
    Write-Error $S.TcpPortRequired
    return
}

# L'intervallo di default (1s) e' pensato per ICMP, molto leggero lato server. Una richiesta HTTP/HTTPS/TCP e'
# ben piu' onerosa (connessione, TLS, generazione risposta): ripetuta troppo di frequente e a lungo puo'
# assomigliare a un flood/DDoS verso l'host monitorato. Imponiamo quindi una pausa minima piu' prudente.
$httpMinIntervalMillis = 3000
if ($Protocol -ne 'Icmp') {
    if (-not $PSBoundParameters.ContainsKey('IntervalMillis') -and $IntervalMillis -lt $httpMinIntervalMillis) {
        $IntervalMillis = $httpMinIntervalMillis
    } elseif ($IntervalMillis -lt $httpMinIntervalMillis) {
        Write-Warning ($S.HttpIntervalWarning -f $Protocol, $httpMinIntervalMillis, $IntervalMillis)
        $IntervalMillis = $httpMinIntervalMillis
    }
}

if ($SaveAsDefault) {
    $cfg.TimeToLive      = $TimeToLive
    $cfg.ResumeThreshold = $ResumeThreshold
    $cfg.Count           = $Count
    $cfg.TimeoutMillis   = $TimeoutMillis
    $cfg.IntervalMillis  = $IntervalMillis
    $cfg.SoundFile       = $SoundFile
    $cfg.Summary         = [bool]$Summary
    $cfg.LogFormat       = $LogFormat
    $cfg.LogRetentionDays = $LogRetentionDays
    $cfg.DisplayFilter   = $DisplayFilter
    $cfg.Protocol        = $Protocol
    $cfg.Port            = $Port
    $cfg.CertWarningDays = $CertWarningDays
    $cfg.Language        = $Language
    $cfg.AlertsEnabled   = -not [bool]$DisableAlerts
    Save-SpingConfig -Config $cfg
    Write-Host $S.SettingsSaved -ForegroundColor Green
    if (-not $ComputerName -and -not $ListName) {
        # -SaveAsDefault usato da solo, senza host: e' un'azione di utilita' legittima (come -ShowSettings),
        # non un tentativo di monitoraggio mancato - salva ed esce pulito invece di dare l'errore "nessun host".
        return
    }
}

if (-not $PSBoundParameters.ContainsKey('MaxRangeHosts') -or $MaxRangeHosts -le 0) { $MaxRangeHosts = 1024 }
if (-not $PSBoundParameters.ContainsKey('TraceCooldownMinutes') -or $TraceCooldownMinutes -le 0) { $TraceCooldownMinutes = 10 }
if (-not $PSBoundParameters.ContainsKey('TraceMaxConcurrent') -or $TraceMaxConcurrent -le 0) { $TraceMaxConcurrent = 5 }
if (-not $PSBoundParameters.ContainsKey('PathTraceIntervalMinutes') -or $PathTraceIntervalMinutes -le 0) { $PathTraceIntervalMinutes = 15 }
if (-not $PSBoundParameters.ContainsKey('PathTraceMaxHops') -or $PathTraceMaxHops -le 0) { $PathTraceMaxHops = 20 }
if (-not $PSBoundParameters.ContainsKey('MacHistoryDepth') -or $MacHistoryDepth -le 0) { $MacHistoryDepth = 3 }

# Merge -ComputerName with an optional saved -ListName
$rawTargets = New-Object System.Collections.Generic.List[string]
if ($ComputerName) { $rawTargets.AddRange([string[]]$ComputerName) }
if ($ListName) {
    $lists = Get-SpingLists
    if ($lists.PSObject.Properties.Name -contains $ListName) {
        $rawTargets.AddRange([string[]](Get-SpingListHosts -ListValue $lists.$ListName))
        # Per la riga "Lista: nome - commento" in testa alla dashboard (e alla griglia -Summary).
        $script:ActiveListName    = $ListName
        $script:ActiveListComment = Get-SpingListComment -ListValue $lists.$ListName
    } else {
        Write-Warning ($S.ListNotExistIgnored -f $ListName)
    }
}
if ($rawTargets.Count -eq 0) {
    Write-Error $S.NoHostsError
    return
}

# Ogni voce puo' essere un host singolo oppure un range/CIDR/subnet mask, che qui viene espanso in piu' host.
$targets = New-Object System.Collections.Generic.List[string]
foreach ($raw in $rawTargets) {
    try {
        $expanded = Expand-SpingTarget -Target $raw -MaxHosts $MaxRangeHosts
    } catch {
        Write-Error $_.Exception.Message
        return
    }
    $targets.AddRange([string[]]$expanded)
}
$seen = New-Object System.Collections.Generic.HashSet[string]
$targets = @($targets | Where-Object { $seen.Add($_) })
if ($targets.Count -eq 0) {
    Write-Error $S.NoHostsError
    return
}

# -MaxRangeHosts protegge gia' OGNI singolo range/CIDR, ma sommando piu' voci (es. piu' range piccoli, o
# una lista salvata che li combina) il totale puo' comunque superare quella soglia senza che nessun singolo
# controllo lo intercetti. Solo un avviso (non un blocco): a differenza di un singolo range enorme, qui
# l'utente ha elencato ogni voce esplicitamente, quindi e' piu' probabile che sia intenzionale.
if ($targets.Count -gt $MaxRangeHosts) {
    Write-Warning ($S.TotalHostsWarning -f $targets.Count, $MaxRangeHosts)
}

$domainSuffix =if ($Domain) { if ($Domain.StartsWith('.')) { $Domain } else { ".$Domain" } } else { '' }

# Logging is OFF by default. -Log turns it on with the default path, -LogFile turns it on with a custom path.
# Il percorso predefinito viene comunque calcolato anche se il logging parte disattivato, cosi' e' gia'
# pronto se viene attivato piu' tardi con il tasto L.
$script:loggingEnabled = [bool]$Log -or $PSBoundParameters.ContainsKey('LogFile')
if (-not $LogFile) {
    if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
    $logExtension = if ($LogFormat -eq 'Json') { 'jsonl' } else { 'csv' }
    $LogFile = Join-Path $LogDir ("sping_{0:yyyyMMdd_HHmmss}.{1}" -f (Get-Date), $logExtension)
}

# HttpClient va creato una sola volta e riusato per ogni ciclo/host (a differenza di Ping, non e' pensato
# per essere ricreato ad ogni richiesta: farlo esaurirebbe le socket disponibili nel tempo).
$script:HttpClient = $null
if ($Protocol -ne 'Icmp') {
    # Ferma il cronometro di ogni host nell'istante in cui la SUA richiesta finisce. Prima i cronometri venivano
    # fermati dopo l'attesa di tutti, quindi ogni host mostrava il tempo del piu' lento. Serve una classe compilata:
    # uno scriptblock non puo' girare sui thread di I/O di .NET, privi di Runspace (vedi SpingCertBypass sotto).
    if (-not ('SpingTimer' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Diagnostics;
using System.Threading.Tasks;

public static class SpingTimer
{
    public static async Task StopWhenDone(Task task, Stopwatch watch)
    {
        try { await task.ConfigureAwait(false); } catch { }
        watch.Stop();
    }
}
'@ -ErrorAction Stop
    }
    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $handler = New-Object System.Net.Http.HttpClientHandler
    if ($CertIgnoreErrors) {
        # PROVATO con un test diagnostico dedicato (vedi CHANGELOG 2.5.9): un callback di validazione basato
        # su scriptblock PowerShell, anche banale come "{ $true }", fallisce se invocato da .NET su un thread
        # privo di Runspace ("There is no Runspace available to run scripts in this thread") - esattamente
        # cio' che succede qui, dato che HttpClientHandler esegue l'handshake TLS su un thread di I/O in
        # background. Soluzione: una vera classe .NET compilata con Add-Type (bytecode reale, nessuna
        # dipendenza da Runspace) invece di uno scriptblock interpretato.
        if (-not ('SpingCertBypass' -as [type])) {
            Add-Type -TypeDefinition @'
using System.Net.Http;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;

public static class SpingCertBypass
{
    public static bool AlwaysValid(HttpRequestMessage request, X509Certificate2 cert, X509Chain chain, SslPolicyErrors errors)
    {
        return true;
    }
}
'@ -ErrorAction Stop
        }
        $handler.ServerCertificateCustomValidationCallback = [SpingCertBypass]::AlwaysValid
    }
    $script:HttpClient = New-Object System.Net.Http.HttpClient($handler)
    $script:HttpClient.Timeout = [TimeSpan]::FromMilliseconds($TimeoutMillis)
}

function Get-SpingNeighborTable {
    # Legge la tabella di vicinato che Windows ha gia' popolato correttamente (passando dall'interfaccia
    # giusta) grazie al ping in corso verso questo stesso host - invece di forzare una nuova risoluzione ARP
    # per conto nostro (SendARP), che su un PC con piu' adattatori di rete (es. VMware, VPN) puo' scegliere
    # l'interfaccia sbagliata e restituire il MAC di un dispositivo completamente diverso.
    # UNA sola chiamata Get-NetNeighbor (senza filtro -IPAddress) per ciclo, indicizzata qui in una hashtable:
    # con molti host monitorati, N chiamate separate -IPAddress (una query CIM ciascuna) erano l'operazione
    # piu' costosa dell'intero ciclo quando -MacMonitor era attivo.
    $table = @{}
    try {
        $neighbors = Get-NetNeighbor -ErrorAction Stop | Where-Object { $_.State -notin @('Unreachable', 'Incomplete') }
        foreach ($n in $neighbors) {
            if (-not $n.LinkLayerAddress -or $n.LinkLayerAddress -eq '00-00-00-00-00-00') { continue }
            if (-not $table.ContainsKey($n.IPAddress)) {
                $table[$n.IPAddress] = ($n.LinkLayerAddress -replace '-', ':').ToUpper()
            }
        }
    } catch { }
    return $table
}

#endregion

#region Ping engine (parallel) --------------------------------------------------

function Start-SpingCycle {
    param($HostStates, [int]$Ttl, [int]$TimeoutMs, [string]$Protocol, [int]$Port)
    switch ($Protocol) {
        'Icmp' { Start-IcmpCycle -HostStates $HostStates -Ttl $Ttl -TimeoutMs $TimeoutMs }
        'Tcp'  { Start-TcpCycle  -HostStates $HostStates -TimeoutMs $TimeoutMs -Port $Port }
        default { Start-HttpCycle -HostStates $HostStates -TimeoutMs $TimeoutMs -Protocol $Protocol }
    }
}

function Start-IcmpCycle {
    param($HostStates, [int]$Ttl, [int]$TimeoutMs)

    $pingOptions = New-Object System.Net.NetworkInformation.PingOptions($Ttl, $false)
    $buffer = [System.Text.Encoding]::ASCII.GetBytes(('a' * 32))

    # Fire every ping asynchronously so all hosts are tested in parallel this cycle.
    foreach ($state in $HostStates) {
        try {
            $p = New-Object System.Net.NetworkInformation.Ping
            $state.PingObj = $p
            $state.Task    = $p.SendPingAsync($state.Host, $TimeoutMs, $buffer, $pingOptions)
            $state.SyncErr = $null
        } catch {
            $state.PingObj = $null
            $state.Task    = $null
            $state.SyncErr = $_.Exception.Message
        }
        # Risoluzione DNS indipendente ad ogni ciclo (la cache DNS scade, l'IP puo' cambiare nel frattempo).
        try {
            $state.DnsTask = [System.Net.Dns]::GetHostAddressesAsync($state.Host)
        } catch {
            $state.DnsTask = $null
        }
    }

    $pendingTasks = @($HostStates | Where-Object { $_.Task } | ForEach-Object { $_.Task })
    $pendingTasks += @($HostStates | Where-Object { $_.DnsTask } | ForEach-Object { $_.DnsTask })
    if ($pendingTasks.Count -gt 0) {
        # Task.WaitAll/WhenAll rilanciano le eccezioni dei singoli task (es. DNS non risolto) come AggregateException.
        # Aspettiamo solo il completamento (senza leggerne il risultato qui) cosi' nessun errore arriva in console:
        # ogni eccezione viene gestita singolarmente piu' sotto, quando si legge il GetResult() di ogni task.
        $whenAllTask = [System.Threading.Tasks.Task]::WhenAll($pendingTasks)
        try { $whenAllTask.Wait($TimeoutMs + 1000) | Out-Null } catch { }
    }

    foreach ($state in $HostStates) {
        if ($state.DnsTask -and $state.DnsTask.IsCompleted) {
            try {
                $addresses = $state.DnsTask.GetAwaiter().GetResult()
                if ($addresses -and $addresses.Count -gt 0) { $state.ResolvedIp = $addresses[0].ToString() }
            } catch { }
        }
        # Contatore di cicli consecutivi con DNS non risolto, usato per dare un dettaglio in piu' nella
        # colonna STATO (es. "tentativi falliti: 12") invece del solo indicatore statico "N/D".
        if ($state.ResolvedIp -eq 'N/D') { $state.DnsFailCount++ } else { $state.DnsFailCount = 0 }
    }

    foreach ($state in $HostStates) {
        if (-not $state.Task) {
            $state.Success    = $false
            $state.StatusText = if ($state.SyncErr) { $state.SyncErr } else { $script:S.PingError }
            $state.LastRtt     = $null
            $state.ReplyTtl    = $null
            continue
        }
        try {
            $reply = $state.Task.GetAwaiter().GetResult()
            $state.Success    = ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
            $state.StatusText = $reply.Status.ToString()
            # Senza risposta .NET restituisce RoundtripTime = 0, che non e' un tempo misurato: va lasciato vuoto,
            # altrimenti un host muto sembra velocissimo a schermo e nei log, e falsa il jitter.
            $state.LastRtt     = if ($state.Success) { $reply.RoundtripTime } else { $null }
            # TTL della risposta. Options manca se il sistema non lo fornisce (es. IPv6): in quel caso resta vuoto.
            $state.ReplyTtl    = if ($showTtlColumn -and $state.Success -and $reply.Options) { $reply.Options.Ttl } else { $null }
        } catch {
            $state.Success    = $false
            $inner = $_.Exception.InnerException
            $state.StatusText = if ($inner) { $inner.Message } else { $_.Exception.Message }
            $state.LastRtt     = $null
            $state.ReplyTtl    = $null
        } finally {
            if ($state.PingObj) { $state.PingObj.Dispose() }
        }
    }
}

function Start-HttpCycle {
    param($HostStates, [int]$TimeoutMs, [string]$Protocol)

    $scheme = $Protocol.ToLower()

    # Fire every request asynchronously so all hosts are tested in parallel this cycle.
    foreach ($state in $HostStates) {
        try {
            $uri = "${scheme}://$($state.Host)"
            $state.Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            $state.Task = $script:HttpClient.GetAsync($uri, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead)
            $state.TimerTask = [SpingTimer]::StopWhenDone($state.Task, $state.Stopwatch)
            $state.SyncErr = $null
        } catch {
            $state.Task    = $null
            $state.SyncErr = $_.Exception.Message
        }
        # Risoluzione DNS indipendente ad ogni ciclo (la cache DNS scade, l'IP puo' cambiare nel frattempo).
        try {
            $state.DnsTask = [System.Net.Dns]::GetHostAddressesAsync($state.Host)
        } catch {
            $state.DnsTask = $null
        }
    }

    $pendingTasks = @($HostStates | Where-Object { $_.Task } | ForEach-Object { $_.Task })
    $pendingTasks += @($HostStates | Where-Object { $_.DnsTask } | ForEach-Object { $_.DnsTask })
    if ($pendingTasks.Count -gt 0) {
        $whenAllTask = [System.Threading.Tasks.Task]::WhenAll($pendingTasks)
        try { $whenAllTask.Wait($TimeoutMs + 1000) | Out-Null } catch { }
    }

    foreach ($state in $HostStates) {
        if ($state.DnsTask -and $state.DnsTask.IsCompleted) {
            try {
                $addresses = $state.DnsTask.GetAwaiter().GetResult()
                if ($addresses -and $addresses.Count -gt 0) { $state.ResolvedIp = $addresses[0].ToString() }
            } catch { }
        }
        # Contatore di cicli consecutivi con DNS non risolto, usato per dare un dettaglio in piu' nella
        # colonna STATO (es. "tentativi falliti: 12") invece del solo indicatore statico "N/D".
        if ($state.ResolvedIp -eq 'N/D') { $state.DnsFailCount++ } else { $state.DnsFailCount = 0 }
    }

    foreach ($state in $HostStates) {
        if (-not $state.Task) {
            $state.Success    = $false
            $state.StatusText = if ($state.SyncErr) { $state.SyncErr } else { $script:S.RequestError }
            $state.LastRtt     = $null
            continue
        }
        try {
            $resp = $state.Task.GetAwaiter().GetResult()
            $state.TimerTask.Wait(100) | Out-Null   # il cronometro si e' fermato alla risposta: qui si legge soltanto
            $code = [int]$resp.StatusCode
            $state.Success    = ($code -ge 200 -and $code -lt 400)
            $state.StatusText = "$code $($resp.ReasonPhrase)"
            $state.LastRtt     = $state.Stopwatch.ElapsedMilliseconds
            $resp.Dispose()
        } catch {
            $state.Stopwatch.Stop()
            $state.Success = $false
            $inner = $_.Exception.InnerException
            if ($_.Exception -is [System.Threading.Tasks.TaskCanceledException] -or ($inner -and $inner -is [System.Threading.Tasks.TaskCanceledException])) {
                $state.StatusText = $script:S.Timeout
            } else {
                $state.StatusText = if ($inner) { $inner.Message } else { $_.Exception.Message }
            }
            $state.LastRtt = $null
        }
    }
}

function Start-TcpCycle {
    param($HostStates, [int]$TimeoutMs, [int]$Port)

    # TcpClient.ConnectAsync in .NET Framework non accetta un CancellationToken: per imporre comunque un
    # timeout, corriamo la connessione in parallelo a un Task.Delay e, se vince il delay, chiudiamo il
    # client (questo aborta il tentativo pendente invece di lasciarlo proseguire in background).
    foreach ($state in $HostStates) {
        try {
            $client = New-Object System.Net.Sockets.TcpClient
            $state.TcpClientObj = $client
            $state.Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            $state.ConnectTask = $client.ConnectAsync($state.Host, $Port)
            $state.TimerTask = [SpingTimer]::StopWhenDone($state.ConnectTask, $state.Stopwatch)
            $delayTask = [System.Threading.Tasks.Task]::Delay($TimeoutMs)
            $state.Task = [System.Threading.Tasks.Task]::WhenAny($state.ConnectTask, $delayTask)
            $state.SyncErr = $null
        } catch {
            $state.Task    = $null
            $state.SyncErr = $_.Exception.Message
        }
        # Risoluzione DNS indipendente ad ogni ciclo (la cache DNS scade, l'IP puo' cambiare nel frattempo).
        try {
            $state.DnsTask = [System.Net.Dns]::GetHostAddressesAsync($state.Host)
        } catch {
            $state.DnsTask = $null
        }
    }

    $pendingTasks = @($HostStates | Where-Object { $_.Task } | ForEach-Object { $_.Task })
    $pendingTasks += @($HostStates | Where-Object { $_.DnsTask } | ForEach-Object { $_.DnsTask })
    if ($pendingTasks.Count -gt 0) {
        $whenAllTask = [System.Threading.Tasks.Task]::WhenAll($pendingTasks)
        try { $whenAllTask.Wait($TimeoutMs + 1000) | Out-Null } catch { }
    }

    foreach ($state in $HostStates) {
        if ($state.DnsTask -and $state.DnsTask.IsCompleted) {
            try {
                $addresses = $state.DnsTask.GetAwaiter().GetResult()
                if ($addresses -and $addresses.Count -gt 0) { $state.ResolvedIp = $addresses[0].ToString() }
            } catch { }
        }
        # Contatore di cicli consecutivi con DNS non risolto, usato per dare un dettaglio in piu' nella
        # colonna STATO (es. "tentativi falliti: 12") invece del solo indicatore statico "N/D".
        if ($state.ResolvedIp -eq 'N/D') { $state.DnsFailCount++ } else { $state.DnsFailCount = 0 }
    }

    foreach ($state in $HostStates) {
        if (-not $state.Task) {
            $state.Success    = $false
            $state.StatusText = if ($state.SyncErr) { $state.SyncErr } else { $script:S.TcpError }
            $state.LastRtt     = $null
            continue
        }
        $connectTask = $state.ConnectTask
        if ($connectTask.IsCompleted -and -not $connectTask.IsFaulted -and -not $connectTask.IsCanceled) {
            $state.TimerTask.Wait(100) | Out-Null   # come sopra: fermato alla connessione, qui si legge soltanto
            $state.Success    = $true
            $state.StatusText = $script:S.TcpOpen -f $Port
            $state.LastRtt     = $state.Stopwatch.ElapsedMilliseconds
        } elseif ($connectTask.IsFaulted) {
            $state.Stopwatch.Stop()
            $state.Success = $false
            $inner = $connectTask.Exception.InnerException
            $state.StatusText = if ($inner) { $inner.Message } else { $script:S.TcpError }
            $state.LastRtt = $null
        } else {
            # Il delay ha vinto la corsa: la connessione non si e' ancora chiusa, la trattiamo come timeout.
            $state.Success    = $false
            $state.StatusText = $script:S.Timeout
            $state.LastRtt     = $null
        }
        # Chiude comunque il client: se la connect era ancora pendente, questo la aborta senza bloccare il ciclo.
        try { $state.TcpClientObj.Close() } catch { }
    }
}


function Get-CertificateExpiry {
    param([string]$HostName, [int]$TimeoutMs, [bool]$IgnoreCertErrors)

    # PROVATO con un test diagnostico dedicato: un callback di validazione basato su scriptblock
    # PowerShell NON puo' essere invocato in modo affidabile durante un handshake TLS, perche' .NET lo
    # richiama da un thread di I/O interno privo di Runspace PowerShell associato ("There is no
    # Runspace available to run scripts in this thread") - e senza Runspace uno scriptblock non puo'
    # eseguire. Questo spiegava tutti i fallimenti dei tentativi precedenti (silenziosi o con errore).
    # Soluzione: nessun callback custom, si usa la validazione predefinita di .NET (nessun codice
    # PowerShell mai invocato durante l'handshake) e si legge il certificato DOPO, da SslStream.
    $targetHost = $HostName
    $port = 443
    if ($HostName -match '^(.+):(\d+)$') { $targetHost = $Matches[1]; $port = [int]$Matches[2] }

    $tcp = $null
    $ssl = $null
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $connectTask = $tcp.ConnectAsync($targetHost, $port)
        if (-not $connectTask.Wait($TimeoutMs)) {
            $script:CertDiagnostics += "${HostName}: timeout in connessione TCP (oltre ${TimeoutMs}ms)"
            return $null
        }

        $ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false)
        $authTask = $ssl.AuthenticateAsClientAsync($targetHost)
        try {
            if (-not $authTask.Wait($TimeoutMs)) {
                $script:CertDiagnostics += "${HostName}: timeout nell'handshake TLS (oltre ${TimeoutMs}ms)"
                return $null
            }
        } catch {
            # Puo' fallire per catena non attendibile (es. certificato self-signed): qui non possiamo
            # installare un override (vedi sopra), quindi -CertIgnoreErrors non si applica a
            # questa sonda. Il certificato, se il peer l'ha gia' inviato, resta pero' spesso leggibile
            # comunque: proviamo a leggerlo lo stesso invece di arrenderci subito.
            $inner = $_.Exception.InnerException
            $msg = if ($inner) { $inner.Message } else { $_.Exception.Message }
            $script:CertDiagnostics += "${HostName}: handshake TLS non completato ($msg) - provo comunque a leggere il certificato"
        }

        $cert = $ssl.RemoteCertificate
        if (-not $cert) {
            $script:CertDiagnostics += "${HostName}: nessun certificato disponibile da SslStream dopo l'handshake"
            return $null
        }
        $cert2 = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($cert)
        return $cert2.NotAfter
    } catch {
        $inner = $_.Exception.InnerException
        $msg = if ($inner) { $inner.Message } else { $_.Exception.Message }
        $script:CertDiagnostics += "${HostName}: $($_.Exception.GetType().Name): $msg"
        return $null
    } finally {
        if ($ssl) { try { $ssl.Close() } catch { } }
        if ($tcp) { try { $tcp.Close() } catch { } }
    }
}

function Start-SpingTraceroute {
    param([string]$TargetHost)

    # tracert.exe lanciato come processo completamente indipendente, con l'output rediretto su file:
    # nessun rischio di bloccare la dashboard (e' fire-and-forget, non aspettiamo il suo completamento),
    # e nessun bisogno di catturare/interpretare il suo output in tempo reale (che sarebbe stato fragile
    # e dipendente dalla lingua di Windows) - l'utente legge il file quando gli serve.
    try {
        if (-not (Test-Path $script:TraceDir)) { New-Item -ItemType Directory -Path $script:TraceDir -Force | Out-Null }
        $safeName = $TargetHost -replace '[:\\/*?"<>|]', '_'
        $traceFile = Join-Path $script:TraceDir ("{0}_{1:yyyyMMdd_HHmmss}.txt" -f $safeName, (Get-Date))
        $proc = Start-Process -FilePath 'tracert.exe' -ArgumentList @('-d', '-h', '20', '-w', '1000', $TargetHost) `
            -RedirectStandardOutput $traceFile -WindowStyle Hidden -PassThru -ErrorAction Stop
        $script:ActiveTraceProcesses.Add($proc)
        return $traceFile
    } catch {
        return $null
    }
}

function Get-SpingActiveTraceCount {
    # Rimuove dalla lista i processi ormai terminati, poi restituisce quanti restano attivi. Ricostruita
    # come vera List (non con "@(...)", che la converte in un array a dimensione fissa e rompe .Add()
    # per sempre da quel momento in poi - bug preesistente, trovato con un diagnostico mirato).
    $stillRunning = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
    foreach ($p in $script:ActiveTraceProcesses) {
        if (-not $p.HasExited) { $stillRunning.Add($p) }
    }
    $script:ActiveTraceProcesses = $stillRunning
    return $script:ActiveTraceProcesses.Count
}

function Invoke-SpingAutoTrace {
    param($State)
    # Estratta cosi' da poterla richiamare sia dal normale innesco a ogni ciclo (primo fallimento) sia dal
    # tasto T quando si attiva la traccia automatica mentre un host e' gia' giu' (altrimenti quell'host non
    # avrebbe mai una traccia, dato che l'innesco normale scatta solo sulla transizione su->giu').
    $cooldownOk = (-not $State.LastTraceTime) -or (((Get-Date) - $State.LastTraceTime).TotalMinutes -ge $TraceCooldownMinutes)
    if (-not $cooldownOk) {
        $noticeText = $script:S.TraceSkippedCooldown -f $State.Host
        if ($noticeText -and $null -ne $script:traceNoticeRow) {
            Write-DashboardLine -Row $script:traceNoticeRow -Text $noticeText -Color ([System.ConsoleColor]::DarkGray)
        }
    } elseif ((Get-SpingActiveTraceCount) -ge $TraceMaxConcurrent) {
        $noticeText = $script:S.TraceSkippedCap -f $State.Host
        if ($noticeText -and $null -ne $script:traceNoticeRow) {
            Write-DashboardLine -Row $script:traceNoticeRow -Text $noticeText -Color ([System.ConsoleColor]::DarkGray)
        }
    } else {
        $traceFile = Start-SpingTraceroute -TargetHost $State.Host
        if ($traceFile) {
            $State.LastTraceTime = Get-Date
            $script:TraceNotices += "$($State.Host) -> $traceFile"
            # Non scrive subito sulla riga: si accumula, cosi' se piu' host partono nello stesso ciclo (o
            # nello stesso "recupero" al tasto T) compaiono tutti insieme invece che l'uno sopra l'altro.
            $script:pendingTraceStarts.Add($State.Host)
        }
    }
}

function Publish-SpingPendingTraceStarts {
    # Da chiamare una volta sola dopo un intero "giro" (un ciclo, o il recupero al tasto T), non dentro
    # Invoke-SpingAutoTrace stesso - cosi' piu' host avviati insieme compaiono sulla stessa riga invece
    # di sovrascriversi a vicenda uno dopo l'altro.
    if ($script:pendingTraceStarts.Count -gt 0 -and $null -ne $script:traceNoticeRow) {
        $joined = $script:pendingTraceStarts -join ', '
        Write-DashboardLine -Row $script:traceNoticeRow -Text ($script:S.TraceStarted -f $joined) -Color ([System.ConsoleColor]::DarkGray)
    }
    $script:pendingTraceStarts = New-Object System.Collections.Generic.List[string]
}

function Start-SpingPathTraceStep {
    param($State, [int]$MaxHops, [int]$TimeoutMs, [int]$IntervalMinutes)

    # Avanza il tracciamento del percorso di UN hop per chiamata, invece di fare tutto il traceroute in
    # un colpo solo: cosi' non blocca mai il ciclo principale, nemmeno per un secondo. Una traccia completa
    # richiede quindi piu' cicli (fino a MaxHops), esattamente come il motore ping/DNS usa gia' lo stesso
    # schema di polling non bloccante (IsCompleted) invece di attese sincrone.
    $State.PathChangedThisCycle = $false

    if (-not $State.PathTraceActive) {
        if ($State.NextPathTraceTime -and (Get-Date) -lt $State.NextPathTraceTime) { return }
        $State.PathTraceActive = $true
        $State.PathTraceHop = 1
        $State.PathTraceHops = New-Object System.Collections.Generic.List[string]
    }

    if (-not $State.PathTraceTask) {
        try {
            $pingOptions = New-Object System.Net.NetworkInformation.PingOptions($State.PathTraceHop, $false)
            $buffer = [System.Text.Encoding]::ASCII.GetBytes(('a' * 32))
            $p = New-Object System.Net.NetworkInformation.Ping
            $State.PathTracePingObj = $p
            $State.PathTraceTask = $p.SendPingAsync($State.Host, $TimeoutMs, $buffer, $pingOptions)
        } catch {
            $State.PathTraceHops.Add('*')
            $State.PathTracePingObj = $null
            $State.PathTraceTask = $null
            $State.PathTraceHop++
        }
        return
    }

    if (-not $State.PathTraceTask.IsCompleted) { return }

    $reachedDestination = $false
    try {
        $reply = $State.PathTraceTask.GetAwaiter().GetResult()
        if ($reply.Address -and ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::TtlExpired -or $reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)) {
            $State.PathTraceHops.Add($reply.Address.ToString())
            if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $reachedDestination = $true }
        } else {
            $State.PathTraceHops.Add('*')
        }
    } catch {
        $State.PathTraceHops.Add('*')
    } finally {
        if ($State.PathTracePingObj) { try { $State.PathTracePingObj.Dispose() } catch { } }
        $State.PathTracePingObj = $null
        $State.PathTraceTask = $null
    }

    $State.PathTraceHop++

    if ($reachedDestination -or $State.PathTraceHop -gt $MaxHops) {
        $newHops = @($State.PathTraceHops)
        if ($null -ne $State.LastPathHops) {
            $oldHops = @($State.LastPathHops)
            $changed = $oldHops.Count -ne $newHops.Count
            if (-not $changed) {
                for ($i = 0; $i -lt $newHops.Count; $i++) {
                    if ($oldHops[$i] -ne $newHops[$i]) { $changed = $true; break }
                }
            }
            if ($changed) {
                $State.PathChangedThisCycle = $true
                $State.PathChangeOldHops = $oldHops
                $State.PathChangeNewHops = $newHops
            }
        }
        $State.LastPathHops = $newHops
        $State.PathTraceActive = $false
        $State.NextPathTraceTime = (Get-Date).AddMinutes($IntervalMinutes)
    }
}

# Annunci di ripristino: UNA sola voce per tutta la sessione e una coda di host da annunciare. Prima ogni host
# creava la propria voce e parlavano tutte insieme.
$script:resumeGroupMs     = 3000   # attesa per raccogliere in un solo annuncio gli host che risalgono quasi insieme
$script:resumeMaxNames    = 10     # oltre questo numero si dice quanti sono, invece di leggerli tutti
$script:resumeQueue       = New-Object System.Collections.Generic.List[object]
$script:resumeQueueSince  = $null  # quando e' entrato in coda il primo host non ancora annunciato
$script:resumeSynth       = $null
$script:resumeSynthFailed = $false
$script:resumePrompt      = $null  # annuncio in corso
$script:resumePromptLimit = $null

function Add-SpingResumeAlert {
    param($State)
    if ($script:resumeQueue.Contains($State)) { return }
    if ($script:resumeQueue.Count -eq 0) { $script:resumeQueueSince = Get-Date }
    $script:resumeQueue.Add($State)
}

function Get-SpingResumeText {
    param([string[]]$Names)
    if ($Names.Count -eq 1) { return ($script:S.ResumeSpeech -f $Names[0]) }
    if ($Names.Count -gt $script:resumeMaxNames) { return ($script:S.ResumeSpeechCount -f $Names.Count) }
    $list = ($Names[0..($Names.Count - 2)] -join ', ') + $script:S.ResumeSpeechAnd + $Names[-1]
    return ($script:S.ResumeSpeechMany -f $list)
}

function Update-SpingResumeAlert {
    # Richiamata di continuo dal ciclo principale: non blocca mai. Fa partire un annuncio solo se la voce e' libera
    # e se e' passato il tempo di raccolta; chi risale nel frattempo resta in coda per l'annuncio successivo.
    if ($script:resumePrompt) {
        if (-not $script:resumePrompt.IsCompleted) {
            # Rete di sicurezza: se la voce resta appesa (es. dispositivo audio scollegato) la coda non si blocca per sempre.
            if ((Get-Date) -lt $script:resumePromptLimit) { return }
            try { $script:resumeSynth.SpeakAsyncCancelAll() } catch { }
        }
        $script:resumePrompt = $null
    }
    if ($script:resumeQueue.Count -eq 0) { return }
    if (((Get-Date) - $script:resumeQueueSince).TotalMilliseconds -lt $script:resumeGroupMs) { return }

    # Chi nel frattempo e' ricaduto non va annunciato come raggiungibile: se e' di nuovo giu' per davvero esce dalla
    # coda (ci rientrera' quando risale), se ha perso solo qualche ping aspetta il prossimo giro.
    $ready = @($script:resumeQueue | Where-Object { $_.Success })
    $waiting = @($script:resumeQueue | Where-Object { -not $_.Success -and $_.ConsecutiveFails -lt $ResumeThreshold })
    $script:resumeQueue.Clear()
    foreach ($w in $waiting) { $script:resumeQueue.Add($w) }
    $script:resumeQueueSince = Get-Date
    if ($ready.Count -eq 0) { return }

    try {
        if ($SoundFile -and (Test-Path $SoundFile)) { (New-Object System.Media.SoundPlayer $SoundFile).Play() }
    } catch { }
    if (-not $script:resumeSynthFailed) {
        try {
            if (-not $script:resumeSynth) {
                Add-Type -AssemblyName System.Speech -ErrorAction Stop
                $script:resumeSynth = New-Object System.Speech.Synthesis.SpeechSynthesizer -ErrorAction Stop
            }
            $script:resumePrompt = $script:resumeSynth.SpeakAsync((Get-SpingResumeText -Names @($ready | ForEach-Object { $_.Host })))
            $script:resumePromptLimit = (Get-Date).AddSeconds(15 + 10 * [Math]::Min($ready.Count, $script:resumeMaxNames))
            return
        } catch { $script:resumeSynthFailed = $true }
    }
    # Voce non disponibile: un solo segnale acustico per tutto il gruppo.
    try { 1..3 | ForEach-Object { [console]::Beep(900, 250) } } catch { }
}

function Stop-SpingResumeAlert {
    # Zittisce subito la voce e svuota la coda (avvisi disattivati con A, o uscita).
    $script:resumeQueue.Clear()
    $script:resumePrompt = $null
    if ($script:resumeSynth) { try { $script:resumeSynth.SpeakAsyncCancelAll() } catch { } }
}

#endregion

#region Log rotation -----------------------------------------------------------

function Invoke-SpingLogRotation {
    param([string]$Directory, [int]$RetentionDays)
    if (-not (Test-Path $Directory)) { return 0 }
    $cutoff = (Get-Date).AddDays(-$RetentionDays)
    $removed = 0
    Get-ChildItem -Path $Directory -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt $cutoff } | ForEach-Object {
        try { Remove-Item -Path $_.FullName -Force -ErrorAction Stop; $removed++ } catch { }
    }
    return $removed
}

if ($LogRetentionDays -gt 0) {
    # Una sola volta all'avvio, non durante la sessione: piu' semplice e prevedibile. Si applica a tutte le
    # sottocartelle di SpingData che accumulano file nel tempo, non solo ai log CSV/JSON.
    $rotatedTotal = 0
    $rotatedTotal += Invoke-SpingLogRotation -Directory $LogDir -RetentionDays $LogRetentionDays
    $rotatedTotal += Invoke-SpingLogRotation -Directory $script:TraceDir -RetentionDays $LogRetentionDays
    $rotatedTotal += Invoke-SpingLogRotation -Directory $script:PathTraceDir -RetentionDays $LogRetentionDays
    $rotatedTotal += Invoke-SpingLogRotation -Directory $script:MacChangeDir -RetentionDays $LogRetentionDays
    if ($rotatedTotal -gt 0) {
        Write-Host ($S.LogRotationDone -f $rotatedTotal, $LogRetentionDays) -ForegroundColor DarkGray
    }
}

#endregion

#region First-run PATH offer ----------------------------------------------------

if (-not $cfg.PathOfferShown -and $PSCommandPath) {
    $cfg.PathOfferShown = $true
    Save-SpingConfig -Config $cfg
    $scriptDir = Split-Path -Parent $PSCommandPath
    try {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $alreadyInPath = $userPath -and (($userPath -split ';') -contains $scriptDir)
    } catch {
        $alreadyInPath = $true   # in caso di dubbio non proporre nulla, piuttosto che rischiare un errore
    }
    if (-not $alreadyInPath) {
        $response = Read-Host ($S.PathOfferPrompt -f $scriptDir)
        if ($response -match '^[SsYy]') {
            try {
                $newPath = if ($userPath) { "$userPath;$scriptDir" } else { $scriptDir }
                [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
                Write-Host $S.PathOfferDone -ForegroundColor Green
            } catch {
                Write-Warning ($S.PathOfferFailed -f $_.Exception.Message)
            }
        }
    }
}

#endregion

#region State & dashboard setup -------------------------------------------------

function Get-SpingDisplayIp {
    param($State)
    # 'N/D' e' il sentinel interno usato in tutta la logica (colore, filtro MAC, ecc.): qui si traduce
    # solo per la VISUALIZZAZIONE, cosi' il resto del codice continua a confrontare con 'N/D' senza modifiche.
    if ($State.ResolvedIp -eq 'N/D') { return $script:S.IpNotResolved }
    return $State.ResolvedIp
}

function Get-SpingDisplayStatus {
    param($State)
    # Quando il DNS non risolve, lo StatusText del motore di ping e' spesso un messaggio tecnico grezzo
    # (es. "No such host is known", non localizzato) che confonde piu' che aiutare: lo sostituiamo con un
    # messaggio coerente con la colonna IP, arricchito dal numero di tentativi falliti consecutivi.
    if ($State.ResolvedIp -eq 'N/D' -and $State.DnsFailCount -eq 0) { return $script:S.Waiting }
    if ($State.ResolvedIp -eq 'N/D') { return ($script:S.DnsNotResolvedStatus -f $State.DnsFailCount) }
    return $State.StatusText
}

$hostStates = foreach ($h in $targets) {
    [pscustomobject]@{
        Host             = "$h$domainSuffix"
        ResolvedIp       = 'N/D'
        TotalSent        = 0
        TotalReceived    = 0
        TotalLost        = 0
        ConsecutiveFails = 0
        TtlExpiredCount  = 0
        StatusText       = $S.Waiting
        LastRtt          = $null
        ReplyTtl         = $null
        TtlReference     = $null
        LastTtl          = $null
        Success          = $false
        PingObj          = $null
        Task             = $null
        SyncErr          = $null
        DnsTask          = $null
        Stopwatch        = $null
        TimerTask        = $null
        Jitter           = $null
        PrevRtt          = $null
        CertExpiry       = $null
        TcpClientObj     = $null
        ConnectTask      = $null
        LastTraceTime    = $null
        PathTraceActive  = $false
        PathTraceHop     = 1
        PathTraceHops    = $null
        PathTraceTask    = $null
        PathTracePingObj = $null
        LastPathHops     = $null
        NextPathTraceTime = $null
        PathChangedThisCycle = $false
        PathChangeOldHops = $null
        PathChangeNewHops = $null
        Row = 0
        MacAddress = $null
        PreviousMacAddress = $null
        MacChangedThisCycle = $false
        MacHistory = $null
        DnsFailCount = 0
    }
}

if ($MacMonitor) {
    foreach ($state in $hostStates) { $state.MacHistory = New-Object System.Collections.Generic.List[string] }
}

# Risoluzione IP iniziale (best-effort), cosi' la colonna IP e' gia' popolata prima del primo ciclo.
# In PARALLELO con un timeout limitato, non piu' un host alla volta in sequenza: con molti host FQDN,
# specialmente quelli che non risolvono affatto, GetHostAddresses() sincrono aspettava per conto proprio
# tutti i retry/timeout del resolver di sistema (anche svariati secondi) per OGNI host, uno dopo l'altro -
# la causa esatta di un avvio molto lento con liste di host FQDN numerose. Stesso schema asincrono gia'
# usato a ogni ciclo di ping piu' sotto (DnsTask + Task.WhenAll), qui eseguito una volta sola all'avvio.
$initialDnsTimeoutMs = [Math]::Max($TimeoutMillis, 2000)
foreach ($state in $hostStates) {
    try { $state.DnsTask = [System.Net.Dns]::GetHostAddressesAsync($state.Host) } catch { $state.DnsTask = $null }
}
$initialDnsTasks = @($hostStates | Where-Object { $_.DnsTask } | ForEach-Object { $_.DnsTask })
if ($initialDnsTasks.Count -gt 0) {
    $initialWhenAll = [System.Threading.Tasks.Task]::WhenAll($initialDnsTasks)
    try { $initialWhenAll.Wait($initialDnsTimeoutMs) | Out-Null } catch { }
}
foreach ($state in $hostStates) {
    if ($state.DnsTask -and $state.DnsTask.IsCompleted) {
        try {
            $addresses = $state.DnsTask.GetAwaiter().GetResult()
            if ($addresses -and $addresses.Count -gt 0) { $state.ResolvedIp = $addresses[0].ToString() }
        } catch { }
    }
    $state.DnsTask = $null
}

if ($Protocol -eq 'Https') {
    $script:CertDiagnostics = @()
    foreach ($state in $hostStates) {
        # Timeout generoso e indipendente da -TimeoutMillis: questa sonda apre una connessione nuova "fredda"
        # (handshake TCP+TLS da zero, a differenza del monitoraggio che riusa connessioni gia' aperte), gira
        # una sola volta all'avvio, quindi puo' permettersi qualche secondo in piu' senza impattare il ciclo.
        $certProbeTimeoutMs = [Math]::Max($TimeoutMillis * 5, 8000)
        $state.CertExpiry = Get-CertificateExpiry -HostName $state.Host -TimeoutMs $certProbeTimeoutMs -IgnoreCertErrors $CertIgnoreErrors
    }
}

if ($hostStates.Count -gt 40 -and -not $Summary) {
    $answer = Read-Host ($S.ManyHostsPrompt -f $hostStates.Count)
    if ($answer -notmatch '^\s*n') { $Summary = $true }
}

Clear-Host

# Larghezza utile = colonne reali della finestra meno una (scrivere nell'ultima colonna puo' far andare a capo).
# Nessun minimo forzato: con un minimo di 60, sotto le 61 colonne ogni riga andava a capo e sfasava le altre.
$script:consoleWidth = [Math]::Max(1, [console]::WindowWidth - 1)
# Ultime dimensioni della finestra per cui e' stato disegnato lo schermo (vedi Update-SpingWindowSize).
# Zero = "mai disegnato": il primo richiamo di Update-SpingWindowSize disegna tutto.
$script:lastWinWidth = 0
$script:lastWinHeight = [console]::WindowHeight
$script:pendingWinSize = $null
$script:pendingWinTime = $null
# Ultimo testo INTERO (non troncato) e colore di ogni riga fissa, indicizzati per numero di riga: servono a
# ridisegnare intestazione e avvisi alla nuova larghezza dopo un ridimensionamento.
$script:lineCache = @{}
$script:nextHeaderRow = 0

# Larghezza della colonna HOST calcolata sul nome piu' lungo tra quelli monitorati (min 12, con un margine di 2),
# cosi' host con FQDN lunghi non sfasano le colonne successive.
$longestHost = ($hostStates | ForEach-Object { $_.Host.Length } | Measure-Object -Maximum).Maximum
$hostColWidth = [Math]::Max(12, $longestHost + 2)
$showCertColumn = ($Protocol -eq 'Https')
# TTL della risposta: solo con ICMP e solo su Windows. Su Linux/macOS .NET restituisce il TTL INVIATO, non quello
# ricevuto: meglio nessuna colonna che un valore sbagliato.
$showTtlColumn = ($Protocol -eq 'Icmp' -and $env:OS -eq 'Windows_NT')
$showMacColumns = [bool]$MacMonitor
$macColWidth = 19
$rowFormat = if ($showCertColumn) {
    "{0,-$hostColWidth}{1,-15}{2,7}{3,11}{4,9}{5,10}{6,7}{7,6}{8,7}{9,9}"
} elseif ($showTtlColumn) {
    "{0,-$hostColWidth}{1,-15}{2,7}{3,5}{4,11}{5,9}{6,10}{7,7}{8,6}{9,7}"
} else {
    "{0,-$hostColWidth}{1,-15}{2,7}{3,11}{4,9}{5,10}{6,7}{7,6}{8,7}"
}

function Format-DashboardRow {
    param([string]$Text)
    if ($Text.Length -ge $consoleWidth) { $Text.Substring(0, $consoleWidth) } else { $Text.PadRight($consoleWidth) }
}

function Write-SpingHeaderLine {
    param([string]$Text, [System.ConsoleColor]$Color = [console]::ForegroundColor)
    # Riserva la prossima riga fissa dell'intestazione e ne memorizza il testo INTERO. Non stampa nulla: il
    # disegno, all'avvio come dopo un ridimensionamento, passa sempre da Update-SpingWindowSize.
    $script:lineCache[$script:nextHeaderRow] = @{ Text = $Text; Color = $Color }
    $script:nextHeaderRow++
}

function Get-SpingWidthWarning {
    # Testo dell'avviso "finestra troppo stretta", vuoto se tutte le colonne entrano.
    if ($script:consoleWidth -lt $script:neededWidth) { return ($S.WidthWarning -f $script:neededWidth) }
    return ''
}

function Get-SpingAutoSummaryColumns {
    # Quante celle (nome host piu' 5 caratteri di margine) entrano nella larghezza attuale della finestra.
    $winWidth = try { [Math]::Max(20, $Host.UI.RawUI.WindowSize.Width) } catch { 80 }
    $cellW = $hostColWidth + 5
    $cols = [Math]::Floor($winWidth / $cellW)
    if ($cols -lt 1) { $cols = 1 }
    return $cols
}

function Get-SpingFilteredHostStates {
    # Logica di filtro condivisa fra la vista completa (una riga per host)
    # e la griglia -Summary, cosi' il tasto F si comporta allo stesso modo in entrambe le modalita' invece
    # di essere disponibile solo nella prima. Niente "switch" annidato dentro Where-Object: ridefinirebbe
    # silenziosamente $_ (vedi il commento gia' presente altrove nel file sullo stesso bug storico).
    return @($hostStates | Where-Object {
        if ($script:displayFilter -eq 'UpOnly') { $_.Success }
        elseif ($script:displayFilter -eq 'DownOnly') { -not $_.Success }
        else { $true }
    })
}

Write-SpingHeaderLine "Sping v$ScriptVersion" DarkCyan

# Riga di stato avvisi (riga 1, sotto la versione) e riga di stato log (riga 2): sempre le primissime righe
# stampate, colorate, per dare un feedback immediato quando si preme A o L. Il titolo della finestra
# (aggiornato anch'esso al toggle) non supporta testo colorato.
$script:alertsEnabled = -not [bool]$DisableAlerts
$script:displayFilter = $DisplayFilter
$script:traceOnFailureEnabled = [bool]$TraceOnFailure
$initialAlertText = if ($script:alertsEnabled) { $S.AlertsOn } else { $S.AlertsOff }
$initialAlertColor = if ($script:alertsEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
Write-SpingHeaderLine $initialAlertText $initialAlertColor
$script:alertsRow = 1

$initialLogText = if ($script:loggingEnabled) { $S.LogOn } else { $S.LogOff }
$initialLogColor = if ($script:loggingEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
Write-SpingHeaderLine $initialLogText $initialLogColor
$script:logStatusRow = 2

$initialAutoTraceText = if ($script:traceOnFailureEnabled) { $S.AutoTraceOn } else { $S.AutoTraceOff }
$initialAutoTraceColor = if ($script:traceOnFailureEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
Write-SpingHeaderLine $initialAutoTraceText $initialAutoTraceColor
$script:autoTraceStatusRow = 3

$script:pathChangeNoticeRow = $null
$script:pathTraceProgressRow = $null
$script:macChangeNoticeRow = $null
$nextNoticeRow = 4
if (-not $Summary) {
    # Riservata sempre (non solo se -TraceOnFailure e' attivo all'avvio): con il tasto T si puo' accendere
    # la traccia automatica a meta' sessione, quindi la riga deve gia' esistere quando serve.
    Write-SpingHeaderLine ''
    $script:traceNoticeRow = $nextNoticeRow
    $nextNoticeRow++
    # Stesso discorso per l'avviso dimensione log: il logging si puo' accendere a caldo con L.
    Write-SpingHeaderLine ''
    $script:logSizeWarningRow = $nextNoticeRow
    $nextNoticeRow++
}
if ($PathTrace -and -not $Summary) {
    Write-SpingHeaderLine ''
    $script:pathChangeNoticeRow = $nextNoticeRow
    $nextNoticeRow++
    Write-SpingHeaderLine ''
    $script:pathTraceProgressRow = $nextNoticeRow
    $nextNoticeRow++
}
if ($MacMonitor -and -not $Summary) {
    Write-SpingHeaderLine ''
    $script:macChangeNoticeRow = $nextNoticeRow
    $nextNoticeRow++
}

if (-not $Summary) {
    $script:neededWidth = $hostColWidth + $(if ($showCertColumn) { 97 } elseif ($showTtlColumn) { 93 } else { 88 }) + 2 + $(if ($showMacColumns) { ($macColWidth * $MacHistoryDepth) + 2 } else { 0 })
    # Riga sempre riservata (vuota se la finestra basta; prende il posto della riga vuota sopra il titolo):
    # cosi' l'avviso puo' comparire o sparire quando la finestra viene ridimensionata.
    $script:widthWarningRow = $script:nextHeaderRow
    Write-SpingHeaderLine (Get-SpingWidthWarning) DarkYellow
}

# Assicura che il buffer verticale della console sia abbastanza alto da contenere tutto il contenuto stampato,
# senza dover scorrere: su alcune console uno scroll del buffer rinumera le righe e invalida le coordinate
# assolute calcolate sotto.
try {
    $rawUi = $Host.UI.RawUI
    $neededHeight = $rawUi.CursorPosition.Y + $hostStates.Count + 25
    $bufSize = $rawUi.BufferSize
    if ($bufSize.Height -lt $neededHeight) {
        $bufSize.Height = $neededHeight
        $rawUi.BufferSize = $bufSize
    }
} catch { }

# Riga con nome e commento della lista in uso. Stampata PRIMA dell'intestazione colonne: le posizioni delle
# righe host ($script:bodyTop) sono calcolate dopo, quindi una riga in piu' qui sopra
# non sposta nulla. Troncata alla larghezza console come le altre righe, per non andare a capo.
$listBannerLine = $null
if ($script:ActiveListName) {
    $listBannerLine = if ($script:ActiveListComment) { $S.ListBannerWithComment -f $script:ActiveListName, $script:ActiveListComment } else { $S.ListBanner -f $script:ActiveListName }
    if ($ComputerName -and $ComputerName.Count -gt 0) { $listBannerLine += ($S.ListBannerExtraHosts -f $ComputerName.Count) }
}

if (-not $Summary) {
    Write-SpingHeaderLine ($S.MonitoringBanner -f $hostStates.Count) Cyan
    if ($listBannerLine) { Write-SpingHeaderLine $listBannerLine Yellow }
    Write-SpingHeaderLine $S.Instructions
} elseif ($listBannerLine) {
    Write-SpingHeaderLine $listBannerLine Yellow
}
# Commento facoltativo della sessione (-Comment o tasto C). La riga e' sempre riservata, anche se vuota: il
# commento puo' essere aggiunto in qualsiasi momento senza spostare le altre righe.
$script:sessionComment = ($Comment -replace '[\x00-\x1F\x7F]+', ' ').Trim()
$script:commentEditing = $false
$script:commentBuffer = ''
$script:commentRow = $script:nextHeaderRow
Write-SpingHeaderLine '' Yellow
# Riga con il filtro attivo (tasto F), sempre visibile.
$script:filterRow = $script:nextHeaderRow
Write-SpingHeaderLine ''
# Riga di stato delle pagine (vedi Write-SpingPageStatus): nella vista completa prende il posto della riga vuota
# che c'era sopra i titoli delle colonne.
$script:pageStatusRow = $script:nextHeaderRow
Write-SpingHeaderLine ''

if (-not $Summary) {
    $headerArgs = @($S.ColHost, $S.ColIp, $S.ColRtt)
    if ($showTtlColumn) { $headerArgs += $S.ColTtl }
    $headerArgs += @($S.ColJitter, $S.ColSent, $S.ColReceived, $S.ColLost, $S.ColLossPct, $S.ColTtlExp)
    if ($showCertColumn) { $headerArgs += $S.ColCertExp }
    $macColFormat = ((0..($MacHistoryDepth - 1) | ForEach-Object { "{$_,-$macColWidth}" }) -join '')
    $headerLine = $rowFormat -f $headerArgs
    if ($showMacColumns) {
        $macHeaderArgs = @(1..$MacHistoryDepth | ForEach-Object { "$($S.ColMacPrefix)$_" })
        $headerLine += '  ' + ($macColFormat -f $macHeaderArgs)
    }
    $headerLine += '  ' + $S.ColStatus
    Write-SpingHeaderLine $headerLine DarkGray
}

# Prima riga disponibile per gli host: tutto cio' che sta sopra e' intestazione a posizione fissa.
$script:bodyTop = $script:nextHeaderRow
$script:helpVisible = $false
$script:helpAreaRow = $script:bodyTop
$script:logSizeWarned = $false
$script:pendingTraceStarts = New-Object System.Collections.Generic.List[string]
$script:firstCycleDone = $false
# Stato della vista: host che passano il filtro, e parte di essi disegnata nella pagina corrente.
$script:viewStates = @()
$script:viewRedrawTime = $null
$script:pageStates = @()
$script:gridRows = @()
$script:pageAnchor = 0        # indice del primo host da mostrare: resta visibile anche se cambia la dimensione della pagina
$script:pageIndex = 0
$script:pageCount = 1
$script:hostsPerPage = 1
$script:windowTooLow = $false

function Write-DashboardLine {
    param([int]$Row, [string]$Text, [System.ConsoleColor]$Color = [console]::ForegroundColor)
    $script:lineCache[$Row] = @{ Text = $Text; Color = $Color }   # per il ridisegno dopo un ridimensionamento
    if ($Row -ge $script:lastWinHeight) { return }   # fuori dalla finestra: scriverci farebbe scorrere o sovrascrivere altre righe
    try {
        [console]::SetCursorPosition(0, $Row)
        $prevColor = [console]::ForegroundColor
        [console]::ForegroundColor = $Color
        [console]::Write((Format-DashboardRow $Text))
        [console]::ForegroundColor = $prevColor
    } catch {
        # Non far crashare il monitoraggio per un problema di rendering: si continua comunque a pingare e a loggare.
    }
}

function Test-SpingTtlChanged {
    param($State)
    return ($null -ne $State.ReplyTtl -and $null -ne $State.TtlReference -and $State.ReplyTtl -ne $State.TtlReference)
}

function Write-SpingHostRow {
    param($State)
    # La riga ($State.Row) e' assegnata da Update-SpingView. Un host che esce dal filtro viene svuotato subito;
    # gli altri si ricompattano al successivo ridisegno della vista (con debounce, vedi Update-SpingViewData).
    $visible = switch ($script:displayFilter) {
        'UpOnly'   { $State.Success }
        'DownOnly' { -not $State.Success }
        default    { $true }
    }
    if (-not $visible) {
        Write-DashboardLine -Row $State.Row -Text ''
        return
    }
    $lossPct = if ($State.TotalSent -gt 0) { [math]::Round(($State.TotalLost / $State.TotalSent) * 100, 1) } else { 0 }
    $rttDisplay = if ($null -ne $State.LastRtt) { $State.LastRtt } else { '-' }
    $jitterDisplay = if ($null -ne $State.Jitter) { [math]::Round($State.Jitter, 1) } else { '-' }
    $rowArgs = @($State.Host, (Get-SpingDisplayIp $State), $rttDisplay)
    if ($showTtlColumn) { $rowArgs += $(if ($null -ne $State.ReplyTtl) { $State.ReplyTtl } else { '-' }) }
    $rowArgs += @($jitterDisplay, $State.TotalSent, $State.TotalReceived, $State.TotalLost, $lossPct, $State.TtlExpiredCount)
    if ($showCertColumn) {
        $certDisplay = '-'
        if ($State.CertExpiry) {
            $daysLeft = [Math]::Floor(($State.CertExpiry - (Get-Date)).TotalDays)
            $certDisplay = if ($daysLeft -le $CertWarningDays) { "$daysLeft!" } else { "$daysLeft" }
        }
        $rowArgs += $certDisplay
    }
    $line = $rowFormat -f $rowArgs
    $statusColor = Get-StatusColor $State
    $statusText = Get-SpingDisplayStatus $State
    $ttlChanged = Test-SpingTtlChanged $State
    # Solo a schermo: nei log lo stato resta "Success" (il TTL ha gia' la sua colonna), per non rompere filtri e medie.
    if ($ttlChanged) { $statusText += ' ' + ($S.TtlChangedSuffix -f $State.TtlReference) }
    if (-not $showMacColumns -and -not $ttlChanged) {
        # STATO va in coda, senza larghezza fissa: puo' essere lungo quanto serve (es. "DestinationHostUnreachable"
        # o con marcatori tipo "[MAC CAMBIATO]" aggiunti) senza spingere le altre colonne fuori allineamento,
        # dato che non c'e' nulla dopo - il taglio, se serve, lo fa gia' Format-DashboardRow sull'intera riga.
        Write-DashboardLine -Row $State.Row -Text "$line  $statusText" -Color $statusColor
        return
    }
    # Con le colonne MAC (o il TTL cambiato, in arancione) servono colori diversi nella stessa riga (verde per il primo indirizzo visto, rosso
    # per ogni deviazione successiva): riusa Write-DashboardSegments, gia' pensata per esattamente questo.
    $segments = New-Object System.Collections.Generic.List[object]
    if ($ttlChanged) {
        # Spezza la riga intorno alla cella del TTL (larga 5, subito dopo host, IP e RTT: vedi $rowFormat).
        $ttlStart = ("{0,-$hostColWidth}{1,-15}{2,7}" -f $State.Host, (Get-SpingDisplayIp $State), $rttDisplay).Length
        $segments.Add(@{ Text = $line.Substring(0, $ttlStart); Color = $statusColor })
        $segments.Add(@{ Text = $line.Substring($ttlStart, 5); Color = [System.ConsoleColor]::DarkYellow })
        $segments.Add(@{ Text = $line.Substring($ttlStart + 5); Color = $statusColor })
    } else {
        $segments.Add(@{ Text = $line; Color = $statusColor })
    }
    $macCells = if ($showMacColumns) { $MacHistoryDepth } else { 0 }
    if ($macCells -gt 0) { $segments.Add(@{ Text = '  '; Color = [console]::ForegroundColor }) }
    for ($i = 0; $i -lt $macCells; $i++) {
        $cellText = if ($null -ne $State.MacHistory -and $i -lt $State.MacHistory.Count) { $State.MacHistory[$i] } else { '-' }
        $cellColor = if ($i -eq 0) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
        if ($cellText -eq '-') { $cellColor = [console]::ForegroundColor }
        $segments.Add(@{ Text = ("{0,-$macColWidth}" -f $cellText); Color = $cellColor })
    }
    $segments.Add(@{ Text = "  $statusText"; Color = $statusColor })
    Write-DashboardSegments -Row $State.Row -Segments $segments
}

function Update-SpingView {
    param([switch]$ResetPage)
    # Calcola quanti host entrano ORA nella finestra, sceglie la pagina e ridisegna tutta la zona host (piu' la
    # guida, se aperta). E' l'unico punto che assegna le righe, per la vista completa e per la griglia -Summary:
    # non si scrive mai oltre il fondo della finestra, quindi lo schermo non scorre.
    if ($ResetPage) { $script:pageAnchor = 0 }
    $perRow = if ($Summary) { Get-SpingAutoSummaryColumns } else { 1 }
    $helpLines = if ($script:helpVisible) { @(Get-SpingHelpLines) } else { @() }
    $rows = $script:lastWinHeight - $script:bodyTop - 1      # l'ultima riga della finestra resta libera
    $script:windowTooLow = ($rows -lt 1)
    if ($script:helpVisible) { $rows -= $helpLines.Count + 1 }   # la guida toglie spazio agli host, non li copre
    $rows = [Math]::Max(1, $rows)

    $total = $script:viewStates.Count
    $script:hostsPerPage = $rows * $perRow
    $script:pageCount = [int][Math]::Max(1, [Math]::Ceiling($total / $script:hostsPerPage))
    # La pagina e' quella che contiene l'host "ancora": ingrandendo o rimpicciolendo la finestra si resta sugli stessi host.
    $script:pageIndex = [int][Math]::Min([Math]::Floor($script:pageAnchor / $script:hostsPerPage), $script:pageCount - 1)
    $first = $script:pageIndex * $script:hostsPerPage
    $last = [Math]::Min($first + $script:hostsPerPage, $total) - 1
    $script:pageStates = if ($last -ge $first) { @($script:viewStates[$first..$last]) } else { @() }

    $newGridRows = New-Object System.Collections.Generic.List[object]
    $used = 0
    for ($i = 0; $i -lt $script:pageStates.Count; $i += $perRow) {
        $row = $script:bodyTop + $used
        if ($Summary) {
            $end = [Math]::Min($i + $perRow, $script:pageStates.Count) - 1
            $newGridRows.Add([PSCustomObject]@{ Hosts = @($script:pageStates[$i..$end]); Row = $row })
        } else {
            $script:pageStates[$i].Row = $row
        }
        $used++
    }
    $script:gridRows = $newGridRows
    Write-SpingPageRows
    # Svuota tutto cio' che resta sotto, fino al fondo della finestra (righe di una pagina piu' piena, guida chiusa).
    for ($row = $script:bodyTop + $used; $row -lt $script:lastWinHeight; $row++) { Write-DashboardLine -Row $row -Text '' }

    $script:helpAreaRow = $script:bodyTop + $used + 1
    for ($i = 0; $i -lt $helpLines.Count; $i++) {
        Write-DashboardLine -Row ($script:helpAreaRow + $i) -Text $helpLines[$i] -Color ([System.ConsoleColor]::Cyan)
    }
    Write-SpingPageStatus
}

function Write-SpingPageRows {
    # Riscrive i dati degli host della pagina corrente, senza spostare nulla.
    if ($Summary) {
        foreach ($gridRow in $script:gridRows) { Write-SpingSummaryGridRow -GridRow $gridRow }
    } else {
        foreach ($pState in $script:pageStates) { Write-SpingHostRow -State $pState }
    }
}

function Write-SpingPageStatus {
    # Riga sempre visibile: pagina, host inattivi e quanti di questi NON sono sullo schermo (in rosso se ce ne sono).
    # I dati importanti stanno all'inizio, cosi' restano leggibili anche in una finestra stretta.
    $down = 0; $downShown = 0
    if ($script:firstCycleDone) {
        $down = @($hostStates | Where-Object { -not $_.Success }).Count
        $downShown = @($script:pageStates | Where-Object { -not $_.Success }).Count
    }
    if ($script:windowTooLow) {
        Write-DashboardLine -Row $script:pageStatusRow -Text ($S.WindowTooLow -f $down) -Color ([System.ConsoleColor]::Red)
        return
    }
    $total = $script:viewStates.Count
    $from = if ($total -gt 0) { $script:pageIndex * $script:hostsPerPage + 1 } else { 0 }
    $to = if ($total -gt 0) { $from + $script:pageStates.Count - 1 } else { 0 }
    $hidden = $down - $downShown
    $text = $S.PageStatus -f ($script:pageIndex + 1), $script:pageCount, $down, $hidden, $from, $to, $total
    if ($script:pageCount -gt 1) { $text += $S.PageStatusKeys }
    if (-not $Summary -and $hostStates.Count -gt 40) { $text += $S.PageSummaryHint }
    $color = if ($hidden -gt 0) { [System.ConsoleColor]::Red } elseif ($down -gt 0) { [System.ConsoleColor]::DarkYellow } else { [System.ConsoleColor]::Gray }
    Write-DashboardLine -Row $script:pageStatusRow -Text $text -Color $color
}

function Update-SpingViewData {
    param([switch]$Force)
    # Da chiamare a ogni ciclo: se l'insieme di host che passano il filtro e' cambiato ricostruisce la vista,
    # altrimenti aggiorna solo i dati. Debounce di ResumeThreshold cicli, cosi' una rete che flappa non fa
    # sfarfallare lo schermo; con -Force (primo ciclo) il cambio e' immediato.
    $matching = @(Get-SpingFilteredHostStates)
    $changed = $matching.Count -ne $script:viewStates.Count
    for ($i = 0; -not $changed -and $i -lt $matching.Count; $i++) {
        if ($matching[$i].Host -ne $script:viewStates[$i].Host) { $changed = $true }
    }
    $debounceMs = [Math]::Max(1000, $ResumeThreshold * $IntervalMillis)
    $debounceElapsed = (-not $script:viewRedrawTime) -or (((Get-Date) - $script:viewRedrawTime).TotalMilliseconds -ge $debounceMs)
    if ($changed -and ($Force -or $debounceElapsed)) {
        $script:viewStates = $matching
        $script:viewRedrawTime = Get-Date
        Update-SpingView
    } else {
        Write-SpingPageRows
        Write-SpingPageStatus
    }
}

function Get-SpingFilterName {
    switch ($script:displayFilter) {
        'UpOnly'   { return $script:S.FilterUpOnly }
        'DownOnly' { return $script:S.FilterDownOnly }
        default    { return $script:S.FilterAll }
    }
}

function Write-SpingFilterLine {
    # Quali host si stanno guardando: grigio = tutti, verde = solo attivi, rosso = solo inattivi.
    $color = switch ($script:displayFilter) {
        'UpOnly'   { [System.ConsoleColor]::Green }
        'DownOnly' { [System.ConsoleColor]::Red }
        default    { [System.ConsoleColor]::Gray }
    }
    Write-DashboardLine -Row $script:filterRow -Text "$($S.FilterLabel): $(Get-SpingFilterName)$($S.FilterKeyHint)" -Color $color
}

function Write-SpingCommentLine {
    # Commento della sessione, oppure la riga di scrittura mentre lo si modifica con il tasto C.
    if ($script:commentEditing) {
        # Se il testo non entra si mostra la parte finale, dove si sta scrivendo.
        $room = [Math]::Max(1, $script:consoleWidth - $S.CommentPrompt.Length - 1)
        $shown = $script:commentBuffer
        if ($shown.Length -gt $room) { $shown = $shown.Substring($shown.Length - $room) }
        Write-DashboardLine -Row $script:commentRow -Text ($S.CommentPrompt + $shown + '_') -Color ([System.ConsoleColor]::White)
    } else {
        $text = if ($script:sessionComment) { $S.SessionComment -f $script:sessionComment } else { '' }
        Write-DashboardLine -Row $script:commentRow -Text $text -Color ([System.ConsoleColor]::Yellow)
    }
}

function Edit-SpingComment {
    param([System.ConsoleKeyInfo]$Key)
    # Gestisce UN tasto durante la scrittura del commento. Non aspetta mai l'utente: il ping continua. In questa
    # modalita' le lettere (Q compresa) sono testo; Ctrl+C e' gia' stato gestito prima e ferma sempre lo script.
    switch ($Key.Key) {
        ([System.ConsoleKey]::Enter) {
            $script:sessionComment = $script:commentBuffer.Trim()
            $script:commentEditing = $false
            break
        }
        ([System.ConsoleKey]::Escape) { $script:commentEditing = $false; break }
        ([System.ConsoleKey]::Backspace) {
            if ($script:commentBuffer.Length -gt 0) { $script:commentBuffer = $script:commentBuffer.Substring(0, $script:commentBuffer.Length - 1) }
            break
        }
        default {
            if (-not [char]::IsControl($Key.KeyChar) -and $script:commentBuffer.Length -lt 200) { $script:commentBuffer += $Key.KeyChar }
        }
    }
}

function Move-SpingPage {
    param([int]$Delta)
    $target = [Math]::Max(0, [Math]::Min($script:pageCount - 1, $script:pageIndex + $Delta))
    if ($target -eq $script:pageIndex) { return }
    $script:pageAnchor = $target * $script:hostsPerPage
    Update-SpingView
}

function Get-SpingHelpLines {
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add($S.HelpTitle)
    $lines.Add($S.HelpQuit)
    $lines.Add($S.HelpAlerts)
    # Il filtro F ora funziona anche nella griglia -Summary, quindi la riga di help va mostrata sempre.
    $lines.Add($S.HelpFilter)
    $lines.Add($S.HelpPage)
    $lines.Add($S.HelpComment)
    $lines.Add($S.HelpReset)
    $lines.Add($S.HelpLog)
    $lines.Add($S.HelpTrace)
    $lines.Add($S.HelpHelp)
    return $lines
}

function Write-SpingSummaryGridRow {
    param($GridRow)
    $segments = New-Object System.Collections.Generic.List[object]
    foreach ($state in $GridRow.Hosts) {
        $sym = if (-not $script:firstCycleDone) { '--' } elseif ($state.Success) { '!!' } elseif ($state.StatusText -eq 'TtlExpired') { 'TT' } else { '..' }
        $cellText = "{0,-$hostColWidth} {1,-2}  " -f $state.Host, $sym
        $segments.Add(@{ Text = $cellText; Color = (Get-StatusColor $state) })
    }
    Write-DashboardSegments -Row $GridRow.Row -Segments $segments
}

function Update-SpingWindowSize {
    param([switch]$Force)
    # Se la finestra e' cambiata, aggiorna la larghezza e ridisegna TUTTO lo schermo. Non basta riscrivere le
    # righe: restringendo la finestra il terminale manda a capo da solo quelle gia' stampate e le sposta.
    # Senza -Force aspetta che le dimensioni siano ferme da 200 ms, cosi' trascinare il bordo non sfarfalla.
    try { $w = [console]::WindowWidth; $h = [console]::WindowHeight } catch { return }
    if ($w -le 0 -or ($w -eq $script:lastWinWidth -and $h -eq $script:lastWinHeight)) { $script:pendingWinSize = $null; return }
    if (-not $Force) {
        if ($script:pendingWinSize -ne "${w}x$h") { $script:pendingWinSize = "${w}x$h"; $script:pendingWinTime = Get-Date; return }
        if (((Get-Date) - $script:pendingWinTime).TotalMilliseconds -lt 200) { return }
    }
    $script:pendingWinSize = $null
    $script:lastWinWidth = $w
    $script:lastWinHeight = $h
    $script:consoleWidth = [Math]::Max(1, $w - 1)

    try { [console]::Clear() } catch { }
    # 1) Intestazione e avvisi: stesso testo, troncato alla nuova larghezza.
    if (-not $Summary) { $script:lineCache[$script:widthWarningRow] = @{ Text = (Get-SpingWidthWarning); Color = [System.ConsoleColor]::DarkYellow } }
    foreach ($row in @($script:lineCache.Keys | Where-Object { $_ -lt $script:bodyTop } | Sort-Object)) {
        $cached = $script:lineCache[$row]
        Write-DashboardLine -Row $row -Text $cached.Text -Color $cached.Color
    }

    Write-SpingCommentLine
    Write-SpingFilterLine

    # 2) Host e guida: le pagine si ricalcolano sulla nuova finestra (se ora ci sta tutto, resta una pagina sola).
    Update-SpingView
}

function Get-StatusColor {
    param($State)
    # Priorita': FQDN non risolto (giallo) > esito ping. Sotto soglia i fallimenti sono arancione (perdita iniziale),
    # da soglia (ResumeThreshold) in su diventano rosso fisso (host considerato down).
    if (-not $script:firstCycleDone) { return [System.ConsoleColor]::Gray }   # ancora nessuna risposta attesa
    if ($State.ResolvedIp -eq 'N/D') { return [System.ConsoleColor]::Yellow }
    if ($State.Success) { return [System.ConsoleColor]::Green }
    if ($State.ConsecutiveFails -ge $ResumeThreshold) { return [System.ConsoleColor]::Red }
    return [System.ConsoleColor]::DarkYellow
}


function Write-DashboardSegments {
    param([int]$Row, [System.Collections.Generic.List[object]]$Segments)
    if ($Row -ge $script:lastWinHeight) { return }
    try {
        [console]::SetCursorPosition(0, $Row)
        $prevColor = [console]::ForegroundColor
        $written = 0
        foreach ($seg in $Segments) {
            $remaining = $consoleWidth - $written
            if ($remaining -le 0) { break }
            $text = if ($seg.Text.Length -gt $remaining) { $seg.Text.Substring(0, $remaining) } else { $seg.Text }
            [console]::ForegroundColor = $seg.Color
            [console]::Write($text)
            $written += $text.Length
        }
        if ($written -lt $consoleWidth) {
            [console]::ForegroundColor = $prevColor
            [console]::Write(''.PadRight($consoleWidth - $written))
        }
        [console]::ForegroundColor = $prevColor
    } catch {
        # Non far crashare il monitoraggio per un problema di rendering: si continua comunque a pingare e a loggare.
    }
}

#endregion

#region Main loop with clean Ctrl+C / Q handling --------------------------------

$script:logWriter = $null
$stopRequested = $false
$script:TraceNotices = @()
$script:PathChangeNotices = @()
$script:MacChangeNotices = @()
$script:ActiveTraceProcesses = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
$previousTreatCtrlC = [console]::TreatControlCAsInput
[console]::TreatControlCAsInput = $true

function Update-SpingWindowTitle {
    $alertText = if ($script:alertsEnabled) { $script:S.AlertsOn } else { $script:S.AlertsOff }
    $filterLabel = Get-SpingFilterName
    $logLabel = if ($script:loggingEnabled) { $script:S.LogOn } else { $script:S.LogOff }
    $traceLabel = if ($script:traceOnFailureEnabled) { $script:S.AutoTraceOn } else { $script:S.AutoTraceOff }
    try {
        $Host.UI.RawUI.WindowTitle = "Sping - $alertText | $($script:S.FilterLabel): $filterLabel | $logLabel | $traceLabel"
    } catch { }
}

Update-SpingWindowTitle

function ConvertTo-SpingCsvField {
    param([string]$Text)
    # Virgolette solo se servono (virgola, virgolette o a capo nel testo), raddoppiando quelle interne: le righe
    # senza questi caratteri restano identiche a prima.
    if ($Text -match '[",\r\n]') { return '"' + ($Text -replace '"', '""') + '"' }
    return $Text
}

function Open-SpingLogWriter {
    $logDirForFile = Split-Path $LogFile -Parent
    if ($logDirForFile -and -not (Test-Path $logDirForFile)) { New-Item -ItemType Directory -Path $logDirForFile -Force | Out-Null }
    $fileIsNew = -not (Test-Path $LogFile)
    # Un CSV iniziato da una versione precedente puo' non avere le colonne Comment e Ttl: si continua col suo formato, per non
    # scrivere righe con piu' colonne dell'intestazione.
    $script:logHasComment = $true
    $script:logHasTtl = $true
    if (-not $fileIsNew -and $LogFormat -ne 'Json') {
        $firstLine = Get-Content -LiteralPath $LogFile -TotalCount 1 -ErrorAction SilentlyContinue
        if ($firstLine) { $script:logHasComment = $firstLine -match ',Comment(,|$)'; $script:logHasTtl = $firstLine -match ',Ttl(,|$)' } else { $fileIsNew = $true }
    }
    # Opened once per activation, not reopened every cycle. Append mode: se il logging viene disattivato e
    # poi riattivato con L nella stessa sessione, riprende sullo stesso file invece di crearne uno nuovo.
    $writer = New-Object System.IO.StreamWriter($LogFile, $true, [System.Text.Encoding]::UTF8)
    $writer.AutoFlush = $true
    if ($fileIsNew -and $LogFormat -ne 'Json') { $writer.WriteLine('Timestamp,Cycle,Host,ResolvedIp,Status,RoundtripMs,ConsecutiveFails,TotalSent,TotalReceived,TotalLost,DnsFailCount,Comment,Ttl') }
    return $writer
}

try {
    if ($script:loggingEnabled) {
        $script:logWriter = Open-SpingLogWriter
    }

    # Primo disegno completo: intestazione, prima pagina di host in attesa, riga di stato.
    $script:viewStates = @(Get-SpingFilteredHostStates)
    Update-SpingWindowSize -Force

    for ($cycle = 1; $cycle -le $Count -and -not $stopRequested; $cycle++) {

        Start-SpingCycle -HostStates $hostStates -Ttl $TimeToLive -TimeoutMs $TimeoutMillis -Protocol $Protocol -Port $Port

        # Prima di scrivere qualsiasi riga: la finestra puo' essere cambiata mentre si aspettavano le risposte.
        Update-SpingWindowSize -Force

        if ($PathTrace) {
            foreach ($state in $hostStates) {
                Start-SpingPathTraceStep -State $state -MaxHops $PathTraceMaxHops -TimeoutMs $TimeoutMillis -IntervalMinutes $PathTraceIntervalMinutes
                if ($state.PathChangedThisCycle) {
                    $script:PathChangeNoticeText = $S.PathChanged -f $state.Host
                    if ($null -ne $script:pathChangeNoticeRow) {
                        Write-DashboardLine -Row $script:pathChangeNoticeRow -Text $script:PathChangeNoticeText -Color ([System.ConsoleColor]::Yellow)
                    }
                    try {
                        if (-not (Test-Path $script:PathTraceDir)) { New-Item -ItemType Directory -Path $script:PathTraceDir -Force | Out-Null }
                        $safeName = $state.Host -replace '[:\\/*?"<>|]', '_'
                        $pathFile = Join-Path $script:PathTraceDir ("{0}_{1:yyyyMMdd_HHmmss}.txt" -f $safeName, (Get-Date))
                        $lines = @("Host: $($state.Host)", "Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')", '', 'Previous path:')
                        $lines += ($state.PathChangeOldHops | ForEach-Object { "  $_" })
                        $lines += ''
                        $lines += 'New path:'
                        $lines += ($state.PathChangeNewHops | ForEach-Object { "  $_" })
                        Set-Content -Path $pathFile -Value $lines -Encoding UTF8
                        $script:PathChangeNotices += "$($state.Host) -> $pathFile"
                    } catch { }
                }
            }

            if ($null -ne $script:pathTraceProgressRow) {
                $activeStates = @($hostStates | Where-Object { $_.PathTraceActive })
                if ($activeStates.Count -gt 0) {
                    # Ruota tra tutte le tracce attualmente attive invece di mostrare sempre la stessa (che
                    # altrimenti "occuperebbe" la riga per tutta la sua durata se e' piu' lenta delle altre,
                    # es. un host irraggiungibile con molti hop a vuoto), cosi' nel tempo si vedono tutte.
                    $pickIndex = ($cycle - 1) % $activeStates.Count
                    $activeState = $activeStates[$pickIndex]
                    $hopsSoFar = if ($activeState.PathTraceHops -and $activeState.PathTraceHops.Count -gt 0) { $activeState.PathTraceHops -join ' > ' } else { '...' }
                    $progressText = $S.PathTraceProgress -f $activeState.Host, $activeState.PathTraceHop, $PathTraceMaxHops, $hopsSoFar
                    if ($activeStates.Count -gt 1) { $progressText += " ($($pickIndex + 1)/$($activeStates.Count))" }
                } else {
                    $nextState = $hostStates | Where-Object { $_.NextPathTraceTime } | Sort-Object NextPathTraceTime | Select-Object -First 1
                    if ($nextState) {
                        $minutesLeft = [Math]::Max(0, [Math]::Ceiling(($nextState.NextPathTraceTime - (Get-Date)).TotalMinutes))
                        $progressText = $S.PathTraceNextIn -f $nextState.Host, $minutesLeft
                    } else {
                        $progressText = ''
                    }
                }
                Write-DashboardLine -Row $script:pathTraceProgressRow -Text $progressText -Color ([System.ConsoleColor]::DarkCyan)
            }
        }

        if ($script:loggingEnabled -and -not $script:logSizeWarned -and ($cycle % 20 -eq 0)) {
            # Controllo economico ogni 20 cicli, non ad ogni ciclo - non serve precisione al secondo per un
            # avviso di manutenzione, e risparmia una scansione della cartella ad ogni giro.
            try {
                $logDirSize = (Get-ChildItem -Path $LogDir -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
                if ($logDirSize -gt 10MB) {
                    $script:logSizeWarned = $true
                    if ($null -ne $script:logSizeWarningRow) {
                        Write-DashboardLine -Row $script:logSizeWarningRow -Text ($S.LogSizeWarning -f [Math]::Round($logDirSize / 1MB, 1)) -Color ([System.ConsoleColor]::DarkYellow)
                    }
                }
            } catch { }
        }

        if ($MacMonitor) {
            # Una sola query della tabella di vicinato per ciclo (vedi commento in Get-SpingNeighborTable),
            # poi un lookup in memoria per ogni host invece di una chiamata CIM a testa.
            $script:neighborTable = Get-SpingNeighborTable
            foreach ($state in $hostStates) {
                $state.MacChangedThisCycle = $false
                if ($state.ResolvedIp -and $state.ResolvedIp -ne 'N/D') {
                    $state.MacAddress = if ($script:neighborTable.ContainsKey($state.ResolvedIp)) { $script:neighborTable[$state.ResolvedIp] } else { $null }
                    if ($state.MacAddress -and $null -ne $state.MacHistory -and $state.MacHistory.Count -eq 0) {
                        $state.MacHistory.Add($state.MacAddress)
                    } elseif ($state.MacAddress -and $null -ne $state.MacHistory -and $state.MacHistory.Count -gt 0 -and $state.MacHistory[$state.MacHistory.Count - 1] -ne $state.MacAddress -and $state.MacHistory.Count -lt $MacHistoryDepth) {
                        $state.MacHistory.Add($state.MacAddress)
                    }
                    if ($state.MacAddress -and $state.PreviousMacAddress -and $state.MacAddress -ne $state.PreviousMacAddress) {
                        $state.MacChangedThisCycle = $true
                        $noticeText = $S.MacChanged -f $state.Host
                        if ($null -ne $script:macChangeNoticeRow) {
                            Write-DashboardLine -Row $script:macChangeNoticeRow -Text $noticeText -Color ([System.ConsoleColor]::Yellow)
                        }
                        try {
                            if (-not (Test-Path $script:MacChangeDir)) { New-Item -ItemType Directory -Path $script:MacChangeDir -Force | Out-Null }
                            $safeName = $state.Host -replace '[:\\/*?"<>|]', '_'
                            $macFile = Join-Path $script:MacChangeDir ("{0}_{1:yyyyMMdd_HHmmss}.txt" -f $safeName, (Get-Date))
                            $lines = @(
                                "Host: $($state.Host)",
                                "IP: $($state.ResolvedIp)",
                                "Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
                                '',
                                "Previous MAC: $($state.PreviousMacAddress)",
                                "New MAC: $($state.MacAddress)"
                            )
                            Set-Content -Path $macFile -Value $lines -Encoding UTF8
                            $script:MacChangeNotices += "$($state.Host) -> $macFile"
                        } catch { }
                    }
                    if ($state.MacAddress) { $state.PreviousMacAddress = $state.MacAddress }
                }
            }
        }

        foreach ($state in $hostStates) {

            # Jitter: media mobile della variazione assoluta tra RTT consecutivi (stessa formula di RFC 3550/1889),
            # calcolata solo quando entrambi i campioni sono disponibili (nessun jitter durante un'interruzione).
            if ($null -ne $state.LastRtt -and $null -ne $state.PrevRtt) {
                $rttDiff = [Math]::Abs($state.LastRtt - $state.PrevRtt)
                $state.Jitter = if ($null -eq $state.Jitter) { $rttDiff } else { $state.Jitter + (($rttDiff - $state.Jitter) / 16) }
            }
            $state.PrevRtt = $state.LastRtt

            # Il primo TTL ricevuto e' il riferimento dell'host (vedi Test-SpingTtlChanged). Si confronta con questo e
            # non col ciclo precedente, cosi' il cambio resta evidenziato finche' la situazione e' diversa.
            if ($null -eq $state.TtlReference) { $state.TtlReference = $state.ReplyTtl }
            # Ultimo TTL ricevuto, conservato anche se poi l'host cade: serve al riepilogo finale.
            if ($null -ne $state.ReplyTtl) { $state.LastTtl = $state.ReplyTtl }

            if ($state.PathChangedThisCycle) {
                $state.StatusText += " $($S.PathChangedSuffix)"
            }
            if ($state.MacChangedThisCycle) {
                $state.StatusText += " $($S.MacChangedSuffix)"
            }

            $state.TotalSent++
            if ($state.Success) {
                $state.TotalReceived++
                if ($script:alertsEnabled -and $state.ConsecutiveFails -ge $ResumeThreshold -and $state.ConsecutiveFails -gt 0) {
                    Add-SpingResumeAlert -State $state
                }
                $state.ConsecutiveFails = 0
            } else {
                $state.TotalLost++
                if ($script:traceOnFailureEnabled -and $state.ConsecutiveFails -eq ($ResumeThreshold - 1)) {
                    Invoke-SpingAutoTrace -State $state
                }
                if ($state.ConsecutiveFails -lt $ResumeThreshold) { $state.ConsecutiveFails++ }
                if ($state.StatusText -eq 'TtlExpired') { $state.TtlExpiredCount++ }
            }

            if ($script:loggingEnabled) {
                $rttForLog = if ($null -ne $state.LastRtt) { $state.LastRtt } else { $null }
                if ($LogFormat -eq 'Json') {
                    # JSON Lines (NDJSON): un oggetto JSON compatto per riga, pensato per l'ingestione in
                    # streaming da parte di strumenti SIEM/monitoring (Splunk, ELK, Sentinel, ecc.), a
                    # differenza di un unico array JSON che richiederebbe il file chiuso per essere valido.
                    $jitterForLog = if ($null -ne $state.Jitter) { [math]::Round($state.Jitter, 1) } else { $null }
                    $certDaysForLog = $null
                    if ($Protocol -eq 'Https' -and $state.CertExpiry) {
                        $certDaysForLog = [Math]::Floor(($state.CertExpiry - (Get-Date)).TotalDays)
                    }
                    $logEntry = [ordered]@{
                        timestamp        = (Get-Date).ToString('o')
                        cycle            = $cycle
                        host             = $state.Host
                        resolvedIp       = $state.ResolvedIp
                        protocol         = $Protocol
                        status           = $state.StatusText
                        rttMs            = $rttForLog
                        jitterMs         = $jitterForLog
                        ttl              = $state.ReplyTtl
                        consecutiveFails = $state.ConsecutiveFails
                        totalSent        = $state.TotalSent
                        totalReceived    = $state.TotalReceived
                        totalLost        = $state.TotalLost
                        certDaysToExpiry = $certDaysForLog
                        dnsFailCount     = $state.DnsFailCount
                        comment          = $script:sessionComment
                    }
                    $script:logWriter.WriteLine(($logEntry | ConvertTo-Json -Compress))
                } else {
                    # DnsFailCount in coda, dopo le colonne storiche: aggiunta puramente additiva, non
                    # cambia posizione/significato delle colonne esistenti per chi gia' le legge per indice.
                    $script:logWriter.WriteLine(('{0},{1},{2},{3},{4},{5},{6},{7},{8},{9},{10}{11}{12}' -f `
                        (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $cycle, $state.Host, $state.ResolvedIp, (ConvertTo-SpingCsvField $state.StatusText), `
                        $(if ($null -ne $rttForLog) { $rttForLog } else { '' }), $state.ConsecutiveFails, $state.TotalSent, $state.TotalReceived, $state.TotalLost, $state.DnsFailCount, `
                        $(if ($script:logHasComment) { ',' + (ConvertTo-SpingCsvField $script:sessionComment) } else { '' }), `
                        $(if ($script:logHasTtl) { ",$($state.ReplyTtl)" } else { '' })))
                }
            }

        }

        $script:firstCycleDone = $true
        Publish-SpingPendingTraceStarts
        Update-SpingViewData -Force:($cycle -eq 1)

        # Wait for the interval in small chunks so Q / Ctrl+C are picked up immediately.
        $elapsed = 0
        while ($elapsed -lt $IntervalMillis -and -not $stopRequested -and $cycle -lt $Count) {
            Update-SpingWindowSize
            Update-SpingResumeAlert
            # Durante la scrittura del commento si leggono tutti i tasti in coda, non uno per giro: cosi' il testo
            # digitato mentre si aspettavano le risposte al ping (o incollato) compare tutto insieme.
            while ($script:commentEditing -and -not $stopRequested -and [console]::KeyAvailable) {
                $key = [console]::ReadKey($true)
                if (($key.Modifiers -band [System.ConsoleModifiers]::Control) -and $key.Key -eq [System.ConsoleKey]::C) { $stopRequested = $true }
                else { Edit-SpingComment -Key $key; Write-SpingCommentLine }
            }
            if (-not $stopRequested -and [console]::KeyAvailable) {
                $key = [console]::ReadKey($true)
                $isCtrlC = ($key.Modifiers -band [System.ConsoleModifiers]::Control) -and ($key.Key -eq [System.ConsoleKey]::C)
                if ($key.Key -eq [System.ConsoleKey]::Q -or $isCtrlC) {
                    $stopRequested = $true
                } elseif ($key.Key -eq [System.ConsoleKey]::C) {
                    # Si parte dal commento attuale, cosi' si puo' correggere senza riscriverlo.
                    $script:commentBuffer = $script:sessionComment
                    $script:commentEditing = $true
                    Write-SpingCommentLine
                } elseif ($key.Key -eq [System.ConsoleKey]::A) {
                    $script:alertsEnabled = -not $script:alertsEnabled
                    if (-not $script:alertsEnabled) { Stop-SpingResumeAlert }
                    $alertColor = if ($script:alertsEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
                    $alertText  = if ($script:alertsEnabled) { $script:S.AlertsOn } else { $script:S.AlertsOff }
                    Write-DashboardLine -Row $script:alertsRow -Text $alertText -Color $alertColor
                    Update-SpingWindowTitle
                } elseif ($key.Key -eq [System.ConsoleKey]::F) {
                    $script:displayFilter = switch ($script:displayFilter) {
                        'All'      { 'UpOnly' }
                        'UpOnly'   { 'DownOnly' }
                        'DownOnly' { 'All' }
                        default    { 'All' }
                    }
                    Write-SpingFilterLine
                    # Una pressione esplicita del tasto ridisegna subito, dalla prima pagina, senza aspettare il debounce.
                    $script:viewStates = @(Get-SpingFilteredHostStates)
                    $script:viewRedrawTime = Get-Date
                    Update-SpingView -ResetPage
                    Update-SpingWindowTitle
                } elseif ($key.Key -eq [System.ConsoleKey]::PageDown -or $key.Key -eq [System.ConsoleKey]::RightArrow) {
                    Move-SpingPage -Delta 1
                } elseif ($key.Key -eq [System.ConsoleKey]::PageUp -or $key.Key -eq [System.ConsoleKey]::LeftArrow) {
                    Move-SpingPage -Delta (-1)
                } elseif ($key.Key -eq [System.ConsoleKey]::R) {
                    foreach ($rState in $hostStates) {
                        $rState.TotalSent = 0
                        $rState.TotalReceived = 0
                        $rState.TotalLost = 0
                        $rState.ConsecutiveFails = 0
                        $rState.DnsFailCount = 0
                        $rState.Jitter = $null
                        $rState.PrevRtt = $null
                        $rState.TtlReference = $rState.ReplyTtl   # il TTL attuale diventa il nuovo riferimento
                        $rState.TtlExpiredCount = 0
                    }
                    Write-SpingPageRows
                } elseif ($key.Key -eq [System.ConsoleKey]::L) {
                    $script:loggingEnabled = -not $script:loggingEnabled
                    if ($script:loggingEnabled) {
                        try {
                            $script:logWriter = Open-SpingLogWriter
                        } catch {
                            # Non si e' riusciti ad aprire il file (es. percorso non scrivibile): resta disattivato
                            # invece di lasciare lo stato incoerente con "ON" ma nessun writer valido.
                            $script:loggingEnabled = $false
                            $script:logWriter = $null
                        }
                    } else {
                        if ($script:logWriter) {
                            try { $script:logWriter.Flush(); $script:logWriter.Close(); $script:logWriter.Dispose() } catch { }
                            $script:logWriter = $null
                        }
                    }
                    $logStatusText = if ($script:loggingEnabled) { $script:S.LogOn } else { $script:S.LogOff }
                    $logStatusColor = if ($script:loggingEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
                    Write-DashboardLine -Row $script:logStatusRow -Text $logStatusText -Color $logStatusColor
                    Update-SpingWindowTitle
                } elseif ($key.Key -eq [System.ConsoleKey]::T) {
                    if ($hostStates.Count -gt 10) {
                        # Attivarla a meta' sessione con molti host gia' giu' potrebbe scatenare una raffica
                        # di tracert tutti insieme; con -TraceOnFailure impostato all'avvio invece va bene,
                        # dato che gli host partono tutti su (nessuna raffica al primo ciclo).
                        if ($null -ne $script:traceNoticeRow) {
                            Write-DashboardLine -Row $script:traceNoticeRow -Text ($script:S.TraceToggleTooManyHosts -f $hostStates.Count) -Color ([System.ConsoleColor]::DarkYellow)
                        }
                    } else {
                        $script:traceOnFailureEnabled = -not $script:traceOnFailureEnabled
                        $traceStatusText = if ($script:traceOnFailureEnabled) { $script:S.AutoTraceOn } else { $script:S.AutoTraceOff }
                        $traceStatusColor = if ($script:traceOnFailureEnabled) { [System.ConsoleColor]::Green } else { [System.ConsoleColor]::Red }
                        Write-DashboardLine -Row $script:autoTraceStatusRow -Text $traceStatusText -Color $traceStatusColor
                        Update-SpingWindowTitle
                        if ($script:traceOnFailureEnabled) {
                            foreach ($tState in $hostStates) {
                                if (-not $tState.Success -and $tState.ConsecutiveFails -ge $ResumeThreshold) { Invoke-SpingAutoTrace -State $tState }
                            }
                            Publish-SpingPendingTraceStarts
                        }
                    }
                } elseif ($key.Key -eq [System.ConsoleKey]::H) {
                    $script:helpVisible = -not $script:helpVisible
                    Update-SpingView
                }
            }
            $wait = [Math]::Min(50, $IntervalMillis - $elapsed)
            Start-Sleep -Milliseconds $wait
            $elapsed += $wait
        }
    }
}
finally {
    [console]::TreatControlCAsInput = $previousTreatCtrlC
    if ($script:logWriter) { $script:logWriter.Flush(); $script:logWriter.Close(); $script:logWriter.Dispose() }
    if ($script:HttpClient) { $script:HttpClient.Dispose() }
    Stop-SpingResumeAlert
    if ($script:resumeSynth) { try { $script:resumeSynth.Dispose() } catch { } }

    try {
        # Il riepilogo parte sotto l'ultima riga usata, mai oltre il fondo della finestra.
        $safeRow = $script:helpAreaRow + $(if ($script:helpVisible) { @(Get-SpingHelpLines).Count } else { 0 })
        $safeRow = [Math]::Min($safeRow, [console]::WindowHeight - 1)
        [console]::SetCursorPosition(0, $safeRow)
    } catch { }
    Write-Host "`n`n$($S.MonitoringEnded)" -ForegroundColor Cyan
    if ($script:sessionComment) { Write-Host ($S.SessionComment -f $script:sessionComment) -ForegroundColor Yellow }

    # Riepilogo finale con le stesse colonne/larghezza/colori della dashboard, per coerenza visiva.
    $summaryColWidth = if ($hostColWidth) { $hostColWidth } else {
        [Math]::Max(12, (($hostStates | ForEach-Object { $_.Host.Length } | Measure-Object -Maximum).Maximum) + 2)
    }
    # Stesso ordine e stesse larghezze della dashboard, senza RTT (l'ultimo valore da solo direbbe poco).
    $summaryFormat = "{0,-$summaryColWidth}{1,-15}" + $(if ($showTtlColumn) { '{2,5}{3,11}{4,9}{5,10}{6,7}{7,6}{8,7}' } else { '{2,11}{3,9}{4,10}{5,7}{6,6}{7,7}' })
    if ($showCertColumn) { $summaryFormat += '{8,9}' }   # CERT c'e' solo con HTTPS, TTL solo con ICMP: mai insieme
    $summaryHeaderArgs = @($S.ColHost, $S.ColIp)
    if ($showTtlColumn) { $summaryHeaderArgs += $S.ColTtl }
    $summaryHeaderArgs += @($S.ColJitter, $S.ColSent, $S.ColReceived, $S.ColLost, $S.ColLossPct, $S.ColTtlExp)
    if ($showCertColumn) { $summaryHeaderArgs += $S.ColCertExp }
    $macColFormat = ((0..($MacHistoryDepth - 1) | ForEach-Object { "{$_,-$macColWidth}" }) -join '')
    $summaryHeaderLine = $summaryFormat -f $summaryHeaderArgs
    if ($showMacColumns) {
        $macHeaderArgs = @(1..$MacHistoryDepth | ForEach-Object { "$($S.ColMacPrefix)$_" })
        $summaryHeaderLine += '  ' + ($macColFormat -f $macHeaderArgs)
    }
    Write-Host $summaryHeaderLine -ForegroundColor DarkGray
    foreach ($state in $hostStates) {
        $lossPct = if ($state.TotalSent -gt 0) { [math]::Round(($state.TotalLost / $state.TotalSent) * 100, 1) } else { 0 }
        $jitterDisplay = if ($null -ne $state.Jitter) { [math]::Round($state.Jitter, 1) } else { '-' }
        $summaryLineArgs = @($state.Host, (Get-SpingDisplayIp $state))
        if ($showTtlColumn) { $summaryLineArgs += $(if ($null -ne $state.LastTtl) { $state.LastTtl } else { '-' }) }
        $summaryLineArgs += @($jitterDisplay, $state.TotalSent, $state.TotalReceived, $state.TotalLost, $lossPct, $state.TtlExpiredCount)
        if ($showCertColumn) {
            $certDisplay = '-'
            if ($state.CertExpiry) {
                $daysLeft = [Math]::Floor(($state.CertExpiry - (Get-Date)).TotalDays)
                $certDisplay = if ($daysLeft -le $CertWarningDays) { "$daysLeft!" } else { "$daysLeft" }
            }
            $summaryLineArgs += $certDisplay
        }
        $line = $summaryFormat -f $summaryLineArgs
        if ($showMacColumns) {
            $macLineArgs = @(0..($MacHistoryDepth - 1) | ForEach-Object {
                if ($null -ne $state.MacHistory -and $_ -lt $state.MacHistory.Count) { $state.MacHistory[$_] } else { '-' }
            })
            $line += '  ' + ($macColFormat -f $macLineArgs)
        }
        $lineColor = Get-StatusColor $state
        if ($showTtlColumn -and $null -ne $state.LastTtl -and $state.LastTtl -ne $state.TtlReference) {
            # TTL diverso dal riferimento: in arancione anche qui, col valore di partenza in fondo alla riga.
            $ttlStart = ("{0,-$summaryColWidth}{1,-15}" -f $state.Host, (Get-SpingDisplayIp $state)).Length
            Write-Host $line.Substring(0, $ttlStart) -ForegroundColor $lineColor -NoNewline
            Write-Host $line.Substring($ttlStart, 5) -ForegroundColor DarkYellow -NoNewline
            Write-Host ($line.Substring($ttlStart + 5) + '  ' + ($S.TtlChangedSuffix -f $state.TtlReference)) -ForegroundColor $lineColor
        } else {
            Write-Host $line -ForegroundColor $lineColor
        }
    }

    if ($script:loggingEnabled) { Write-Host ($S.LogSavedTo -f $LogFile) }
    if ($script:TraceNotices.Count -gt 0) {
        Write-Host ''
        Write-Host $S.TraceNoticesHeader -ForegroundColor DarkGray
        foreach ($notice in $script:TraceNotices) { Write-Host "  $notice" -ForegroundColor DarkGray }
    }
    if ($script:PathChangeNotices.Count -gt 0) {
        Write-Host ''
        Write-Host $S.PathChangeNoticesHeader -ForegroundColor Yellow
        foreach ($notice in $script:PathChangeNotices) { Write-Host "  $notice" -ForegroundColor Yellow }
    }
    if ($script:MacChangeNotices.Count -gt 0) {
        Write-Host ''
        Write-Host $S.MacChangeNoticesHeader -ForegroundColor Yellow
        foreach ($notice in $script:MacChangeNotices) { Write-Host "  $notice" -ForegroundColor Yellow }
    }
}

#endregion
