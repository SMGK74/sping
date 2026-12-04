<#
.SYNOPSIS
    Genera il CSV di import massivo per Sping (ListName,Host,Comment) partendo da una tabella Sede,Subnet
    e da uno schema fisso di indirizzi host, uguale per tutte le sedi.

.DESCRIPTION
    Pensato per il caso "molte sedi, indirizzamento diverso, ma apparati sempre nella stessa posizione
    dentro la subnet". Per ogni riga del file di input (una sede) calcola gli IP indicati da -Offsets
    dentro la subnet della sede e scrive una lista Sping per sede.

    File di input (CSV, separatore virgola o punto e virgola rilevato in automatico):
        Sede          obbligatoria  nome della sede, diventa il nome della lista (con -ListPrefix davanti)
        Subnet        obbligatoria  10.12.4.0/24, 10.12.4.0/255.255.255.0, oppure solo 10.12.4.0
                                    (in quel caso si usa -DefaultPrefixLength)
        Commento      facoltativa   commento della lista; se manca o e' vuoto si usano le subnet della sede
        Offsets       facoltativa   offset solo per quella riga (es. "1,21" o "1 21"), al posto di -Offsets
    Sono accettati anche i nomi di colonna ListName, Rete, Comment, Offset. Colonne in piu' vengono ignorate.

    Sedi con piu' subnet: una riga per subnet, con lo stesso nome di Sede. Tutte le righe confluiscono
    nella stessa lista Sping. Se una subnet secondaria ha apparati in posizioni diverse, compila per
    quella riga la colonna Offsets; le altre righe continuano a usare -Offsets.

    Offset:
        positivo  posizione a partire dall'indirizzo di rete     (1 = primo host, es. 10.12.4.1 su /24)
        negativo  posizione a partire dall'indirizzo di broadcast (-1 = ultimo host, es. 10.12.4.254 su /24)
    Funziona con qualsiasi lunghezza di prefisso, non solo /24: l'offset e' relativo alla subnet della sede.

    Se anche una sola riga ha un errore (subnet non valida, offset fuori dalla subnet, stessa subnet ripetuta per una sede)
    il file di output NON viene scritto: vengono elencati tutti gli errori, cosi' si corregge la tabella
    in un solo giro invece di importare a meta'.

.PARAMETER InputFile
    CSV con le colonne Sede e Subnet (e facoltativamente Commento).

.PARAMETER Offsets
    Posizioni degli host dentro ogni subnet, es. 1,2,3,10,11,-1. Vale per le righe con la colonna
    Offsets vuota; facoltativo se tutte le righe hanno la colonna Offsets compilata.

.PARAMETER OutputFile
    CSV da generare, da passare poi a: sping -ImportFile <file> -ListSave

.PARAMETER ListPrefix
    Prefisso aggiunto al nome di ogni lista, es. "VVF-" (utile per scorrerle con -ListName VVF<Tab>).

.PARAMETER DefaultPrefixLength
    Lunghezza del prefisso da usare quando la subnet e' scritta senza /xx. Default 24.

.EXAMPLE
    .\New-SpingSiteLists.ps1 -InputFile .\sedi.csv -Offsets 1,2,3,10,11,-1 -ListPrefix "VVF-" -OutputFile .\sedi_sping.csv
    sping -ImportFile .\sedi_sping.csv -ListSave
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InputFile,

    [int[]]$Offsets,

    [string]$OutputFile = '.\sedi_sping.csv',

    [string]$ListPrefix = '',

    [ValidateRange(1, 32)]
    [int]$DefaultPrefixLength = 24
)

$ErrorActionPreference = 'Stop'

# Aritmetica IP in [uint64]: evita il problema dei letterali esadecimali interpretati come Int32 con segno
# (lo stesso bug corretto in Sping 2.24.0 sulle subnet mask).
function ConvertTo-IpNumber([string]$Ip) {
    $addr = $null
    if (-not [System.Net.IPAddress]::TryParse($Ip, [ref]$addr) -or $addr.AddressFamily -ne 'InterNetwork') { return $null }
    $b = $addr.GetAddressBytes()
    return ([uint64]$b[0] * 16777216) + ([uint64]$b[1] * 65536) + ([uint64]$b[2] * 256) + [uint64]$b[3]
}

