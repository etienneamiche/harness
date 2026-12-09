#Requires -Version 7.4

<#
.SYNOPSIS
    Teste le harness : génère un projet de chaque type dans un dossier temporaire,
    puis lance le doctor et les autotests Pester dans chacun.

.DESCRIPTION
    Utilise l'état courant du dépôt, modifications non commitées comprises
    (copier --vcs-ref HEAD). Code de sortie 1 au moindre échec.

.PARAMETER Scenario
    Scénarios à générer (par défaut : tous) :
      sandbox : kind=sandbox, modules react + dotnet + game ;
      python  : kind=app, modules react + python ;
      dotnet  : kind=app, module dotnet seul (archi « .NET seul ») ;
      root    : kind=root, aucun module ;
      libs    : kind=libs, modules react + dotnet (workflow de publication, et son contrôle de la branche par défaut joué par bash) ;
      infra   : kind=infra, module infra ;
      invalid, invalid2, invalid3 : combinaisons refusées (game sans dotnet,
      python avec dotnet, infra hors du type infra) : Copier doit échouer.

.PARAMETER Keep
    Conserve les projets générés pour les inspecter.
#>
[CmdletBinding()]
param(
    [ValidateSet('sandbox', 'python', 'dotnet', 'root', 'libs', 'infra', 'invalid', 'invalid2', 'invalid3')]
    [string[]] $Scenario = @('sandbox', 'python', 'dotnet', 'root', 'libs', 'infra', 'invalid', 'invalid2', 'invalid3'),
    [switch] $Keep
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$work = Join-Path ([IO.Path]::GetTempPath()) "harness-test-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
$failed = 0
# Copier (Python) écrit en UTF-8 : sans ça, ses messages accentués s'affichent mal.
$env:PYTHONUTF8 = '1'
# Pas d'installation de plugins pour des projets jetables (registre de Claude Code).
$env:HARNESS_SKIP_PLUGINS = '1'

$scenarios = @{
    sandbox = @{ Kind = 'sandbox'; Modules = '["react", "dotnet", "game"]' }
    python  = @{ Kind = 'app';     Modules = '["react", "python"]' }
    dotnet  = @{ Kind = 'app';     Modules = '["dotnet"]' }
    root    = @{ Kind = 'root';    Modules = '[]' }
    libs    = @{ Kind = 'libs';    Modules = '["react", "dotnet"]' }
    infra   = @{ Kind = 'infra';   Modules = '["infra"]' }
    invalid = @{ Kind = 'app';     Modules = '["react", "game"]'; MustFail = 'game s''utilise avec dotnet et react' }
    invalid2 = @{ Kind = 'app';    Modules = '["react", "dotnet", "python"]'; MustFail = 'un seul backend' }
    invalid3 = @{ Kind = 'app';    Modules = '["infra"]'; MustFail = 'réservé au dépôt d''infrastructure' }
}

# Script `run` d'une étape de publish-libs.yml, repérée par son id, sans son indentation YAML.
function Get-WorkflowStepScript([string] $Id) {
    $lines = Get-Content (Join-Path $repo '.github' 'workflows' 'publish-libs.yml')
    $i = 0
    while ($i -lt $lines.Count -and $lines[$i] -notmatch "^\s*- id: $([regex]::Escape($Id))\s*$") { $i++ }
    while ($i -lt $lines.Count -and $lines[$i] -notmatch '^\s*run: \|\s*$') { $i++ }
    if ($i -ge $lines.Count) { throw "étape « $Id » sans script dans publish-libs.yml" }
    $indent = $null
    $body = foreach ($line in $lines[($i + 1)..($lines.Count - 1)]) {
        if ($line.Trim() -eq '') { ''; continue }
        $lead = $line.Length - $line.TrimStart().Length
        $indent ??= $lead
        if ($lead -lt $indent) { break }
        $line.Substring($indent)
    }
    ($body -join "`n") + "`n"
}

# bash de Git for Windows (celui de System32 serait WSL), ou celui du système ailleurs.
function Get-Bash {
    if (-not $IsWindows) { return 'bash' }
    $dir = Split-Path (Get-Command git -ErrorAction Stop).Source
    while ($dir) {
        $bash = Join-Path $dir 'bin' 'bash.exe'
        if (Test-Path -LiteralPath $bash) { return $bash }
        $dir = Split-Path $dir
    }
    throw 'bash de Git introuvable'
}

# Le contrôle « commit sur la branche par défaut » de publish-libs.yml, joué par bash sur un dépôt
# jetable : un commit de main passe ; une autre branche, une branche absente ou inconnue sont refusées.
function Test-DefaultBranchCheck([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'check.sh'
    [IO.File]::WriteAllText($script, (Get-WorkflowStepScript 'on-default-branch'))
    $git = '-C', $Dir, '-c', 'commit.gpgsign=false', '-c', 'core.hooksPath=/dev/null',
        '-c', 'user.name=harness-test', '-c', 'user.email=harness-test@example.invalid'
    git init -q -b main $Dir
    git @git commit -q --allow-empty -m main
    git @git update-ref refs/remotes/origin/main HEAD
    git @git switch -q -c work
    git @git commit -q --allow-empty -m work
    $bash = Get-Bash
    $cases = @(
        @{ Name = 'commit de main'; Ref = 'main'; Branch = 'main' }
        @{ Name = 'commit hors de main'; Ref = 'work'; Branch = 'main'; Reason = 'absent de « main »' }
        @{ Name = 'branche absente'; Ref = 'main'; Branch = 'develop'; Reason = 'absente de l''historique' }
        @{ Name = 'branche inconnue'; Ref = 'main'; Branch = ''; Reason = 'branche par défaut du dépôt inconnue' }
    )
    $errors = 0
    foreach ($c in $cases) {
        git @git switch -q --detach $c.Ref
        $env:TAG = 'ui-v1.0.0'
        $env:DEFAULT_BRANCH = $c.Branch
        Push-Location $Dir
        try { $out = & $bash $script.Replace('\', '/') 2>&1 | Out-String; $code = $LASTEXITCODE }
        finally { Pop-Location; Remove-Item Env:TAG, Env:DEFAULT_BRANCH -ErrorAction SilentlyContinue }
        $ok = $c.Reason ? ($code -ne 0 -and $out.Contains($c.Reason)) : ($code -eq 0)
        if ($ok) { Write-Host "contrôle de la branche par défaut, $($c.Name) : OK" }
        else { Write-Host "contrôle de la branche par défaut, $($c.Name) : attendu $($c.Reason ? "un refus « $($c.Reason) »" : 'un succès'), obtenu (code $code) $out" -ForegroundColor Red; $errors++ }
    }
    $errors
}

foreach ($name in $Scenario) {
    $s = $scenarios[$name]
    $k = $s.Kind
    # Le dossier racine s'appelle `services` pour kind=root : claudeMdExcludes en dépend.
    $dest = Join-Path $work $name ($k -eq 'root' ? 'services' : "test-$name")
    New-Item -ItemType Directory -Force $dest | Out-Null
    git -C $dest init -q -b main
    Write-Host "`n=== $name (kind=$k, modules=$($s.Modules)) → $dest" -ForegroundColor Cyan

    $copierOutput = copier copy --quiet --trust --defaults --vcs-ref HEAD --data kind=$k --data "modules=$($s.Modules)" --data "description=Projet de test ($k)" $repo $dest 2>&1 |
        Where-Object { $_ -notmatch 'DirtyLocalWarning|dirty|^\s*warn\(' }
    # Un refus attendu n'affiche que sa raison, pas la trace Python complète.
    if ($s.MustFail) { $copierOutput | Select-Object -Last 1 | Out-Host } else { $copierOutput | Out-Host }
    if ($s.MustFail) {
        # Le refus doit venir du validateur, avec la bonne raison : pas de n'importe quelle erreur.
        if ($LASTEXITCODE -eq 0) { Write-Host 'combinaison invalide acceptée par Copier' -ForegroundColor Red; $failed++ }
        elseif (($copierOutput | Out-String) -notmatch [regex]::Escape($s.MustFail)) { Write-Host "refus pour une autre raison que « $($s.MustFail) »" -ForegroundColor Red; $failed++ }
        else { Write-Host 'combinaison invalide refusée par Copier, pour la bonne raison : OK' }
        continue
    }
    if ($LASTEXITCODE -ne 0) { Write-Host "copier a échoué" -ForegroundColor Red; $failed++; continue }

    pwsh -NoProfile -File (Join-Path $dest '.harness' 'tools' 'doctor.ps1') -Deep -Offline
    if ($LASTEXITCODE -ne 0) { $failed++ }

    # scripts/launch.ps1 est posé dans une app, un jeu, le bac à sable ou libs qui a un module
    # lançable (react ou dotnet), et nulle part ailleurs.
    $launchable = $k -in 'app', 'game', 'sandbox', 'libs' -and ($s.Modules -match '"(react|dotnet)"')
    if ((Test-Path (Join-Path $dest 'scripts' 'launch.ps1')) -eq $launchable) { Write-Host "scripts/launch.ps1 $($launchable ? 'posé' : 'absent') : OK" }
    else { Write-Host "scripts/launch.ps1 $($launchable ? 'manquant' : 'posé à tort') (kind=$k)" -ForegroundColor Red; $failed++ }

    # Le workflow de publication n'existe que dans libs. Il appelle le workflow réutilisable du
    # harness, épinglé sur la version installée (main pour une version de développement), et
    # garde l'expression GitHub intacte (le rendu Jinja ne doit pas la consommer).
    $publish = Join-Path $dest '.github' 'workflows' 'publish.yml'
    if ($k -eq 'libs') {
        $content = (Test-Path $publish) ? (Get-Content $publish -Raw) : ''
        $ok = $content -match 'uses: etienneamiche/harness/\.github/workflows/publish-libs\.yml@(main|v\d+\.\d+\.\d+)\r?\n' -and
            $content.Contains('user: ${{ vars.NUGET_USER }}') -and $content.Contains('path: ${{ runner.temp }}/nupkg') -and $content.Contains('id-token: write')
        if ($ok) { Write-Host 'workflow de publication : OK' }
        else { Write-Host 'workflow de publication absent ou mal rendu' -ForegroundColor Red; $failed++ }
        if (Test-DefaultBranchCheck (Join-Path $work 'default-branch-check')) { $failed++ }
    }
    elseif (Test-Path (Join-Path $dest '.github' 'workflows')) {
        Write-Host "workflow posé hors de libs (kind=$k)" -ForegroundColor Red; $failed++
    }

    # Un projet tout juste généré doit se commiter : le hook pre-commit (gitleaks) ne doit
    # rien trouver dans les fichiers du harness eux-mêmes.
    # La config git du poste est écartée (fins de ligne, signature, identité) : seul compte le
    # hook pre-commit du projet, que ce commit doit passer.
    $git = '-C', $dest, '-c', 'core.autocrlf=false', '-c', 'core.safecrlf=false', '-c', 'commit.gpgsign=false',
        '-c', 'user.name=harness-test', '-c', 'user.email=harness-test@example.invalid'
    git @git add -A
    git @git commit -q -m 'chore: harness (#0)' 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { Write-Host 'le premier commit du projet généré est refusé' -ForegroundColor Red; $failed++ }
    else { Write-Host 'premier commit : OK (pre-commit passé)' }
}

if (-not $Keep) { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
else { Write-Host "`nProjets conservés dans $work" }
Write-Host "`n$(if ($failed) { "ÉCHEC : $failed type(s) en erreur" } else { 'Tout est vert.' })" -ForegroundColor ($failed ? 'Red' : 'Green')
exit ([int]($failed -gt 0))
