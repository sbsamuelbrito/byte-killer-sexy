<#
.SYNOPSIS
    BYTE KILLER SEXY - instalador completo para Windows 10/11 de um ambiente de
    desenvolvimento e IA, com interface ASCII animada no terminal.

.DESCRIPTION
    Instala, via winget e instaladores oficiais, os aplicativos definidos em apps.json:
    OpenCode (Desktop e CLI), Claude (Desktop e Claude Code), Git, GitHub Desktop/CLI,
    VS Code, Node.js, Termius, Docker Desktop, Python, WinRAR, WSL 2, winget,
    Google Antigravity, llama.cpp e T3 Code.

    O script e idempotente (nao reinstala o que ja existe), grava logs, gera um
    relatorio JSON, tenta fallbacks quando um ID do winget falha e continua a
    instalacao mesmo se um aplicativo falhar.

.PARAMETER Only
    Instala apenas os apps indicados (chave, nome, alias ou ID). Ex.: -Only git,nodejs

.PARAMETER Skip
    Pula os apps indicados. Ex.: -Skip docker,wsl

.PARAMETER Interactive
    Exibe um menu para escolher os aplicativos.

.PARAMETER List
    Lista o catalogo e sai, sem instalar nada.

.PARAMETER DryRun
    Simula a instalacao: mostra o que seria feito e o status atual.

.PARAMETER Force
    Reinstala mesmo que o aplicativo ja esteja presente.

.PARAMETER Upgrade
    Atualiza os apps ja instalados em vez de apenas ignora-los.

.PARAMETER NoElevate
    Nao solicita elevacao (alguns apps podem falhar).

.PARAMETER NoRestartPrompt
    Nao pergunta sobre reinicializacao ao final.

.PARAMETER NoAnimation
    Desativa a arte e as animacoes ASCII (modo texto simples).
    Tambem pode ser controlado pela variavel de ambiente BKS_ANIMATION=off|on.

.PARAMETER Restart
    Reinicia o computador automaticamente ao final, se necessario.

.PARAMETER SkipWslDistro
    Instala o WSL 2 sem baixar a distro Ubuntu.

.PARAMETER WslDistro
    Nome da distro WSL. Padrao: Ubuntu.

.PARAMETER LogDir
    Pasta de logs. Padrao: <pasta do script>\logs

.PARAMETER AppsFile
    Caminho alternativo para o apps.json.

.PARAMETER GitName
    Configura git config --global user.name, se informado.

.PARAMETER GitEmail
    Configura git config --global user.email, se informado.

.EXAMPLE
    .\Install-All.ps1

.EXAMPLE
    .\Install-All.ps1 -Interactive

.EXAMPLE
    .\Install-All.ps1 -Only git,nodejs,vscode -Upgrade

.EXAMPLE
    .\Install-All.ps1 -DryRun

.NOTES
    Execute como administrador. O script baixa instaladores oficiais e usa winget.
    Revise o codigo antes de executar em producao.
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string[]]$Only,
    [string[]]$Skip,
    [switch]$Interactive,
    [switch]$List,
    [switch]$DryRun,
    [switch]$Force,
    [switch]$Upgrade,
    [switch]$NoElevate,
    [switch]$NoRestartPrompt,
    [switch]$NoAnimation,
    [switch]$Restart,
    [switch]$SkipWslDistro,
    [string]$WslDistro = 'Ubuntu',
    [string]$LogDir,
    [string]$AppsFile,
    [string]$GitName,
    [string]$GitEmail,
    [switch]$Elevated
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:ScriptRoot = $PSScriptRoot
if (-not $script:ScriptRoot) { $script:ScriptRoot = (Get-Location).Path }
$script:StartTime = Get-Date
$script:LogDir = $LogDir
$script:LogFile = $null
$script:TranscriptFile = $null
$script:ReportFile = $null
$script:SummaryFile = $null
$script:TranscriptStarted = $false
$script:IsAdmin = $false
$script:NeedsReboot = $false
$script:NeedsSignOut = $false
$script:ExitCode = 0

# Tema e animacao ----------------------------------------------------------
$script:Animation = $true
if ($NoAnimation) { $script:Animation = $false }
switch ($env:BKS_ANIMATION) {
    'off' { $script:Animation = $false }
    'on' { $script:Animation = $true }
}
if (-not [Environment]::UserInteractive) { $script:Animation = $false }
if ($env:BKS_ANIMATION -ne 'on') {
    try { if ([Console]::IsOutputRedirected) { $script:Animation = $false } } catch { }
}
try { $Host.UI.RawUI.WindowTitle = 'BYTE KILLER SEXY // instalador' } catch { }

# ---------------------------------------------------------------------------
# Logging e utilitarios de console
# ---------------------------------------------------------------------------

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERROR', 'STEP', 'DETAIL')][string]$Level = 'INFO'
    )
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$timestamp] [$Level] $Message"
    if ($script:LogFile) {
        try { Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 } catch { }
    }
    $color = switch ($Level) {
        'OK' { 'Green' }
        'WARN' { 'Yellow' }
        'ERROR' { 'Red' }
        'STEP' { 'Cyan' }
        'DETAIL' { 'DarkGray' }
        default { 'Gray' }
    }
    Write-Host $line -ForegroundColor $color
}

function Write-Section {
    param([Parameter(Mandatory = $true)][string]$Text)
    $label = ' ' + $Text.ToUpperInvariant() + ' '
    $dashes = 69 - $label.Length
    if ($dashes -lt 0) { $dashes = 0 }
    Write-Host ''
    Write-Host ('  +-[' + $label + ']' + ('-' * $dashes) + '+') -ForegroundColor DarkRed
    if ($script:LogFile) {
        try { Add-Content -LiteralPath $script:LogFile -Value "`r`n=== $Text ===" -Encoding UTF8 } catch { }
    }
}

# ---------------------------------------------------------------------------
# Arte ASCII e tema carregados de theme.ps1 (dot-sourced no Main)

function New-BigWord {
    param([string]$Word)
    $rows = @('', '', '')
    foreach ($ch in $Word.ToUpperInvariant().ToCharArray()) {
        $glyph = $script:BigFont[[string]$ch]
        if (-not $glyph) { continue }
        $width = 0
        foreach ($row in $glyph) {
            if ($row.Length -gt $width) { $width = $row.Length }
        }
        for ($i = 0; $i -lt 3; $i++) {
            $rows[$i] += $glyph[$i].TrimEnd().PadRight($width) + ' '
        }
    }
    return $rows
}

function Get-BksLogo {
    $byte = New-BigWord 'BYTE'
    $killer = New-BigWord 'KILLER'
    $width = $byte[0].Length
    $lines = @()
    for ($i = 0; $i -lt 3; $i++) {
        $lines += ('  ' + $byte[$i].PadRight($width) + '  ' + $killer[$i].TrimEnd())
    }
    return $lines
}

function Test-SkipAnimation {
    try {
        if ([Console]::KeyAvailable) {
            [void][Console]::ReadKey($true)
            return $true
        }
    } catch { }
    return $false
}

function Show-CheckeredRule {
    param([int]$Width = 73, [switch]$NoBlank)
    $even = ''
    $odd = ''
    for ($i = 0; $i -lt $Width; $i++) {
        if ($i % 2 -eq 0) {
            $even += '#'
            $odd += ' '
        } else {
            $even += ' '
            $odd += '#'
        }
    }
    Write-Host ('  ' + $even) -ForegroundColor DarkGray
    Write-Host ('  ' + $odd) -ForegroundColor DarkRed
    if (-not $NoBlank) { Write-Host '' }
}

