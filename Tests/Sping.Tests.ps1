#Requires -Modules Pester
<#
.SYNOPSIS
    Test Pester per le funzioni pure di Sping.ps1 (calcoli IP/CIDR, gestione liste, stringhe di lingua).

.DESCRIPTION
    Sping.ps1 e' uno script monolitico a file singolo (nessun modulo, per restare completamente portabile -
    vedi .NOTES in Sping.ps1), non un modulo che esporta funzioni: non si puo' quindi fare un semplice
    Import-Module. Per testare le funzioni pure senza duplicarne il codice (che andrebbe fuori sincrono col
    tempo) e senza eseguire l'intero script (che all'avvio processa parametri, tocca il filesystem in
    SpingData, ecc.), questo file analizza Sping.ps1 con il parser AST di PowerShell, estrae SOLO il testo
    delle funzioni/assegnazioni che vuole testare e lo esegue in isolamento. Il codice sotto test e' quindi
    sempre quello che finisce davvero nello script pubblicato, non una copia.
#>

BeforeAll {
    $script:SpingPath = Join-Path $PSScriptRoot '..' 'Sping.ps1'
    $script:SpingPath = (Resolve-Path $script:SpingPath).Path

    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:SpingPath, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        throw "Sping.ps1 non si analizza correttamente (errori di parsing): $($parseErrors -join '; ')"
    }

    # Il dot-sourcing resta DIRETTAMENTE nel corpo di BeforeAll (niente funzione wrapper attorno): un
    # dot-source fatto dentro una funzione resta chiuso nello scope locale di quella funzione e sparisce
    # non appena la funzione ritorna - le funzioni estratte non sarebbero piu' visibili dai blocchi It
    # sottostanti. Un semplice foreach non apre un nuovo scope, quindi va bene.
    foreach ($name in @(
        'ConvertTo-SpingUInt32Ip',
        'ConvertFrom-SpingUInt32Ip',
        'Expand-SpingCidr',
        'Expand-SpingTarget',
        'Get-SpingListHosts',
        'Get-SpingListComment'
    )) {
        $funcAst = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
        }, $true)
        if (-not $funcAst) {
            throw "Funzione '$name' non trovata in Sping.ps1 - questo file di test e' disallineato con lo script (rinominata o rimossa?)."
        }
        . ([ScriptBlock]::Create($funcAst.Extent.Text))
    }

    # $script:BuiltInStrings serve solo per il test di parita' chiavi EN/IT piu' sotto: si estrae
    # l'assegnazione completa (non e' una funzione) ed eseguita cosi' com'e'.
    $stringsAssignAst = $ast.Find({
        param($node)
        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
        $node.Left.Extent.Text -eq '$script:BuiltInStrings'
    }, $true)
    if (-not $stringsAssignAst) {
        throw "'`$script:BuiltInStrings' non trovato in Sping.ps1 - questo file di test e' disallineato con lo script."
    }
    . ([ScriptBlock]::Create($stringsAssignAst.Extent.Text))
}

Describe 'ConvertTo-SpingUInt32Ip / ConvertFrom-SpingUInt32Ip' {
    It 'fa un roundtrip esatto per <Ip>' -TestCases @(
        @{ Ip = '0.0.0.0' }
        @{ Ip = '255.255.255.255' }
        @{ Ip = '192.168.1.1' }
        @{ Ip = '10.0.0.5' }
        @{ Ip = '172.16.254.1' }
    ) {
        param($Ip)
        $value = ConvertTo-SpingUInt32Ip -IpString $Ip
        ConvertFrom-SpingUInt32Ip -Value $value | Should -Be $Ip
    }

    It 'ordina gli indirizzi correttamente (10.0.0.1 < 10.0.0.2)' {
        $a = ConvertTo-SpingUInt32Ip -IpString '10.0.0.1'
        $b = ConvertTo-SpingUInt32Ip -IpString '10.0.0.2'
        $b | Should -BeGreaterThan $a
    }
}

Describe 'Expand-SpingCidr' {
    It 'esclude network e broadcast per un /24 (254 host utilizzabili)' {
        $result = Expand-SpingCidr -BaseIp '10.0.0.0' -Prefix 24 -MaxHosts 1024 -Original '10.0.0.0/24'
        $result.Count | Should -Be 254
        $result | Should -Not -Contain '10.0.0.0'
        $result | Should -Not -Contain '10.0.0.255'
        $result[0] | Should -Be '10.0.0.1'
        $result[-1] | Should -Be '10.0.0.254'
    }

    It 'per un /30 restituisce i 2 host utilizzabili (esclusi network/broadcast)' {
        $result = Expand-SpingCidr -BaseIp '10.0.0.0' -Prefix 30 -MaxHosts 1024 -Original '10.0.0.0/30'
        $result | Should -Be @('10.0.0.1', '10.0.0.2')
    }

    It 'per un /31 (RFC 3021) include entrambi gli indirizzi, nessuna esclusione' {
        $result = Expand-SpingCidr -BaseIp '10.0.0.0' -Prefix 31 -MaxHosts 1024 -Original '10.0.0.0/31'
        $result | Should -Be @('10.0.0.0', '10.0.0.1')
    }

    It 'per un /32 restituisce un singolo host, nessuna esclusione' {
        $result = Expand-SpingCidr -BaseIp '10.0.0.5' -Prefix 32 -MaxHosts 1024 -Original '10.0.0.5/32'
        $result | Should -Be @('10.0.0.5')
    }

    It 'lancia un errore se il conteggio supera MaxHosts' {
        { Expand-SpingCidr -BaseIp '10.0.0.0' -Prefix 8 -MaxHosts 10 -Original '10.0.0.0/8' } | Should -Throw
    }

    It 'lancia un errore per un prefisso fuori range' {
        { Expand-SpingCidr -BaseIp '10.0.0.0' -Prefix 33 -MaxHosts 1024 -Original '10.0.0.0/33' } | Should -Throw
    }
}

