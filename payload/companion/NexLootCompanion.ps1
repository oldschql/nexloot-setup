# NexLoot Companion - kleines Programm im Infobereich (Tray) fuer Offiziere / Lootmaster.
# Liest die NexLoot-Daten aus WoW (SavedVariables), laedt sie in die Webapp-Datenbank (Supabase)
# und schreibt neuere Staende aus der Webapp als WebData.lua in den NexLoot-Addon-Ordner.
# Start: "NexLoot Companion starten.bat" (oder: powershell -ExecutionPolicy Bypass -File NexLootCompanion.ps1)
param(
    [switch] $Setup,      # Einstellungen oeffnen
    [switch] $NoUi,       # nur Funktionen laden (Tests)
    [string] $DataDir = ''
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # sonst ist Invoke-WebRequest in Windows PowerShell 5.1 sehr langsam
. (Join-Path $PSScriptRoot 'NexLootCore.ps1')

$script:AppVersion = '1.23.0'
if (-not $DataDir) { $DataDir = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'NexLootCompanion' }
$script:DataDir = $DataDir
$script:ConfigPath = Join-Path $DataDir 'config.json'
$script:StatePath = Join-Path $DataDir 'state.json'
$script:LogPath = Join-Path $DataDir 'protokoll.txt'
$script:AppDir = $PSScriptRoot # 1.18: Ordner der App (Auto-Update)
if (-not (Test-Path -LiteralPath $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }

# ---------------------------------------------------------------------------------------------
# Protokoll, Einstellungen, Zustand
# ---------------------------------------------------------------------------------------------
function Write-NexLog([string] $Msg) {
    try {
        if ((Test-Path -LiteralPath $script:LogPath) -and (Get-Item -LiteralPath $script:LogPath).Length -gt 512KB) {
            $old = $script:LogPath + '.alt'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
            Move-Item -LiteralPath $script:LogPath $old
        }
        [System.IO.File]::AppendAllText($script:LogPath, [DateTime]::Now.ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $Msg + "`r`n", $script:NexUtf8)
    } catch { }
}

# Passwort mit Windows-Verschluesselung (DPAPI) speichern: nur dieser Windows-Benutzer kann es lesen
function Protect-NexSecret([string] $Plain) {
    if (-not $Plain) { return '' }
    try { return 'dpapi:' + (ConvertTo-SecureString -String $Plain -AsPlainText -Force | ConvertFrom-SecureString) }
    catch { return 'plain:' + $Plain }
}
function Unprotect-NexSecret([string] $Stored) {
    if (-not $Stored) { return '' }
    if ($Stored.StartsWith('dpapi:')) {
        $ss = ConvertTo-SecureString -String $Stored.Substring(6)
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    }
    if ($Stored.StartsWith('plain:')) { return $Stored.Substring(6) }
    return $Stored
}

function Read-NexConfig {
    if (-not (Test-Path -LiteralPath $script:ConfigPath)) { return $null }
    try { return ConvertFrom-NexJson ([System.IO.File]::ReadAllText($script:ConfigPath, $script:NexUtf8)) } catch { return $null }
}
function Save-NexConfig($Raw) { Write-NexFileAtomic $script:ConfigPath (ConvertTo-NexJson $Raw) }

function Get-NexCfg($Raw) {
    return [pscustomobject]@{
        url = [string]$Raw['url']; key = [string]$Raw['key']; guild = [string]$Raw['guild']
        password = (Unprotect-NexSecret ([string]$Raw['password'])); name = [string]$Raw['name']
        svPath = [string]$Raw['svPath']; addonPath = [string]$Raw['addonPath']; webUrl = [string]$Raw['webUrl']
        discordUrl = (Unprotect-NexSecret ([string]$Raw['discord'])); discordSince = (Get-NexLong $Raw['discordSince'])
        # 1.7: Gilden-Meilensteine (Standard: an), optional ein eigener Webhook dafuer
        discordMs = ($Raw['discordMilestones'] -ne $false); msUrl = (Unprotect-NexSecret ([string]$Raw['discordMsHook'])); msSince = (Get-NexLong $Raw['msSince'])
        # 1.8: Raid-Setups aus der Webapp (Standard: an), optional ein eigener Webhook dafuer
        discordSetups = ($Raw['discordSetups'] -ne $false); setupUrl = (Unprotect-NexSecret ([string]$Raw['discordSetupHook']))
        # 1.8.1: die Spieler im Setup erwaehnen (@Name; nur wer in der Webapp mit Discord verknuepft ist)
        discordSetupPing = ($Raw['discordSetupPing'] -ne $false)
        # 1.14: Zusammenfassung nach jedem Raid (Standard: an). Aus = fertige Raids nur als erledigt eintragen
        discordRaid = ($Raw['discordRaid'] -ne $false)
    }
}

# Sicherung per Mail (1.6): eigene Einstellungen, nur auf diesem PC (nicht im Verbindungscode)
function Get-NexMailCfg($Raw) {
    if ($null -eq $Raw) { return $null }
    $hostName = [string]$Raw['mailHost']; if (-not $hostName) { $hostName = 'smtp.gmail.com' }
    $port = Get-NexLong $Raw['mailPort'] 587; if ($port -le 0) { $port = 587 }
    $hour = 22; if ($Raw.Contains('mailHour')) { $hour = [int](Get-NexLong $Raw['mailHour'] 22) }
    $from = ([string]$Raw['mailFrom']).Trim()
    return [pscustomobject]@{
        on = [bool]$Raw['mailOn']; to = ([string]$Raw['mailTo']).Trim(); from = $from; user = $from
        pass = (Unprotect-NexSecret ([string]$Raw['mailPass'])); host = $hostName; port = [int]$port; ssl = $true; hour = $hour
    }
}

function Read-NexState {
    $st = $null
    if (Test-Path -LiteralPath $script:StatePath) { try { $st = ConvertFrom-NexJson ([System.IO.File]::ReadAllText($script:StatePath, $script:NexUtf8)) } catch { } }
    if (-not ($st -is [System.Collections.IDictionary])) { $st = New-Object System.Collections.Specialized.OrderedDictionary }
    return $st
}
function Save-NexState($St) { Write-NexFileAtomic $script:StatePath (ConvertTo-NexJson $St) }

# Verbindungscode: alles, was ein weiterer Offizier braucht, in einer Zeile (enthaelt das Schreib-Passwort!)
# 1.15: oder den eigenen Zugang eines Offiziers (beginnt mit nlk1., legt die Webapp unter Verwaltung an)
function New-NexConnectionCode($Raw) {
    $o = [ordered]@{ u = [string]$Raw['url']; k = [string]$Raw['key']; g = [string]$Raw['guild']; p = (Unprotect-NexSecret ([string]$Raw['password'])); w = [string]$Raw['webUrl'] }
    return 'NEXLOOT1:' + [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes((ConvertTo-NexJson $o)))
}
function Read-NexConnectionCode([string] $Code) {
    $Code = $Code.Trim()
    if (-not $Code.StartsWith('NEXLOOT1:')) { return $null }
    try {
        $j = ConvertFrom-NexJson ([System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Code.Substring(9))))
        if ($j -is [System.Collections.IDictionary] -and $j['u'] -and $j['k'] -and $j['g']) { return $j }
    } catch { }
    return $null
}

# ---------------------------------------------------------------------------------------------
# WoW-Ordner finden: ...\World of Warcraft\_classic_beta_\WTF\Account\<Konto>\SavedVariables\NexLoot.lua
# ---------------------------------------------------------------------------------------------
function Find-NexWowCandidates([string[]] $Roots = @()) {
    $list = New-Object System.Collections.ArrayList
    $rootList = New-Object System.Collections.ArrayList
    $given = @($Roots | Where-Object { $_ })
    foreach ($r in $given) { [void]$rootList.Add($r) }
    if ($given.Count -eq 0) {
        $pf86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
        foreach ($r in @($pf86, $env:ProgramFiles, $env:ProgramW6432)) { if ($r) { [void]$rootList.Add((Join-Path $r 'World of Warcraft')) } }
        try {
            foreach ($key in @('HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft', 'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft')) {
                $ip = (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).InstallPath
                if ($ip) { [void]$rootList.Add($ip); [void]$rootList.Add((Split-Path ($ip.TrimEnd('\')) -Parent)) }
            }
        } catch { }
        try {
            foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
                if ($d.DriveType -ne 'Fixed' -or -not $d.IsReady) { continue }
                foreach ($sub in @('World of Warcraft', 'Games\World of Warcraft', 'Program Files (x86)\World of Warcraft', 'Program Files\World of Warcraft', 'Blizzard\World of Warcraft', 'Battle.net\World of Warcraft')) {
                    [void]$rootList.Add((Join-Path $d.RootDirectory.FullName $sub))
                }
            }
        } catch { }
    }
    $seen = @{}
    foreach ($root in $rootList) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $flavors = @()
        if (Test-Path -LiteralPath (Join-Path $root 'WTF')) { $flavors += Get-Item -LiteralPath $root }
        $flavors += @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '_*_' })
        foreach ($f in $flavors) {
            $acctRoot = Join-Path $f.FullName 'WTF\Account'
            $addon = Join-Path $f.FullName 'Interface\AddOns\NexLoot'
            if (-not (Test-Path -LiteralPath $acctRoot)) { continue }
            foreach ($a in (Get-ChildItem -LiteralPath $acctRoot -Directory -ErrorAction SilentlyContinue)) {
                if ($a.Name -eq 'SavedVariables') { continue }
                $sv = Join-Path $a.FullName 'SavedVariables\NexLoot.lua'
                $key = $sv.ToLowerInvariant()
                if ($seen.ContainsKey($key)) { continue }
                $seen[$key] = $true
                $has = Test-Path -LiteralPath $sv
                if (-not $has -and -not (Test-Path -LiteralPath $addon)) { continue }
                $when = 0
                if ($has) { $when = (Get-Item -LiteralPath $sv).LastWriteTimeUtc.Ticks }
                $label = $f.Name + '  -  Konto ' + $a.Name
                if (-not $has) { $label += '  (noch keine NexLoot-Daten)' }
                if (-not (Test-Path -LiteralPath $addon)) { $label += '  (NexLoot-Addon fehlt!)' }
                [void]$list.Add([pscustomobject]@{ Label = $label; Sv = $sv; Addon = $addon; When = $when })
            }
        }
    }
    $sorted = New-Object System.Collections.ArrayList
    foreach ($c in ($list | Sort-Object -Property When -Descending)) { [void]$sorted.Add($c) }
    return , $sorted
}

# ---------------------------------------------------------------------------------------------
# Autostart (Verknuepfung im Autostart-Ordner)
# ---------------------------------------------------------------------------------------------
function Get-NexAutostartPath { return Join-Path ([Environment]::GetFolderPath('Startup')) 'NexLoot Companion.lnk' }
function Test-NexAutostart { return (Test-Path -LiteralPath (Get-NexAutostartPath)) }
# 1.6.2: ueber conhost.exe --headless starten - sonst zeigt Windows 11 (Windows-Terminal) ein Fenster in der Taskleiste
function Get-NexLaunch([string] $Extra = '') {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $ch = Join-Path $env:SystemRoot 'System32\conhost.exe'
    $argLine = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $PSScriptRoot 'NexLootCompanion.ps1') + '"'
    if ($Extra) { $argLine += ' ' + $Extra }
    if (Test-Path -LiteralPath $ch) { return [pscustomobject]@{ File = $ch; Args = '--headless "' + $ps + '" ' + $argLine } }
    return [pscustomobject]@{ File = $ps; Args = $argLine }
}
function Set-NexAutostart([bool] $On) {
    $lnk = Get-NexAutostartPath
    if (-not $On) { if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force }; return }
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($lnk)
    $l = Get-NexLaunch
    $s.TargetPath = $l.File
    $s.Arguments = $l.Args
    $s.WorkingDirectory = $PSScriptRoot
    $s.WindowStyle = 7
    $s.Description = 'NexLoot Companion'
    $s.Save()
}

