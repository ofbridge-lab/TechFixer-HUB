<#
    Update-Manifest.ps1
    -------------------
    Robot de mise a jour du manifeste versions.json du TechFixer Hub.
    Pilote par les donnees : chaque outil ayant un bloc "resolve" est resolu automatiquement.
    Ajouter un outil = ajouter un bloc "resolve" (AUCUN changement de code).

    Types de resolveur supportes :
      - github     : liste TOUTES les releases, ignore prerelease/draft, prend le plus haut numero
                     (repo, assetRx, [versionRx], [includePrerelease])
      - redirect   : HEAD une URL "toujours-derniere", lit la version dans le nom du fichier final
                     (url, versionRx)  -> dl reste l'URL stable
      - scrape     : GET une page, regex version (+ lien optionnel)
                     (url, versionRx, [linkRx])
      - majorgeeks : version depuis le <title> de la page de detail ; dl = page getmirror
                     (detail, mirror). Le telechargement se fait en 2 temps cote hub (dlVia=majorgeeks).
      - winget     : suit le manifeste winget-pkgs (microsoft/winget-pkgs) du paquet : liste les dossiers
                     de version, prend le plus haut, lit le .installer.yaml -> InstallerUrl (+ sha256).
                     Auto-suivant : winget-pkgs est maintenu par la communaute a chaque nouvelle version.
                     (package="Editeur.NomPaquet", [arch]="x64" par defaut)
      - template   : scrape une page pour la version, puis construit l'URL via un gabarit {version}.
                     Pour les editeurs a URL previsible mais sans version-less alias.
                     (versionUrl, versionRx, urlTemplate avec "{version}")

    Compatible Windows PowerShell 5.1 ET PowerShell 7 (utilise curl pour les redirections).
    Sur GitHub Actions : renseigner $env:GITHUB_TOKEN pour eviter le rate-limit de l'API.

    Usage : ./scripts/Update-Manifest.ps1 -ManifestPath versions.json
