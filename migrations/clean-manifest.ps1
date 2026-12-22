#Requires -Version 7.4
# Lancé par Copier à la racine du projet, à la fin de chaque mise à jour (_migrations de copier.yml).
# post-install.ps1 écrit le manifeste avant que Copier supprime les fichiers retirés du harness : le doctor les croirait
# effacés à la main. Leurs entrées sont ôtées ici. Le manifeste n'est pas régénéré : il signerait les fichiers que le
# projet a modifiés. Un fichier absent avant la mise à jour garde son entrée : le doctor doit continuer à le réclamer.

$ErrorActionPreference = 'Stop'
$file = Join-Path $PWD '.harness' 'manifest.json'
if (-not (Test-Path -LiteralPath $file)) { exit 0 }
# Un conflit dans le manifeste lui-même : il sera régénéré après la résolution.
try { $manifest = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable }
catch { exit 0 }
$gone = foreach ($path in @($manifest.Keys)) {
    if (Test-Path -LiteralPath (Join-Path $PWD $path)) { continue }
    git cat-file -e "HEAD:./$path" 2>$null
    if ($LASTEXITCODE -eq 0) { $path }
}
if ($gone) {
    foreach ($path in $gone) { $manifest.Remove($path) }
    [IO.File]::WriteAllText($file, ($manifest | ConvertTo-Json) + "`n", [Text.UTF8Encoding]::new($false))
    Write-Host "harness : manifeste sans les $(@($gone).Count) fichier(s) retiré(s) du harness"
}
exit 0