function ConvertFrom-IpNumber([uint64]$Number) {
    $o1 = [uint64][math]::Floor($Number / 16777216) % 256
    $o2 = [uint64][math]::Floor($Number / 65536) % 256
    $o3 = [uint64][math]::Floor($Number / 256) % 256
    $o4 = $Number % 256
    return "$o1.$o2.$o3.$o4"
}

function Get-PrefixFromMask([string]$Mask) {
    $n = ConvertTo-IpNumber $Mask
    if ($null -eq $n) { return $null }
    $bits = [Convert]::ToString([int64]$n, 2).PadLeft(32, '0')
    if ($bits -notmatch '^1*0*$') { return $null }   # bit non contigui
    return ($bits.ToCharArray() | Where-Object { $_ -eq '1' }).Count
}

function Get-RowValue($Row, [string[]]$Names) {
    foreach ($n in $Names) {
        if ($Row.PSObject.Properties.Name -contains $n) { return ([string]$Row.$n).Trim() }
    }
    return ''
}

if ($Offsets -contains 0) { throw "Offset 0 non valido: e' l'indirizzo di rete. Usa 1 per il primo host, -1 per l'ultimo." }

if (-not (Test-Path -LiteralPath $InputFile)) { throw "File non trovato: $InputFile" }

# Separatore: virgola o punto e virgola, valido solo se produce le colonne Sede e Subnet (o i loro alias).
$rows = $null
foreach ($delim in @(',', ';')) {
    $attempt = @(Import-Csv -LiteralPath $InputFile -Delimiter $delim)
    if ($attempt.Count -gt 0) {
        $cols = $attempt[0].PSObject.Properties.Name
        if (($cols | Where-Object { $_ -in 'Sede', 'ListName' }) -and ($cols | Where-Object { $_ -in 'Subnet', 'Rete' })) {
            $rows = $attempt
            break
        }
    }
}
if (-not $rows) { throw "Colonne Sede e Subnet non trovate in $InputFile (provati virgola e punto e virgola come separatore)." }

$errors   = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]
$output   = New-Object System.Collections.Generic.List[object]
# Una sede puo' comparire su piu' righe (una per subnet): tutte confluiscono nella stessa lista.
# Ordered: le liste escono nello stesso ordine della tabella.
$sites       = [ordered]@{}
$seenSubnets = @{}
$lineNo = 1   # riga 1 = intestazione

