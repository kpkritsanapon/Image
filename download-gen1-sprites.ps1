# Download the 151 default front-facing Generation 1 Pokemon sprites from PokeAPI.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.
$ErrorActionPreference = "Stop"

$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$OutputDir = Join-Path $BaseDir "Pokemon_Sprites_Gen1_$Stamp"
$ZipPath = Join-Path $BaseDir "Pokemon_Sprites_Gen1_$Stamp.zip"
$ApiUrl = "https://pokeapi.co/api/v2/pokemon?limit=151&offset=0"
$SpriteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon"

Write-Host "Fetching the official Gen 1 Pokedex names from PokeAPI..." -ForegroundColor Cyan
if ($PSVersionTable.PSVersion.Major -le 5) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
$catalog = Invoke-RestMethod -Uri $ApiUrl -Method Get -TimeoutSec 30
if (-not $catalog.results -or $catalog.results.Count -ne 151) {
    throw "PokeAPI did not return exactly 151 Pokemon. No archive was created."
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
$report = New-Object System.Collections.Generic.List[string]
$report.Add("# Pokemon Generation 1 - Default Sprites")
$report.Add("")
$report.Add("- 151 original-size PNG sprites, named by National Pokedex number.")
$report.Add("- Source: https://github.com/PokeAPI/sprites")
$report.Add("- Sprite URL pattern: $SpriteBase/{id}.png")
$report.Add("- These are default front-facing sprites, not face portraits.")
$report.Add("- Check source repository notices and applicable Pokemon rights before redistribution or commercial use.")
$report.Add("")

$failed = New-Object System.Collections.Generic.List[string]
for ($id = 1; $id -le 151; $id++) {
    $slug = $catalog.results[$id - 1].name
    $displayName = (Get-Culture).TextInfo.ToTitleCase($slug)
    $fileName = "{0:D3}_{1}.png" -f $id, $displayName
    $target = Join-Path $OutputDir $fileName
    $temp = "$target.part"
    $url = "$SpriteBase/$id.png"
    $success = $false

    for ($attempt = 1; $attempt -le 4; $attempt++) {
        try {
            Invoke-WebRequest -Uri $url -OutFile $temp -UseBasicParsing -TimeoutSec 45
            $bytes = [System.IO.File]::ReadAllBytes($temp)
            if ($bytes.Length -lt 8) {
                throw "Downloaded file is too small to be a PNG."
            }
            $signature = "89504e470d0a1a0a"
            $actual = ([BitConverter]::ToString($bytes[0..7])).Replace("-", "").ToLowerInvariant()
            if ($actual -ne $signature) {
                throw "Downloaded content is not a valid PNG."
            }
            Move-Item -LiteralPath $temp -Destination $target -Force
            Write-Host ("[{0}/151] OK  {1}" -f $id, $fileName)
            $success = $true
            break
        }
        catch {
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
            if ($attempt -lt 4) {
                $wait = [Math]::Pow(2, $attempt)
                Write-Warning ("Retry {0}/3 for #{1} after error: {2}" -f $attempt, $id, $_.Exception.Message)
                Start-Sleep -Seconds $wait
            }
        }
    }
    if (-not $success) {
        $failed.Add(("{0:D3} {1}: download failed after 4 attempts" -f $id, $slug))
    }
}

$pngs = @(Get-ChildItem -LiteralPath $OutputDir -Filter "*.png" -File)
if ($failed.Count -gt 0 -or $pngs.Count -ne 151) {
    $failed | Set-Content -LiteralPath (Join-Path $OutputDir "DOWNLOAD_ERRORS.txt") -Encoding UTF8
    throw ("Download incomplete: {0}/151 PNG files. See DOWNLOAD_ERRORS.txt in {1}" -f $pngs.Count, $OutputDir)
}

[System.IO.File]::WriteAllLines((Join-Path $OutputDir "README_SOURCE_AND_CREDITS.txt"), $report, $utf8)
if (Test-Path -LiteralPath $ZipPath) { Remove-Item -LiteralPath $ZipPath -Force }
Compress-Archive -Path (Join-Path $OutputDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal

$zip = Get-Item -LiteralPath $ZipPath
Write-Host ""
Write-Host "SUCCESS: 151 PNG sprites downloaded and validated." -ForegroundColor Green
Write-Host ("Folder: {0}" -f $OutputDir)
Write-Host ("ZIP:    {0} ({1:N2} MB)" -f $ZipPath, ($zip.Length / 1MB))
Write-Host "No GitHub Actions runner is required."