function Show-Splash {
    if (-not $script:Animation) { return }
    
    $art = $script:SplashArt

    
    $skip = $false
    Write-Host ''
    
    # Renderizar arte linha por linha com cores
    $lineIdx = 0
    foreach ($line in $art) {
        $color = 'Gray'
        if ($line -match '[01]') { $color = 'White' }
        
        Write-Host $line -ForegroundColor $color
        Start-Sleep -Milliseconds 8
        if (Test-SkipAnimation) { $skip = $true; break }
        $lineIdx++
    }
    
    if (-not $skip) {
        # Efeito target sweep
        Write-Host ''
        $barWidth = 72
        for ($sweep = 0; $sweep -lt 2; $sweep++) {
            for ($pos = 0; $pos -lt $barWidth; $pos += 3) {
                $remaining = [math]::Max(0, $barWidth - $pos - 8)
                $bar = (' ' * $pos) + '[======>' + (' ' * $remaining)
                Write-Host ("`r  " + $bar) -NoNewline -ForegroundColor Red
                Start-Sleep -Milliseconds 15
                if (Test-SkipAnimation) { $skip = $true; break }
            }
            if ($skip) { break }
            for ($pos = $barWidth; $pos -ge 0; $pos -= 3) {
                $remaining = [math]::Max(0, $barWidth - $pos - 8)
                $bar = (' ' * $pos) + '<======]' + (' ' * $remaining)
                Write-Host ("`r  " + $bar) -NoNewline -ForegroundColor Red
                Start-Sleep -Milliseconds 15
                if (Test-SkipAnimation) { $skip = $true; break }
            }
            if ($skip) { break }
        }
        Write-Host ("`r  " + (' ' * 72)) -NoNewline
        Write-Host ''
    }
    
    if (-not $skip) {
        $messages = @(
            '  [ SISTEMA BYTE KILLER SEXY ]',
            '  // dev + ai installer // winget + fallbacks //',
            '  >> rastreando alvos...',
            '  >> travando sistemas...',
            '  >> ALVOS ADQUIRIDOS.'
        )
        foreach ($msg in $messages) {
            $color = 'White'
            if ($msg -match 'ALVOS') { $color = 'Green' }
            elseif ($msg -match '\[') { $color = 'Red' }
            foreach ($ch in $msg.ToCharArray()) {
                Write-Host $ch -NoNewline -ForegroundColor $color
                Start-Sleep -Milliseconds 6
                if (Test-SkipAnimation) { $skip = $true; break }
            }
            Write-Host ''
            if ($skip) { break }
        }
    }
    
    Write-Host ''
}

function Show-Banner {
    Write-Host ''
    Show-CheckeredRule -Width 73 -NoBlank
    Write-Host ''
    $logoLines = Get-BksLogo
    $colors = @('White', 'Gray', 'White')
    for ($i = 0; $i -lt $logoLines.Count; $i++) {
        Write-Host $logoLines[$i] -ForegroundColor $colors[$i % $colors.Count]
    }
    Write-Host ''
    Write-Host '  [=]=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|[=]' -ForegroundColor DarkRed
    Write-Host '  [#] BYTE KILLER SEXY  //  windows dev + ai installer  //  v2.0' -ForegroundColor Red
    Write-Host '  [=]=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|=|[=]' -ForegroundColor DarkRed
    Write-Host ''
}

function Show-AppHeader {
    param($App, [int]$Index, [int]$Total)
    $width = 70
    $pct = 0
    if ($Total -gt 0) { $pct = [int]((($Index - 1) * 100) / $Total) }
    $title = ('[{0:00}/{1:00}] {2}' -f $Index, $Total, $App.name.ToUpperInvariant())
    if ($title.Length -gt ($width - 2)) { $title = $title.Substring(0, $width - 5) + '...' }
    $target = 'alvo: ' + (Get-MethodLabel $App)
    if ($target.Length -gt ($width - 2)) { $target = $target.Substring(0, $width - 5) + '...' }
    $borderTop = '  +' + ('=' * $width) + '+'
    $borderBot = '  +' + ('-' * $width) + '+'
    Write-Host ''
    Write-Host $borderTop -ForegroundColor Red
    Write-Host ('  | ' + $title.PadRight($width - 1) + '|') -ForegroundColor White
    Write-Host ('  | ' + $target.PadRight($width - 1) + '|') -ForegroundColor DarkGray
    $barWidth = $width - 10
    $fill = [int]($barWidth * $pct / 100)
    if ($script:Animation) {
        for ($pos = 0; $pos -lt $barWidth; $pos += 2) {
            $chars = for ($i = 0; $i -lt $barWidth; $i++) {
                if ($i -lt $fill) { '#' }
                elseif ($i -eq $pos) { '>' }
                elseif ($i -eq ($pos + 1) -and $pos -lt ($barWidth - 1)) { '=' }
                else { '.' }
            }
            $bar = -join $chars
            $content = (' [' + $bar + '] ' + ('{0,3}%' -f $pct)).PadRight($width)
            Write-Host ("`r  |" + $content + '|') -NoNewline -ForegroundColor Red
            Start-Sleep -Milliseconds 10
        }
        Write-Host ''
    } else {
        $bar = ('#' * $fill).PadRight($barWidth, '.')
        $content = (' [' + $bar + '] ' + ('{0,3}%' -f $pct)).PadRight($width)
        Write-Host ('  |' + $content + '|') -ForegroundColor Red
    }
    Write-Host $borderBot -ForegroundColor DarkRed
}

function Show-ResultBadge {
    param([string]$Status, [string]$Duration)
    switch ($Status) {
        'OK' { Write-Host ("  [>>] OK       alvo instalado em $Duration") -ForegroundColor Green }
        'IGNORADO' { Write-Host ("  [--] SKIP     ja estava na maquina ($Duration)") -ForegroundColor DarkGray }
        'SIMULADO' { Write-Host ("  [..] DRYRUN   simulacao concluida ($Duration)") -ForegroundColor Cyan }
        'FALHOU' { Write-Host ("  [!!] FALHOU   veja o log ($Duration)") -ForegroundColor Red }
        default { Write-Host ("  [??] $Status ($Duration)") -ForegroundColor Yellow }
    }
}

function Format-Duration {
    param([TimeSpan]$Span)
    if ($Span.TotalMinutes -ge 1) {
        return ('{0}m {1}s' -f [int][math]::Floor($Span.TotalMinutes), $Span.Seconds)
    }
    return ('{0}s' -f [int][math]::Round($Span.TotalSeconds))
}

function Test-IsAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-CommandPath {
    param([Parameter(Mandatory = $true)][string]$Name)
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

function Expand-EnvPath {
    param([string]$Path)
    if (-not $Path) { return $Path }
    return [Environment]::ExpandEnvironmentVariables($Path)
}

function Test-Internet {
    $urls = @(
        'https://www.msftconnecttest.com/connecttest.txt',
        'https://cdn.winget.microsoft.com/cache'
    )
    foreach ($url in $urls) {
        try {
            $response = Invoke-WebRequest -Uri $url -UseBasicParsing -Method Head -TimeoutSec 8 -ErrorAction Stop
            if ($response.StatusCode -lt 500) { return $true }
        } catch { }
    }
    return $false
}

function Get-FreeSpaceGB {
    try {
        $disk = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $env:SystemDrive) -ErrorAction Stop
        if ($disk) { return [math]::Round(($disk.FreeSpace / 1GB), 1) }
    } catch { }
    return $null
}

function Test-Virtualization {
    try {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($null -eq $cpu.VirtualizationFirmwareEnabled) { return $null }
        return [bool]$cpu.VirtualizationFirmwareEnabled
    } catch {
        return $null
    }
}

function Test-PendingReboot {
    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootInProgress',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    )
    foreach ($key in $keys) {
        if (Test-Path -LiteralPath $key) { return $true }
    }
    try {
        $pending = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'PendingFileRenameOperations' -ErrorAction Stop).PendingFileRenameOperations
        if ($pending) { return $true }
    } catch { }
    return $false
}

function Invoke-External {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [switch]$Echo
    )
    $result = [pscustomobject]@{
        ExitCode = -1
        Output   = ''
        Error    = $null
    }
    $lines = New-Object System.Collections.Generic.List[string]
    $code = -1
    try {
        & $FilePath @ArgumentList 2>&1 | ForEach-Object {
            $text = [string]$_
            $escape = [char]27
            $text = $text -replace ([regex]::Escape([string]$escape) + '\[[0-9;?]*[a-zA-Z]'), ''
            foreach ($segment in ($text -split "`r")) {
                $clean = $segment.TrimEnd()
                if ($clean.Trim().Length -eq 0) { continue }
                $lines.Add($clean)
                if ($Echo) { Write-Host ('      ' + $clean) -ForegroundColor DarkGray }
                if ($script:LogFile) {
                    try {
                        Add-Content -LiteralPath $script:LogFile -Value ('[{0}] [OUT] {1}' -f (Get-Date -Format 'HH:mm:ss'), $clean) -Encoding UTF8
                    } catch { }
                }
            }
        }
        if ($null -ne $LASTEXITCODE) { $code = [int]$LASTEXITCODE }
    } catch {
        $result.Error = $_.Exception.Message
        if ($Echo) { Write-Host ('      ' + $result.Error) -ForegroundColor Red }
    }
    $result.ExitCode = $code
    $result.Output = ($lines -join [Environment]::NewLine)
    return $result
}