Describe 'Expand-SpingTarget' {
    It 'espande la notazione CIDR' {
        $result = Expand-SpingTarget -Target '10.0.0.0/30' -MaxHosts 1024
        $result | Should -Be @('10.0.0.1', '10.0.0.2')
    }

    It 'espande la notazione subnet mask in modo identico al CIDR equivalente' {
        $result = Expand-SpingTarget -Target '10.0.0.0/255.255.255.252' -MaxHosts 1024
        $result | Should -Be @('10.0.0.1', '10.0.0.2')
    }

    It 'rifiuta una subnet mask con bit non contigui' {
        { Expand-SpingTarget -Target '10.0.0.0/255.255.0.255' -MaxHosts 1024 } | Should -Throw
    }

    It 'espande un range con IP completi' {
        $result = Expand-SpingTarget -Target '10.0.0.1-10.0.0.3' -MaxHosts 1024
        $result | Should -Be @('10.0.0.1', '10.0.0.2', '10.0.0.3')
    }

    It 'espande la scorciatoia di range (solo ultimo ottetto)' {
        $result = Expand-SpingTarget -Target '10.0.0.1-3' -MaxHosts 1024
        $result | Should -Be @('10.0.0.1', '10.0.0.2', '10.0.0.3')
    }

    It 'rifiuta una scorciatoia di range con ultimo numero oltre 255' {
        { Expand-SpingTarget -Target '10.0.0.1-300' -MaxHosts 1024 } | Should -Throw
    }

    It 'rifiuta un range dove la fine precede l''inizio' {
        { Expand-SpingTarget -Target '10.0.0.10-10.0.0.1' -MaxHosts 1024 } | Should -Throw
    }

    It 'restituisce un host singolo invariato (non e'' un range/CIDR/mask)' {
        $result = Expand-SpingTarget -Target 'web-server-01' -MaxHosts 1024
        $result | Should -Be @('web-server-01')
    }

    It 'restituisce un IP singolo invariato' {
        $result = Expand-SpingTarget -Target '192.168.1.1' -MaxHosts 1024
        $result | Should -Be @('192.168.1.1')
    }
}

Describe 'Get-SpingListHosts' {
    It 'restituisce un array vuoto per $null' {
        $result = Get-SpingListHosts -ListValue $null
        @($result).Count | Should -Be 0
    }

    It 'legge il formato legacy (array semplice di host)' {
        $legacy = @('10.0.0.1', '10.0.0.2')
        $result = Get-SpingListHosts -ListValue $legacy
        $result | Should -Be @('10.0.0.1', '10.0.0.2')
    }

    It 'legge il formato nuovo (oggetto con proprieta'' Hosts)' {
        $newFormat = [pscustomobject]@{ Hosts = @('10.0.0.1', '10.0.0.2'); Comment = 'test' }
        $result = Get-SpingListHosts -ListValue $newFormat
        $result | Should -Be @('10.0.0.1', '10.0.0.2')
    }
}

Describe 'Get-SpingListComment' {
    It 'restituisce stringa vuota per $null' {
        Get-SpingListComment -ListValue $null | Should -Be ''
    }

    It 'restituisce stringa vuota se l''oggetto non ha la proprieta'' Comment (formato legacy)' {
        $legacy = @('10.0.0.1')
        Get-SpingListComment -ListValue $legacy | Should -Be ''
    }

    It 'restituisce il commento quando presente' {
        $withComment = [pscustomobject]@{ Hosts = @('10.0.0.1'); Comment = 'Router sede Nord' }
        Get-SpingListComment -ListValue $withComment | Should -Be 'Router sede Nord'
    }
}

Describe 'Coerenza delle stringhe di lingua (EN/IT)' {
    It 'le lingue integrate en e it esistono' {
        $script:BuiltInStrings.ContainsKey('en') | Should -Be $true
        $script:BuiltInStrings.ContainsKey('it') | Should -Be $true
    }

    It 'ogni chiave presente in EN esiste anche in IT, e viceversa' {
        $enKeys = @($script:BuiltInStrings['en'].Keys)
        $itKeys = @($script:BuiltInStrings['it'].Keys)
        $missingInIt = @($enKeys | Where-Object { $itKeys -notcontains $_ })
        $missingInEn = @($itKeys | Where-Object { $enKeys -notcontains $_ })

        # Pester valuta -Because anche su un test che passa: tenerlo comunque e' utile per capire subito
        # quali chiavi mancano se in futuro il test fallisce.
        $missingInIt.Count | Should -Be 0 -Because "chiavi presenti in EN ma mancanti in IT: $($missingInIt -join ', ')"
        $missingInEn.Count | Should -Be 0 -Because "chiavi presenti in IT ma mancanti in EN: $($missingInEn -join ', ')"
    }

    It 'nessuna stringa integrata e'' vuota' {
        foreach ($lang in $script:BuiltInStrings.Keys) {
            foreach ($key in $script:BuiltInStrings[$lang].Keys) {
                $script:BuiltInStrings[$lang][$key] | Should -Not -BeNullOrEmpty -Because "chiave '$key' vuota nella lingua '$lang'"
            }
        }
    }
}