# ---------------------------------------------------------------------------------------------
# Oberflaeche
# ---------------------------------------------------------------------------------------------
function New-NexIcon([System.Drawing.Color] $Ring) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $Ring), 0, 0, 32, 32)
    $g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 24, 22, 32))), 3, 3, 26, 26)
    $font = New-Object System.Drawing.Font('Segoe UI', 17, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = [System.Drawing.StringAlignment]::Center
    $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString('N', $font, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 209, 0))), (New-Object System.Drawing.RectangleF(0, 1, 32, 32)), $fmt)
    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

function Show-NexSetup($Raw) {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NexLoot Companion - Einrichtung'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'
    $f.ClientSize = New-Object System.Drawing.Size(600, 806)
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $f.Icon = New-NexIcon ([System.Drawing.Color]::FromArgb(255, 255, 209, 0))
    $f.TopMost = $true
    $y = 14
    $intro = New-Object System.Windows.Forms.Label
    $intro.Text = "Einmal einrichten. Am einfachsten: den Verbindungscode einfügen, den du vom Gildenleiter bekommst – " +
        "dann sind die oberen Felder schon ausgefüllt. Danach nur noch deinen Namen und den WoW-Ordner prüfen."
    $intro.SetBounds(14, $y, 572, 36); $f.Controls.Add($intro); $y += 44
    $fields = @{}
    $add = {
        param($label, $name, $secret)
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $label; $l.SetBounds(14, $script:sy + 3, 170, 20); $f.Controls.Add($l)
        $t = New-Object System.Windows.Forms.TextBox
        $t.SetBounds(186, $script:sy, 400, 24)
        if ($secret) { $t.UseSystemPasswordChar = $true }
        $f.Controls.Add($t)
        $fields[$name] = $t
        $script:sy += 32
    }
    $script:sy = $y
    & $add 'Verbindungscode:' 'code' $false
    $script:sy += 6
    & $add 'Supabase-Adresse:' 'url' $false
    & $add 'Öffentlicher Schlüssel:' 'key' $false
    & $add 'Gilde (Kennung):' 'guild' $false
    & $add 'Schreib-Passwort:' 'password' $true
    & $add 'Dein Charaktername:' 'name' $false
    & $add 'Webapp-Adresse (optional):' 'webUrl' $false
    & $add 'Discord-Webhook (optional):' 'discord' $true
    $dhint = New-Object System.Windows.Forms.Label
    $dhint.Text = 'Discord-Kanal für die Posts der App (Webhook: Kanal → Einstellungen → Integrationen). Geheim halten!'
    $dhint.SetBounds(186, $script:sy - 6, 400, 30); $dhint.ForeColor = [System.Drawing.Color]::FromArgb(255, 90, 90, 90); $f.Controls.Add($dhint)
    $script:sy += 28
    # 1.14: Zusammenfassung nach jedem Raid an/aus (aus = fuer die ganze Gilde: fertige Raids werden als erledigt eingetragen)
    $sumOn = New-Object System.Windows.Forms.CheckBox
    $sumOn.Text = 'Nach jedem Raid die Zusammenfassung posten'; $sumOn.SetBounds(186, $script:sy - 4, 400, 22); $sumOn.Checked = $true; $f.Controls.Add($sumOn)
    $script:sy += 20
    $sumHint = New-Object System.Windows.Forms.Label
    $sumHint.Text = 'Aus: Die App trägt fertige Raids als erledigt ein – dann postet sie auch keine andere Companion-App.'
    $sumHint.SetBounds(186, $script:sy - 2, 400, 30); $sumHint.ForeColor = [System.Drawing.Color]::FromArgb(255, 90, 90, 90); $f.Controls.Add($sumHint)
    $script:sy += 34
    # 1.7: Gilden-Meilensteine (1.8.3: Level 40/45/60) - in denselben Kanal oder einen eigenen
    $msOn = New-Object System.Windows.Forms.CheckBox
    $msOn.Text = 'Gilden-Meilensteine posten (Level 40 / 45 / 60, erster 60er)'; $msOn.SetBounds(186, $script:sy - 4, 400, 22); $msOn.Checked = $true; $f.Controls.Add($msOn)
    $script:sy += 24
    & $add 'Webhook Meilensteine:' 'discordMs' $true
    $mhint = New-Object System.Windows.Forms.Label
    $mhint.Text = 'Optional: eigener Kanal für die Meilensteine. Leer = derselbe Webhook wie oben.'
    $mhint.SetBounds(186, $script:sy - 6, 400, 18); $mhint.ForeColor = [System.Drawing.Color]::FromArgb(255, 90, 90, 90); $f.Controls.Add($mhint)
    $script:sy += 14
    # 1.8: Raid-Setups aus der Webapp (eine Nachricht pro Setup, wird bei Aenderungen bearbeitet)
    $dsOn = New-Object System.Windows.Forms.CheckBox
    $dsOn.Text = 'Raid-Setups posten (aus der Webapp, wird bei Änderungen aktualisiert)'; $dsOn.SetBounds(186, $script:sy, 400, 22); $dsOn.Checked = $true; $f.Controls.Add($dsOn)
    $script:sy += 24
    # 1.8.1: Spieler im Setup erwaehnen (wie bei Raid-Helper)
    $dsPing = New-Object System.Windows.Forms.CheckBox
    $dsPing.Text = 'Spieler im Setup erwähnen (@Name, wer in der Webapp mit Discord verknüpft ist)'; $dsPing.SetBounds(186, $script:sy, 400, 22); $dsPing.Checked = $true; $f.Controls.Add($dsPing)
    $script:sy += 28
    & $add 'Webhook Raid-Setups:' 'discordSetup' $true
    $shint = New-Object System.Windows.Forms.Label
    $shint.Text = 'Optional: eigener Kanal für die Raid-Setups. Leer = derselbe Webhook wie oben.'
    $shint.SetBounds(186, $script:sy - 6, 400, 18); $shint.ForeColor = [System.Drawing.Color]::FromArgb(255, 90, 90, 90); $f.Controls.Add($shint)
    $script:sy += 14
    $y = $script:sy + 6
    $lw = New-Object System.Windows.Forms.Label
    $lw.Text = 'WoW (Konto mit NexLoot):'; $lw.SetBounds(14, $y + 3, 170, 20); $f.Controls.Add($lw)
    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = 'DropDownList'; $combo.SetBounds(186, $y, 400, 24); $f.Controls.Add($combo)
    $y += 30
    $browse = New-Object System.Windows.Forms.Button
    $browse.Text = 'WoW-Ordner selbst wählen …'; $browse.SetBounds(186, $y, 200, 26); $f.Controls.Add($browse)
    $y += 34
    $auto = New-Object System.Windows.Forms.CheckBox
    $auto.Text = 'Mit Windows starten (empfohlen)'; $auto.SetBounds(186, $y, 300, 22); $auto.Checked = $true; $f.Controls.Add($auto)
    $y += 30
    $status = New-Object System.Windows.Forms.Label
    $status.SetBounds(14, $y, 572, 54); $status.ForeColor = [System.Drawing.Color]::FromArgb(255, 60, 60, 60); $f.Controls.Add($status)
    $test = New-Object System.Windows.Forms.Button
    $test.Text = 'Verbindung testen'; $test.SetBounds(14, 758, 150, 30); $f.Controls.Add($test)
    $dtest = New-Object System.Windows.Forms.Button
    $dtest.Text = 'Discord testen'; $dtest.SetBounds(170, 758, 120, 30); $f.Controls.Add($dtest)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Speichern'; $ok.SetBounds(386, 758, 96, 30); $f.Controls.Add($ok)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Abbrechen'; $cancel.SetBounds(490, 758, 96, 30); $f.Controls.Add($cancel)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel

    $script:cands = Find-NexWowCandidates
    $fill = {
        $combo.Items.Clear()
        foreach ($c in $script:cands) { [void]$combo.Items.Add($c.Label) }
        if ($combo.Items.Count -gt 0) { $combo.SelectedIndex = 0 }
    }
    & $fill
    if ($null -ne $Raw) {
        foreach ($k in @('url', 'key', 'guild', 'name', 'webUrl')) { if ($Raw.Contains($k)) { $fields[$k].Text = [string]$Raw[$k] } }
        if ($Raw.Contains('password')) { $fields['password'].Text = Unprotect-NexSecret ([string]$Raw['password']) }
        if ($Raw.Contains('discord')) { $fields['discord'].Text = Unprotect-NexSecret ([string]$Raw['discord']) }
        $sumOn.Checked = ($Raw['discordRaid'] -ne $false)
        if ($Raw.Contains('discordMsHook')) { $fields['discordMs'].Text = Unprotect-NexSecret ([string]$Raw['discordMsHook']) }
        $msOn.Checked = ($Raw['discordMilestones'] -ne $false)
        if ($Raw.Contains('discordSetupHook')) { $fields['discordSetup'].Text = Unprotect-NexSecret ([string]$Raw['discordSetupHook']) }
        $dsOn.Checked = ($Raw['discordSetups'] -ne $false)
        $dsPing.Checked = ($Raw['discordSetupPing'] -ne $false)
        if ($Raw['svPath']) {
            $idx = -1
            for ($i = 0; $i -lt $script:cands.Count; $i++) { if ($script:cands[$i].Sv -eq $Raw['svPath']) { $idx = $i } }
            if ($idx -lt 0) {
                [void]$script:cands.Insert(0, [pscustomobject]@{ Label = [string]$Raw['svPath']; Sv = [string]$Raw['svPath']; Addon = [string]$Raw['addonPath']; When = 0 })
                & $fill
                $idx = 0
            }
            $combo.SelectedIndex = $idx
        }
        $auto.Checked = Test-NexAutostart
    }
    if (-not $fields['name'].Text) { $fields['name'].Text = $env:USERNAME }
    if ($script:cands.Count -eq 0) { $status.Text = 'Kein WoW-Ordner mit NexLoot gefunden – bitte „WoW-Ordner selbst wählen“.' }

    $fields['code'].Add_TextChanged({
        $j = Read-NexConnectionCode $fields['code'].Text
        if ($null -ne $j) {
            $fields['url'].Text = [string]$j['u']; $fields['key'].Text = [string]$j['k']; $fields['guild'].Text = [string]$j['g']
            if ($j['p']) { $fields['password'].Text = [string]$j['p'] }
            if ($j['w']) { $fields['webUrl'].Text = [string]$j['w'] }
            $status.Text = 'Verbindungscode übernommen.'
        }
    })
    $browse.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Ordner „World of Warcraft“ bzw. „_classic_beta_“ wählen'
        if ($dlg.ShowDialog($f) -eq 'OK') {
            $found = Find-NexWowCandidates @($dlg.SelectedPath, (Split-Path $dlg.SelectedPath -Parent))
            if ($found.Count -eq 0) { $status.Text = 'Dort gibt es kein WTF\Account mit NexLoot. Bitte den Ordner wählen, in dem „WTF“ und „Interface“ liegen.' }
            else { foreach ($c in $found) { [void]$script:cands.Insert(0, $c) }; & $fill; $status.Text = 'Gefunden: ' + $found[0].Label }
        }
    })
    $collect = {
        $r = New-Object System.Collections.Specialized.OrderedDictionary
        $r['url'] = $fields['url'].Text.Trim().TrimEnd('/')
        $r['key'] = $fields['key'].Text.Trim()
        $r['guild'] = $fields['guild'].Text.Trim()
        $r['password'] = Protect-NexSecret $fields['password'].Text
        $r['name'] = $fields['name'].Text.Trim()
        $r['webUrl'] = $fields['webUrl'].Text.Trim()
        $dh = $fields['discord'].Text.Trim()
        $r['discord'] = Protect-NexSecret $dh
        # ab wann posten: ab jetzt (neuer/anderer Webhook) - aeltere Raids werden nicht nachgeholt
        $oldHook = ''; if ($null -ne $Raw -and $Raw.Contains('discord')) { $oldHook = Unprotect-NexSecret ([string]$Raw['discord']) }
        if ($dh -and $dh -eq $oldHook -and $Raw.Contains('discordSince')) { $r['discordSince'] = Get-NexLong $Raw['discordSince'] }
        elseif ($dh) { $r['discordSince'] = Get-NexUnixNow }
        $r['discordRaid'] = [bool]$sumOn.Checked # 1.14
        # 1.7: Meilensteine - ab wann posten: ab dem Einschalten bzw. ab einem neuen Webhook dafuer
        $mh = $fields['discordMs'].Text.Trim()
        $r['discordMsHook'] = Protect-NexSecret $mh
        $r['discordMilestones'] = [bool]$msOn.Checked
        $oldMs = ''; if ($null -ne $Raw -and $Raw.Contains('discordMsHook')) { $oldMs = Unprotect-NexSecret ([string]$Raw['discordMsHook']) }
        $wasOn = ($null -ne $Raw -and $Raw['discordMilestones'] -ne $false -and $Raw.Contains('msSince'))
        if ($msOn.Checked -and $wasOn -and $mh -eq $oldMs) { $r['msSince'] = Get-NexLong $Raw['msSince'] }
        elseif ($msOn.Checked) { $r['msSince'] = Get-NexUnixNow }
        # 1.8: Raid-Setups
        $r['discordSetupHook'] = Protect-NexSecret ($fields['discordSetup'].Text.Trim())
        $r['discordSetups'] = [bool]$dsOn.Checked
        $r['discordSetupPing'] = [bool]$dsPing.Checked
        if ($combo.SelectedIndex -ge 0) { $c = $script:cands[$combo.SelectedIndex]; $r['svPath'] = $c.Sv; $r['addonPath'] = $c.Addon }
        if ($null -ne $Raw) { foreach ($k in @($Raw.Keys)) { if (([string]$k).StartsWith('mail')) { $r[$k] = $Raw[$k] } } } # Sicherung per Mail bleibt
        return $r
    }
    $test.Add_Click({
        $r = & $collect
        $status.Text = 'Teste …'; $f.Refresh()
        try {
            $cfg = Get-NexCfg $r
            $w = Get-NexWeb $cfg
            [void](Invoke-NexHttp $cfg 'POST' '/rest/v1/rpc/nexloot_auth' ([ordered]@{ p_guild = $cfg.guild; p_secret = $cfg.password }))
            if ($null -eq $w) { $status.Text = 'Verbindung ok, Passwort ok. In der Webapp sind noch keine Daten – die kommen beim ersten Abgleich.' }
            else { $status.Text = 'Verbindung ok, Passwort ok. Webapp-Stand: ' + $w['rev'] + ' (' + $w['coins'].Count + ' Spieler, ' + $w['history'].Count + ' vergebene Items).' }
        } catch { $status.Text = 'Fehler: ' + $_.Exception.Message }
    })
    $dtest.Add_Click({
        $u = $fields['discord'].Text.Trim()
        $mu = $fields['discordMs'].Text.Trim()
        $su = $fields['discordSetup'].Text.Trim()
        if (-not (Test-NexWebhookUrl $u) -and -not $mu -and -not $su) { $status.Text = 'Discord: bitte die Webhook-Adresse aus Discord einfügen (https://discord.com/api/webhooks/…).'; return }
        if ($mu -and -not (Test-NexWebhookUrl $mu)) { $status.Text = 'Webhook Meilensteine: Die Adresse sieht nicht richtig aus (https://discord.com/api/webhooks/…).'; return }
        if ($su -and -not (Test-NexWebhookUrl $su)) { $status.Text = 'Webhook Raid-Setups: Die Adresse sieht nicht richtig aus (https://discord.com/api/webhooks/…).'; return }
        $status.Text = 'Discord: sende Test …'; $f.Refresh()
        $none = [ordered]@{ parse = (New-Object System.Collections.ArrayList) }
        $msgs = @()
        if (Test-NexWebhookUrl $u) { $msgs += , @($u, 'NexLoot Companion: Test – der Webhook funktioniert. Nach jedem Raid kommt hier die Zusammenfassung.') }
        if ($mu) { $msgs += , @($mu, 'NexLoot Companion: Test – hier kommen die Gilden-Meilensteine (Level 40, 45, 60).') }
        if ($su) { $msgs += , @($su, 'NexLoot Companion: Test – hier kommen die Raid-Setups aus der Webapp.') }
        $okAll = $true; $err = ''
        foreach ($x in $msgs) {
            $res = Send-NexDiscord $x[0] ([ordered]@{ username = 'NexLoot'; content = $x[1]; allowed_mentions = $none })
            if (-not $res.Ok) { $okAll = $false; $err = $res.Message }
        }
        if ($okAll -and $msgs.Count -gt 1) { $status.Text = 'Discord: ' + $msgs.Count + ' Testnachrichten gesendet – schau in die Kanäle.' }
        elseif ($okAll) { $status.Text = 'Discord: Testnachricht gesendet – schau in den Kanal.' }
        else { $status.Text = $err }
    })
    $script:setupResult = $null
    $ok.Add_Click({
        $r = & $collect
        $miss = @()
        if ($r['url'] -notmatch '^https?://') { $miss += 'Supabase-Adresse' }
        if (-not $r['key']) { $miss += 'Schlüssel' }
        if (-not $r['guild']) { $miss += 'Gilde' }
        if (-not $fields['password'].Text) { $miss += 'Schreib-Passwort' }
        if (-not $r['name']) { $miss += 'Name' }
        if (-not $r['svPath']) { $miss += 'WoW-Ordner' }
        if ($miss.Count -gt 0) { $status.Text = 'Bitte ausfüllen: ' + ($miss -join ', '); return }
        $dh = $fields['discord'].Text.Trim()
        if ($dh -and -not (Test-NexWebhookUrl $dh)) { $status.Text = 'Discord-Webhook: Die Adresse sieht nicht richtig aus (https://discord.com/api/webhooks/…). Feld leer lassen, wenn du keinen willst.'; return }
        $mh = $fields['discordMs'].Text.Trim()
        if ($mh -and -not (Test-NexWebhookUrl $mh)) { $status.Text = 'Webhook Meilensteine: Die Adresse sieht nicht richtig aus (https://discord.com/api/webhooks/…). Feld leer lassen = derselbe Webhook.'; return }
        $shk = $fields['discordSetup'].Text.Trim()
        if ($shk -and -not (Test-NexWebhookUrl $shk)) { $status.Text = 'Webhook Raid-Setups: Die Adresse sieht nicht richtig aus (https://discord.com/api/webhooks/…). Feld leer lassen = derselbe Webhook.'; return }
        try { Set-NexAutostart $auto.Checked } catch { Write-NexLog ('Autostart: ' + $_.Exception.Message) }
        $script:setupResult = $r
        $f.Close()
    })
    $cancel.Add_Click({ $f.Close() })
    [void]$f.ShowDialog()
    return $script:setupResult
}