function Refresh-EnvironmentPath {
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($scope in @('Machine', 'User')) {
        $value = [Environment]::GetEnvironmentVariable('Path', $scope)
        if ($value) {
            foreach ($item in ($value -split ';')) {
                if ($item.Trim()) { $parts.Add($item.Trim()) }
            }
        }
    }
    $extra = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
        (Join-Path $env:APPDATA 'npm'),
        (Join-Path $env:LOCALAPPDATA 'Programs\OpenCode\bin'),
        (Join-Path $env:USERPROFILE '.local\bin'),
        (Join-Path $env:USERPROFILE '.opencode\bin'),
        (Join-Path $env:USERPROFILE '.bun\bin'),
        'C:\Program Files\Microsoft VS Code\bin',
        'C:\Program Files\Git\cmd',
        'C:\Program Files\nodejs',
        'C:\Program Files\Docker\Docker\resources\bin',
        'C:\Program Files\WinRAR'
    )
    foreach ($dir in $extra) {
        if ($dir -and (Test-Path -LiteralPath $dir)) { $parts.Add($dir) }
    }
    $pythonRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Python'),
        'C:\Program Files'
    )
    foreach ($root in $pythonRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        Get-ChildItem -LiteralPath $root -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue | ForEach-Object {
            $parts.Add($_.FullName)
            $scripts = Join-Path $_.FullName 'Scripts'
            if (Test-Path -LiteralPath $scripts) { $parts.Add($scripts) }
        }
    }
    $seen = @{}
    $final = New-Object System.Collections.Generic.List[string]
    foreach ($part in $parts) {
        $trimmed = $part.Trim()
        if (-not $trimmed) { continue }
        if (-not $seen.ContainsKey($trimmed)) {
            $seen[$trimmed] = $true
            $final.Add($trimmed)
        }
    }
    $env:Path = ($final -join ';')
}

function Add-UserPath {
    param([Parameter(Mandatory = $true)][string]$Directory)
    if (-not $Directory) { return }
    if (-not (Test-Path -LiteralPath $Directory)) { return }
    try {
        $current = [Environment]::GetEnvironmentVariable('Path', 'User')
        $items = @()
        if ($current) { $items = @($current -split ';' | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() }) }
        if ($items -notcontains $Directory) {
            $items += $Directory
            [Environment]::SetEnvironmentVariable('Path', ($items -join ';'), 'User')
            Write-Log "PATH do usuario atualizado: $Directory" INFO
        }
    } catch {
        Write-Log "Nao foi possivel atualizar o PATH do usuario: $($_.Exception.Message)" WARN
    }
}

# ---------------------------------------------------------------------------
# Catalogo e selecao
# ---------------------------------------------------------------------------

function Load-Apps {
    param([string]$Path)
    if (-not $Path) { $Path = Join-Path $script:ScriptRoot 'apps.json' }
    if (-not (Test-Path -LiteralPath $Path)) { throw "Catalogo nao encontrado: $Path" }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $json = $raw | ConvertFrom-Json
    if (-not $json.apps) { throw "apps.json invalido: propriedade 'apps' ausente." }
    $apps = New-Object System.Collections.Generic.List[object]
    foreach ($item in $json.apps) {
        if (-not $item.key -or -not $item.name) { throw 'App sem key/name no apps.json.' }
        $ids = @()
        if ($null -ne $item.ids) { $ids = @($item.ids | Where-Object { $_ }) }
        $aliases = @()
        if ($null -ne $item.aliases) { $aliases = @($item.aliases | Where-Object { $_ }) }
        $requires = @()
        if ($null -ne $item.requires) { $requires = @($item.requires | Where-Object { $_ }) }
        $wingetArgs = @()
        if ($null -ne $item.wingetArgs) { $wingetArgs = @($item.wingetArgs | Where-Object { $_ }) }
        $altPackages = @()
        if ($null -ne $item.altPackages) { $altPackages = @($item.altPackages | Where-Object { $_ }) }
        $installByDefault = $true
        if ($null -ne $item.installByDefault) { $installByDefault = [bool]$item.installByDefault }
        $app = [pscustomobject]@{
            key             = [string]$item.key
            name            = [string]$item.name
            category        = [string]$item.category
            method          = [string]$item.method
            ids             = $ids
            package         = [string]$item.package
            altPackages     = $altPackages
            aliases         = $aliases
            verify          = $item.verify
            installByDefault = $installByDefault
            optional        = [bool]$item.optional
            requires        = $requires
            wingetArgs      = $wingetArgs
            notes           = [string]$item.notes
        }
        $apps.Add($app)
    }
    return $apps.ToArray()
}

function Get-MethodLabel {
    param($App)
    switch ($App.method) {
        'winget' {
            if ($App.ids.Count -gt 0) { return ('winget: ' + ($App.ids -join ' / ')) }
            return 'winget'
        }
        'opencode-cli' { return ('npm ' + $App.package + ' -> winget -> zip') }
        'claude-code' { return ('winget -> nativo -> npm ' + ($App.altPackages -join ' / ')) }
        'wsl' { return ('WSL 2 + ' + $WslDistro) }
        'npm' { return ('npm: ' + $App.package) }
        default { return $App.method }
    }
}

