#Requires -Version 7.4

<#
.SYNOPSIS
  Lance l'application en local.

.DESCRIPTION
  Fichier commun géré par le harness : il lit ce que chaque module déclare dans
  .harness/modules/<module>/module.json (bloc `launch`), et lance la brique trouvée dans le projet.
  `roots` liste les dossiers possibles (frontend/ d'une app, node/ de libs, backend/ d'une app) :
  le premier présent est retenu, et {root} est remplacé par son nom. Si le dossier `installed`
  manque, la commande `install` passe d'abord.

  Une seule brique à la fois : le front (module react) ou l'API (module dotnet). Le lancement de
  plusieurs briques ensemble et les secrets de dev arrivent plus tard dans la phase 6.

.PARAMETER DryRun
  Affiche les commandes sans les lancer.

.EXAMPLE
  pwsh -NoProfile -File scripts/launch.ps1
#>
param([switch] $DryRun)

$ErrorActionPreference = 'Stop'

function Stop-Launch([string] $Message) {
    Write-Host $Message -ForegroundColor Red
    exit 1
}
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

$bricks = foreach ($manifest in Get-ChildItem (Join-Path $project '.harness' 'modules' '*' 'module.json') -ErrorAction SilentlyContinue) {
    $launch = (Get-Content $manifest.FullName -Raw | ConvertFrom-Json -AsHashtable)['launch']
    if (-not $launch) { continue }
    if (-not $launch.command) { Stop-Launch "Le bloc launch de $($manifest.FullName) n'a pas de commande." }
    $root = @($launch.roots) | Where-Object { Test-Path -LiteralPath (Join-Path $project $_) -PathType Container } | Select-Object -First 1
    if ($root) {
        [pscustomobject]@{
            Name      = $launch.name
            Installed = if ($launch.installed) { $launch.installed.Replace('{root}', $root) }
            Install   = if ($launch.install) { $launch.install.Replace('{root}', $root) }
            Command   = $launch.command.Replace('{root}', $root)
        }
    }
}
$bricks = @($bricks)

if ($bricks.Count -eq 0) {
    Stop-Launch "Rien à lancer : aucun module de .harness/modules ne déclare de lancement pour un dossier de ce projet."
}
if ($bricks.Count -gt 1) {
    Stop-Launch "Plusieurs briques à lancer ($($bricks.Name -join ', ')) : le lancement groupé n'existe pas encore."
}

$brick = $bricks[0]
Push-Location $project
try {
    if ($brick.Install -and -not (Test-Path -LiteralPath (Join-Path $project $brick.Installed))) {
        Write-Host "$($brick.Name) : $($brick.Install)" -ForegroundColor Cyan
        if (-not $DryRun) {
            pwsh -NoProfile -Command $brick.Install
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        }
    }
    Write-Host "$($brick.Name) : $($brick.Command)" -ForegroundColor Cyan
    if (-not $DryRun) {
        pwsh -NoProfile -Command $brick.Command
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}
