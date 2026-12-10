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
  plusieurs briques ensemble arrive plus tard dans la phase 6.

  Secrets de dev : si le fichier SOPS de l'app existe, la commande de lancement passe par
  `sops exec-env`. Les valeurs n'arrivent que dans l'environnement du processus lancé : ni
  fichier en clair, ni affichage. Par défaut, le fichier est homelab/secrets/dev/<project_name>.sops.yaml,
  homelab étant le dossier voisin du projet et project_name celui de .copier-answers.harness.yml.
  Sans ce fichier, l'app se lance sans secret. L'installation ne reçoit jamais les secrets.

  Base locale : si backend/compose.yaml existe, `scripts/db.ps1 migrate` démarre Postgres et
  applique les migrations avant le lancement. Ni la base ni le migrateur ne reçoivent les secrets.

.PARAMETER SecretsFile
  Fichier SOPS des secrets de dev, à la place du fichier par défaut. Il doit exister.

.PARAMETER DryRun
  Affiche les commandes sans les lancer (rien n'est déchiffré).

.EXAMPLE
  pwsh -NoProfile -File scripts/launch.ps1
#>
param(
    [string] $SecretsFile,
    [switch] $DryRun
)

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

# Secrets de dev : le fichier désigné, sinon celui de l'app dans le homelab voisin, s'il existe.
if ($SecretsFile) {
    if (-not (Test-Path -LiteralPath $SecretsFile -PathType Leaf)) { Stop-Launch "Fichier de secrets introuvable : $SecretsFile" }
    $secrets = (Resolve-Path -LiteralPath $SecretsFile).Path
}
else {
    $secrets = $null
    $answers = Join-Path $project '.copier-answers.harness.yml'
    # Un nom absent ou inattendu (séparateur de chemin, `..`) laisse simplement l'app sans secret.
    $name = $null
    $line = if (Test-Path -LiteralPath $answers) { Select-String -LiteralPath $answers -Pattern '^project_name:\s*(.+?)\s*$' | Select-Object -First 1 }
    if ($line) {
        $value = $line.Matches[0].Groups[1].Value.Trim('''', '"')
        if ($value -match '^[\w. -]+$' -and $value -notmatch '\.\.') { $name = $value }
    }
    if ($name) {
        $candidate = Join-Path (Split-Path $project -Parent) 'homelab' 'secrets' 'dev' "$name.sops.yaml"
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $secrets = $candidate }
    }
}
if ($secrets) {
    if (-not (Get-Command sops -ErrorAction SilentlyContinue)) {
        Stop-Launch "Secrets de dev présents ($secrets), mais sops est introuvable : il s'installe avec le profil admin de setup-workstation.ps1."
    }
    Write-Host "secrets de dev : $secrets (sops exec-env)" -ForegroundColor Cyan
}

# Base locale : si l'app en a une (backend/compose.yaml), Postgres démarre et les migrations
# passent avant le lancement, par scripts/db.ps1.
if (Test-Path -LiteralPath (Join-Path $project 'backend' 'compose.yaml') -PathType Leaf) {
    $db = Join-Path $project 'scripts' 'db.ps1'
    if (-not (Test-Path -LiteralPath $db -PathType Leaf)) {
        Stop-Launch "backend/compose.yaml existe, mais scripts/db.ps1 manque : il est posé par le harness avec le module dotnet."
    }
    Write-Host 'base : scripts/db.ps1 migrate' -ForegroundColor Cyan
    if (-not $DryRun) {
        pwsh -NoProfile -File $db migrate
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
}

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
        if ($secrets) {
            # sops exec-env passe la commande au shell du système (cmd /C, sh -c) : encodée, elle
            # traverse ce shell sans souci de guillemets.
            $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($brick.Command))
            sops exec-env $secrets "pwsh -NoProfile -EncodedCommand $encoded"
        }
        else { pwsh -NoProfile -Command $brick.Command }
        exit $LASTEXITCODE
    }
}
finally {
    Pop-Location
}