#>
[CmdletBinding()]
param(
    [string]$ManifestPath = 'versions.json'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$UA = 'TechFixer-Manifest-Bot/1.0'

# --- version -> cle comparable [version] (jusqu'a 4 segments) ------------------------------
function Get-VersionKey([string]$v) {
    $nums = [regex]::Matches($v, '\d+') | ForEach-Object { [int]$_.Value }
    if (-not $nums) { return [version]'0.0' }
    $nums = @($nums)
    while ($nums.Count -lt 2) { $nums += 0 }
    if ($nums.Count -gt 4) { $nums = $nums[0..3] }
    return [version]($nums -join '.')
}

# --- extrait la version depuis un texte via regex (concatene les groupes captures) ---------
function Extract-Version([string]$text, [string]$rx) {
    if ([string]::IsNullOrWhiteSpace($rx)) { $rx = '\d+(?:\.\d+)+' }
    $m = [regex]::Match($text, $rx)
    if (-not $m.Success) { return $null }
    $groups = @()
    for ($i = 1; $i -lt $m.Groups.Count; $i++) { if ($m.Groups[$i].Success) { $groups += $m.Groups[$i].Value } }
    if ($groups.Count -gt 0) { return ($groups -join '.') }
    return $m.Value
}

# --- HEAD via curl : renvoie @{ Final=<url finale>; FileName=<nom> } ------------------------
function Resolve-Redirect([string]$url) {
    $browserUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
    # Windows : curl.exe (curl seul est un alias de Invoke-WebRequest en PS 5.1) ; Linux (runner GitHub) : curl
    $curlCmd = if ($env:OS -eq 'Windows_NT') { 'curl.exe' } else { 'curl' }
    $headers = & $curlCmd -sIL -A $browserUa --connect-timeout 15 --max-time 40 $url 2>$null
    $final = $url; $cd = $null
    foreach ($line in $headers) {
        if ($line -match '^[Ll]ocation:\s*(.+?)\s*$') { $final = $Matches[1] }
        if ($line -match '^[Cc]ontent-[Dd]isposition:.*filename\*?=(?:UTF-8'''')?"?([^";]+)"?') { $cd = $Matches[1] }
    }
    $fname = if ($cd) { $cd.Trim('"') } else { [IO.Path]::GetFileName(($final -split '\?')[0]) }
    return @{ Final = $final; FileName = $fname }
}

function New-Headers {
    $h = @{ 'User-Agent' = $UA; 'Accept' = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $h['Authorization'] = "Bearer $($env:GITHUB_TOKEN)" }
    return $h
}

# En-tetes navigateur realiste pour les sites tiers (scrape/majorgeeks/template/redirect) :
# un UA "bot" declenche le blocage anti-bot de certains editeurs (ex. hwinfo.com -> 403).
$script:BrowserUA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
function New-BrowserHeaders {
    return @{ 'User-Agent' = $script:BrowserUA; 'Accept' = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' }
}

# ------------------------------------------------------------------------------------------
if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "Manifeste introuvable : $ManifestPath" }
$manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
$changed = $false
$report = New-Object System.Collections.Generic.List[object]

# Entrees a resoudre : les outils, puis "_hub" (mise a jour du hub lui-meme).
# "_hub" se suit tout seul : sans bloc "resolve", il est lu dans la derniere release publiee du depot
# (asset TechFixHUB.exe, empreinte SHA-256 obligatoire). Publier la release suffit.
$items = @($manifest.tools.PSObject.Properties | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Value = $_.Value } })
if ($manifest.PSObject.Properties['_hub'] -and $manifest._hub) {
    if (-not $manifest._hub.PSObject.Properties['resolve']) {
        $hubRepo = if ($env:GITHUB_REPOSITORY) { $env:GITHUB_REPOSITORY } else { 'ofbridge-lab/TechFixer-HUB' }
        $manifest._hub | Add-Member -NotePropertyName resolve -NotePropertyValue ([pscustomobject]@{
            type = 'github'; repo = $hubRepo; assetRx = '^TechFixHUB\.exe$'; versionRx = '[Vv](\d+\.\d+\.\d+)'
            requireSha = $true; notesFromRelease = $true
        })
    }
    $items += [pscustomobject]@{ Name = '_hub'; Value = $manifest._hub }
}

foreach ($it in $items) {
    $id = $it.Name
    $tool = $it.Value
    $r = $tool.resolve
    if (-not $r) { continue }

    $newLatest = $null; $newDl = $null; $newDlVia = $null; $newSha = $null; $newNotes = $null; $err = $null
    try {
        switch ($r.type) {
            'github' {
                $rels = Invoke-RestMethod -Uri "https://api.github.com/repos/$($r.repo)/releases?per_page=30" -Headers (New-Headers) -TimeoutSec 40
                $bestKey = [version]'0.0'; $bestAsset = $null; $bestRel = $null
                foreach ($rel in $rels) {
                    if ($rel.draft) { continue }
                    if ($rel.prerelease -and -not $r.includePrerelease) { continue }
                    $src = if ($rel.tag_name) { [string]$rel.tag_name } else { [string]$rel.name }
                    $ver = Extract-Version $src $r.versionRx
                    if (-not $ver) { $ver = Extract-Version ([string]$rel.name) $r.versionRx }
                    if (-not $ver) { continue }
                    $asset = $rel.assets | Where-Object { $_.name -match $r.assetRx } | Select-Object -First 1
                    if (-not $asset) { continue }
                    $key = Get-VersionKey $ver
                    if ($key -gt $bestKey) { $bestKey = $key; $newLatest = $ver; $newDl = $asset.browser_download_url; $bestAsset = $asset; $bestRel = $rel }
                }
                if (-not $newLatest) { throw 'aucune release exploitable (tag/asset non trouve)' }
                # sha256 de l'asset (integrite : le hub verifie ce hash au telechargement)
                if ($bestAsset -and $bestAsset.digest -and ([string]$bestAsset.digest) -match '^sha256:([0-9a-fA-F]{64})$') { $newSha = $Matches[1] }
                # requireSha : sans empreinte, on ne publie PAS la version (le hub refuserait l'exe, ou pire).
                # Repli : calculer l'empreinte en telechargeant l'asset (cas d'une release sans "digest").
                if (-not $newSha -and $r.requireSha -and $newDl -and $newLatest -ne [string]$tool.latest) {
                    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('asset_' + [guid]::NewGuid().ToString('N'))
                    try {
                        Invoke-WebRequest -Uri $newDl -OutFile $tmp -Headers (New-Headers) -UseBasicParsing -TimeoutSec 180
                        $newSha = (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash.ToLowerInvariant()
                    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
                }
                if ($r.requireSha -and -not $newSha -and $newLatest -ne [string]$tool.latest) { throw 'empreinte SHA-256 introuvable : version non publiee' }
                # Notes : premier paragraphe du corps de la release (sans commentaires HTML), 400 caracteres au plus
                if ($r.notesFromRelease -and $bestRel -and $bestRel.body) {
                    $body = [regex]::Replace([string]$bestRel.body, '(?s)<!--.*?-->', '').Trim()
                    $para = ($body -split '(\r?\n){2,}' | Where-Object { $_ -and $_.Trim() -and $_ -notmatch '^\s*[#>|\-]' } | Select-Object -First 1)
                    if ($para) { $para = ($para -replace '\*\*','' -replace '\s+',' ').Trim(); if ($para.Length -gt 400) { $para = $para.Substring(0,397) + '...' }; $newNotes = $para }
                }
            }
            'redirect' {
                $res = Resolve-Redirect $r.url
                $newLatest = Extract-Version $res.FileName $r.versionRx
                if (-not $newLatest -and -not $r.versionOverride) { throw "version illisible dans '$($res.FileName)'" }
                $newDl = $r.url   # l'URL stable reste le lien de telechargement
            }
            'scrape' {
                $html = Invoke-WebRequest -Uri $r.url -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $newLatest = Extract-Version ([string]$html.Content) $r.versionRx
                if (-not $newLatest) { throw 'version non trouvee sur la page' }
                if ($r.linkRx) {
                    $lm = [regex]::Match([string]$html.Content, $r.linkRx)
                    if ($lm.Success) { $newDl = $lm.Value }
                }
            }
            'winget' {
                $arch = if ($r.arch) { $r.arch } else { 'x64' }
                $segs = $r.package -split '\.'
                $top = $segs[0].Substring(0,1).ToLowerInvariant()
                $pkgPath = "manifests/$top/$($segs -join '/')"
                $dirs = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-pkgs/contents/$pkgPath" -Headers (New-Headers) -TimeoutSec 40
                $versions = $dirs | Where-Object { $_.type -eq 'dir' -and $_.name -match '^\d' } | ForEach-Object { $_.name }
                if (-not $versions) { throw "aucun dossier de version trouve sous $pkgPath" }
                $bestKey = [version]'0.0'; $bestVer = $null
                foreach ($v in $versions) { $k = Get-VersionKey $v; if ($k -gt $bestKey) { $bestKey = $k; $bestVer = $v } }
                if (-not $bestVer) { throw 'impossible de determiner la derniere version winget' }

                $files = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-pkgs/contents/$pkgPath/$bestVer" -Headers (New-Headers) -TimeoutSec 40
                $installerFile = $files | Where-Object { $_.name -match '\.installer\.yaml$' } | Select-Object -First 1
                if (-not $installerFile) { throw "installer.yaml introuvable pour $bestVer" }
                $yaml = Invoke-RestMethod -Uri $installerFile.download_url -Headers (New-Headers) -TimeoutSec 40

                # Parsing minimal : associe chaque bloc "- Architecture: X" a son InstallerUrl/Sha256 (ordre des lignes).
                $archs = [regex]::Matches($yaml, 'Architecture:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                $urls  = [regex]::Matches($yaml, 'InstallerUrl:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                $shas  = [regex]::Matches($yaml, 'InstallerSha256:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                if (-not $urls) { throw 'InstallerUrl introuvable dans le manifeste winget' }
                $idx = [Array]::IndexOf($archs, $arch); if ($idx -lt 0) { $idx = 0 }
                $newDl = $urls[[Math]::Min($idx, $urls.Count-1)]
                if ($shas -and $shas.Count -gt $idx) { $newSha = $shas[$idx] }
                $newLatest = Extract-Version $bestVer $r.versionRx
                if (-not $newLatest) { $newLatest = $bestVer }
            }
            'template' {
                $html = Invoke-WebRequest -Uri $r.versionUrl -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $newLatest = Extract-Version ([string]$html.Content) $r.versionRx
                if (-not $newLatest) { throw 'version non trouvee sur la page (template)' }
                $newDl = $r.urlTemplate.Replace('{version}', $newLatest)
            }
            'majorgeeks' {
                # Version : lue dans le <title> de la page de detail ("Download <Nom> <version>  - MajorGeeks")
                $page = Invoke-WebRequest -Uri $r.detail -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $tm = [regex]::Match([string]$page.Content, '<title>(.*?)</title>', ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Singleline'))
                $title = if ($tm.Success) { $tm.Groups[1].Value } else { '' }
                $newLatest = Extract-Version $title $r.versionRx
                if (-not $newLatest) { throw "version illisible dans le titre : '$title'" }
                # Si "mirror" fourni : telechargement via MajorGeeks (2 temps cote hub, dlVia=majorgeeks).
                # Sinon : mode "version seule" (on garde le dl direct deja present dans le manifeste).
                if ($r.mirror) { $newDl = $r.mirror; $newDlVia = 'majorgeeks' }
            }
            default { throw "type de resolveur inconnu : $($r.type)" }
        }

        # Surcharge optionnelle de la VERSION par une source plus precise (ex. redirect pour le lien
        # direct fiable, mais MajorGeeks pour la version complete quand le nom de fichier est ambigu).
        if ($r.versionOverride) {
            $vo = $r.versionOverride
            try {
                if ($vo.type -eq 'majorgeeks') {
                    $vp = Invoke-WebRequest -Uri $vo.detail -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                    $vm = [regex]::Match([string]$vp.Content, '<title>(.*?)</title>', ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Singleline'))
                    $vTitle = if ($vm.Success) { $vm.Groups[1].Value } else { '' }
                    $vVer = Extract-Version $vTitle $vo.versionRx
                } elseif ($vo.type -eq 'scrape') {
                    $vp = Invoke-WebRequest -Uri $vo.url -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                    $vVer = Extract-Version ([string]$vp.Content) $vo.versionRx
                }
                if ($vVer) { $newLatest = $vVer }
            } catch { }   # non-bloquant : on garde la version du resolveur principal si la surcharge echoue
        }
    } catch { $err = $_.Exception.Message }

    if ($err) {
        $report.Add([pscustomobject]@{ id=$id; type=$r.type; ancien=$tool.latest; nouveau='ERREUR'; note=$err })
        continue
    }

    # Applique si change
    $oldLatest = [string]$tool.latest
    $oldDl = if ($tool.PSObject.Properties.Name -contains 'dl') { [string]$tool.dl } else { $null }
    $note = 'inchange'
    if ($newLatest -and $newLatest -ne $oldLatest) {
        $tool.latest = $newLatest; $changed = $true; $note = "MAJ $oldLatest -> $newLatest"
    }
    if ($newDl -and $newDl -ne $oldDl) {
        if ($tool.PSObject.Properties.Name -contains 'dl') { $tool.dl = $newDl }
        else { $tool | Add-Member -NotePropertyName dl -NotePropertyValue $newDl -Force }
        # dlType deduit si absent (sauf majorgeeks : le vrai fichier est resolu cote hub ; sauf _hub : pas de dlType)
        if (-not $newDlVia -and $id -ne '_hub' -and -not ($tool.PSObject.Properties.Name -contains 'dlType')) {
            $dt = if ($newDl -match '\.zip(\?|$)') { 'zip' } elseif ($newDl -match '\.exe(\?|$)') { 'exe' } else { 'zip' }
            $tool | Add-Member -NotePropertyName dlType -NotePropertyValue $dt -Force
        }
        $changed = $true
        if ($note -eq 'inchange') { $note = 'dl mis a jour' }
    }
    if ($newDlVia) {
        if ($tool.PSObject.Properties.Name -contains 'dlVia') {
            if ($tool.dlVia -ne $newDlVia) { $tool.dlVia = $newDlVia; $changed = $true }
        } else { $tool | Add-Member -NotePropertyName dlVia -NotePropertyValue $newDlVia -Force; $changed = $true }
    }
    if ($newNotes -and $note -ne 'inchange' -and ([string]$tool.notes) -ne $newNotes) {
        if ($tool.PSObject.Properties.Name -contains 'notes') { $tool.notes = $newNotes }
        else { $tool | Add-Member -NotePropertyName notes -NotePropertyValue $newNotes -Force }
        $changed = $true
    }
    if ($newSha) {
        if ($tool.PSObject.Properties.Name -contains 'sha256') {
            if ($tool.sha256 -ne $newSha) { $tool.sha256 = $newSha; $changed = $true }
        } else { $tool | Add-Member -NotePropertyName sha256 -NotePropertyValue $newSha -Force; $changed = $true }
    }
    $report.Add([pscustomobject]@{ id=$id; type=$r.type; ancien=$oldLatest; nouveau=$newLatest; note=$note })
}

Write-Host "`n=== Resolution du manifeste ==="
$report | Format-Table id, type, ancien, nouveau, note -AutoSize | Out-String -Width 4096 | Write-Host

if ($changed) {
    $manifest.updated = (Get-Date -Format 'yyyy-MM-dd')
    $json = $manifest | ConvertTo-Json -Depth 12
    Set-Content -LiteralPath $ManifestPath -Value $json -Encoding UTF8
    Write-Host "versions.json mis a jour."
    if ($env:GITHUB_OUTPUT) { "changed=true" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8 }
} else {
    Write-Host "Aucun changement."
    if ($env:GITHUB_OUTPUT) { "changed=false" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8 }
}
<#
    Update-Manifest.ps1
    -------------------
    Robot de mise a jour du manifeste versions.json du TechFixer Hub.
    Pilote par les donnees : chaque outil ayant un bloc "resolve" est resolu automatiquement.
    Ajouter un outil = ajouter un bloc "resolve" (AUCUN changement de code).

    Types de resolveur supportes :
      - github     : liste TOUTES les releases, ignore prerelease/draft, prend le plus haut numero
                     (repo, assetRx, [versionRx], [includePrerelease])
      - redirect   : HEAD une URL "toujours-derniere", lit la version dans le nom du fichier final
                     (url, versionRx)  -> dl reste l'URL stable
      - scrape     : GET une page, regex version (+ lien optionnel)
                     (url, versionRx, [linkRx])
      - majorgeeks : version depuis le <title> de la page de detail ; dl = page getmirror
                     (detail, mirror). Le telechargement se fait en 2 temps cote hub (dlVia=majorgeeks).
      - winget     : suit le manifeste winget-pkgs (microsoft/winget-pkgs) du paquet : liste les dossiers
                     de version, prend le plus haut, lit le .installer.yaml -> InstallerUrl (+ sha256).
                     Auto-suivant : winget-pkgs est maintenu par la communaute a chaque nouvelle version.
                     (package="Editeur.NomPaquet", [arch]="x64" par defaut)
      - template   : scrape une page pour la version, puis construit l'URL via un gabarit {version}.
                     Pour les editeurs a URL previsible mais sans version-less alias.
                     (versionUrl, versionRx, urlTemplate avec "{version}")

    Compatible Windows PowerShell 5.1 ET PowerShell 7 (utilise curl pour les redirections).
    Sur GitHub Actions : renseigner $env:GITHUB_TOKEN pour eviter le rate-limit de l'API.

    Usage : ./scripts/Update-Manifest.ps1 -ManifestPath versions.json
#>
[CmdletBinding()]
param(
    [string]$ManifestPath = 'versions.json'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$UA = 'TechFixer-Manifest-Bot/1.0'

# --- version -> cle comparable [version] (jusqu'a 4 segments) ------------------------------
function Get-VersionKey([string]$v) {
    $nums = [regex]::Matches($v, '\d+') | ForEach-Object { [int]$_.Value }
    if (-not $nums) { return [version]'0.0' }
    $nums = @($nums)
    while ($nums.Count -lt 2) { $nums += 0 }
    if ($nums.Count -gt 4) { $nums = $nums[0..3] }
    return [version]($nums -join '.')
}

# --- extrait la version depuis un texte via regex (concatene les groupes captures) ---------
function Extract-Version([string]$text, [string]$rx) {
    if ([string]::IsNullOrWhiteSpace($rx)) { $rx = '\d+(?:\.\d+)+' }
    $m = [regex]::Match($text, $rx)
    if (-not $m.Success) { return $null }
    $groups = @()
    for ($i = 1; $i -lt $m.Groups.Count; $i++) { if ($m.Groups[$i].Success) { $groups += $m.Groups[$i].Value } }
    if ($groups.Count -gt 0) { return ($groups -join '.') }
    return $m.Value
}

# --- HEAD via curl : renvoie @{ Final=<url finale>; FileName=<nom> } ------------------------
function Resolve-Redirect([string]$url) {
    $browserUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
    # Windows : curl.exe (curl seul est un alias de Invoke-WebRequest en PS 5.1) ; Linux (runner GitHub) : curl
    $curlCmd = if ($env:OS -eq 'Windows_NT') { 'curl.exe' } else { 'curl' }
    $headers = & $curlCmd -sIL -A $browserUa --connect-timeout 15 --max-time 40 $url 2>$null
    $final = $url; $cd = $null
    foreach ($line in $headers) {
        if ($line -match '^[Ll]ocation:\s*(.+?)\s*$') { $final = $Matches[1] }
        if ($line -match '^[Cc]ontent-[Dd]isposition:.*filename\*?=(?:UTF-8'''')?"?([^";]+)"?') { $cd = $Matches[1] }
    }
    $fname = if ($cd) { $cd.Trim('"') } else { [IO.Path]::GetFileName(($final -split '\?')[0]) }
    return @{ Final = $final; FileName = $fname }
}

function New-Headers {
    $h = @{ 'User-Agent' = $UA; 'Accept' = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $h['Authorization'] = "Bearer $($env:GITHUB_TOKEN)" }
    return $h
}

# En-tetes navigateur realiste pour les sites tiers (scrape/majorgeeks/template/redirect) :
# un UA "bot" declenche le blocage anti-bot de certains editeurs (ex. hwinfo.com -> 403).
$script:BrowserUA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
function New-BrowserHeaders {
    return @{ 'User-Agent' = $script:BrowserUA; 'Accept' = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8' }
}

# ------------------------------------------------------------------------------------------
if (-not (Test-Path -LiteralPath $ManifestPath)) { throw "Manifeste introuvable : $ManifestPath" }
$manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
$changed = $false
$report = New-Object System.Collections.Generic.List[object]

foreach ($prop in $manifest.tools.PSObject.Properties) {
    $id = $prop.Name
    $tool = $prop.Value
    $r = $tool.resolve
    if (-not $r) { continue }

    $newLatest = $null; $newDl = $null; $newDlVia = $null; $newSha = $null; $err = $null
    try {
        switch ($r.type) {
            'github' {
                $rels = Invoke-RestMethod -Uri "https://api.github.com/repos/$($r.repo)/releases?per_page=30" -Headers (New-Headers) -TimeoutSec 40
                $bestKey = [version]'0.0'; $bestAsset = $null
                foreach ($rel in $rels) {
                    if ($rel.draft) { continue }
                    if ($rel.prerelease -and -not $r.includePrerelease) { continue }
                    $src = if ($rel.tag_name) { [string]$rel.tag_name } else { [string]$rel.name }
                    $ver = Extract-Version $src $r.versionRx
                    if (-not $ver) { $ver = Extract-Version ([string]$rel.name) $r.versionRx }
                    if (-not $ver) { continue }
                    $asset = $rel.assets | Where-Object { $_.name -match $r.assetRx } | Select-Object -First 1
                    if (-not $asset) { continue }
                    $key = Get-VersionKey $ver
                    if ($key -gt $bestKey) { $bestKey = $key; $newLatest = $ver; $newDl = $asset.browser_download_url; $bestAsset = $asset }
                }
                if (-not $newLatest) { throw 'aucune release exploitable (tag/asset non trouve)' }
                # sha256 de l'asset (integrite : le hub verifie ce hash au telechargement)
                if ($bestAsset -and $bestAsset.digest -and ([string]$bestAsset.digest) -match '^sha256:([0-9a-fA-F]{64})$') { $newSha = $Matches[1] }
            }
            'redirect' {
                $res = Resolve-Redirect $r.url
                $newLatest = Extract-Version $res.FileName $r.versionRx
                if (-not $newLatest -and -not $r.versionOverride) { throw "version illisible dans '$($res.FileName)'" }
                $newDl = $r.url   # l'URL stable reste le lien de telechargement
            }
            'scrape' {
                $html = Invoke-WebRequest -Uri $r.url -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $newLatest = Extract-Version ([string]$html.Content) $r.versionRx
                if (-not $newLatest) { throw 'version non trouvee sur la page' }
                if ($r.linkRx) {
                    $lm = [regex]::Match([string]$html.Content, $r.linkRx)
                    if ($lm.Success) { $newDl = $lm.Value }
                }
            }
            'winget' {
                $arch = if ($r.arch) { $r.arch } else { 'x64' }
                $segs = $r.package -split '\.'
                $top = $segs[0].Substring(0,1).ToLowerInvariant()
                $pkgPath = "manifests/$top/$($segs -join '/')"
                $dirs = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-pkgs/contents/$pkgPath" -Headers (New-Headers) -TimeoutSec 40
                $versions = $dirs | Where-Object { $_.type -eq 'dir' -and $_.name -match '^\d' } | ForEach-Object { $_.name }
                if (-not $versions) { throw "aucun dossier de version trouve sous $pkgPath" }
                $bestKey = [version]'0.0'; $bestVer = $null
                foreach ($v in $versions) { $k = Get-VersionKey $v; if ($k -gt $bestKey) { $bestKey = $k; $bestVer = $v } }
                if (-not $bestVer) { throw 'impossible de determiner la derniere version winget' }

                $files = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-pkgs/contents/$pkgPath/$bestVer" -Headers (New-Headers) -TimeoutSec 40
                $installerFile = $files | Where-Object { $_.name -match '\.installer\.yaml$' } | Select-Object -First 1
                if (-not $installerFile) { throw "installer.yaml introuvable pour $bestVer" }
                $yaml = Invoke-RestMethod -Uri $installerFile.download_url -Headers (New-Headers) -TimeoutSec 40

                # Parsing minimal : associe chaque bloc "- Architecture: X" a son InstallerUrl/Sha256 (ordre des lignes).
                $archs = [regex]::Matches($yaml, 'Architecture:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                $urls  = [regex]::Matches($yaml, 'InstallerUrl:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                $shas  = [regex]::Matches($yaml, 'InstallerSha256:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value }
                if (-not $urls) { throw 'InstallerUrl introuvable dans le manifeste winget' }
                $idx = [Array]::IndexOf($archs, $arch); if ($idx -lt 0) { $idx = 0 }
                $newDl = $urls[[Math]::Min($idx, $urls.Count-1)]
                if ($shas -and $shas.Count -gt $idx) { $newSha = $shas[$idx] }
                $newLatest = Extract-Version $bestVer $r.versionRx
                if (-not $newLatest) { $newLatest = $bestVer }
            }
            'template' {
                $html = Invoke-WebRequest -Uri $r.versionUrl -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $newLatest = Extract-Version ([string]$html.Content) $r.versionRx
                if (-not $newLatest) { throw 'version non trouvee sur la page (template)' }
                $newDl = $r.urlTemplate.Replace('{version}', $newLatest)
            }
            'majorgeeks' {
                # Version : lue dans le <title> de la page de detail ("Download <Nom> <version>  - MajorGeeks")
                $page = Invoke-WebRequest -Uri $r.detail -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                $tm = [regex]::Match([string]$page.Content, '<title>(.*?)</title>', ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Singleline'))
                $title = if ($tm.Success) { $tm.Groups[1].Value } else { '' }
                $newLatest = Extract-Version $title $r.versionRx
                if (-not $newLatest) { throw "version illisible dans le titre : '$title'" }
                # Si "mirror" fourni : telechargement via MajorGeeks (2 temps cote hub, dlVia=majorgeeks).
                # Sinon : mode "version seule" (on garde le dl direct deja present dans le manifeste).
                if ($r.mirror) { $newDl = $r.mirror; $newDlVia = 'majorgeeks' }
            }
            default { throw "type de resolveur inconnu : $($r.type)" }
        }

        # Surcharge optionnelle de la VERSION par une source plus precise (ex. redirect pour le lien
        # direct fiable, mais MajorGeeks pour la version complete quand le nom de fichier est ambigu).
        if ($r.versionOverride) {
            $vo = $r.versionOverride
            try {
                if ($vo.type -eq 'majorgeeks') {
                    $vp = Invoke-WebRequest -Uri $vo.detail -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                    $vm = [regex]::Match([string]$vp.Content, '<title>(.*?)</title>', ([Text.RegularExpressions.RegexOptions]'IgnoreCase, Singleline'))
                    $vTitle = if ($vm.Success) { $vm.Groups[1].Value } else { '' }
                    $vVer = Extract-Version $vTitle $vo.versionRx
                } elseif ($vo.type -eq 'scrape') {
                    $vp = Invoke-WebRequest -Uri $vo.url -Headers (New-BrowserHeaders) -UseBasicParsing -TimeoutSec 40
                    $vVer = Extract-Version ([string]$vp.Content) $vo.versionRx
                }
                if ($vVer) { $newLatest = $vVer }
            } catch { }   # non-bloquant : on garde la version du resolveur principal si la surcharge echoue
        }
    } catch { $err = $_.Exception.Message }

    if ($err) {
        $report.Add([pscustomobject]@{ id=$id; type=$r.type; ancien=$tool.latest; nouveau='ERREUR'; note=$err })
        continue
    }

    # Applique si change
    $oldLatest = [string]$tool.latest
    $oldDl = if ($tool.PSObject.Properties.Name -contains 'dl') { [string]$tool.dl } else { $null }
    $note = 'inchange'
    if ($newLatest -and $newLatest -ne $oldLatest) {
        $tool.latest = $newLatest; $changed = $true; $note = "MAJ $oldLatest -> $newLatest"
    }
    if ($newDl -and $newDl -ne $oldDl) {
        if ($tool.PSObject.Properties.Name -contains 'dl') { $tool.dl = $newDl }
        else { $tool | Add-Member -NotePropertyName dl -NotePropertyValue $newDl -Force }
        # dlType deduit si absent (sauf majorgeeks : le vrai fichier est resolu cote hub)
        if (-not $newDlVia -and -not ($tool.PSObject.Properties.Name -contains 'dlType')) {
            $dt = if ($newDl -match '\.zip(\?|$)') { 'zip' } elseif ($newDl -match '\.exe(\?|$)') { 'exe' } else { 'zip' }
            $tool | Add-Member -NotePropertyName dlType -NotePropertyValue $dt -Force
        }
        $changed = $true
        if ($note -eq 'inchange') { $note = 'dl mis a jour' }
    }
    if ($newDlVia) {
        if ($tool.PSObject.Properties.Name -contains 'dlVia') {
            if ($tool.dlVia -ne $newDlVia) { $tool.dlVia = $newDlVia; $changed = $true }
        } else { $tool | Add-Member -NotePropertyName dlVia -NotePropertyValue $newDlVia -Force; $changed = $true }
    }
    if ($newSha) {
        if ($tool.PSObject.Properties.Name -contains 'sha256') {
            if ($tool.sha256 -ne $newSha) { $tool.sha256 = $newSha; $changed = $true }
        } else { $tool | Add-Member -NotePropertyName sha256 -NotePropertyValue $newSha -Force; $changed = $true }
    }
    $report.Add([pscustomobject]@{ id=$id; type=$r.type; ancien=$oldLatest; nouveau=$newLatest; note=$note })
}

Write-Host "`n=== Resolution du manifeste ==="
$report | Format-Table id, type, ancien, nouveau, note -AutoSize | Out-String -Width 4096 | Write-Host

if ($changed) {
    $manifest.updated = (Get-Date -Format 'yyyy-MM-dd')
    $json = $manifest | ConvertTo-Json -Depth 12
    Set-Content -LiteralPath $ManifestPath -Value $json -Encoding UTF8
    Write-Host "versions.json mis a jour."
    if ($env:GITHUB_OUTPUT) { "changed=true" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8 }
} else {
    Write-Host "Aucun changement."
    if ($env:GITHUB_OUTPUT) { "changed=false" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8 }
}