# Einstellungen "Sicherung per Mail" (1.6). Rueckgabe: geaenderte Einstellungen oder $null
function Show-NexBackupSetup($Raw) {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NexLoot Companion - Sicherung per Mail'
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $f.StartPosition = 'CenterScreen'
    $f.ClientSize = New-Object System.Drawing.Size(560, 430)
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $f.Icon = New-NexIcon ([System.Drawing.Color]::FromArgb(255, 255, 209, 0))
    $f.TopMost = $true
    $intro = New-Object System.Windows.Forms.Label
    $intro.Text = 'Jeden Abend schickt die Companion-App eine Sicherung der Datenbank als SQL-Datei (erst CREATE TABLE, dann der Stand) per Mail. Fehlt ein Abend (PC aus), wird er beim nächsten Start nachgeholt.'
    $intro.SetBounds(14, 12, 532, 48); $f.Controls.Add($intro)
    $on = New-Object System.Windows.Forms.CheckBox
    $on.Text = 'Jeden Abend eine Sicherung per Mail schicken'; $on.SetBounds(14, 64, 400, 22); $f.Controls.Add($on)
    $fields = @{}
    $y = 96
    foreach ($def in @(@('Empfänger:', 'mailTo', $false), @('Absender (Gmail-Adresse):', 'mailFrom', $false), @('App-Passwort:', 'mailPass', $true), @('Mailserver:', 'mailHost', $false))) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $def[0]; $l.SetBounds(14, $y + 3, 170, 20); $f.Controls.Add($l)
        $t = New-Object System.Windows.Forms.TextBox
        $t.SetBounds(186, $y, 360, 24)
        if ($def[2]) { $t.UseSystemPasswordChar = $true }
        $f.Controls.Add($t); $fields[$def[1]] = $t
        $y += 32
    }
    $fields['mailHost'].Width = 250
    $lp = New-Object System.Windows.Forms.Label
    $lp.Text = 'Port:'; $lp.SetBounds(444, $y - 32 + 3, 36, 20); $f.Controls.Add($lp)
    $port = New-Object System.Windows.Forms.TextBox
    $port.SetBounds(482, $y - 32, 64, 24); $f.Controls.Add($port)
    $lh = New-Object System.Windows.Forms.Label
    $lh.Text = 'Uhrzeit (ab):'; $lh.SetBounds(14, $y + 3, 170, 20); $f.Controls.Add($lh)
    $hour = New-Object System.Windows.Forms.NumericUpDown
    $hour.Minimum = 0; $hour.Maximum = 23; $hour.SetBounds(186, $y, 60, 24); $f.Controls.Add($hour)
    $lu = New-Object System.Windows.Forms.Label
    $lu.Text = 'Uhr'; $lu.SetBounds(252, $y + 3, 60, 20); $f.Controls.Add($lu)
    $y += 36
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Gmail: Das normale Passwort geht nicht. Unter myaccount.google.com/apppasswords ein App-Passwort erstellen (dafür muss die 2-Schritt-Bestätigung an sein) und hier eintragen. Es wird verschlüsselt gespeichert.'
    $hint.SetBounds(14, $y, 532, 48); $hint.ForeColor = [System.Drawing.Color]::FromArgb(255, 90, 90, 90); $f.Controls.Add($hint)
    $y += 54
    $status = New-Object System.Windows.Forms.Label
    $status.SetBounds(14, $y, 532, 58); $status.ForeColor = [System.Drawing.Color]::FromArgb(255, 60, 60, 60); $f.Controls.Add($status)
    $test = New-Object System.Windows.Forms.Button
    $test.Text = 'Test-Sicherung jetzt senden'; $test.SetBounds(14, 384, 190, 30); $f.Controls.Add($test)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Speichern'; $ok.SetBounds(346, 384, 96, 30); $f.Controls.Add($ok)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Abbrechen'; $cancel.SetBounds(450, 384, 96, 30); $f.Controls.Add($cancel)
    $f.AcceptButton = $ok; $f.CancelButton = $cancel
    $mc = Get-NexMailCfg $Raw
    $on.Checked = $mc.on
    $fields['mailTo'].Text = $mc.to; $fields['mailFrom'].Text = $mc.from; $fields['mailPass'].Text = $mc.pass; $fields['mailHost'].Text = $mc.host
    $port.Text = [string]$mc.port; $hour.Value = [decimal]$mc.hour
    $collect = {
        $r = New-Object System.Collections.Specialized.OrderedDictionary
        foreach ($k in @($Raw.Keys)) { $r[$k] = $Raw[$k] }
        $r['mailOn'] = [bool]$on.Checked
        $r['mailTo'] = $fields['mailTo'].Text.Trim()
        $r['mailFrom'] = $fields['mailFrom'].Text.Trim()
        $r['mailPass'] = Protect-NexSecret ($fields['mailPass'].Text.Replace(' ', '')) # Google zeigt das App-Passwort in Vierergruppen
        $r['mailHost'] = $fields['mailHost'].Text.Trim()
        $pp = 0; [void][int]::TryParse($port.Text.Trim(), [ref]$pp); if ($pp -le 0) { $pp = 587 }
        $r['mailPort'] = $pp
        $r['mailHour'] = [int]$hour.Value
        return $r
    }
    $check = {
        param($r)
        $miss = @()
        if ($r['mailTo'] -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') { $miss += 'Empfänger' }
        if ($r['mailFrom'] -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') { $miss += 'Absender' }
        if (-not (Unprotect-NexSecret ([string]$r['mailPass']))) { $miss += 'App-Passwort' }
        if (-not $r['mailHost']) { $miss += 'Mailserver' }
        return $miss
    }
    $test.Add_Click({
        $r = & $collect
        $miss = & $check $r
        if ($miss.Count -gt 0) { $status.Text = 'Bitte ausfüllen: ' + ($miss -join ', '); return }
        $status.Text = 'Sende Test-Sicherung …'; $f.Refresh()
        $ctx = @{ cfg = $script:cfg; state = (New-Object System.Collections.Specialized.OrderedDictionary); dataDir = $script:DataDir }
        $b = Invoke-NexBackup $ctx (Get-NexMailCfg $r) -Force
        if ($b.Sent) { $status.Text = $b.Message + ' Schau ins Postfach (auch in den Spam-Ordner).' } else { $status.Text = $b.Error }
        Write-NexLog ('Test: ' + $b.Message + $b.Error)
    })
    $script:backupResult = $null
    $ok.Add_Click({
        $r = & $collect
        if ($r['mailOn']) {
            $miss = & $check $r
            if ($miss.Count -gt 0) { $status.Text = 'Bitte ausfüllen: ' + ($miss -join ', '); return }
        }
        $script:backupResult = $r
        $f.Close()
    })
    $cancel.Add_Click({ $f.Close() })
    [void]$f.ShowDialog()
    return $script:backupResult
}

function Show-NexBalloon([string] $Text, [string] $Kind = 'Info') {
    if (-not $script:ni) { return }
    $script:ni.ShowBalloonTip(6000, 'NexLoot Companion', $Text, [System.Windows.Forms.ToolTipIcon]::$Kind)
}

function Set-NexStatus([string] $Text, [bool] $IsError) {
    $script:statusText = $Text
    $script:statusAt = [DateTime]::Now
    $short = $Text
    if ($short.Length -gt 50) { $short = $short.Substring(0, 50) + '...' }
    $script:ni.Text = ('NexLoot: ' + $short).Substring(0, [Math]::Min(63, ('NexLoot: ' + $short).Length))
    $script:miStatus.Text = [DateTime]::Now.ToString('HH:mm') + '  ' + $short
    if ($IsError) { $script:ni.Icon = $script:iconErr } else { $script:ni.Icon = $script:iconOk }
}

function Invoke-NexTick([switch] $Force) {
    $now = [DateTime]::Now
    $mt = 0L
    if ($script:cfg.svPath -and (Test-Path -LiteralPath $script:cfg.svPath)) { $mt = (Get-Item -LiteralPath $script:cfg.svPath).LastWriteTimeUtc.Ticks }
    if ($mt -ne $script:lastSvMtime) { $script:lastSvMtime = $mt; $script:svChangedAt = $now }
    $due = $Force -or ($null -ne $script:svChangedAt -and ($now - $script:svChangedAt).TotalSeconds -ge 2) -or (($now - $script:lastSync).TotalSeconds -ge 30)
    try { Invoke-NexUpdTick } catch { } # 1.18: Auto-Update (eigener Takt: alle 30 Minuten)
    if ($script:restarting) { return }
    if (-not $due) { return }
    $script:svChangedAt = $null
    $script:lastSync = $now
    try {
        $ctx = @{ cfg = $script:cfg; state = $script:state; dataDir = $script:DataDir }
        $res = Invoke-NexSync $ctx
        # 1.14: Fehler beim Abgleich der Wunschlisten, Council-Stimmen und Beitritte ins Protokoll (jeden einmal)
        $se = @()
        if ($res.PrioError) { $se += 'Wunschlisten: ' + $res.PrioError }
        if ($res.VoteError) { $se += 'Council-Stimmen: ' + $res.VoteError }
        if ($res.JoinError) { $se += 'Beitritte/Rerolls: ' + $res.JoinError }
        if ($res.LinkError) { $se += 'Codes aus dem Spiel: ' + $res.LinkError } # 1.15
        if ($res.ConsError) { $se += 'Pflichtliste: ' + $res.ConsError } # 1.16
        if (@($res.LinkDone).Count -gt 0) {
            $lm = 'Webapp: ' + (@($res.LinkDone) -join ', ') + ' mit dem Code aus dem Spiel bestätigt.'
            Write-NexLog $lm; Show-NexBalloon $lm 'Info'
        }
        $sej = $se -join ' | '
        if ($sej -and $sej -ne $script:lastSyncExtraError) { Write-NexLog $sej }
        $script:lastSyncExtraError = $sej
        if ($script:cfg.discordUrl -or $script:cfg.discordRaid -eq $false) {
            try {
                $dres = Invoke-NexDiscord $ctx $res
                if ($dres.Posted -gt 0) { Write-NexLog $dres.Message; Show-NexBalloon $dres.Message 'Info' }
                elseif ($dres.Skipped -gt 0) { Write-NexLog $dres.Message }
                if ($dres.Error -and $dres.Error -ne $script:lastDiscordError) { Write-NexLog $dres.Error; Show-NexBalloon $dres.Error 'Warning' }
                $script:lastDiscordError = $dres.Error
            } catch {
                $em = $_.Exception.Message
                if ($script:cfg.discordUrl) { $em = $em.Replace($script:cfg.discordUrl, '(Webhook)') }
                Write-NexLog ('Discord: ' + $em)
            }
        }
        # 1.7: Gildenliste hochladen (Gildenuebersicht), Meilensteine posten
        try {
            $ro = Invoke-NexRoster $ctx $res
            if ($ro.Uploaded) { Write-NexLog $ro.Message }
            if ($ro.Info) { Write-NexLog $ro.Info }
            if ($ro.Error -and $ro.Error -ne $script:lastRosterError) { Write-NexLog $ro.Error; Show-NexBalloon $ro.Error 'Warning' }
            if ($ro.Uploaded -or $ro.Error) { $script:lastRosterError = $ro.Error }
            if ($ro.Uploaded) { $script:lastRoster = $ro }
            $mres = Invoke-NexMilestones $ctx 0 -Force:($ro.Milestones -gt 0)
            if ($mres.Posted -gt 0) { Write-NexLog $mres.Message; Show-NexBalloon $mres.Message 'Info' }
            if ($mres.Error -and $mres.Error -ne $script:lastMsError) {
                Write-NexLog $mres.Error
                if ($mres.Error -notmatch 'nexloot_gilde\.sql') { Show-NexBalloon $mres.Error 'Warning' } # (dazu kam schon die Meldung der Gildenliste)
            }
            $script:lastMsError = $mres.Error
        } catch {
            $em = $_.Exception.Message
            foreach ($u in @($script:cfg.discordUrl, $script:cfg.msUrl)) { if ($u) { $em = $em.Replace($u, '(Webhook)') } }
            Write-NexLog ('Gildenliste: ' + $em)
        }
        # 1.9: Rezepte (Berufe) fuer die Webapp
        try {
            $rres = Invoke-NexRecipes $ctx $res
            if ($rres.Uploaded) { Write-NexLog $rres.Message }
            if ($rres.Error -and $rres.Error -ne $script:lastRecipeError) { Write-NexLog $rres.Error; Show-NexBalloon $rres.Error 'Warning' }
            $script:lastRecipeError = $rres.Error
        } catch { Write-NexLog ('Rezepte: ' + $_.Exception.Message) }
        # 1.10: Ausruestung fuer die Webapp (Reiter Gilde, Raid-Planer)
        try {
            $gres = Invoke-NexGear $ctx $res
            if ($gres.Uploaded) { Write-NexLog $gres.Message }
            if ($gres.Error -and $gres.Error -ne $script:lastGearError) { Write-NexLog $gres.Error; Show-NexBalloon $gres.Error 'Warning' }
            $script:lastGearError = $gres.Error
        } catch { Write-NexLog ('Ausrüstung: ' + $_.Exception.Message) }
        # 1.19: Consumables je Bosskampf fuer die Webapp (Reiter Consumables)
        try {
            $fres = Invoke-NexConsFights $ctx $res
            if ($fres.Uploaded) { Write-NexLog $fres.Message }
            if ($fres.Error -and $fres.Error -ne $script:lastConsFError) { Write-NexLog $fres.Error; Show-NexBalloon $fres.Error 'Warning' }
            $script:lastConsFError = $fres.Error
        } catch { Write-NexLog ('Bosskämpfe: ' + $_.Exception.Message) }
        # 1.21: Loot je Boss fuer die Webapp (Comp je Boss: wer ein Item vom Boss noch braucht)
        try {
            $bres = Invoke-NexBossLoot $ctx $res
            if ($bres.Uploaded) { Write-NexLog $bres.Message }
            if ($bres.Error -and $bres.Error -ne $script:lastBossLootError) { Write-NexLog $bres.Error }
            $script:lastBossLootError = $bres.Error
        } catch { Write-NexLog ('Loot je Boss: ' + $_.Exception.Message) }
        # 1.8: Raid-Setups aus der Webapp nach Discord (neu, geaendert, entfernt)
        try {
            $sres = Invoke-NexSetupPosts $ctx
            if ($sres.Message) { Write-NexLog $sres.Message; Show-NexBalloon $sres.Message 'Info' }
            if ($sres.Info) { Write-NexLog $sres.Info }
            if ($sres.Error -and $sres.Error -ne $script:lastSetupError) { Write-NexLog $sres.Error; Show-NexBalloon $sres.Error 'Warning' }
            $script:lastSetupError = $sres.Error
        } catch {
            $em = $_.Exception.Message
            foreach ($u in @($script:cfg.discordUrl, $script:cfg.setupUrl)) { if ($u) { $em = $em.Replace($u, '(Webhook)') } }
            Write-NexLog ('Raid-Setups: ' + $em)
        }
        # 1.17: Warcraft Logs (WoW Forever) ueber diesen PC holen - Supabase wird dort nicht durchgelassen
        try {
            $wres = Invoke-NexWcl $ctx
            if ($wres.Rounds -gt 0 -and -not $wres.Error -and -not $script:wclLogged) {
                Write-NexLog 'Warcraft Logs: diese App holt die Logs für die Webapp.'
                $script:wclLogged = $true
            }
            if ($wres.Error -and $wres.Error -ne $script:lastWclError) { Write-NexLog $wres.Error }
            if ($wres.Rounds -gt 0 -or $wres.Error -or $wres.Kind -eq 'none') { $script:lastWclError = $wres.Error }
        } catch { Write-NexLog ('Warcraft Logs: ' + $_.Exception.Message) }
        if ($null -ne $script:mail -and $script:mail.on) {
            try {
                $bres = Invoke-NexBackup $ctx $script:mail
                if ($bres.Sent) { Write-NexLog $bres.Message }
                if ($bres.Error -and $bres.Error -ne $script:lastBackupError) { Write-NexLog $bres.Error; Show-NexBalloon $bres.Error 'Warning' }
                if ($bres.Sent -or $bres.Error) { $script:lastBackupError = $bres.Error }
            } catch { Write-NexLog ('Sicherung per Mail: ' + $_.Exception.Message) }
        }
        # 1.15: aktuelle Fehler fuer die Status-Meldung an die Webapp
        $ae = @()
        if ($res.Action -eq 'svError') { $ae += $res.Message }
        if ($sej) { $ae += $sej }
        foreach ($x in @($dres, $ro, $mres, $rres, $gres, $sres, $bres, $wres)) { if ($null -ne $x -and $x.Error) { $ae += [string]$x.Error } }
        Set-NexAppErrors $script:state $ae $script:cfg
        # 1.22: Fehler behoben (z. B. kurz kein Internet)? Gleich melden, damit die Webapp ihn nicht 15 Minuten lang rot zeigt
        if (-not [string]$script:state['errNow'] -and $script:state['repErr'] -eq $true -and ((Get-NexUnixNow) - (Get-NexLong $script:state['reportAt'])) -ge 60) { $script:reportNow = $true }
        # 1.22: Versionen der Spieler fuer die Webapp (Verwaltung)
        try { $vi = Get-NexVersInfo $res.Local ([string]$script:cfg.guild); if ($null -ne $vi) { $script:state['addonVers'] = $vi } } catch { }
        Save-NexState $script:state
        $script:errCount = 0
        if ($res.Action -ne 'none' -or $script:lastAction -ne 'none') { Write-NexLog ($res.Action + ': ' + $res.Message) }
        $script:lastAction = $res.Action
        $script:lastRes = $res
        Set-NexStatus $res.Message ($res.Action -eq 'svError')
        if ($res.Conflict) {
            $script:lastReport = $res.ReportPath
            Show-NexBalloon 'Konflikt: Spiel und Webapp wurden getrennt geändert. Es gilt der Webapp-Stand. Klicken für den Bericht.' 'Warning'
        } elseif ($res.Notify) {
            $script:lastReport = $null
            Show-NexBalloon ($res.Message + ' Im Spiel: /reload') 'Info'
        }
        $script:lastError = ''
    } catch {
        $msg = $_.Exception.Message
        $script:errCount++
        Write-NexLog ('Fehler: ' + $msg)
        Set-NexStatus ('Fehler: ' + $msg) $true
        try { Set-NexAppErrors $script:state @('Abgleich: ' + $msg) $script:cfg; Save-NexState $script:state } catch { }
        if ($msg -ne $script:lastError -and ($script:errCount -ge 3 -or $msg -match 'Passwort|API key|JWT')) {
            $script:lastError = $msg
            Show-NexBalloon ('Abgleich klappt nicht: ' + $msg) 'Error'
        }
    }
    # 1.15: Status an die Webapp melden (hoechstens alle 15 Minuten) - und sagen, wenn es eine neuere App gibt
    try {
        $rctx = @{ cfg = $script:cfg; state = $script:state; dataDir = $script:DataDir }
        $rep = Invoke-NexAppReport $rctx $script:AppVersion (New-NexAppInfo $script:cfg $script:state $script:mail) 0 -Force:([bool]$script:reportNow)
        $script:reportNow = $false
        if ($rep.Sent) {
            if ($rep.Newer -and [string]$script:state['newerShown'] -ne $rep.Latest) {
                $script:state['newerShown'] = $rep.Latest
                $by = ''; if ($rep.LatestBy) { $by = ' (läuft schon bei ' + $rep.LatestBy + ')' }
                if ((Get-NexUpdRole).Role -eq 'officer') { # 1.18: kommt per Auto-Update
                    Write-NexLog ('Es gibt eine neuere Companion-App: ' + $rep.Latest + $by + '. Sie kommt per Auto-Update, sobald sie bereitgestellt ist.')
                } else {
                    $nm = 'Es gibt eine neuere Companion-App: ' + $rep.Latest + $by + '. Das Update bekommst du vom Gildenleiter.'
                    Write-NexLog $nm; Show-NexBalloon $nm 'Info'
                }
            }
            Save-NexState $script:state
        }
    } catch { }
}

function Show-NexStatusBox {
    $lines = @()
    $lines += 'Status: ' + $script:statusText
    if ($script:statusAt) { $lines += 'Zuletzt geprüft: ' + $script:statusAt.ToString('dd.MM.yyyy HH:mm:ss') }
    if ($script:lastRes) {
        if ($null -ne $script:lastRes.LocalRev) { $lines += 'Stand im Spiel (zuletzt gespeichert): ' + $script:lastRes.LocalRev }
        if ($null -ne $script:lastRes.WebRev) { $lines += 'Stand in der Webapp: ' + $script:lastRes.WebRev }
    }
    $lines += ''
    $lines += 'WoW-Daten: ' + $script:cfg.svPath
    $lines += 'Addon-Ordner: ' + $script:cfg.addonPath
    $lines += 'Gilde: ' + $script:cfg.guild + '   Name: ' + $script:cfg.name
    # 1.15: Zugang, Webapp nur fuer Mitglieder, neuere Version
    $kn = [string]$script:state['keyName']
    if (([string]$script:cfg.password).StartsWith('nlk1.')) {
        $kl = 'Zugang: dein eigener Zugang'
        if ($kn) { $kl += ' („' + $kn + '“)' }
        $lines += $kl + ' – in der Webapp unter Verwaltung einzeln sperrbar'
    } elseif ($script:state['sharedOff'] -eq $true) {
        $lines += 'Zugang: gemeinsames Schreib-Passwort – in der Webapp ABGESCHALTET. Hol dir dort (Verwaltung) einen eigenen Verbindungscode.'
    } else { $lines += 'Zugang: gemeinsames Schreib-Passwort' }
    if ($script:state['membersOnly'] -eq $true) { $lines += 'Webapp: nur für Mitglieder (die App liest mit ihrem Zugang)' }
    $nw = $script:state['newer']
    $updLines = @(Get-NexUpdStatusLines) # 1.18
    if ($nw -is [System.Collections.IDictionary]) {
        $nwt = ' – Update beim Gildenleiter holen'
        if ($updLines.Count -gt 0 -and $updLines[0] -like 'Auto-Update: an*') { $nwt = ' – kommt per Auto-Update' }
        $lines += 'Neuere Version: ' + [string]$nw['v'] + ' (läuft bei ' + [string]$nw['by'] + ')' + $nwt
    }
    $lines += $updLines
    if ($script:cfg.discordRaid -eq $false) { $lines += 'Raid-Zusammenfassung: aus (fertige Raids werden als erledigt eingetragen, auch für die anderen Apps)' }
    elseif ($script:cfg.discordUrl) { $lines += 'Raid-Zusammenfassung: an (Discord-Webhook eingetragen)' }
    else { $lines += 'Raid-Zusammenfassung: kein Discord-Webhook eingetragen' }
    if (-not $script:cfg.discordMs) { $lines += 'Gilden-Meilensteine: aus' }
    elseif ($script:cfg.msUrl) { $lines += 'Gilden-Meilensteine: an (eigener Webhook)' }
    elseif ($script:cfg.discordUrl) { $lines += 'Gilden-Meilensteine: an (derselbe Kanal)' }
    else { $lines += 'Gilden-Meilensteine: an, aber kein Webhook eingetragen' }
    if (-not $script:cfg.discordSetups) { $lines += 'Raid-Setups in Discord: aus' }
    elseif ($script:cfg.setupUrl) { $lines += 'Raid-Setups in Discord: an (eigener Webhook)' + $(if ($script:cfg.discordSetupPing) { ', mit @-Erwähnungen' } else { '' }) }
    elseif ($script:cfg.discordUrl) { $lines += 'Raid-Setups in Discord: an (derselbe Kanal)' + $(if ($script:cfg.discordSetupPing) { ', mit @-Erwähnungen' } else { '' }) }
    else { $lines += 'Raid-Setups in Discord: an, aber kein Webhook eingetragen' }
    $sf = $script:state['setupsFeed']
    if ($sf -is [System.Collections.IDictionary]) { $lines += 'Raid-Setups fürs Spiel: ' + @($sf['list']).Count + ' veröffentlicht (Stand ' + (Format-NexDate (Get-NexLong $sf['at']) 'dd.MM. HH:mm') + ')' }
    $ra = Get-NexLong $script:state['rosterAt']
    if ($ra -gt 0) {
        $gl = 'Gildenliste: zuletzt hochgeladen ' + (Format-NexDate $ra 'dd.MM. HH:mm')
        if ($script:lastRoster) { $gl += ' (' + $script:lastRoster.Members + ' Mitglieder)' }
        $lines += $gl
    } else { $lines += 'Gildenliste: noch nicht hochgeladen (kommt von Offizieren mit NexLoot 0.29)' }
    $rcu = ConvertTo-NexMap $script:state['recipesUp'] # 1.9: Rezepte
    if ($rcu.Count -gt 0) {
        $rl = 'Rezepte: ' + $rcu.Count + ' Rezeptlisten in der Webapp'
        $rua = Get-NexLong $script:state['recipesUpAt']
        if ($rua -gt 0) { $rl += ' (zuletzt hochgeladen ' + (Format-NexDate $rua 'dd.MM. HH:mm') + ')' }
        $lines += $rl
    } else { $lines += 'Rezepte: noch keine hochgeladen (kommen von Spielern mit NexLoot 0.31, die ihr Berufsfenster öffnen)' }
    $gru = ConvertTo-NexMap $script:state['gearUp'] # 1.10: Ausruestung
    if ($gru.Count -gt 0) {
        $gl2 = 'Ausrüstung: von ' + $gru.Count + ' Spielern in der Webapp'
        $gua = Get-NexLong $script:state['gearUpAt']
        if ($gua -gt 0) { $gl2 += ' (zuletzt hochgeladen ' + (Format-NexDate $gua 'dd.MM. HH:mm') + ')' }
        $lines += $gl2
    } else { $lines += 'Ausrüstung: noch keine hochgeladen (kommt von Spielern mit NexLoot 0.35)' }
    $wa = Get-NexLong $script:state['wclOkAt'] # 1.17: Warcraft Logs
    if ($wa -gt 0) { $lines += 'Warcraft Logs: diese App holt die Logs für die Webapp (zuletzt ' + (Format-NexDate $wa 'dd.MM. HH:mm') + ')' }
    elseif ($script:lastWclError) { $lines += $script:lastWclError }
    if ($null -ne $script:mail -and $script:mail.on) {
        $bl = 'Sicherung per Mail: an ' + $script:mail.to + ', jeden Abend ab ' + $script:mail.hour + ' Uhr'
        $ba = Get-NexLong $script:state['backupAt']
        if ($ba -gt 0) { $bl += ' (zuletzt ' + (Format-NexDate $ba 'dd.MM. HH:mm') + ')' }
        $lines += $bl
    } else { $lines += 'Sicherung per Mail: aus' }
    $lines += ''
    $lines += 'WoW speichert die NexLoot-Daten beim Ausloggen und bei /reload. Neue Stände aus der Webapp'
    $lines += 'werden beim nächsten Einloggen bzw. /reload übernommen.'
    [void][System.Windows.Forms.MessageBox]::Show(($lines -join "`r`n"), 'NexLoot Companion ' + $script:AppVersion, 'OK', 'Information')
}

# ---------------------------------------------------------------------------------------------
# 1.18: Auto-Update (nexloot_app_update.sql). Der private Schluessel liegt nur beim Gildenleiter: mit Windows-
# Verschluesselung (DPAPI) in update-signing.key - nie im Verbindungscode, nie in Supabase, nie im Protokoll.
# ---------------------------------------------------------------------------------------------
function Get-NexUpdSignKeyPath { return Join-Path $script:DataDir 'update-signing.key' }

function Read-NexUpdSignKey {
    $p = Get-NexUpdSignKeyPath
    if (-not (Test-Path -LiteralPath $p)) { return '' }
    try {
        $s = ([System.IO.File]::ReadAllText($p, $script:NexUtf8)).Trim()
        if ($s.StartsWith('dpapi:')) {
            $x = Unprotect-NexSecret $s
            if ($x -match '^<RSAKeyValue>.*<D>.*</RSAKeyValue>$') { return $x }
        }
    } catch { }
    if (-not $script:updKeyWarned) { $script:updKeyWarned = $true; Write-NexLog 'Auto-Update: Der private Schlüssel ist hier nicht lesbar (anderer Windows-Benutzer?).' }
    return ''
}

function Save-NexUpdSignKey([string] $Xml) {
    $s = Protect-NexSecret $Xml
    if (-not $s.StartsWith('dpapi:')) { throw 'Die Windows-Verschlüsselung ist hier nicht verfügbar - der Schlüssel wird nicht ungeschützt gespeichert.' }
    Write-NexFileAtomic (Get-NexUpdSignKeyPath) $s
}

function Get-NexUpdBy {
    $n = ''
    if ($script:cfg) { $n = ConvertTo-NexUpdText ([string]$script:cfg.name) }
    if ($n) { return $n }
    return 'Gildenleiter'
}

# Rolle dieser App: publisher (hat den privaten Schluessel), officer (hat update-key.txt), off
function Get-NexUpdRole {
    $priv = Read-NexUpdSignKey
    if ($priv) {
        $pub = Get-NexUpdPublicFromPrivate $priv
        return @{ Role = 'publisher'; Private = $priv; Public = $pub; Fp = (Get-NexUpdFingerprint $pub); Key = (Read-NexUpdKey $script:AppDir) }
    }
    $k = Read-NexUpdKey $script:AppDir
    if ($null -ne $k) { return @{ Role = 'officer'; Key = $k; Fp = $k.Fp } }
    return @{ Role = 'off' }
}

# Beim Gildenleiter: update-key.txt im App-Ordner passend zum eigenen Schluessel halten (z. B. nach einer neuen
# Version in einem neuen Ordner - die ZIP fuer die Offiziere braucht sie)
function Sync-NexUpdKeyFile($Role) {
    if ($Role.Role -ne 'publisher') { return }
    if ($null -ne $Role.Key -and $Role.Key.Public -eq $Role.Public) { return }
    try { Write-NexUpdKey $script:AppDir $Role.Public (Get-NexUpdBy); $Role.Key = Read-NexUpdKey $script:AppDir }
    catch { Write-NexLog ('Auto-Update: update-key.txt nicht geschrieben: ' + $_.Exception.Message) }
}

function Set-NexUpdError([string] $Msg, [bool] $Balloon = $true) {
    if ($Msg -and $Msg -ne $script:lastUpdError) { Write-NexLog $Msg; if ($Balloon) { Show-NexBalloon $Msg 'Warning' } }
    $script:lastUpdError = $Msg
}

# Alle 30 Minuten (das erste Mal gut eine Minute nach dem Start): bereitstellen (Gildenleiter) bzw. nach einem
# Update sehen und es installieren (Offiziere)
function Invoke-NexUpdTick([switch] $Force, [switch] $Manual) {
    $now = [DateTime]::Now
    if (-not $Force -and $null -ne $script:updNext -and $now -lt $script:updNext) { return }
    $script:updNext = $now.AddMinutes(30)
    if (-not $script:cfg -or -not $script:cfg.url -or -not $script:cfg.guild) { return }
    if ($Manual) { $script:lastUpdError = '' }
    $role = Get-NexUpdRole
    try {
        if ($role.Role -eq 'publisher') {
            Sync-NexUpdKeyFile $role
            # Bereitgestellt wird nur, was hier laeuft. Liegt im App-Ordner eine neuere Version (neue Dateien kopiert),
            # startet die App neu - sobald die Dateien eine Minute ruhen und keine Syntaxfehler haben.
            $dv = Get-NexUpdFileVersion ([System.IO.File]::ReadAllBytes((Join-Path $script:AppDir 'NexLootCompanion.ps1')))
            if ($dv -ne $script:AppVersion) {
                if (-not (Test-NexNewerVersion $dv $script:AppVersion)) { Set-NexUpdError ('Auto-Update: Im App-Ordner liegt Version ' + $dv + ', es läuft ' + $script:AppVersion + ' - nichts bereitgestellt.'); return }
                if (-not (Test-NexUpdFilesStable $script:AppDir 60)) { $script:updNext = $now.AddMinutes(2); return }
                $se = Test-NexUpdScripts $script:AppDir @('NexLootCompanion.ps1', 'NexLootCore.ps1')
                if ($se) { Set-NexUpdError ('Auto-Update: Version ' + $dv + ' im App-Ordner hat einen Fehler - kein Neustart. ' + $se); return }
                Write-NexLog ('Auto-Update: Im App-Ordner liegt Version ' + $dv + ' (läuft: ' + $script:AppVersion + ') - die App startet neu und stellt sie dann bereit.')
                $script:state['updFrom'] = $script:AppVersion
                Save-NexState $script:state
                Restart-NexApp
                return
            }
            $r = Invoke-NexUpdPublish $script:cfg $script:AppDir $role.Private (Get-NexUpdBy) 0 (Get-NexLong $script:state['updForceAt'])
            if ($r.Forced) { $script:state['updForceAt'] = Get-NexUnixNow }
            if ($r.Latest) { $script:state['updPub'] = $r.Latest }
            Save-NexState $script:state
            if ($r.Published) { Write-NexLog $r.Message; Show-NexBalloon $r.Message 'Info' }
            elseif ($Manual -and -not $r.Error -and $r.Latest) { Show-NexBalloon ('Auto-Update: Version ' + $r.Latest + ' ist für die Offiziere bereitgestellt.') 'Info' }
            Set-NexUpdError $r.Error
        } elseif ($role.Role -eq 'officer') {
            $u = Get-NexUpdUpdate $script:cfg $role.Key $script:AppVersion ([string]$script:state['updBad'])
            if ($u.Status -eq 'ready') { Install-NexUpdAndRestart $u; return }
            if ($u.Status -eq 'bad') {
                if ($u.Error) {
                    $script:state['updBad'] = $u.Sig.Substring(0, [Math]::Min(24, $u.Sig.Length))
                    Save-NexState $script:state
                    Set-NexUpdError $u.Error
                }
            } elseif ($u.Status -eq 'error') { Set-NexUpdError $u.Error ([bool]$Manual) }
            else {
                Set-NexUpdError ''
                if ($Manual) {
                    if ($u.Status -eq 'none') { Show-NexBalloon ('Auto-Update: ' + $role.Key.By + ' hat noch keine Version bereitgestellt.') 'Info' }
                    else { Show-NexBalloon ('Auto-Update: Du hast die neueste Version (' + $script:AppVersion + ').') 'Info' }
                }
            }
        } elseif ($Manual) {
            Show-NexBalloon 'Auto-Update ist aus: Die Datei update-key.txt fehlt (kommt mit der ZIP vom Gildenleiter).' 'Info'
        }
    } catch {
        $m = [string]$_.Exception.Message
        if (Test-NexMissingRpc $m 'nexloot_app_') {
            $script:updNext = $now.AddHours(6)
            Set-NexUpdError 'Auto-Update: In Supabase fehlt noch nexloot_app_update.sql (einmal im SQL Editor ausführen).' ($role.Role -eq 'publisher' -or $Manual)
        } else { Set-NexUpdError ('Auto-Update: ' + $m) ([bool]$Manual) }
    }
}

function Install-NexUpdAndRestart($u) {
    $err = Install-NexUpdFiles $script:AppDir $u.Files (Join-Path $script:DataDir 'update')
    if ($err) { Set-NexUpdError ('Auto-Update ' + $u.Version + ': ' + $err); return }
    Write-NexLog ('Auto-Update: Version ' + $u.Version + ' installiert (vorher ' + $script:AppVersion + '), die App startet neu.')
    $script:state['updFrom'] = $script:AppVersion
    $script:state.Remove('updBad')
    Save-NexState $script:state
    Restart-NexApp
}

# Neu starten: die neue Version wartet, bis diese beendet ist (NEXLOOT_RESTART, siehe Start)
function Restart-NexApp {
    $ok = $false
    try {
        $env:NEXLOOT_RESTART = '1'
        $l = Get-NexLaunch
        Start-Process -FilePath $l.File -ArgumentList $l.Args -WorkingDirectory $script:AppDir -WindowStyle Hidden
        $ok = $true
    } catch {
        Write-NexLog ('Neustart: ' + $_.Exception.Message)
    } finally { Remove-Item Env:NEXLOOT_RESTART -ErrorAction SilentlyContinue }
    if (-not $ok) {
        Show-NexBalloon 'Update installiert - bitte die App einmal neu starten (Rechtsklick → Beenden, dann „NexLoot Companion starten“).' 'Warning'
        return
    }
    $script:restarting = $true
    $script:timer.Stop(); $script:ni.Visible = $false; [System.Windows.Forms.Application]::Exit()
}

# ZIP fuer die Offiziere auf dem Desktop: die App-Dateien, update-key.txt und eine Anleitung (keine Passwoerter)
function New-NexUpdZip {
    $role = Get-NexUpdRole
    if ($role.Role -ne 'publisher') { throw 'Auto-Update ist noch nicht eingerichtet.' }
    Sync-NexUpdKeyFile $role
    $files = Read-NexUpdAppFiles $script:AppDir
    $ver = Get-NexUpdFileVersion ([byte[]]$files['NexLootCompanion.ps1'])
    if (-not $ver) { throw 'Die Version der App ist nicht zu erkennen.' }
    $desk = [Environment]::GetFolderPath('Desktop')
    if (-not $desk -or -not (Test-Path -LiteralPath $desk)) { $desk = $script:DataDir }
    $base = 'NexLoot-Companion-' + $ver + '-Offiziere'
    $zip = Join-Path $desk ($base + '.zip')
    $i = 2
    while (Test-Path -LiteralPath $zip) { $zip = Join-Path $desk ($base + ' (' + $i + ').zip'); $i++ }
    $tmp = Join-Path $script:DataDir ('zip-' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss'))
    $dir = Join-Path $tmp ('Companion-App ' + $ver)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    try {
        foreach ($n in @($files.Keys)) { [System.IO.File]::WriteAllBytes((Join-Path $dir $n), [byte[]]$files[$n]) }
        [System.IO.File]::Copy((Join-Path $script:AppDir $script:NexUpdKeyFile), (Join-Path $dir $script:NexUpdKeyFile), $true)
        [System.IO.File]::WriteAllText((Join-Path $dir 'LIES MICH.txt'), (New-NexUpdReadme $ver (Get-NexUpdBy) $role.Fp), (New-Object System.Text.UTF8Encoding($true)))
        try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop } catch { }
        [System.IO.Compression.ZipFile]::CreateFromDirectory($tmp, $zip)
    } finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force } catch { } }
    return $zip
}