function Show-AppList {
    $apps = Load-Apps -Path $AppsFile
    Write-Host ''
    Write-Host '  BYTE KILLER SEXY  //  catalogo de alvos' -ForegroundColor Red
    Write-Host ('  ' + ('-' * 108)) -ForegroundColor DarkRed
    Write-Host ('  {0,-22} {1,-36} {2}' -f 'CHAVE', 'NOME', 'METODO / ID') -ForegroundColor DarkGray
    Write-Host ('  ' + ('-' * 108)) -ForegroundColor DarkGray
    foreach ($app in $apps) {
        $flag = 'opcional'
        $color = 'DarkGray'
        if ($app.installByDefault) {
            $flag = 'padrao'
            $color = 'White'
        }
        Write-Host ('  {0,-22} ' -f $app.key) -NoNewline -ForegroundColor DarkRed
        Write-Host ('{0,-36} ' -f $app.name) -NoNewline -ForegroundColor $color
        Write-Host ('{0} [{1}]' -f (Get-MethodLabel $app), $flag) -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  Exemplos: -Only git,nodejs  |  -Skip docker,wsl  |  -Interactive' -ForegroundColor DarkGray
}

function Expand-Tokens {
    param([string[]]$Values)
    if ($null -eq $Values) { return @() }
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($value in @($Values)) {
        foreach ($part in ($value -split '[,; ]+')) {
            if ($part.Trim()) { $out.Add($part.Trim()) }
        }
    }
    return $out.ToArray()
}

function Test-AppMatches {
    param($App, [string[]]$Tokens)
    foreach ($rawToken in @($Tokens)) {
        $token = $rawToken.Trim().ToLowerInvariant()
        if (-not $token) { continue }
        if ($App.key.ToLowerInvariant() -eq $token) { return $true }
        if ($App.name.ToLowerInvariant() -eq $token) { return $true }
        if ($App.category -and $App.category.ToLowerInvariant() -eq $token) { return $true }
        foreach ($alias in @($App.aliases)) {
            if ($alias.ToLowerInvariant() -eq $token) { return $true }
        }
        foreach ($id in @($App.ids)) {
            if ($id.ToLowerInvariant() -eq $token) { return $true }
        }
        if ($token.Contains('*')) {
            if ($App.key -like $token -or $App.name -like $token) { return $true }
        }
    }
    return $false
}

function Select-AppsInteractive {
    param($Apps)
    Write-Section 'SELECIONE OS ALVOS'
    Write-Host '  [*] = marcado por padrao   [ ] = fora da instalacao padrao' -ForegroundColor DarkGray
    Write-Host ''
    for ($i = 0; $i -lt $Apps.Count; $i++) {
        $app = $Apps[$i]
        $mark = '[ ]'
        if ($app.installByDefault) { $mark = '[*]' }
        $installed = ''
        if ($app.verify -and $app.verify.type -eq 'command' -and $app.verify.command) {
            if (Get-CommandPath $app.verify.command) { $installed = '  (ja instalado)' }
        }
        $suffix = ''
        if ($app.optional) { $suffix = '  (opcional)' }
        Write-Host ('  {0,2}. ' -f ($i + 1)) -NoNewline -ForegroundColor DarkRed
        Write-Host ('{0} ' -f $mark) -NoNewline -ForegroundColor Red
        Write-Host ('{0,-34}' -f $app.name) -NoNewline -ForegroundColor White
        Write-Host ('{0,-16}' -f $app.category) -NoNewline -ForegroundColor DarkGray
        Write-Host ($suffix + $installed) -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host "  Enter = padrao | 'all' = todos | numeros separados por virgula (ex.: 1,3,5)" -ForegroundColor DarkGray
    while ($true) {
        $answer = Read-Host 'Selecao'
        if ([string]::IsNullOrWhiteSpace($answer)) {
            return @($Apps | Where-Object { $_.installByDefault })
        }
        if ($answer.Trim() -match '^(all|todos|\*)$') { return @($Apps) }
        $indices = New-Object System.Collections.Generic.List[int]
        $valid = $true
        foreach ($part in ($answer -split '[,; ]+')) {
            if (-not $part.Trim()) { continue }
            $number = 0
            if ([int]::TryParse($part.Trim(), [ref]$number) -and $number -ge 1 -and $number -le $Apps.Count) {
                if (-not $indices.Contains($number - 1)) { $indices.Add($number - 1) }
            } else {
                $valid = $false
                break
            }
        }
        if ($valid -and $indices.Count -gt 0) {
            $picked = New-Object System.Collections.Generic.List[object]
            foreach ($index in $indices) { $picked.Add($Apps[$index]) }
            return $picked.ToArray()
        }
        Write-Host 'Selecao invalida. Tente novamente.' -ForegroundColor Yellow
    }
}

function Resolve-Selection {
    param($Apps)
    if ($Interactive) { return @(Select-AppsInteractive -Apps $Apps) }
    $selected = New-Object System.Collections.Generic.List[object]
    $onlyTokens = @(Expand-Tokens -Values $Only)
    $skipTokens = @(Expand-Tokens -Values $Skip)
    if ($onlyTokens.Count -gt 0) {
        foreach ($app in $Apps) {
            if (Test-AppMatches -App $app -Tokens $onlyTokens) { $selected.Add($app) }
        }
        foreach ($token in $onlyTokens) {
            $found = $false
            foreach ($app in $Apps) {
                if (Test-AppMatches -App $app -Tokens @($token)) { $found = $true; break }
            }
            if (-not $found) { Write-Log "Nenhum app corresponde a '$token'." WARN }
        }
    } else {
        foreach ($app in $Apps) {
            if ($app.installByDefault) { $selected.Add($app) }
        }
    }
    if ($skipTokens.Count -gt 0) {
        $filtered = New-Object System.Collections.Generic.List[object]
        foreach ($app in $selected) {
            if (-not (Test-AppMatches -App $app -Tokens $skipTokens)) { $filtered.Add($app) }
        }
        $selected = $filtered
    }
    return $selected.ToArray()
}

function Add-Dependencies {
    param($Selected, $Apps)
    $keys = @{}
    foreach ($app in $Selected) { $keys[$app.key.ToLowerInvariant()] = $true }
    $final = New-Object System.Collections.Generic.List[object]
    foreach ($app in $Selected) { $final.Add($app) }
    foreach ($app in $Selected) {
        foreach ($dependency in @($app.requires)) {
            $depKey = $dependency.ToLowerInvariant()
            if ($keys.ContainsKey($depKey)) { continue }
            $depApp = $Apps | Where-Object { $_.key.ToLowerInvariant() -eq $depKey } | Select-Object -First 1
            if ($depApp) {
                $final.Add($depApp)
                $keys[$depKey] = $true
                Write-Log "Dependencia adicionada: $($depApp.name)" INFO
            }
        }
    }
    $order = @{}
    for ($i = 0; $i -lt $Apps.Count; $i++) { $order[$Apps[$i].key.ToLowerInvariant()] = $i }
    return @($final.ToArray() | Sort-Object { $order[$_.key.ToLowerInvariant()] })
}

# ---------------------------------------------------------------------------
# Deteccao de estado e versao
# ---------------------------------------------------------------------------

function Get-WingetInstalledVersion {
    param([string]$Id)
    if (-not (Get-CommandPath 'winget')) { return $null }
    $result = Invoke-External -FilePath 'winget' -ArgumentList @(
        'list', '--id', $Id, '--exact', '--accept-source-agreements', '--disable-interactivity'
    )
    if ($result.ExitCode -ne 0) { return $null }
    foreach ($line in ($result.Output -split "`r?`n")) {
        if (-not $line.Trim()) { continue }
        $tokens = @($line.Trim() -split '\s{2,}')
        for ($i = 0; $i -lt $tokens.Count; $i++) {
            if ($tokens[$i].Trim() -ieq $Id) {
                if ($i + 1 -lt $tokens.Count) { return $tokens[$i + 1].Trim() }
                return 'instalado'
            }
        }
    }
    return $null
}

function Get-AppState {
    param($App)
    $state = [pscustomobject]@{ Installed = $false; Version = ''; Source = '' }
    if ($App.key -ieq 'wsl') {
        $version = Invoke-External -FilePath 'wsl' -ArgumentList @('--version')
        if ($version.ExitCode -ne 0) { return $state }
        $state.Installed = $true
        $state.Source = 'wsl'
        if ($version.Output) {
            $first = @(($version.Output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 1)
            if ($first.Count -gt 0) {
                $line = ($first[0] -replace "`0", '').Trim()
                if ($line -match '(\d+\.\d+\.\d+(?:\.\d+)?)') {
                    $state.Version = $Matches[1]
                } else {
                    $state.Version = $line
                }
            }
        }
        if (-not $SkipWslDistro) {
            $list = Invoke-External -FilePath 'wsl' -ArgumentList @('-l', '-q')
            if ($list.ExitCode -eq 0) {
                $names = @(($list.Output -split "`r?`n") | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
                if ($names -notcontains $WslDistro) {
                    $state.Installed = $false
                    $state.Source = 'wsl-sem-distro'
                }
            }
        }
        return $state
    }
    if ($App.verify -and $App.verify.type -eq 'command' -and $App.verify.command) {
        if (Get-CommandPath $App.verify.command) {
            $state.Installed = $true
            $state.Source = 'command'
        }
    } elseif ($App.verify -and $App.verify.type -eq 'path' -and $App.verify.path) {
        $path = Expand-EnvPath $App.verify.path
        if (Test-Path -LiteralPath $path) {
            $state.Installed = $true
            $state.Source = 'path'
        }
    }
    foreach ($id in @($App.ids)) {
        if ($state.Installed) { break }
        $version = Get-WingetInstalledVersion -Id $id
        if ($version) {
            $state.Installed = $true
            $state.Version = $version
            $state.Source = "winget:$id"
        }
    }
    return $state
}

function Get-AppVersion {
    param($App, $State)
    if ($State -and $State.Version) { return $State.Version }
    if ($App.verify -and $App.verify.type -eq 'path' -and $App.verify.path) {
        $path = Expand-EnvPath $App.verify.path
        if (Test-Path -LiteralPath $path) {
            try { return (Get-Item -LiteralPath $path).VersionInfo.ProductVersion } catch { }
        }
        return ''
    }
    if ($App.verify -and $App.verify.type -eq 'command' -and $App.verify.command) {
        $verifyArgs = @()
        if ($App.verify.args) { $verifyArgs = @($App.verify.args) }
        $result = Invoke-External -FilePath $App.verify.command -ArgumentList $verifyArgs
        if ($result.Output) {
            $first = @(($result.Output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 1)
            if ($first.Count -gt 0) { return $first[0].Trim() }
        }
    }
    if ($State) { return $State.Version }
    return ''
}

# ---------------------------------------------------------------------------
# Metodos de instalacao
# ---------------------------------------------------------------------------

function Get-WingetErrorHint {
    param([int]$Code)
    switch ($Code) {
        0 { return 'sucesso' }
        3010 { return 'sucesso (reinicializacao necessaria)' }
        -1978335189 { return 'nenhuma atualizacao aplicavel' }
        -1978335212 { return 'pacote nao encontrado na fonte' }
        -1978335135 { return 'instalacao cancelada' }
        default { return ('codigo {0} (0x{0:X8})' -f $Code) }
    }
}

function Install-ViaWinget {
    param($App, [string]$Id)
    $arguments = @(
        'install', '--id', $Id, '--exact', '--source', 'winget',
        '--accept-package-agreements', '--accept-source-agreements',
        '--disable-interactivity', '--silent'
    )
    if ($Force) { $arguments += '--force' }
    if ($App.wingetArgs.Count -gt 0) { $arguments += @($App.wingetArgs) }
    Write-Log ('Executando: winget ' + ($arguments -join ' ')) DETAIL
    return Invoke-External -FilePath 'winget' -ArgumentList $arguments -Echo
}

function Upgrade-App {
    param($App)
    foreach ($id in @($App.ids)) {
        $arguments = @(
            'upgrade', '--id', $id, '--exact', '--source', 'winget',
            '--accept-package-agreements', '--accept-source-agreements',
            '--disable-interactivity', '--silent'
        )
        $result = Invoke-External -FilePath 'winget' -ArgumentList $arguments -Echo
        if ($result.ExitCode -eq 0) {
            return [pscustomobject]@{ Success = $true; Message = "Atualizado via winget ($id)" }
        }
    }
    return [pscustomobject]@{ Success = $false; Message = 'Sem atualizacao disponivel' }
}

function Get-NpmPath {
    $command = Get-Command 'npm.cmd' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    $node = Get-CommandPath 'node'
    if ($node) {
        $candidate = Join-Path (Split-Path -Parent $node) 'npm.cmd'
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    foreach ($candidate in @('C:\Program Files\nodejs\npm.cmd', (Join-Path $env:APPDATA 'npm\npm.cmd'))) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Install-ViaNpm {
    param([string]$Package)
    if (-not $Package) {
        return [pscustomobject]@{ Success = $false; Message = 'Pacote npm nao informado' }
    }
    $npm = Get-NpmPath
    if (-not $npm) {
        return [pscustomobject]@{ Success = $false; Message = 'npm nao encontrado (Node.js ausente)' }
    }
    $arguments = @('install', '-g', $Package, '--no-fund', '--no-audit')
    Write-Log ('Executando: npm install -g ' + $Package) DETAIL
    $result = Invoke-External -FilePath $npm -ArgumentList $arguments -Echo
    if ($result.ExitCode -ne 0) {
        return [pscustomobject]@{ Success = $false; Message = "npm falhou para $Package (codigo $($result.ExitCode))" }
    }
    $prefixResult = Invoke-External -FilePath $npm -ArgumentList @('config', 'get', 'prefix')
    if ($prefixResult.ExitCode -eq 0 -and $prefixResult.Output.Trim()) {
        $prefixLines = @($prefixResult.Output -split "`r?`n" | Where-Object { $_.Trim() })
        if ($prefixLines.Count -gt 0) { Add-UserPath $prefixLines[-1].Trim() }
    }
    Add-UserPath (Join-Path $env:APPDATA 'npm')
    Refresh-EnvironmentPath
    return [pscustomobject]@{ Success = $true; Message = "Instalado via npm: $Package" }
}

function Install-OpenCodeZip {
    $architecture = 'x64'
    if ($env:PROCESSOR_ARCHITECTURE -match 'ARM64') { $architecture = 'arm64' }
    $url = "https://opencode.ai/update/api/latest/cli/opencode/opencode-windows-$architecture.zip"
    $zip = Join-Path $env:TEMP ('opencode-cli-' + [guid]::NewGuid().ToString('N') + '.zip')
    $destination = Join-Path $env:LOCALAPPDATA 'Programs\OpenCode\bin'
    try {
        Write-Log "Baixando OpenCode standalone: $url" INFO
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        Expand-Archive -LiteralPath $zip -DestinationPath $destination -Force -ErrorAction Stop
        $exe = Get-ChildItem -LiteralPath $destination -Filter 'opencode.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $exe) { throw 'opencode.exe nao encontrado no pacote baixado.' }
        Add-UserPath $exe.DirectoryName
        Add-UserPath $destination
        Refresh-EnvironmentPath
        return [pscustomobject]@{ Success = $true; Message = "Binario standalone em $($exe.DirectoryName)" }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = "Download standalone falhou: $($_.Exception.Message)" }
    } finally {
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
    }
}

function Install-ClaudeNative {
    $installer = Join-Path $env:TEMP ('claude-install-' + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
        Write-Log 'Baixando instalador nativo do Claude Code...' INFO
        Invoke-WebRequest -Uri 'https://claude.ai/install.ps1' -OutFile $installer -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
        $result = Invoke-External -FilePath 'powershell.exe' -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer
        ) -Echo
        Add-UserPath (Join-Path $env:USERPROFILE '.local\bin')
        Refresh-EnvironmentPath
        if ($result.ExitCode -eq 0 -and (Get-CommandPath 'claude')) {
            return [pscustomobject]@{ Success = $true; Message = 'Instalado pelo instalador nativo do Claude Code' }
        }
        return [pscustomobject]@{ Success = $false; Message = "Instalador nativo do Claude Code falhou (codigo $($result.ExitCode))" }
    } catch {
        return [pscustomobject]@{ Success = $false; Message = "Instalador nativo do Claude Code falhou: $($_.Exception.Message)" }
    } finally {
        Remove-Item -LiteralPath $installer -Force -ErrorAction SilentlyContinue
    }
}

function Install-WslApp {
    param($App)
    $messages = New-Object System.Collections.Generic.List[string]
    foreach ($feature in @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform')) {
        try {
            $current = Get-WindowsOptionalFeature -Online -FeatureName $feature -ErrorAction Stop
            if ($current.State -ne 'Enabled') {
                Write-Log "Habilitando recurso do Windows: $feature" INFO
                $result = Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart -ErrorAction Stop
                if ($result.RestartNeeded) { $script:NeedsReboot = $true }
                $messages.Add("$feature habilitado")
            } else {
                $messages.Add("$feature ja habilitado")
            }
        } catch {
            $messages.Add("falha ao habilitar $feature : $($_.Exception.Message)")
            Write-Log "Falha ao habilitar $feature : $($_.Exception.Message)" WARN
        }
    }

    $wslCheck = Invoke-External -FilePath 'wsl' -ArgumentList @('--version')
    $wslAvailable = ($wslCheck.ExitCode -eq 0)
    $wingetOk = $false
    if ($wslAvailable) {
        $wingetOk = $true
        $messages.Add('pacote WSL ja presente')
    } else {
        $wingetResult = Install-ViaWinget -App $App -Id 'Microsoft.WSL'
        $wingetOk = ($wingetResult.ExitCode -eq 0 -or $wingetResult.ExitCode -eq 3010)
        if ($wingetOk) {
            if ($wingetResult.ExitCode -eq 3010) { $script:NeedsReboot = $true }
            $messages.Add('pacote WSL instalado')
        } else {
            $messages.Add("winget WSL falhou ($(Get-WingetErrorHint -Code $wingetResult.ExitCode))")
        }
    }

    Refresh-EnvironmentPath
    $defaultVersion = Invoke-External -FilePath 'wsl' -ArgumentList @('--set-default-version', '2')
    if ($defaultVersion.ExitCode -eq 0) { $messages.Add('WSL 2 definido como padrao') }

    $update = Invoke-External -FilePath 'wsl' -ArgumentList @('--update')
    if ($update.ExitCode -ne 0) {
        $update = Invoke-External -FilePath 'wsl' -ArgumentList @('--update', '--web-download')
    }
    if ($update.ExitCode -eq 0) { $messages.Add('WSL atualizado') }

    if (-not $SkipWslDistro) {
        $list = Invoke-External -FilePath 'wsl' -ArgumentList @('-l', '-q')
        $distros = @()
        foreach ($line in ($list.Output -split "`r?`n")) {
            $name = ($line -replace "`0", '').Trim()
            if ($name) { $distros += $name }
        }
        if ($distros -notcontains $WslDistro) {
            Write-Log "Instalando distro $WslDistro (pode demorar varios minutos)..." INFO
            $distroResult = Invoke-External -FilePath 'wsl' -ArgumentList @('--install', '-d', $WslDistro, '--no-launch') -Echo
            if ($distroResult.ExitCode -eq 0) {
                $messages.Add("distro $WslDistro instalada")
            } else {
                $messages.Add("distro $WslDistro falhou (codigo $($distroResult.ExitCode)); abra o Microsoft Store e instale manualmente")
            }
        } else {
            $messages.Add("distro $WslDistro ja instalada")
        }
    }

    $featureFailed = $false
    foreach ($message in $messages) {
        if ($message -like 'falha ao habilitar*') { $featureFailed = $true }
    }
    $success = (-not $featureFailed) -and $wingetOk
    return [pscustomobject]@{ Success = $success; Message = ($messages -join '; ') }
}

function Install-App {
    param($App)
    switch ($App.method) {
        'winget' {
            $messages = New-Object System.Collections.Generic.List[string]
            foreach ($id in @($App.ids)) {
                Write-Log "Tentando instalar via winget: $id" INFO
                $result = Install-ViaWinget -App $App -Id $id
                if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
                    if ($result.ExitCode -eq 3010) { $script:NeedsReboot = $true }
                    return [pscustomobject]@{ Success = $true; Message = "Instalado via winget ($id)" }
                }
                $messages.Add("$id : $(Get-WingetErrorHint -Code $result.ExitCode)")
                Start-Sleep -Seconds 2
            }
            return [pscustomobject]@{ Success = $false; Message = ($messages -join ' | ') }
        }
        'opencode-cli' {
            $messages = New-Object System.Collections.Generic.List[string]
            $npmResult = Install-ViaNpm -Package $App.package
            if ($npmResult.Success) {
                Refresh-EnvironmentPath
                if (Get-CommandPath 'opencode') {
                    return [pscustomobject]@{ Success = $true; Message = $npmResult.Message }
                }
                $messages.Add('npm instalou, mas opencode nao entrou no PATH')
            } else {
                $messages.Add($npmResult.Message)
            }
            foreach ($id in @($App.ids)) {
                Write-Log "Tentando instalar via winget: $id" INFO
                $result = Install-ViaWinget -App $App -Id $id
                if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
                    Refresh-EnvironmentPath
                    if (Get-CommandPath 'opencode') {
                        return [pscustomobject]@{ Success = $true; Message = "Instalado via winget ($id)" }
                    }
                    $messages.Add("winget $id instalou, mas opencode nao entrou no PATH")
                } else {
                    $messages.Add("$id : $(Get-WingetErrorHint -Code $result.ExitCode)")
                }
                Start-Sleep -Seconds 2
            }
            foreach ($package in @($App.altPackages)) {
                $altResult = Install-ViaNpm -Package $package
                if ($altResult.Success) {
                    Refresh-EnvironmentPath
                    if (Get-CommandPath 'opencode') {
                        return [pscustomobject]@{ Success = $true; Message = $altResult.Message }
                    }
                } else {
                    $messages.Add($altResult.Message)
                }
            }
            $zipResult = Install-OpenCodeZip
            if ($zipResult.Success) {
                Refresh-EnvironmentPath
                if (Get-CommandPath 'opencode') {
                    return [pscustomobject]@{ Success = $true; Message = $zipResult.Message }
                }
            }
            $messages.Add($zipResult.Message)
            return [pscustomobject]@{ Success = $false; Message = ($messages -join ' | ') }
        }
        'claude-code' {
            $messages = New-Object System.Collections.Generic.List[string]
            foreach ($id in @($App.ids)) {
                Write-Log "Tentando instalar via winget: $id" INFO
                $result = Install-ViaWinget -App $App -Id $id
                if ($result.ExitCode -eq 0 -or $result.ExitCode -eq 3010) {
                    Refresh-EnvironmentPath
                    if (Get-CommandPath 'claude') {
                        return [pscustomobject]@{ Success = $true; Message = "Instalado via winget ($id)" }
                    }
                    $messages.Add("winget $id instalou, mas claude nao entrou no PATH")
                } else {
                    $messages.Add("$id : $(Get-WingetErrorHint -Code $result.ExitCode)")
                }
                Start-Sleep -Seconds 2
            }
            $nativeResult = Install-ClaudeNative
            if ($nativeResult.Success) {
                return [pscustomobject]@{ Success = $true; Message = $nativeResult.Message }
            }
            $messages.Add($nativeResult.Message)
            foreach ($package in @($App.altPackages)) {
                $npmResult = Install-ViaNpm -Package $package
                if ($npmResult.Success) {
                    Refresh-EnvironmentPath
                    if (Get-CommandPath 'claude') {
                        return [pscustomobject]@{ Success = $true; Message = $npmResult.Message }
                    }
                } else {
                    $messages.Add($npmResult.Message)
                }
            }
            return [pscustomobject]@{ Success = $false; Message = ($messages -join ' | ') }
        }
        'wsl' {
            return Install-WslApp -App $App
        }
        'npm' {
            $npmResult = Install-ViaNpm -Package $App.package
            return [pscustomobject]@{ Success = $npmResult.Success; Message = $npmResult.Message }
        }
        default {
            return [pscustomobject]@{ Success = $false; Message = "Metodo desconhecido: $($App.method)" }
        }
    }
}

function Add-DockerUser {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $members = @(Get-LocalGroupMember -Group 'docker-users' -ErrorAction Stop)
        $alreadyMember = $false
        foreach ($member in $members) {
            if ($member.Name -ieq $identity) { $alreadyMember = $true; break }
        }
        if ($alreadyMember) {
            Write-Log 'Usuario ja pertence ao grupo docker-users.' INFO
        } else {
            Add-LocalGroupMember -Group 'docker-users' -Member $identity -ErrorAction Stop
            $script:NeedsSignOut = $true
            Write-Log "Usuario $identity adicionado ao grupo docker-users. Faca logoff/login para aplicar." OK
        }
    } catch {
        Write-Log "Nao foi possivel adicionar o usuario ao grupo docker-users: $($_.Exception.Message)" WARN
    }
}

function Invoke-PostInstall {
    param($App)
    switch ($App.key) {
        'nodejs' {
            $npm = Get-NpmPath
            if ($npm) {
                $result = Invoke-External -FilePath $npm -ArgumentList @('config', 'get', 'prefix')
                if ($result.ExitCode -eq 0 -and $result.Output.Trim()) {
                    $lines = @($result.Output -split "`r?`n" | Where-Object { $_.Trim() })
                    if ($lines.Count -gt 0) { Add-UserPath $lines[-1].Trim() }
                }
            }
            Add-UserPath (Join-Path $env:APPDATA 'npm')
            Refresh-EnvironmentPath
        }
        'python' {
            $roots = @((Join-Path $env:LOCALAPPDATA 'Programs\Python'), 'C:\Program Files')
            foreach ($root in $roots) {
                if (-not (Test-Path -LiteralPath $root)) { continue }
                Get-ChildItem -LiteralPath $root -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue | ForEach-Object {
                    Add-UserPath $_.FullName
                    Add-UserPath (Join-Path $_.FullName 'Scripts')
                }
            }
            Refresh-EnvironmentPath
        }
        'docker' {
            Add-DockerUser
            Add-UserPath 'C:\Program Files\Docker\Docker\resources\bin'
            Refresh-EnvironmentPath
        }
        'git' {
            # A configuracao do Git e aplicada em Set-GitConfiguration, mesmo
            # quando o Git ja estava instalado antes desta execucao.
        }
        'opencode-cli' {
            Add-UserPath (Join-Path $env:APPDATA 'npm')
            Add-UserPath (Join-Path $env:USERPROFILE '.opencode\bin')
            Refresh-EnvironmentPath
        }
        'claude-code' {
            Add-UserPath (Join-Path $env:USERPROFILE '.local\bin')
            Refresh-EnvironmentPath
        }
    }
}

function Set-GitConfiguration {
    if (-not $GitName -and -not $GitEmail) { return }
    Refresh-EnvironmentPath
    $git = Get-CommandPath 'git'
    if (-not $git) {
        Write-Log 'Git nao encontrado; a configuracao de nome/e-mail nao foi aplicada.' WARN
        return
    }
    if ($GitName) {
        $result = Invoke-External -FilePath $git -ArgumentList @('config', '--global', 'user.name', $GitName)
        if ($result.ExitCode -eq 0) {
            Write-Log 'git user.name configurado.' OK
        } else {
            Write-Log 'Falha ao configurar git user.name.' WARN
        }
    }
    if ($GitEmail) {
        $result = Invoke-External -FilePath $git -ArgumentList @('config', '--global', 'user.email', $GitEmail)
        if ($result.ExitCode -eq 0) {
            Write-Log 'git user.email configurado.' OK
        } else {
            Write-Log 'Falha ao configurar git user.email.' WARN
        }
    }
}

# ---------------------------------------------------------------------------
# Pre-flight, elevacao e logging
# ---------------------------------------------------------------------------

function Initialize-Logging {
    if (-not $script:LogDir) { $script:LogDir = Join-Path $script:ScriptRoot 'logs' }
    try {
        New-Item -ItemType Directory -Path $script:LogDir -Force -ErrorAction Stop | Out-Null
        $testFile = Join-Path $script:LogDir ('.write-test-' + [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $testFile -Value 'ok' -ErrorAction Stop
        Remove-Item -LiteralPath $testFile -Force -ErrorAction SilentlyContinue
    } catch {
        $script:LogDir = Join-Path $env:TEMP 'windows-installer-logs'
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $unique = "$stamp-$PID"
    $script:LogFile = Join-Path $script:LogDir "install-$unique.log"
    $script:TranscriptFile = Join-Path $script:LogDir "transcript-$unique.log"
    $script:ReportFile = Join-Path $script:LogDir "report-$unique.json"
    $script:SummaryFile = Join-Path $script:LogDir "resumo-$unique.txt"
    Set-Content -LiteralPath $script:LogFile -Value ('Instalador iniciado em ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) -Encoding UTF8
    try {
        Start-Transcript -Path $script:TranscriptFile -Force | Out-Null
        $script:TranscriptStarted = $true
    } catch { }
}

function Assert-Environment {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $build = [int]$os.BuildNumber
    Write-Log ("Sistema: {0} (build {1})" -f $os.Caption, $build) INFO
    Write-Log ("PowerShell: {0}" -f $PSVersionTable.PSVersion.ToString()) INFO
    Write-Log ("Executando como administrador: {0}" -f $script:IsAdmin) INFO
    if ($PSVersionTable.PSVersion.Major -lt 5) { throw 'PowerShell 5.1 ou superior e necessario.' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Este instalador requer Windows de 64 bits.' }
    if ($build -lt 17763) { throw "Windows 10 1809 (build 17763) ou superior e necessario. Build atual: $build." }
    $free = Get-FreeSpaceGB
    if ($null -ne $free) {
        Write-Log ("Espaco livre em {0} {1} GB" -f $env:SystemDrive, $free) INFO
        if ($free -lt 10) { Write-Log 'Espaco livre abaixo de 10 GB. Recomendado: 15 GB ou mais.' WARN }
    }
    if (-not (Test-Internet)) {
        Write-Log 'Nao foi possivel confirmar a conexao com a internet. O instalador vai continuar; falhas de rede serao registradas.' WARN
    } else {
        Write-Log 'Conexao com a internet: OK' INFO
    }
    if (Test-PendingReboot) {
        Write-Log 'Ha uma reinicializacao pendente no Windows. Recomenda-se reiniciar antes de continuar.' WARN
    }
    $virtualization = Test-Virtualization
    if ($virtualization -eq $false) {
        Write-Log 'Virtualizacao parece desabilitada na BIOS. WSL 2 e Docker podem nao funcionar.' WARN
    }
}

function Ensure-Winget {
    Refresh-EnvironmentPath
    if (Get-CommandPath 'winget') {
        $version = Invoke-External -FilePath 'winget' -ArgumentList @('--version')
        if ($version.Output) { Write-Log ('winget ' + $version.Output.Trim()) OK }
        return $true
    }
    Write-Log 'winget nao encontrado. Tentando instalar o App Installer...' WARN
    $temp = Join-Path $env:TEMP ('winget-bootstrap-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp -Force | Out-Null
    try {
        $files = @(
            @{ Url = 'https://aka.ms/Microsoft.VCLibs.x64.14.00.Desktop.appx'; Name = 'VCLibs.appx' },
            @{ Url = 'https://aka.ms/Microsoft.UI.Xaml.2.8.appx'; Name = 'UIXaml.appx' },
            @{ Url = 'https://aka.ms/getwinget'; Name = 'winget.msixbundle' }
        )
        foreach ($file in $files) {
            $path = Join-Path $temp $file.Name
            Write-Log "Baixando $($file.Name)..." INFO
            Invoke-WebRequest -Uri $file.Url -OutFile $path -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop
        }
        Add-AppxPackage -Path (Join-Path $temp 'VCLibs.appx') -ErrorAction SilentlyContinue
        Add-AppxPackage -Path (Join-Path $temp 'UIXaml.appx') -ErrorAction SilentlyContinue
        Add-AppxPackage -Path (Join-Path $temp 'winget.msixbundle') -ErrorAction Stop
    } catch {
        Write-Log "Falha ao instalar o winget automaticamente: $($_.Exception.Message)" ERROR
    } finally {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
    }
    Refresh-EnvironmentPath
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        if (Get-CommandPath 'winget') { return $true }
        Start-Sleep -Seconds 2
        Refresh-EnvironmentPath
    }
    return $false
}

function Update-WingetSources {
    if ($DryRun) { return }
    Write-Log 'Atualizando indices do winget...' INFO
    $result = Invoke-External -FilePath 'winget' -ArgumentList @('source', 'update')
    if ($result.ExitCode -ne 0) {
        Write-Log 'Nao foi possivel atualizar os indices do winget; usando o cache local.' WARN
    }
}

function Restart-Elevated {
    $executable = (Get-Process -Id $PID).Path
    if (-not $executable) { $executable = 'powershell.exe' }
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'))
    if ($Only) { $arguments += @('-Only', ('"' + ($Only -join ',') + '"')) }
    if ($Skip) { $arguments += @('-Skip', ('"' + ($Skip -join ',') + '"')) }
    if ($Interactive) { $arguments += '-Interactive' }
    if ($DryRun) { $arguments += '-DryRun' }
    if ($Force) { $arguments += '-Force' }
    if ($Upgrade) { $arguments += '-Upgrade' }
    if ($NoRestartPrompt) { $arguments += '-NoRestartPrompt' }
    if ($Restart) { $arguments += '-Restart' }
    if ($SkipWslDistro) { $arguments += '-SkipWslDistro' }
    if ($WslDistro) { $arguments += @('-WslDistro', ('"' + $WslDistro + '"')) }
    if ($script:LogDir) { $arguments += @('-LogDir', ('"' + $script:LogDir + '"')) }
    if ($AppsFile) { $arguments += @('-AppsFile', ('"' + $AppsFile + '"')) }
    if ($GitName) { $arguments += @('-GitName', ('"' + $GitName + '"')) }
    if ($GitEmail) { $arguments += @('-GitEmail', ('"' + $GitEmail + '"')) }
    $arguments += '-Elevated'
    Write-Host 'Solicitando privilegios de administrador (UAC)...' -ForegroundColor Yellow
    try {
        $process = Start-Process -FilePath $executable -ArgumentList $arguments -Verb RunAs -PassThru -Wait -ErrorAction Stop
        exit $process.ExitCode
    } catch {
        Write-Host 'Elevacao cancelada ou negada. Execute como administrador ou use -NoElevate.' -ForegroundColor Red
        exit 1
    }
}

# ---------------------------------------------------------------------------
# Plano, execucao e resumo
# ---------------------------------------------------------------------------

function Show-Plan {
    param($Apps)
    Write-Section 'PLANO DE INSTALACAO'
    $index = 0
    foreach ($app in $Apps) {
        $index++
        $method = Get-MethodLabel $app
        if ($method.Length -gt 46) { $method = $method.Substring(0, 43) + '...' }
        Write-Host ('  {0,2}. ' -f $index) -NoNewline -ForegroundColor DarkRed
        Write-Host ('{0,-38} ' -f $app.name) -NoNewline -ForegroundColor White
        Write-Host $method -ForegroundColor DarkGray
    }
    Write-Host ''
    $mode = 'padrao'
    if ($Interactive) { $mode = 'interativo' }
    $sim = 'nao'
    if ($DryRun) { $sim = 'sim' }
    Write-Host ("  {0} alvos  |  modo: {1}  |  simulacao: {2}" -f $Apps.Count, $mode, $sim) -ForegroundColor Red
    if ($DryRun) { Write-Host '  MODO SIMULACAO: nada sera instalado.' -ForegroundColor Yellow }
}

function Install-Apps {
    param($Apps)
    $results = New-Object System.Collections.Generic.List[object]
    $index = 0
    foreach ($app in $Apps) {
        $index++
        Show-AppHeader -App $app -Index $index -Total $Apps.Count
        if ($script:LogFile) {
            try { Add-Content -LiteralPath $script:LogFile -Value ("`r`n=== [{0}/{1}] {2} ===" -f $index, $Apps.Count, $app.name) -Encoding UTF8 } catch { }
        }
        $stopwatch = [Diagnostics.Stopwatch]::StartNew()
        $result = [pscustomobject]@{
            App      = $app.name
            Key      = $app.key
            Status   = 'PENDENTE'
            Version  = ''
            Message  = ''
            Duration = ''
        }
        try {
            $state = Get-AppState -App $app
            if ($state.Installed -and -not $Force) {
                if ($Upgrade -and $app.method -eq 'winget') {
                    Write-Log 'Ja instalado. Tentando atualizar...' INFO
                    $upgradeResult = Upgrade-App -App $app
                    if ($upgradeResult.Success) {
                        $result.Status = 'OK'
                        $result.Message = $upgradeResult.Message
                    } else {
                        $result.Status = 'IGNORADO'
                        $result.Message = $upgradeResult.Message
                    }
                } else {
                    $result.Status = 'IGNORADO'
                    $result.Message = 'Ja instalado'
                }
                $result.Version = Get-AppVersion -App $app -State $state
            } elseif ($DryRun) {
                $result.Status = 'SIMULADO'
                $result.Message = 'Seria instalado com: ' + (Get-MethodLabel $app)
                $result.Version = Get-AppVersion -App $app -State $state
            } else {
                $installResult = Install-App -App $app
                if ($installResult.Success) {
                    Refresh-EnvironmentPath
                    $newState = Get-AppState -App $app
                    $result.Status = 'OK'
                    $result.Message = $installResult.Message
                    $result.Version = Get-AppVersion -App $app -State $newState
                    if (-not $newState.Installed) {
                        $result.Message = $result.Message + ' | Instalador concluiu; confirme manualmente'
                    }
                } else {
                    $result.Status = 'FALHOU'
                    $result.Message = $installResult.Message
                }
            }
        } catch {
            $result.Status = 'FALHOU'
            $result.Message = $_.Exception.Message
        }
        $stopwatch.Stop()
        $result.Duration = Format-Duration -Span $stopwatch.Elapsed
        if ($result.Status -eq 'OK' -and -not $DryRun) {
            try {
                Invoke-PostInstall -App $app
            } catch {
                Write-Log "Pos-instalacao de $($app.name): $($_.Exception.Message)" WARN
            }
        }
        $level = 'INFO'
        switch ($result.Status) {
            'OK' { $level = 'OK' }
            'FALHOU' { $level = 'ERROR' }
            'IGNORADO' { $level = 'DETAIL' }
            'SIMULADO' { $level = 'INFO' }
        }
        Write-Log ("{0}: {1} ({2}) {3}" -f $app.name, $result.Status, $result.Duration, $result.Message) $level
        Show-ResultBadge -Status $result.Status -Duration $result.Duration
        $results.Add($result)
    }
    return $results.ToArray()
}

function Show-Summary {
    param($Results)
    $ok = 0
    $skipped = 0
    $failed = 0
    $simulated = 0
    foreach ($result in $Results) {
        switch ($result.Status) {
            'OK' { $ok++ }
            'IGNORADO' { $skipped++ }
            'FALHOU' { $failed++ }
            'SIMULADO' { $simulated++ }
        }
    }
    Write-Section 'RESULTADO FINAL'
    $elapsed = (Get-Date) - $script:StartTime
    $art = $script:SummaryArt
    $stats = @(
        'BYTE KILLER SEXY',
        '================================',
        ("OK ......... {0}" -f $ok),
        ("IGNORADOS .. {0}" -f $skipped),
        ("FALHAS ..... {0}" -f $failed),
        ("SIMULADOS .. {0}" -f $simulated),
        '',
        ("tempo ...... {0}" -f (Format-Duration -Span $elapsed)),
        '',
        '[ MISSAO CUMPRIDA ]'
    )
    $rows = [math]::Max($art.Count, $stats.Count)
    Write-Host ''
    for ($i = 0; $i -lt $rows; $i++) {
        $left = ' ' * 30
        if ($i -lt $art.Count) { $left = $art[$i] }
        $right = ''
        if ($i -lt $stats.Count) { $right = $stats[$i] }
        $stampColor = 'Red'
        if ($i -ge 10) { $stampColor = 'DarkRed' }
        Write-Host ('  ' + $left) -NoNewline -ForegroundColor $stampColor
        $color = 'Gray'
        if ($i -eq 0) { $color = 'White' }
        elseif ($right -like '=*') { $color = 'Red' }
        elseif ($right -like 'FALHAS*' -and $failed -gt 0) { $color = 'Red' }
        elseif ($right -like 'OK *' -and $ok -gt 0) { $color = 'Green' }
        elseif ($right -like '*MISSAO*') { $color = 'Green' }
        Write-Host ('  ' + $right) -ForegroundColor $color
    }
    Write-Host ''
    Write-Host '  detalhes:' -ForegroundColor DarkGray
    foreach ($result in $Results) {
        $color = 'Gray'
        switch ($result.Status) {
            'OK' { $color = 'Green' }
            'IGNORADO' { $color = 'DarkGray' }
            'SIMULADO' { $color = 'Cyan' }
            'FALHOU' { $color = 'Red' }
        }
        $message = [string]$result.Message
        if ($message.Length -gt 70) { $message = $message.Substring(0, 67) + '...' }
        $version = [string]$result.Version
        if ($version.Length -gt 20) { $version = $version.Substring(0, 17) + '...' }
        Write-Host ('  {0,-32} {1,-10} {2,-22} {3}' -f $result.App, $result.Status, $version, $message) -ForegroundColor $color
    }
    Write-Host ''
    Write-Host ("  Log: {0}" -f $script:LogFile) -ForegroundColor DarkGray
    Write-Host ("  Relatorio: {0}" -f $script:ReportFile) -ForegroundColor DarkGray

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('BYTE KILLER SEXY - Resumo')
    $lines.Add('Data: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
    $lines.Add("Computador: $env:COMPUTERNAME | Usuario: $env:USERNAME")
    $lines.Add("Administrador: $script:IsAdmin | Simulacao: $([bool]$DryRun)")
    $lines.Add('')
    foreach ($result in $Results) {
        $lines.Add(('{0,-32} {1,-10} {2,-22} {3}' -f $result.App, $result.Status, $result.Version, $result.Message))
    }
    $lines.Add('')
    $lines.Add("OK=$ok Ignorados=$skipped Falhas=$failed Simulados=$simulated")
    try { $lines | Set-Content -LiteralPath $script:SummaryFile -Encoding UTF8 } catch { }

    try {
        [pscustomobject]@{
            started     = $script:StartTime.ToString('o')
            finished    = (Get-Date).ToString('o')
            computer    = $env:COMPUTERNAME
            user        = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            isAdmin     = $script:IsAdmin
            dryRun      = [bool]$DryRun
            needsReboot = $script:NeedsReboot
            needsSignOut = $script:NeedsSignOut
            results     = @($Results)
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $script:ReportFile -Encoding UTF8
    } catch {
        Write-Log "Nao foi possivel gravar o relatorio JSON: $($_.Exception.Message)" WARN
    }

    if ($failed -gt 0) { $script:ExitCode = 1 }
}

function Invoke-RebootPrompt {
    if ($script:NeedsSignOut) {
        Write-Log 'Faca logoff e login para o grupo docker-users ter efeito.' WARN
    }
    $needsReboot = $script:NeedsReboot -or (Test-PendingReboot)
    if (-not $needsReboot) { return }
    if ($Restart) {
        Write-Log 'Reiniciando o computador...' WARN
        Restart-Computer -Force
        return
    }
    if ($NoRestartPrompt -or $DryRun) {
        Write-Log 'Reinicializacao recomendada para concluir WSL/Docker.' WARN
        return
    }
    if (-not [Environment]::UserInteractive) {
        Write-Log 'Reinicializacao recomendada (sessao nao interativa).' WARN
        return
    }
    $answer = Read-Host 'Deseja reiniciar agora? (s/N)'
    if ($answer -match '^(s|sim|y|yes)$') {
        Write-Log 'Reiniciando...' WARN
        Restart-Computer -Force
    }
}

# ---------------------------------------------------------------------------
# Entrada principal
# ---------------------------------------------------------------------------

function Main {
    # Carregar tema e personalizacao
    $themeFile = Join-Path $script:ScriptRoot 'theme.ps1'
    if (Test-Path $themeFile) { . $themeFile }
    $script:IsAdmin = Test-IsAdmin

    if ($List) {
        Show-AppList
        return
    }

    if (-not $script:IsAdmin -and -not $NoElevate -and -not $Elevated) {
        Show-Banner
        Restart-Elevated
        return
    }

    Show-Splash
    Show-Banner

    if (-not $script:IsAdmin) {
        if ($NoElevate) {
            Write-Host 'AVISO: executando sem privilegios de administrador. Alguns apps podem falhar.' -ForegroundColor Yellow
        } else {
            Write-Host 'ERRO: elevacao nao concedida.' -ForegroundColor Red
            exit 1
        }
    }

    Initialize-Logging
    Write-Log 'Instalador iniciado.' INFO
    Write-Log ('Log: ' + $script:LogFile) INFO

    try {
        Assert-Environment
        $apps = Load-Apps -Path $AppsFile

        if ($DryRun) {
            if (Get-CommandPath 'winget') {
                Write-Log 'winget presente (simulacao).' INFO
            } else {
                Write-Log 'winget ausente (simulacao).' WARN
            }
        } else {
            if (-not (Ensure-Winget)) {
                throw 'winget indisponivel. Instale o App Installer e tente novamente.'
            }
            Update-WingetSources
        }

        $selected = @(Resolve-Selection -Apps $apps)
        if ($selected.Count -eq 0) {
            Write-Log 'Nenhum aplicativo selecionado.' WARN
            return
        }
        $selected = @(Add-Dependencies -Selected $selected -Apps $apps)
        Show-Plan -Apps $selected

        $results = @(Install-Apps -Apps $selected)
        if (-not $DryRun) { Set-GitConfiguration }
        Show-Summary -Results $results
        Invoke-RebootPrompt
    } catch {
        Write-Log ('Erro fatal: ' + $_.Exception.Message) ERROR
        Write-Log ($_.ScriptStackTrace) ERROR
        $script:ExitCode = 1
    }
}

try {
    if ($AppsFile) { $AppsFile = [IO.Path]::GetFullPath($AppsFile) }
    if ($LogDir) { $script:LogDir = [IO.Path]::GetFullPath($LogDir) }
    Main
} catch {
    Write-Host ('Erro inesperado: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host ($_.ScriptStackTrace) -ForegroundColor DarkGray
    $script:ExitCode = 1
} finally {
    if ($script:TranscriptStarted) {
        try { Stop-Transcript | Out-Null } catch { }
    }
}

exit $script:ExitCode