foreach ($row in $rows) {
    $lineNo++
    $site      = Get-RowValue $row @('Sede', 'ListName')
    $subnet    = Get-RowValue $row @('Subnet', 'Rete')
    $note      = Get-RowValue $row @('Commento', 'Comment')
    $rowOffTxt = Get-RowValue $row @('Offsets', 'Offset')

    if (-not $site -and -not $subnet) { continue }   # riga vuota
    if (-not $site)   { $errors.Add("Riga ${lineNo}: Sede mancante (subnet $subnet)"); continue }
    if (-not $subnet) { $errors.Add("Riga ${lineNo}: Subnet mancante per '$site'"); continue }

    $listName = "$ListPrefix$site"

    # Offset della riga: colonna Offsets se compilata (es. "1,21" o "1 21"), altrimenti -Offsets.
    $rowOffsets = $Offsets
    if (-not $rowOffTxt -and -not $Offsets) { $errors.Add("Riga ${lineNo}: '$site' colonna Offsets vuota e nessun -Offsets generale indicato"); continue }
    if ($rowOffTxt) {
        $tokens = @($rowOffTxt -split '[\s,|]+' | Where-Object { $_ })
        $bad = @($tokens | Where-Object { $_ -notmatch '^-?\d+$' -or [int]$_ -eq 0 })
        if ($bad.Count -gt 0) { $errors.Add("Riga ${lineNo}: '$site' Offsets non validi '$rowOffTxt' (servono numeri diversi da 0, es. 1,21 oppure -1)"); continue }
        $rowOffsets = @($tokens | ForEach-Object { [int]$_ })
    }

    # Subnet: a.b.c.d/nn, a.b.c.d/maschera, oppure a.b.c.d con -DefaultPrefixLength
    $parts = $subnet -split '/'
    $ipNum = ConvertTo-IpNumber $parts[0]
    if ($null -eq $ipNum) { $errors.Add("Riga ${lineNo}: '$site' indirizzo non valido '$subnet'"); continue }
    $prefix = $DefaultPrefixLength
    if ($parts.Count -eq 2) {
        if ($parts[1] -match '^\d{1,2}$' -and [int]$parts[1] -le 32) { $prefix = [int]$parts[1] }
        else {
            $prefix = Get-PrefixFromMask $parts[1]
            if ($null -eq $prefix) { $errors.Add("Riga ${lineNo}: '$site' prefisso o maschera non validi '$subnet'"); continue }
        }
    } elseif ($parts.Count -gt 2) { $errors.Add("Riga ${lineNo}: '$site' subnet non valida '$subnet'"); continue }

    $size      = [uint64][math]::Pow(2, 32 - $prefix)
    $network   = [uint64]([math]::Floor($ipNum / $size) * $size)
    $broadcast = $network + $size - 1
    $cidr      = "$(ConvertFrom-IpNumber $network)/$prefix"
    if ($network -ne $ipNum) { $warnings.Add("Riga ${lineNo}: '$site' $subnet non e' un indirizzo di rete, uso $cidr") }

    if ($seenSubnets.ContainsKey($cidr)) {
        $prev = $seenSubnets[$cidr]
        if ($prev.Site -eq $listName) { $errors.Add("Riga ${lineNo}: '$site' subnet $cidr ripetuta (gia' alla riga $($prev.Line))"); continue }
        $warnings.Add("Riga ${lineNo}: '$site' ha la stessa subnet $cidr di '$($prev.Site)' (riga $($prev.Line))")
    } else {
        $seenSubnets[$cidr] = @{ Site = $listName; Line = $lineNo }
    }

    if (-not $sites.Contains($listName)) {
        $sites[$listName] = @{ Hosts = (New-Object System.Collections.Generic.List[string]); Notes = (New-Object System.Collections.Generic.List[string]); Cidrs = (New-Object System.Collections.Generic.List[string]) }
    }
    $entry = $sites[$listName]
    $entry.Cidrs.Add($cidr)
    if ($note -and -not $entry.Notes.Contains($note)) { $entry.Notes.Add($note) }

    foreach ($off in $rowOffsets) {
        $h = if ($off -gt 0) { [int64]$network + $off } else { [int64]$broadcast + $off }
        if ($h -le [int64]$network -or $h -ge [int64]$broadcast) {
            $errors.Add("Riga ${lineNo}: '$site' offset $off fuori dagli host utilizzabili di $cidr")
            continue
        }
        $ip = ConvertFrom-IpNumber ([uint64]$h)
        if (-not $entry.Hosts.Contains($ip)) { $entry.Hosts.Add($ip) }
    }
}

foreach ($listName in $sites.Keys) {
    $entry = $sites[$listName]
    # Commento: quelli scritti in tabella (uniti se la sede ne ha piu' d'uno), altrimenti le subnet della sede.
    $comment = if ($entry.Notes.Count -gt 0) { $entry.Notes -join ' / ' } else { $entry.Cidrs -join ', ' }
    $first = $true
    foreach ($ip in $entry.Hosts) {
        # Il commento basta sulla prima riga di ogni lista: Sping prende il primo non vuoto.
        $output.Add([pscustomobject]@{ ListName = $listName; Host = $ip; Comment = $(if ($first) { $comment } else { '' }) })
        $first = $false
    }
}

foreach ($w in $warnings) { Write-Warning $w }

if ($errors.Count -gt 0) {
    Write-Host "`n$($errors.Count) errori, file NON generato. Correggi la tabella e rilancia:" -ForegroundColor Red
    $errors | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    exit 1
}
if ($output.Count -eq 0) { throw "Nessuna sede trovata in $InputFile." }

# UTF-8 con BOM: cosi' i nomi con accenti (es. Forli', Aosta/Aoste) restano corretti anche se il file
# viene generato con PowerShell 7 e importato con Windows PowerShell 5.1, che senza BOM legge in ANSI.
$outPath = [System.IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputFile))
$lines = $output | ConvertTo-Csv -NoTypeInformation
[System.IO.File]::WriteAllLines($outPath, [string[]]$lines, (New-Object System.Text.UTF8Encoding($true)))

Write-Host ("{0} sedi, {1} host scritti in {2}" -f $sites.Count, $output.Count, $outPath) -ForegroundColor Green
Write-Host "Import in Sping:  sping -ImportFile `"$outPath`" -ListSave" -ForegroundColor Cyan