function Invoke-NexUpdZipMenu {
    try { $zip = New-NexUpdZip }
    catch {
        [void][System.Windows.Forms.MessageBox]::Show('ZIP erstellen hat nicht geklappt: ' + $_.Exception.Message, 'NexLoot Companion – Auto-Update', 'OK', 'Error')
        return
    }
    Write-NexLog ('Auto-Update: ZIP für die Offiziere erstellt: ' + $zip)
    Show-NexBalloon ('ZIP für die Offiziere erstellt: ' + [System.IO.Path]::GetFileName($zip) + ' (auf dem Desktop). Nur privat weitergeben.') 'Info'
    try { Start-Process explorer.exe ('/select,"' + $zip + '"') } catch { }
}

function Invoke-NexUpdSetupMenu {
    $title = 'NexLoot Companion – Auto-Update'
    $role = Get-NexUpdRole
    if ($role.Role -eq 'publisher') { Invoke-NexUpdZipMenu; return }
    if ($role.Role -eq 'officer') {
        $q = 'Bei dir kommen die Updates von ' + $role.Key.By + ' (Schlüssel ' + $role.Fp + ').' + "`r`n`r`n" +
             'Erstellst du einen eigenen Schlüssel, stellst ab jetzt DU die Updates bereit: Die anderen Offiziere bekommen sie dann nur noch, ' +
             'wenn sie einmal deine ZIP installieren - und du bekommst keine mehr von ' + $role.Key.By + '.' + "`r`n`r`n" +
             'Nur machen, wenn du ab jetzt die Updates verteilst (z. B. als neuer Gildenleiter). Eigenen Schlüssel erstellen?'
        if ([System.Windows.Forms.MessageBox]::Show($q, $title, 'YesNo', 'Warning', 'Button2') -ne 'Yes') { return }
    } else {
        $q = 'Auto-Update für die Companion-App der Offiziere einrichten?' + "`r`n`r`n" +
             '• Deine App erstellt einen Schlüssel. Der geheime Teil bleibt verschlüsselt auf diesem PC (nur dein Windows-Benutzer kann ihn lesen).' + "`r`n" +
             '• Auf deinem Desktop entsteht eine ZIP für die Offiziere. Die schickst du ihnen einmal privat; sie installieren sie wie ein normales Update.' + "`r`n" +
             '• Danach installierst du neue Versionen nur noch bei dir. Deine App stellt sie unterschrieben über Supabase bereit, ' +
             'und die Apps der Offiziere aktualisieren sich selbst (innerhalb von etwa 30 Minuten).' + "`r`n`r`n" +
             'Das macht nur einer in der Gilde - normalerweise der Gildenleiter. Vorher in Supabase einmal nexloot_app_update.sql ausführen.'
        if ([System.Windows.Forms.MessageBox]::Show($q, $title, 'YesNo', 'Question') -ne 'Yes') { return }
    }
    $zip = ''
    try {
        $kp = New-NexUpdKeyPair
        Save-NexUpdSignKey $kp.Private
        Write-NexUpdKey $script:AppDir $kp.Public (Get-NexUpdBy)
        $fp = Get-NexUpdFingerprint $kp.Public
        $kp = $null
        $script:state.Remove('updForceAt')
        Save-NexState $script:state
        Write-NexLog ('Auto-Update: Schlüssel erstellt (Fingerabdruck ' + $fp + ')')
        $zip = New-NexUpdZip
        Write-NexLog ('Auto-Update: ZIP für die Offiziere erstellt: ' + $zip)
    } catch {
        Write-NexLog ('Auto-Update einrichten: ' + $_.Exception.Message)
        [void][System.Windows.Forms.MessageBox]::Show('Auto-Update einrichten hat nicht geklappt: ' + $_.Exception.Message, $title, 'OK', 'Error')
        return
    }
    $script:lastUpdError = ''
    Invoke-NexUpdTick -Force
    $msg = 'Fertig. Die ZIP für die Offiziere liegt auf deinem Desktop:' + "`r`n" + [System.IO.Path]::GetFileName($zip) + "`r`n`r`n" +
           'So geht es weiter:' + "`r`n" +
           '1. Schick die ZIP einmal privat an die Offiziere (z. B. als Discord-Nachricht). Sie enthält keine Passwörter.' + "`r`n" +
           '2. Sie beenden ihre App, kopieren die Dateien aus der ZIP in ihren Companion-App-Ordner (ersetzen) und starten sie wieder.' + "`r`n" +
           '3. Ab dann installierst du neue Versionen nur bei dir - die Apps der Offiziere holen sie sich selbst.' + "`r`n`r`n" +
           'Schlüssel-Fingerabdruck: ' + $fp + ' (steht auch bei den Offizieren unter „Status anzeigen“).'
    if ($script:lastUpdError) { $msg += "`r`n`r`n" + 'Achtung: ' + $script:lastUpdError }
    [void][System.Windows.Forms.MessageBox]::Show($msg, $title, 'OK', 'Information')
    try { Start-Process explorer.exe ('/select,"' + $zip + '"') } catch { }
}

function Update-NexUpdMenu {
    $role = Get-NexUpdRole
    if ($role.Role -eq 'publisher') {
        $t = 'Du stellst die Updates bereit'
        if ($script:state['updPub']) { $t += ' (' + [string]$script:state['updPub'] + ')' }
        $script:miUpdInfo.Text = $t
    } elseif ($role.Role -eq 'officer') { $script:miUpdInfo.Text = 'An – Updates von ' + $role.Key.By }
    else { $script:miUpdInfo.Text = 'Aus (update-key.txt fehlt)' }
    $script:miUpdNow.Visible = ($role.Role -ne 'off')
    $script:miUpdZip.Visible = ($role.Role -eq 'publisher')
    $script:miUpdSetup.Visible = ($role.Role -ne 'publisher')
    if ($role.Role -eq 'officer') { $script:miUpdSetup.Text = 'Selbst bereitstellen (neuer Schlüssel) …' } else { $script:miUpdSetup.Text = 'Einrichten (nur Gildenleiter) …' }
}

function Get-NexUpdStatusLines {
    $role = Get-NexUpdRole
    $l = @()
    if ($role.Role -eq 'publisher') {
        $s = 'Auto-Update: Du stellst die App für die Offiziere bereit (Schlüssel ' + $role.Fp + ')'
        if ($script:state['updPub']) { $s += ' – bereitgestellt: ' + [string]$script:state['updPub'] }
        $l += $s
    } elseif ($role.Role -eq 'officer') { $l += 'Auto-Update: an – Updates von ' + $role.Key.By + ' (Schlüssel ' + $role.Fp + ')' }
    else { $l += 'Auto-Update: aus (update-key.txt fehlt – kommt mit der ZIP vom Gildenleiter)' }
    if ($script:lastUpdError) { $l += $script:lastUpdError }
    return $l
}

function Start-NexTray {
    $script:iconOk = New-NexIcon ([System.Drawing.Color]::FromArgb(255, 255, 209, 0))
    $script:iconErr = New-NexIcon ([System.Drawing.Color]::FromArgb(255, 220, 60, 60))
    $script:ni = New-Object System.Windows.Forms.NotifyIcon
    $script:ni.Icon = $script:iconOk
    $script:ni.Text = 'NexLoot Companion'
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $script:miStatus = New-Object System.Windows.Forms.ToolStripMenuItem 'Startet …'
    $script:miStatus.Enabled = $false
    [void]$menu.Items.Add($script:miStatus)
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Jetzt abgleichen'
    $mi.Add_Click({ Invoke-NexTick -Force }); [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Status anzeigen'
    $mi.Add_Click({ Show-NexStatusBox }); [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Letzten Raid nach Discord senden'
    $mi.Add_Click({
        if (-not $script:cfg.discordUrl) { Show-NexBalloon 'Kein Discord-Webhook eingetragen (Einstellungen).' 'Warning'; return }
        $t = $null; if ($script:lastRes) { $t = $script:lastRes.Target }
        $last = $null
        if ($null -ne $t) { foreach ($e in $t['sessions']) { if ((Get-NexLong $e['stop']) -gt 0 -and ($null -eq $last -or (Get-NexLong $e['stop']) -gt (Get-NexLong $last['stop']))) { $last = $e } } }
        if ($null -eq $last) { Show-NexBalloon 'Noch kein beendeter Raid bekannt.' 'Info'; return }
        $r = Send-NexDiscordAll $script:cfg.discordUrl (New-NexDiscordMessages $t $last ([string]$script:cfg.webUrl))
        if ($r.Ok) { Show-NexBalloon ('Discord: „' + [string]$last['name'] + '“ gesendet.') 'Info' } else { Show-NexBalloon $r.Message 'Warning' }
    })
    [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Webapp öffnen'
    $mi.Add_Click({ if ($script:cfg.webUrl) { Start-Process $script:cfg.webUrl } else { Show-NexBalloon 'Keine Webapp-Adresse eingetragen (Einstellungen).' } })
    [void]$menu.Items.Add($mi)
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Einstellungen …'
    $mi.Add_Click({
        $r = Show-NexSetup $script:raw
        if ($null -ne $r) {
            $script:raw = $r; Save-NexConfig $r; $script:cfg = Get-NexCfg $r; $script:mail = Get-NexMailCfg $r
            $keep = New-Object System.Collections.Specialized.OrderedDictionary
            foreach ($k in @('backupSlot', 'backupAt', 'decayDone', 'decayBy', 'appId', 'newerShown', 'updBad', 'updPub', 'updForceAt')) { if ($script:state.Contains($k)) { $keep[$k] = $script:state[$k] } }
            $script:state = $keep
            $script:reportNow = $true
            Invoke-NexTick -Force
        }
    })
    [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Sicherung per Mail …'
    $mi.Add_Click({
        $r = Show-NexBackupSetup $script:raw
        if ($null -ne $r) {
            $script:raw = $r; Save-NexConfig $r; $script:mail = Get-NexMailCfg $r
            if ($script:mail.on) { Show-NexBalloon ('Sicherung per Mail ist an: jeden Abend ab ' + $script:mail.hour + ' Uhr an ' + $script:mail.to + '.') 'Info' }
            Invoke-NexTick -Force
        }
    })
    [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Sicherung jetzt per Mail senden'
    $mi.Add_Click({
        if ($null -eq $script:mail -or -not $script:mail.to) { Show-NexBalloon 'Sicherung per Mail ist noch nicht eingerichtet (Rechtsklick → Sicherung per Mail …).' 'Warning'; return }
        $ctx = @{ cfg = $script:cfg; state = $script:state; dataDir = $script:DataDir }
        $b = Invoke-NexBackup $ctx $script:mail -Force
        if ($b.Sent) { Write-NexLog $b.Message; Show-NexBalloon $b.Message 'Info'; Save-NexState $script:state } else { Write-NexLog $b.Error; Show-NexBalloon $b.Error 'Warning' }
    })
    [void]$menu.Items.Add($mi)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Verbindungscode für andere Offiziere kopieren'
    $mi.Add_Click({
        # 1.15: Mit eigenem Zugang ist das dein persoenlicher Code - andere Offiziere bekommen in der Webapp einen eigenen
        if (([string]$script:cfg.password).StartsWith('nlk1.')) {
            $q = 'Du benutzt deinen eigenen Zugang. Wer diesen Code bekommt, schreibt mit deinem Zugang – und sperrt ihn jemand, ' +
                 'geht er auch bei ihm nicht mehr.' + "`r`n`r`n" + 'Besser: In der Webapp unter Verwaltung → Zugänge für den anderen Offizier einen eigenen Code anlegen.' +
                 "`r`n`r`n" + 'Trotzdem kopieren?'
            if ([System.Windows.Forms.MessageBox]::Show($q, 'NexLoot Companion', 'YesNo', 'Warning') -ne 'Yes') { return }
        }
        [System.Windows.Forms.Clipboard]::SetText((New-NexConnectionCode $script:raw))
        Show-NexBalloon 'Verbindungscode kopiert. Nur privat weitergeben – er enthält das Schreib-Passwort!' 'Warning'
    })
    [void]$menu.Items.Add($mi)
    # 1.18: Auto-Update
    $script:miUpd = New-Object System.Windows.Forms.ToolStripMenuItem 'Auto-Update'
    $script:miUpdInfo = New-Object System.Windows.Forms.ToolStripMenuItem 'Auto-Update'
    $script:miUpdInfo.Enabled = $false
    [void]$script:miUpd.DropDownItems.Add($script:miUpdInfo)
    [void]$script:miUpd.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $script:miUpdNow = New-Object System.Windows.Forms.ToolStripMenuItem 'Jetzt prüfen'
    $script:miUpdNow.Add_Click({ Invoke-NexUpdTick -Force -Manual })
    [void]$script:miUpd.DropDownItems.Add($script:miUpdNow)
    $script:miUpdZip = New-Object System.Windows.Forms.ToolStripMenuItem 'ZIP für die Offiziere erstellen'
    $script:miUpdZip.Add_Click({ Invoke-NexUpdZipMenu })
    [void]$script:miUpd.DropDownItems.Add($script:miUpdZip)
    $script:miUpdSetup = New-Object System.Windows.Forms.ToolStripMenuItem 'Einrichten (nur Gildenleiter) …'
    $script:miUpdSetup.Add_Click({ Invoke-NexUpdSetupMenu })
    [void]$script:miUpd.DropDownItems.Add($script:miUpdSetup)
    $script:miUpd.Add_DropDownOpening({ try { Update-NexUpdMenu } catch { } })
    [void]$menu.Items.Add($script:miUpd)
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Protokoll öffnen'
    $mi.Add_Click({ if (Test-Path -LiteralPath $script:LogPath) { Start-Process notepad.exe ('"' + $script:LogPath + '"') } })
    [void]$menu.Items.Add($mi)
    $script:miAuto = New-Object System.Windows.Forms.ToolStripMenuItem 'Mit Windows starten'
    $script:miAuto.Checked = Test-NexAutostart
    $script:miAuto.Add_Click({ try { Set-NexAutostart (-not $script:miAuto.Checked); $script:miAuto.Checked = Test-NexAutostart } catch { Show-NexBalloon $_.Exception.Message 'Error' } })
    [void]$menu.Items.Add($script:miAuto)
    [void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem 'Beenden'
    $mi.Add_Click({ $script:timer.Stop(); $script:ni.Visible = $false; [System.Windows.Forms.Application]::Exit() })
    [void]$menu.Items.Add($mi)
    $script:ni.ContextMenuStrip = $menu
    $script:ni.Add_DoubleClick({ Show-NexStatusBox })
    $script:ni.Add_BalloonTipClicked({ if ($script:lastReport -and (Test-Path -LiteralPath $script:lastReport)) { Start-Process notepad.exe ('"' + $script:lastReport + '"') } })
    $script:ni.Visible = $true

    $script:lastSvMtime = -1L
    $script:svChangedAt = $null
    $script:lastSync = [DateTime]::MinValue
    $script:lastAction = ''
    $script:errCount = 0
    $script:lastError = ''
    $script:lastDiscordError = ''
    $script:lastBackupError = ''
    $script:lastSetupError = ''
    $script:lastWclError = ''
    $script:wclLogged = $false
    $script:reportNow = $true
    $script:lastUpdError = '' # 1.18: Auto-Update
    $script:restarting = $false
    $script:updNext = [DateTime]::Now.AddSeconds(75)
    $script:timer = New-Object System.Windows.Forms.Timer
    $script:timer.Interval = 3000
    $script:timer.Add_Tick({ Invoke-NexTick })
    $script:timer.Start()
    $uf = [string]$script:state['updFrom']
    if ($uf) { # 1.18: gerade per Auto-Update neu gestartet
        $script:state.Remove('updFrom')
        try { Save-NexState $script:state } catch { }
        $um = 'Automatisch aktualisiert: Version ' + $uf + ' → ' + $script:AppVersion + '. Läuft wieder im Hintergrund.'
        Write-NexLog $um; Show-NexBalloon $um
    } else { Show-NexBalloon 'Läuft im Hintergrund (Symbol unten rechts). Rechtsklick für das Menü.' }
    Invoke-NexTick -Force
    [System.Windows.Forms.Application]::Run()
    $script:ni.Dispose()
}

# ---------------------------------------------------------------------------------------------
# Start
# ---------------------------------------------------------------------------------------------
if ($NoUi) { return }

# 1.6.2: falls doch ein Konsolenfenster offen ist (Start ohne die .bat), es verstecken
try {
    Add-Type -Namespace NexLoot -Name Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h, int c);' -ErrorAction Stop
    $cw = [NexLoot.Win]::GetConsoleWindow()
    if ($cw -ne [System.IntPtr]::Zero) { [void][NexLoot.Win]::ShowWindow($cw, 0) }
} catch { }
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\NexLootCompanion', [ref]$created)
# 1.18: Nach einem Auto-Update startet die neue Version, waehrend die alte noch endet - dann kurz warten
if (-not $created -and $env:NEXLOOT_RESTART -eq '1') {
    try { $created = $mutex.WaitOne(60000) } catch [System.Threading.AbandonedMutexException] { $created = $true }
}
if ($env:NEXLOOT_RESTART) { Remove-Item Env:NEXLOOT_RESTART -ErrorAction SilentlyContinue }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
if (-not $created) {
    $hint = 'Die NexLoot Companion-App läuft schon (Symbol unten rechts in der Taskleiste).'
    if ($Setup) { $hint += ' Die Einstellungen öffnest du dort mit Rechtsklick → Einstellungen …' }
    [void][System.Windows.Forms.MessageBox]::Show($hint, 'NexLoot Companion', 'OK', 'Information')
    return
}
try {
    $script:raw = Read-NexConfig
    if ($null -eq $script:raw -or $Setup) {
        $r = Show-NexSetup $script:raw
        if ($null -eq $r) { return }
        $script:raw = $r
        Save-NexConfig $r
    }
    $script:cfg = Get-NexCfg $script:raw
    $script:mail = Get-NexMailCfg $script:raw
    $script:state = Read-NexState
    # 1.6.2: Autostart-Verknuepfung aus aelteren Versionen auf den unsichtbaren Start umstellen
    try { if (Test-NexAutostart) { Set-NexAutostart $true } } catch { Write-NexLog ('Autostart: ' + $_.Exception.Message) }
    Write-NexLog ('Start (Version ' + $script:AppVersion + ')')
    Start-NexTray
} catch {
    Write-NexLog ('Abbruch: ' + $_.Exception.Message)
    [void][System.Windows.Forms.MessageBox]::Show('NexLoot Companion: ' + $_.Exception.Message, 'NexLoot Companion', 'OK', 'Error')
} finally {
    if ($created) { try { $mutex.ReleaseMutex() } catch { } }
    $mutex.Dispose()
}
