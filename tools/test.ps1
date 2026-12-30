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
      dotnet  : kind=app, module dotnet seul (archi « .NET seul ») ; workflow des images des apps, joué par bash ;
      root    : kind=root, aucun module ;
      libs    : kind=libs, modules react + dotnet (workflow de publication, et son contrôle de la branche par défaut joué par bash) ;
      infra   : kind=infra, module infra ;
      template : kind=template, aucun module ;
      migration : un projet généré par la v0.7.2 (avant la première migration), puis mis à jour vers l'état courant ;
      invalid, invalid2, invalid3 : combinaisons refusées (game sans dotnet,
      python avec dotnet, infra hors du type infra) : Copier doit échouer.

.PARAMETER Keep
    Conserve les projets générés pour les inspecter.
#>
[CmdletBinding()]
param(
    [ValidateSet('sandbox', 'python', 'dotnet', 'root', 'libs', 'infra', 'template', 'migration', 'invalid', 'invalid2', 'invalid3')]
    [string[]] $Scenario = @('sandbox', 'python', 'dotnet', 'root', 'libs', 'infra', 'template', 'migration', 'invalid', 'invalid2', 'invalid3'),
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
    template = @{ Kind = 'template'; Modules = '[]' }
    invalid = @{ Kind = 'app';     Modules = '["react", "game"]'; MustFail = 'game s''utilise avec dotnet et react' }
    invalid2 = @{ Kind = 'app';    Modules = '["react", "dotnet", "python"]'; MustFail = 'un seul backend' }
    invalid3 = @{ Kind = 'app';    Modules = '["infra"]'; MustFail = 'réservé au dépôt d''infrastructure' }
}

# Script `run` d'une étape d'un workflow réutilisable, repérée par son id, sans son indentation YAML.
function Get-WorkflowStepScript([string] $Id, [string] $Workflow = 'publish-libs.yml') {
    $lines = Get-Content (Join-Path $repo '.github' 'workflows' $Workflow)
    $i = 0
    while ($i -lt $lines.Count -and $lines[$i] -notmatch "^\s*- id: $([regex]::Escape($Id))\s*$") { $i++ }
    while ($i -lt $lines.Count -and $lines[$i] -notmatch '^\s*run: \|\s*$') { $i++ }
    if ($i -ge $lines.Count) { throw "étape « $Id » sans script dans $Workflow" }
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

# L'étape « package » de publish-libs.yml, jouée par bash sur un dépôt jetable : release.json, manifestes et
# Dockerfile ; vérifie le registre, l'image et la version rendus, et les refus du registre ghcr.
function Test-PackageResolve([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'package.sh'
    # Sans jq (bash de Git pour Windows), un remplaçant en Python couvre les seules formes du script :
    # jq -r [--arg nom valeur] '.chemin[$nom].champ // empty' fichier.
    $jqShim = @'
command -v jq > /dev/null || jq() {
  python - "$@" <<'PY'
import json, re, sys
args = sys.argv[1:]; names = {}; rest = []
i = 0
while i < len(args):
    if args[i] == '-r': i += 1
    elif args[i] == '--arg': names[args[i + 1]] = args[i + 2]; i += 3
    else: rest.append(args[i]); i += 1
expr, path = rest
expr, _, default = expr.partition(' // ')
value = json.load(open(path, encoding='utf-8'))
for field, var in re.findall(r'\.(\w+)|\[\$(\w+)\]', expr):
    value = value.get(field if field else names[var]) if isinstance(value, dict) else None
print('' if value is None and default == 'empty' else ('null' if value is None else value))
PY
}
'@
    [IO.File]::WriteAllText($script, $jqShim.Replace("`r`n", "`n") + "`n" + (Get-WorkflowStepScript 'package'))
    $bash = Get-Bash
    $cases = @(
        @{ Name = 'image ghcr'; Tag = 'migrator-v1.2.0'; Expect = @('registry=ghcr', 'image=ghcr.io/owner-x/marblestudio-migrator', 'version=1.2.0', 'path=dotnet/src/Migrator') }
        @{ Name = 'image sans Dockerfile'; Tag = 'nodocker-v1.0.0'; Reason = 'Dockerfile absent' }
        @{ Name = 'image au nom invalide'; Tag = 'badname-v1.0.0'; Reason = '« image » du paquet' }
        @{ Name = 'image hors de dotnet/'; Tag = 'outside-v1.0.0'; Reason = 'une image vit sous dotnet/' }
        @{ Name = 'chemin qui remonte par ..'; Tag = 'escape-v1.0.0'; Reason = 'pas de segment ..' }
        @{ Name = 'image à la mauvaise version'; Tag = 'migrator-v9.9.9'; Reason = 'le manifeste du paquet déclare « 1.2.0 »' }
        @{ Name = 'paquet NuGet inchangé'; Tag = 'hosting-v0.2.0'; Expect = @('registry=nuget', 'image=', 'version=0.2.0') }
    )
    $release = @{ packages = @{
            migrator = @{ registry = 'ghcr'; path = 'dotnet/src/Migrator'; image = 'marblestudio-migrator' }
            nodocker = @{ registry = 'ghcr'; path = 'dotnet/src/NoDocker'; image = 'nodocker' }
            badname  = @{ registry = 'ghcr'; path = 'dotnet/src/Migrator'; image = 'Bad_Name' }
            outside  = @{ registry = 'ghcr'; path = 'tools/x'; image = 'x' }
            escape   = @{ registry = 'ghcr'; path = 'dotnet/../dotnet/src/Migrator'; image = 'x' }
            hosting  = @{ registry = 'nuget'; path = 'dotnet/src/Hosting' }
        } } | ConvertTo-Json -Depth 5
    Set-Content (Join-Path $Dir 'release.json') $release
    foreach ($p in 'dotnet/src/Migrator', 'dotnet/src/NoDocker', 'dotnet/src/Hosting', 'tools/x') { New-Item -ItemType Directory -Force (Join-Path $Dir $p) | Out-Null }
    Set-Content (Join-Path $Dir 'dotnet/src/Migrator/Migrator.csproj') '<Project><PropertyGroup><Version>1.2.0</Version></PropertyGroup></Project>'
    Set-Content (Join-Path $Dir 'dotnet/src/Migrator/Dockerfile') 'FROM scratch'
    Set-Content (Join-Path $Dir 'dotnet/src/NoDocker/NoDocker.csproj') '<Project><PropertyGroup><Version>1.0.0</Version></PropertyGroup></Project>'
    Set-Content (Join-Path $Dir 'dotnet/src/Hosting/Hosting.csproj') '<Project><PropertyGroup><Version>0.2.0</Version></PropertyGroup></Project>'
    $errors = 0
    foreach ($c in $cases) {
        $output = Join-Path $Dir 'output.txt'
        Set-Content $output ''
        $env:TAG = $c.Tag; $env:REF_TYPE = 'tag'; $env:OWNER = 'Owner-X'
        $env:GITHUB_OUTPUT = $output.Replace('\', '/'); $env:GITHUB_STEP_SUMMARY = (Join-Path $Dir 'summary.txt').Replace('\', '/')
        Push-Location $Dir
        try { $out = & $bash $script.Replace('\', '/') 2>&1 | Out-String; $code = $LASTEXITCODE }
        finally { Pop-Location; Remove-Item Env:TAG, Env:REF_TYPE, Env:OWNER, Env:GITHUB_OUTPUT, Env:GITHUB_STEP_SUMMARY -ErrorAction SilentlyContinue }
        $lines = @(Get-Content $output)
        $ok = if ($c.Reason) { $code -ne 0 -and $out.Contains($c.Reason) }
        else { $code -eq 0 -and -not @($c.Expect | Where-Object { $_ -notin $lines }) }
        if ($ok) { Write-Host "résolution du paquet, $($c.Name) : OK" }
        else { Write-Host "résolution du paquet, $($c.Name) : attendu $($c.Reason ? "un refus « $($c.Reason) »" : $c.Expect -join ', '), obtenu (code $code) $out $($lines -join ' ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# L'étape « push » de publish-libs.yml, jouée par bash avec un docker simulé : FAKE_MANIFEST dit ce que
# répond « docker manifest inspect » (exists, unknown, absent ou error). Vérifie les push, latest et la déconnexion.
function Test-ImagePush([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'push.sh'
    $fakeDocker = @'
docker() {
  echo "docker $*" >> "$DOCKER_LOG"
  case "$1 ${2:-}" in
    "manifest inspect")
      case "$FAKE_MANIFEST" in
        exists) echo '{"schemaVersion":2}' ;;
        unknown) echo "manifest unknown" >&2; return 1 ;;
        absent) echo "no such manifest: $3" >&2; return 1 ;;
        *) echo "unauthorized: authentication required" >&2; return 1 ;;
      esac ;;
    "load "*|"login "*) cat > /dev/null ;;
  esac
  return 0
}
'@
    [IO.File]::WriteAllText($script, $fakeDocker.Replace("`r`n", "`n") + "`n" + (Get-WorkflowStepScript 'push'))
    $bash = Get-Bash
    $archive = (Join-Path $Dir 'image.tar.gz').Replace('\', '/')
    & $bash -c "echo image | gzip > '$archive'"
    $cases = @(
        @{ Name = 'version nouvelle'; Version = '1.2.0'; Manifest = 'unknown'; Push = @('docker push ghcr.io/o/img:1.2.0', 'docker push ghcr.io/o/img:latest') }
        @{ Name = 'version absente (message du client)'; Version = '1.2.1'; Manifest = 'absent'; Push = @('docker push ghcr.io/o/img:1.2.1', 'docker push ghcr.io/o/img:latest') }
        @{ Name = 'préversion nouvelle'; Version = '1.3.0-rc.1'; Manifest = 'unknown'; Push = @('docker push ghcr.io/o/img:1.3.0-rc.1'); NoLatest = $true }
        @{ Name = 'version déjà publiée'; Version = '1.2.0'; Manifest = 'exists'; Reason = 'existe déjà sur GHCR' }
        @{ Name = 'réponse de GHCR inattendue'; Version = '1.2.0'; Manifest = 'error'; Reason = 'n''a pas pu dire' }
    )
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'docker.log'
        Set-Content $log ''
        $env:IMAGE = 'ghcr.io/o/img'; $env:VERSION = $c.Version; $env:ACTOR = 'bot'; $env:GITHUB_TOKEN = 'jeton-de-test'
        $env:ARCHIVE = $archive; $env:FAKE_MANIFEST = $c.Manifest; $env:DOCKER_LOG = $log.Replace('\', '/')
        $env:GITHUB_STEP_SUMMARY = (Join-Path $Dir 'summary.txt').Replace('\', '/')
        try { $out = & $bash $script.Replace('\', '/') 2>&1 | Out-String; $code = $LASTEXITCODE }
        finally { Remove-Item Env:IMAGE, Env:VERSION, Env:ACTOR, Env:GITHUB_TOKEN, Env:ARCHIVE, Env:FAKE_MANIFEST, Env:DOCKER_LOG, Env:GITHUB_STEP_SUMMARY -ErrorAction SilentlyContinue }
        $calls = @(Get-Content $log | Where-Object { $_ })
        $pushes = @($calls | Where-Object { $_ -like 'docker push *' })
        $loggedOut = $calls[-1] -eq 'docker logout ghcr.io'
        $ok = if ($c.Reason) { $code -ne 0 -and $out.Contains($c.Reason) -and -not $pushes -and $loggedOut }
        else { $code -eq 0 -and (($pushes -join '|') -eq ($c.Push -join '|')) -and $loggedOut }
        if ($ok) { Write-Host "push de l'image, $($c.Name) : OK" }
        else { Write-Host "push de l'image, $($c.Name) : obtenu (code $code) $out / appels : $($calls -join ' ; ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# Joue un script d'étape par bash, avec ces variables d'environnement, depuis un dossier. Rend le code, la sortie
# et les lignes écrites dans GITHUB_OUTPUT.
function Invoke-WorkflowStep([string] $Script, [string] $Dir, [hashtable] $Env, [string] $Folder = $Dir) {
    $output = Join-Path $Dir 'output.txt'
    Set-Content $output ''
    $all = $Env + @{ GITHUB_OUTPUT = $output.Replace('\', '/'); GITHUB_STEP_SUMMARY = (Join-Path $Dir 'summary.txt').Replace('\', '/') }
    foreach ($key in $all.Keys) { [Environment]::SetEnvironmentVariable($key, $all[$key]) }
    Push-Location $Folder
    try { $out = & (Get-Bash) $Script.Replace('\', '/') 2>&1 | Out-String; $code = $LASTEXITCODE }
    finally { Pop-Location; foreach ($key in $all.Keys) { [Environment]::SetEnvironmentVariable($key, $null) } }
    @{ Code = $code; Out = $out; Lines = @(Get-Content $output | Where-Object { $_ }) }
}

# Les étapes « version » et « images » de publish-app.yml, jouées par bash sur des dépôts jetables : forme du tag,
# commit de main ou d'une branche release/*, puis images déduites des briques présentes.
function Test-AppResolve([string] $Dir) {
    $repoDir = Join-Path $Dir 'repo'
    New-Item -ItemType Directory -Force $repoDir | Out-Null
    $version = Join-Path $Dir 'version.sh'
    $images = Join-Path $Dir 'images.sh'
    [IO.File]::WriteAllText($version, (Get-WorkflowStepScript 'version' 'publish-app.yml'))
    [IO.File]::WriteAllText($images, (Get-WorkflowStepScript 'images' 'publish-app.yml'))
    $git = '-C', $repoDir, '-c', 'commit.gpgsign=false', '-c', 'core.hooksPath=/dev/null',
        '-c', 'user.name=harness-test', '-c', 'user.email=harness-test@example.invalid'
    git init -q -b main $repoDir
    git @git commit -q --allow-empty -m main
    git @git update-ref refs/remotes/origin/main HEAD
    git @git switch -q -c release
    git @git commit -q --allow-empty -m release
    git @git switch -q -c work
    git @git commit -q --allow-empty -m work
    $errors = 0
    $cases = @(
        @{ Name = 'version, commit de main'; Tag = 'v1.4.0'; Ref = 'main'; Expect = 'version=1.4.0' }
        @{ Name = 'préversion, commit de main'; Tag = 'v1.4.0-rc.1'; Ref = 'main'; Expect = 'version=1.4.0-rc.1' }
        @{ Name = 'préversion, branche release/*'; Tag = 'v1.4.0-rc.1'; Ref = 'release'; Release = $true; Expect = 'version=1.4.0-rc.1' }
        @{ Name = 'version, branche release/*'; Tag = 'v1.4.0'; Ref = 'release'; Release = $true; Reason = 'absent de « main » :' }
        @{ Name = 'préversion, branche de travail'; Tag = 'v1.4.0-rc.1'; Ref = 'work'; Release = $true; Reason = 'des branches « release/* »' }
        @{ Name = 'préversion sans branche release/*'; Tag = 'v1.4.0-rc.1'; Ref = 'work'; Reason = 'des branches « release/* »' }
        @{ Name = 'tag incomplet'; Tag = 'v1.4'; Ref = 'main'; Reason = 'forme attendue vX.Y.Z' }
        @{ Name = 'lancé sur une branche'; Tag = 'main'; Type = 'branch'; Ref = 'main'; Reason = 'se lance sur un tag' }
        @{ Name = 'dépôt sans main'; Tag = 'v1.4.0'; Ref = 'main'; NoMain = $true; Reason = 'branche « main » absente' }
    )
    foreach ($c in $cases) {
        git @git switch -q --detach $c.Ref
        if ($c.Release) { git @git update-ref refs/remotes/origin/release/1.4.0 release }
        if ($c.NoMain) { git @git update-ref -d refs/remotes/origin/main }
        $r = Invoke-WorkflowStep $version $Dir @{ TAG = $c.Tag; REF_TYPE = ($c.Type ?? 'tag') } $repoDir
        if ($c.Release) { git @git update-ref -d refs/remotes/origin/release/1.4.0 }
        $ok = $c.Reason ? ($r.Code -ne 0 -and $r.Out.Contains($c.Reason)) : ($r.Code -eq 0 -and $c.Expect -in $r.Lines)
        if ($ok) { Write-Host "tag d'une app, $($c.Name) : OK" }
        else { Write-Host "tag d'une app, $($c.Name) : attendu $($c.Reason ?? $c.Expect), obtenu (code $($r.Code)) $($r.Out) $($r.Lines -join ' ')" -ForegroundColor Red; $errors++ }
    }
    $front = '{"name":"front","context":"frontend","file":"frontend/Dockerfile"}'
    $back = '{"name":"back","context":"backend","file":"backend/Dockerfile"}'
    $migrations = '{"name":"migrations","context":"backend","file":"backend/Dockerfile.migrations"}'
    $cases = @(
        @{ Name = 'front, back et base'; Expect = "images=[$front,$back,$migrations]"
            Files = 'frontend/package.json', 'frontend/Dockerfile', 'backend/App.slnx', 'backend/Dockerfile', 'backend/Dockerfile.migrations', 'backend/db/migrations/0001.sql' }
        @{ Name = 'front seul'; Expect = "images=[$front]"; Files = 'frontend/package.json', 'frontend/Dockerfile' }
        @{ Name = 'back seul'; Expect = "images=[$back]"; Files = 'backend/App.slnx', 'backend/Dockerfile' }
        @{ Name = 'front sans Dockerfile'; Reason = 'frontend/Dockerfile absent'; Files = , 'frontend/package.json' }
        @{ Name = 'base sans image des migrations'; Reason = 'backend/Dockerfile.migrations absent'; Files = 'backend/App.slnx', 'backend/Dockerfile', 'backend/db/migrations/0001.sql' }
        @{ Name = 'back Python'; Reason = 'pour un back Python'; Files = 'frontend/package.json', 'frontend/Dockerfile', 'backend/pyproject.toml' }
        @{ Name = 'aucune brique'; Reason = 'aucune image à construire'; Files = , 'README.md' }
    )
    foreach ($c in $cases) {
        $app = Join-Path $Dir 'app'
        if (Test-Path $app) { Remove-Item $app -Recurse -Force }
        foreach ($file in $c.Files) { New-Item -ItemType File -Force (Join-Path $app $file) | Out-Null }
        $r = Invoke-WorkflowStep $images $Dir @{ VERSION = '1.4.0'; REPOSITORY = 'Owner-X/mon-app' } $app
        $ok = if ($c.Reason) { $r.Code -ne 0 -and $r.Out.Contains($c.Reason) }
        else { $r.Code -eq 0 -and $c.Expect -cin $r.Lines -and 'prefix=ghcr.io/owner-x/mon-app' -cin $r.Lines -and (($c.Expect -replace '^images=') | ConvertFrom-Json) }
        if ($ok) { Write-Host "images d'une app, $($c.Name) : OK" }
        else { Write-Host "images d'une app, $($c.Name) : attendu $($c.Reason ?? $c.Expect), obtenu (code $($r.Code)) $($r.Out) $($r.Lines -join ' ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# L'étape « push » de publish-app.yml, jouée par bash avec un docker simulé. FAKE_PUBLISHED liste les images déjà
# sur GHCR, sous la forme image=commit ; « error » à la place du commit simule une réponse inattendue.
# FAKE_DENIED, sous la forme image=N, fait refuser les N premiers envois de l'image. L'attente est simulée.
function Test-AppPush([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'push.sh'
    $fakeDocker = @'
sleep() { :; }
docker() {
  echo "docker $*" >> "$DOCKER_LOG"
  local image="${*: -1}" entry commit=''
  for entry in $FAKE_PUBLISHED; do [[ "${entry%%=*}" == "$image" ]] && commit="${entry#*=}"; done
  case "$1 ${2:-}" in
    "manifest inspect")
      [[ "$commit" != error ]] || { echo "unauthorized: authentication required" >&2; return 1; }
      [[ -n "$commit" ]] || { echo "manifest unknown" >&2; return 1; }
      echo '{"schemaVersion":2}' ;;
    "image inspect") if [[ "$3" == --format ]]; then echo "$commit"; fi ;;
    "load "*|"login "*) cat > /dev/null ;;
    "push "*)
      local denied="${FAKE_DENIED:-}"
      if [[ "${denied%%=*}" == "$image" && $(grep -c "^docker push $image" "$DOCKER_LOG") -le "${denied#*=}" ]]; then
        echo 'error from registry: denied' >&2; return 1
      fi ;;
  esac
  return 0
}
'@
    [IO.File]::WriteAllText($script, $fakeDocker.Replace("`r`n", "`n") + "`n" + (Get-WorkflowStepScript 'push' 'publish-app.yml'))
    $archives = (Join-Path $Dir 'archives').Replace('\', '/')
    $none = (Join-Path $Dir 'empty').Replace('\', '/')
    New-Item -ItemType Directory -Force $archives, $none | Out-Null
    foreach ($n in 'back', 'front') { & (Get-Bash) -c "echo image | gzip > '$archives/$n.tar.gz'" }
    $back, $front = 'ghcr.io/o/app-back:1.4.0', 'ghcr.io/o/app-front:1.4.0'
    $cases = @(
        @{ Name = 'version nouvelle'; Published = ''; Push = $back, $front }
        @{ Name = 'envoi repris'; Published = "$back=abc"; Push = , $front }
        @{ Name = 'tout déjà publié par ce commit'; Published = "$back=abc $front=abc"; Push = @() }
        @{ Name = 'version prise par un autre commit'; Published = "$front=def"; Reason = 'construite depuis le commit « def »' }
        @{ Name = 'réponse de GHCR inattendue'; Published = "$front=error"; Reason = 'n''a pas pu dire' }
        @{ Name = 'premier envoi refusé'; Published = ''; Denied = "$back=1"; Push = $back, $back, $front }
        @{ Name = 'envoi toujours refusé'; Published = ''; Denied = "$back=9"; Push = $back, $back, $back; Reason = "$back : envoi refusé 3 fois" }
        @{ Name = 'aucune archive'; Archives = $none; Reason = 'aucune archive'; NoLogin = $true }
    )
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'docker.log'
        Set-Content $log ''
        $r = Invoke-WorkflowStep $script $Dir @{
            PREFIX = 'ghcr.io/o/app'; VERSION = '1.4.0'; REVISION = 'abc'; ACTOR = 'bot'; GITHUB_TOKEN = 'jeton-de-test'
            ARCHIVES = ($c.Archives ?? $archives); FAKE_PUBLISHED = $c.Published; FAKE_DENIED = $c.Denied; DOCKER_LOG = $log.Replace('\', '/')
        }
        $calls = @(Get-Content $log | Where-Object { $_ })
        $pushes = @($calls | Where-Object { $_ -like 'docker push *' } | ForEach-Object { $_ -replace '^docker push ' })
        $closed = $c.NoLogin ? (-not $calls) : ($calls[-1] -eq 'docker logout ghcr.io')
        $ok = $closed -and (($pushes -join '|') -eq ($c.Push -join '|')) -and ($c.Reason ? ($r.Code -ne 0 -and $r.Out.Contains($c.Reason)) : ($r.Code -eq 0))
        if ($ok) { Write-Host "envoi des images d'une app, $($c.Name) : OK" }
        else { Write-Host "envoi des images d'une app, $($c.Name) : obtenu (code $($r.Code)) $($r.Out) / appels : $($calls -join ' ; ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# L'étape « bricks » de check-repo.yml, jouée par bash : les contrôles déduits du contenu du dépôt.
function Test-CheckBricks([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'bricks.sh'
    [IO.File]::WriteAllText($script, (Get-WorkflowStepScript 'bricks' 'check-repo.yml'))
    $cases = @(
        @{ Name = 'app front et back'; Expect = 'template= node=frontend dotnet=backend'; Files = 'frontend/package.json', 'backend/App.slnx' }
        @{ Name = 'front seul'; Expect = 'template= node=frontend dotnet='; Files = , 'frontend/package.json' }
        @{ Name = 'back seul'; Expect = 'template= node= dotnet=backend'; Files = , 'backend/App.slnx' }
        @{ Name = 'libs'; Expect = 'template= node=node dotnet=dotnet'; Files = 'node/package.json', 'dotnet/Libs.slnx' }
        @{ Name = 'template'; Expect = 'template=true node= dotnet='; Files = 'copier.yml', 'scripts/test.ps1' }
        @{ Name = 'template sans tests'; Reason = 'template sans scripts/test.ps1'; Files = , 'copier.yml' }
        @{ Name = 'dépôt sans brique'; Expect = 'template= node= dotnet='; Files = , 'README.md'; Text = '::notice::rien à contrôler' }
    )
    $errors = 0
    foreach ($c in $cases) {
        $app = Join-Path $Dir 'app'
        if (Test-Path $app) { Remove-Item $app -Recurse -Force }
        foreach ($file in $c.Files) { New-Item -ItemType File -Force (Join-Path $app $file) | Out-Null }
        $r = Invoke-WorkflowStep $script $Dir @{} $app
        $ok = $c.Reason ? ($r.Code -ne 0 -and $r.Out.Contains($c.Reason)) : ($r.Code -eq 0 -and ($r.Lines -join ' ') -ceq $c.Expect -and $r.Out.Contains("$($c.Text)"))
        if ($ok) { Write-Host "contrôles d'un dépôt, $($c.Name) : OK" }
        else { Write-Host "contrôles d'un dépôt, $($c.Name) : attendu $($c.Reason ?? $c.Expect), obtenu (code $($r.Code)) $($r.Out) $($r.Lines -join ' ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# L'étape « report » de check-repo.yml, jouée par bash avec un gh simulé : l'état posé sur le commit selon le
# résultat des jobs.
function Test-CheckReport([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'report.sh'
    [IO.File]::WriteAllText($script, "gh() { echo `"gh `$*`" >> `"`$GH_LOG`"; }`n" + (Get-WorkflowStepScript 'report' 'check-repo.yml'))
    $cases = @(
        @{ Name = 'app front et back'; Results = 'success success success success skipped'; State = 'success'; Text = 'Contrôles du dépôt réussis' }
        @{ Name = 'dépôt sans brique'; Results = 'success success skipped skipped skipped'; State = 'success'; Text = 'Secrets et harness contrôlés ; ni template' }
        @{ Name = 'secret trouvé'; Results = 'success failure skipped skipped skipped'; State = 'failure'; Text = 'Contrôles du dépôt en échec' }
        @{ Name = 'back en échec'; Results = 'success success success failure skipped'; State = 'failure'; Text = 'Contrôles du dépôt en échec' }
        @{ Name = 'PR d''un fork'; Results = 'success success success success skipped'; Fork = $true; Code = 0 }
        @{ Name = 'PR d''un fork, en échec'; Results = 'success success success failure skipped'; Fork = $true; Code = 1 }
        @{ Name = 'contrôle annulé'; Results = 'success success cancelled success skipped'; State = 'failure'; Text = 'Contrôles du dépôt en échec' }
        @{ Name = 'briques introuvables'; Results = 'failure success skipped skipped skipped'; State = 'failure'; Text = 'Contrôles du dépôt en échec' }
    )
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'gh.log'
        Set-Content $log ''
        $r = Invoke-WorkflowStep $script $Dir @{ REPOSITORY = 'o/app'; COMMIT = 'abc'; RESULTS = $c.Results; FORK = $c.Fork ? 'true' : 'false'; RUN_URL = 'https://example.invalid/1'; GH_LOG = $log.Replace('\', '/') }
        $calls = @(Get-Content $log | Where-Object { $_ })
        $ok = $c.Fork ? ($r.Code -eq $c.Code -and -not $calls) : $r.Code -eq 0 -and $calls.Count -eq 1 -and $calls[0].StartsWith("gh api --method POST repos/o/app/statuses/abc -f state=$($c.State) -f context=checks -f description=$($c.Text)")
        if ($ok) { Write-Host "résultat des contrôles, $($c.Name) : OK" }
        else { Write-Host "résultat des contrôles, $($c.Name) : attendu $($c.State), obtenu (code $($r.Code)) $($r.Out) / appels : $($calls -join ' ; ')" -ForegroundColor Red; $errors++ }
    }
    # Le job attend tous les autres, même en échec : un contrôle oublié dans needs donnerait un faux vert.
    $yaml = (Get-Content (Join-Path $repo '.github' 'workflows' 'check-repo.yml') -Raw).Replace("`r`n", "`n")
    $jobs = [regex]::Matches($yaml.Substring($yaml.IndexOf("`njobs:")), '(?m)^  ([a-z][a-z0-9_-]*):$') | ForEach-Object { $_.Groups[1].Value }
    $report = [regex]::Match($yaml, '(?ms)^  report:\n.*?^    steps:').Value
    $needs = [regex]::Match($report, '(?m)^    needs: \[(.+)\]$').Groups[1].Value -split ', '
    $others = @($jobs | Where-Object { $_ -ne 'report' } | Sort-Object)
    if ($others.Count -and ($others -join ' ') -ceq (($needs | Sort-Object) -join ' ') -and $report -match '(?m)^    if: always\(\)$') { Write-Host 'résultat des contrôles, tous les jobs attendus : OK' }
    else { Write-Host "résultat des contrôles : report attend « $needs », jobs du workflow « $others », ou if: always() manque" -ForegroundColor Red; $errors++ }
    $errors
}

# L'étape « dispatch » de update-packages.yml, jouée par bash avec un gh simulé : les branches de Renovate
# (FAKE_BRANCHES), celles qui ont une PR, ouverte ou non (FAKE_KNOWN), les PR ouvertes (FAKE_PRS) et les passages de
# checks.yml, commit et conclusion (FAKE_RUNS).
function Test-PackageDispatch([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'dispatch.sh'
    $fakeGh = @'
gh() {
  echo "gh $*" >> "$GH_LOG"
  local all=" $* " value
  case "$1 $2" in
    "api --paginate") printf '%s\n' $FAKE_BRANCHES ;;
    "api --method")
      if [[ "$all" == *" head=o:"* ]]; then
        # Sans state=all, GitHub ne rend que les PR ouvertes.
        value="${all#* head=o:}"; value="${value%% *}"
        if [[ "$all" == *" state=all "* && " $FAKE_KNOWN " == *" $value "* ]]; then echo 1
        elif [[ "$FAKE_PRS" == *" $value "* ]]; then echo 1; else echo 0; fi
      else
        printf '%s\n' "$FAKE_PRS"
      fi ;;
    "run list")
      value="${all#* --commit }"; value="${value%% *}"
      for run in $FAKE_RUNS; do if [[ "$run" == "$value":* ]]; then echo "run:${run#*:}"; fi; done ;;
  esac
  return 0
}
'@
    [IO.File]::WriteAllText($script, $fakeGh.Replace("`r`n", "`n") + "`n" + (Get-WorkflowStepScript 'dispatch' 'update-packages.yml'))
    $pr = { param($Number, $Branch, $Commit, $Origin = 'o/app') "$Number $Branch $Commit $Origin" }
    $both = (& $pr 4 'renovate/non-major' 'aaa'), (& $pr 5 'renovate/react-20.x' 'bbb')
    $names = 'renovate/non-major renovate/react-20.x'
    $cases = @(
        @{ Name = 'deux PR nouvelles'; Branches = $names; Known = $names; Prs = $both; Launch = 'renovate/non-major', 'renovate/react-20.x' }
        @{ Name = 'PR déjà contrôlée'; Branches = $names; Known = $names; Prs = $both; Runs = 'aaa:success'; Launch = , 'renovate/react-20.x' }
        @{ Name = 'contrôle en cours'; Branches = $names; Known = $names; Prs = $both; Runs = 'aaa: bbb:failure'; Launch = @() }
        @{ Name = 'passage en attente d''approbation'; Branches = $names; Known = $names; Prs = $both; Runs = 'aaa:action_required bbb:cancelled'; Launch = 'renovate/non-major', 'renovate/react-20.x' }
        @{ Name = 'passage en attente, puis contrôle fait'; Branches = $names; Known = $names; Prs = $both; Runs = 'aaa:action_required aaa:success'; Launch = , 'renovate/react-20.x' }
        @{ Name = 'aucune mise à jour'; Branches = ''; Known = ''; Prs = @(); Launch = @() }
        @{ Name = 'PR d''une autre branche ou d''un fork'; Branches = ''; Known = ''; Launch = @()
            Prs = (& $pr 6 'feature/1-x' 'ccc'), (& $pr 7 'renovate/non-major' 'ddd' 'autre/app') }
        @{ Name = 'branche dont la PR est fermée'; Branches = $names; Known = $names; Prs = @(); Launch = @() }
        @{ Name = 'ouverture des PR refusée par GitHub'; Branches = $names; Known = ''; Prs = @(); Launch = @(); Reason = 'Allow GitHub Actions to create and approve pull requests' }
    )
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'gh.log'
        Set-Content $log ''
        $r = Invoke-WorkflowStep $script $Dir @{
            GH_REPO = 'o/app'; GH_LOG = $log.Replace('\', '/'); FAKE_BRANCHES = $c.Branches; FAKE_KNOWN = $c.Known
            FAKE_PRS = ($c.Prs -join "`n"); FAKE_RUNS = ($c.Runs ?? '')
        }
        $launched = @(Get-Content $log | Where-Object { $_ -like 'gh workflow run *' } | ForEach-Object { $_ -replace '^gh workflow run checks\.yml --ref ' })
        $ok = ($launched -join '|') -ceq ($c.Launch -join '|') -and ($c.Reason ? ($r.Code -ne 0 -and $r.Out.Contains($c.Reason)) : ($r.Code -eq 0))
        if ($ok) { Write-Host "contrôles des PR de Renovate, $($c.Name) : OK" }
        else { Write-Host "contrôles des PR de Renovate, $($c.Name) : obtenu (code $($r.Code)) $($r.Out) / lancés : $($launched -join ' ; ')" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# La fusion de la PR « renovate/automerge », rejouée avec un gh simulé : FAKE_STATES liste les états successifs du commit.
function Test-PackageMerge([string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $script = Join-Path $Dir 'merge.sh'
    $fakeGh = @'
sleep() { :; }
gh() {
  echo "gh $*" >> "$GH_LOG"
  case "$*" in
    *"/pulls -f state=open"*) if [[ -n "$FAKE_PR" ]]; then echo "$FAKE_PR"; fi ;;
    *"/commits --jq"*) printf '%s\n' $FAKE_AUTHORS ;;
    *"/status --jq"*)
      local count; count=$(grep -c '/status --jq' "$GH_LOG")
      local states; IFS=',' read -ra states <<< "$FAKE_STATES"
      echo "${states[$((count - 1 < ${#states[@]} ? count - 1 : ${#states[@]} - 1))]}" ;;
  esac
  return 0
}
'@
    [IO.File]::WriteAllText($script, $fakeGh.Replace("`r`n", "`n") + "`n" + (Get-WorkflowStepScript 'merge' 'update-packages.yml'))
    $bot = 'github-actions[bot]'
    $pr = "4 aaa $bot chore(deps): update patch, minor and dev dependencies"
    $cases = @(
        @{ Name = 'contrôles verts'; Pr = $pr; Authors = $bot; States = 'success true'; Merged = $true }
        @{ Name = 'contrôles en cours, puis verts'; Pr = $pr; Authors = $bot; States = 'pending false,pending false,success true'; Merged = $true }
        @{ Name = 'checks pas encore posé'; Pr = $pr; Authors = $bot; States = 'success false'; Text = 'contrôles pas finis' }
        @{ Name = 'contrôle en échec'; Pr = $pr; Authors = $bot; States = 'pending false,failure false'; Text = 'un contrôle a échoué' }
        @{ Name = 'checks vert, autre statut en échec'; Pr = $pr; Authors = $bot; States = 'failure true'; Text = 'un contrôle a échoué' }
        @{ Name = 'commit ajouté à la main'; Pr = $pr; Authors = "$bot moi"; States = 'success true'; Text = 'un autre auteur' }
        @{ Name = 'branche ouverte par quelqu''un d''autre'; Pr = $pr.Replace($bot, 'moi'); Authors = $bot; States = 'success true'; Text = 'un autre auteur' }
        @{ Name = 'aucune PR'; Pr = ''; Authors = ''; States = ''; Text = 'aucune petite mise à jour' }
    )
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'gh.log'
        Set-Content $log ''
        $r = Invoke-WorkflowStep $script $Dir @{
            GH_REPO = 'o/app'; GH_LOG = $log.Replace('\', '/'); TRIES = '4'; PAUSE = '0'; FAKE_PR = $c.Pr; FAKE_AUTHORS = $c.Authors; FAKE_STATES = $c.States
        }
        $calls = (Get-Content $log) -join "`n"
        $merge = 'gh pr merge 4 --squash --delete-branch --match-head-commit aaa --subject chore(deps): update patch, minor and dev dependencies (#4)'
        $ok = $r.Code -eq 0 -and ($c.Merged ? ($calls.Contains($merge) -and $calls.IndexOf('context=auditor') -in 0..$calls.IndexOf($merge)) :
            (-not $calls.Contains('pr merge') -and -not $calls.Contains('context=auditor') -and $r.Out.Contains($c.Text)))
        if ($ok) { Write-Host "fusion des petites mises à jour, $($c.Name) : OK" }
        else { Write-Host "fusion des petites mises à jour, $($c.Name) : obtenu (code $($r.Code)) $($r.Out) / appels : $calls" -ForegroundColor Red; $errors++ }
    }
    $errors
}

# La configuration commune de Renovate, dans update-packages.yml : du JSON valide, les règles promises (délai, sauf
# pour libs ; versions majeures hors du groupe ; seuls les correctifs, les mineures npm et NuGet hors 0.x et les
# dépendances de dev dans le groupe fusionné sans revue), et des expressions qui lisent
# les fichiers de paquets d'un template Copier sans prendre le nom du projet, un script ou une plage pour un paquet.
function Test-RenovateConfig {
    $yaml = Get-Content (Join-Path $repo '.github' 'workflows' 'update-packages.yml') -Raw
    $config = ([regex]::Match($yaml, '(?s)RENOVATE_CONFIG: \|\r?\n(.*?)\r?\n        run: \|').Groups[1].Value) | ConvertFrom-Json
    $ignored = @($config.packageRules | Where-Object { $_.enabled -eq $false -and 'custom.regex' -in $_.matchManagers } | ForEach-Object { $_.matchPackageNames })
    $samples = @{
        npm   = @(
            '  "name": "{{ project_name }}",', '  "version": "0.1.0",', '  "packageManager": "pnpm@10.34.9",', '    "dev": "vite --port {{ port }}",',
            '    "@marblestudio/ui": "^0.2.0",{% if auth != ''none'' %}', '    "react": "19.2.0"'
        ) -join "`n"
        nuget = '    <PackageVersion Include="Shouldly" Version="4.3.0" />{% if postgres %}'
    }
    $found = foreach ($manager in $config.customManagers) {
        foreach ($pattern in $manager.matchStrings) {
            foreach ($m in [regex]::Matches($samples[$manager.datasourceTemplate], $pattern)) {
                if ($m.Groups['depName'].Value -notin $ignored) { "$($m.Groups['depName'])@$($m.Groups['currentValue'])" }
            }
        }
    }
    $expected = '@marblestudio/ui@^0.2.0', 'react@19.2.0', 'pnpm@10.34.9', 'Shouldly@4.3.0'
    $rule = { param($Match) $config.packageRules | Where-Object $Match }
    $libs = & $rule { '@marblestudio/**' -in $_.matchPackageNames -and 'MarbleStudio.**' -in $_.matchPackageNames }
    $group = & $rule { $_.groupName }
    $minor = @($group | Where-Object { $_.groupSlug -eq 'automerge' -and 'minor' -in $_.matchUpdateTypes -and "$($_.matchDepTypes)" -ne 'devDependencies' })
    # « !/…/ » : Renovate garde les versions que l'expression ne reconnaît pas.
    $current = "$($minor.matchCurrentVersion)"
    $unstable = $current -replace '^!/|/$'
    $minorOk = $minor.Count -eq 1 -and (($minor.matchDatasources | Sort-Object) -join ' ') -eq 'npm nuget' -and $current -match '^!/.+/$' -and
        -not @('1.2.0', '^1.2.0', '~7.0.2', '10.0.0' | Where-Object { $_ -match $unstable }) -and
        -not @('0.1.1', '^0.2.0', '~0.5.0' | Where-Object { $_ -notmatch $unstable })
    # Le saut de majeure NuGet présenté comme une mineure : la dernière règle l'emporte, donc après toutes les « automerge ».
    $jump = $group[-1]
    $jumpOk = "$($jump.matchDatasources) | $($jump.matchUpdateTypes) | $($jump.matchJsonata)" -ceq
        'nuget | minor patch | $split(currentValue, ".")[0] != $split(newValue, ".")[0]' -and
        $jump.groupSlug -eq 'non-major' -and $jump.groupName -ceq $group[0].groupName
    # Sans lui, une version NuGet compte comme un minimum : aucune mise à jour n'est jamais proposée dans un template.
    $versioning = @($config.customManagers | Where-Object { $_.datasourceTemplate -eq 'nuget' -and $_.versioningTemplate -ne 'semver-coerced' }).Count -eq 0
    $policy = $versioning -and -not $config.automerge -and $config.minimumReleaseAge -eq '3 days' -and
        $libs.PSObject.Properties['minimumReleaseAge'] -and $null -eq $libs.minimumReleaseAge -and
        # Le job « merge » se fie au nom de la branche : aucune version majeure, ni mineure en 0.x ou d'image hors dev, ne doit y entrer.
        'major' -notin $group.matchUpdateTypes -and $minorOk -and $jumpOk -and
        $group[0].groupSlug -eq 'non-major' -and 'github-actions' -notin $config.enabledManagers -and
        -not @('Dockerfile', 'Dockerfile.jinja', '{% if postgres %}Dockerfile.migrations{% endif %}' | Where-Object { "template/$_" -notmatch $config.dockerfile.managerFilePatterns[0].Trim('/') })
    $ok = $policy -and (($found | Sort-Object) -join ' ') -ceq (($expected | Sort-Object) -join ' ')
    if ($ok) { Write-Host 'configuration de Renovate : OK'; return 0 }
    Write-Host "configuration de Renovate : règles $($policy ? 'OK' : 'fausses'), paquets lus : $($found -join ' ')" -ForegroundColor Red
    1
}

# scripts/db.ps1 et le passage de launch.ps1 par lui, joués dans un projet généré avec un docker et un
# dotnet simulés (scripts PowerShell placés en tête du PATH). FAKE_TABLES liste les tables que psql
# renvoie, FAKE_CONFIG remplace la config compose, FAKE_FAIL fait échouer (code 3, avec un message sur
# la sortie standard) l'appel qui contient ce texte. Vérifie les commandes passées, les codes de sortie
# et les messages.
function Test-DbScript([string] $Project, [string] $Dir) {
    New-Item -ItemType Directory -Force $Dir | Out-Null
    $bin = Join-Path $Dir 'bin'
    $empty = Join-Path $Dir 'empty'
    New-Item -ItemType Directory -Force $bin, $empty | Out-Null
    $fake = @'
$line = "$(Split-Path $PSCommandPath -LeafBase) $($args -join ' ')"
Add-Content -LiteralPath $env:FAKE_LOG $line
if ($env:FAKE_FAIL -and $line.Contains($env:FAKE_FAIL)) { "échec simulé : $env:FAKE_FAIL"; exit 3 }
$all = '{"services":{"db":{"environment":{"POSTGRES_DB":"testapp"}},"migrator":{}}}'
# Comme docker compose : sans tous les profils, la config omet le migrateur (profil tools).
if ($line -match ' config --format json' -and $line -notmatch ' --profile \* ') { '{"services":{"db":{"environment":{"POSTGRES_DB":"testapp"}}}}' }
elseif ($line -match ' config --format json') { $env:FAKE_CONFIG ? $env:FAKE_CONFIG : $all }
elseif ($line -match ' port db 5432') { '127.0.0.1:55432' }
elseif ($line -match 'SELECT' -and $env:FAKE_TABLES) { $env:FAKE_TABLES -split ',' }
exit 0
'@
    foreach ($tool in 'docker', 'dotnet') { Set-Content -LiteralPath (Join-Path $bin "$tool.ps1") $fake }
    $pwsh = (Get-Command pwsh).Source
    $db = Join-Path $Project 'scripts' 'db.ps1'
    $launch = Join-Path $Project 'scripts' 'launch.ps1'
    $compose = Join-Path $Project 'backend' 'compose.yaml'
    $extraData = Join-Path $Project 'backend' 'src' 'Other.Data'
    $migrate = 'run --rm --no-deps --env MIGRATOR_CONNECTION_STRING=Host=db;Port=5432;Username=postgres;Database={0} --env MIGRATOR_ENSURE_DATABASE=true migrator'
    $cases = @(
        @{ Name = 'sans compose.yaml'; Script = $db; Args = @('up'); NoCompose = $true; Reason = 'backend/compose.yaml introuvable'; Absent = @('docker') }
        @{ Name = 'sans docker'; Script = $db; Args = @('up'); NoTools = $true; Reason = 'docker est introuvable' }
        @{ Name = 'up'; Script = $db; Args = @('up'); Calls = @('up --detach --wait db'); Absent = @(' run ') }
        @{ Name = 'migrate'; Script = $db; Args = @('migrate'); Calls = @('up --detach --wait db', ($migrate -f 'testapp')) }
        @{ Name = 'nom de base invalide'; Script = $db; Args = @('migrate', '-Database', 'Test-App'); Reason = 'Nom de base invalide'; Absent = @(' up ') }
        @{ Name = 'nom de base suivi d''un saut de ligne'; Script = $db; Args = @('migrate', '-Database', "testapp`n"); Reason = 'Nom de base invalide'; Absent = @(' up ') }
        @{ Name = 'base réservée'; Script = $db; Args = @('reset', '-Database', 'postgres'); Reason = 'réservée à Postgres'; Absent = @(' up ') }
        @{ Name = 'service db absent'; Script = $db; Args = @('up'); Config = '{"services":{"web":{}}}'; Reason = 'pas de service db'; Absent = @(' up ') }
        @{ Name = 'service migrator absent'; Script = $db; Args = @('migrate'); Config = '{"services":{"db":{"environment":{"POSTGRES_DB":"testapp"}}}}'; Reason = 'pas de service migrator'; Absent = @(' run ') }
        @{ Name = 'échec de docker compose up'; Script = $db; Args = @('up'); Fail = ' up '; Reason = 'docker compose up a échoué (code 3)'; Out = 'échec simulé :  up ' }
        @{ Name = 'échec de la config compose, message rendu'; Script = $db; Args = @('up'); Fail = ' config '; Reason = 'docker compose config a échoué (code 3)'; Out = 'échec simulé :  config '; Absent = @(' up ') }
        @{ Name = 'échec du DROP, message rendu'; Script = $db; Args = @('reset'); Fail = 'DROP DATABASE'; Reason = 'docker compose exec a échoué (code 3)'; Out = 'échec simulé : DROP DATABASE'; Absent = @(' run ') }
        @{ Name = 'migration en échec, message rendu'; Script = $db; Args = @('migrate'); Fail = ' run '; Reason = 'docker compose run a échoué (code 3)'; Out = 'échec simulé :  run ' }
        @{ Name = 'reset de la base des tests'; Script = $db; Args = @('reset', '-Database', 'testapp_test')
            Calls = @('DROP DATABASE IF EXISTS "testapp_test" WITH (FORCE)', ($migrate -f 'testapp_test')) }
        @{ Name = 'scaffold'; Script = $db; Args = @('scaffold'); Tables = 'public.invoice,billing.customer'
            Calls = @('dotnet tool restore', 'dotnet restore ', 'dotnet ef dbcontext scaffold Host=127.0.0.1;Port=55432;Username=postgres;Database=testapp Npgsql.EntityFrameworkCore.PostgreSQL',
                '--context TestDbContext --force --no-onconfiguring --table public.invoice --table billing.customer')
            Absent = @(' run ') }
        @{ Name = 'scaffold sans table'; Script = $db; Args = @('scaffold'); Out = 'rien à générer'; Absent = @('dotnet ef') }
        @{ Name = 'scaffold avec deux projets Data'; Script = $db; Args = @('scaffold'); Tables = 'public.invoice'; ExtraData = $true; Reason = 'Un seul projet backend/src/*.Data attendu'; Absent = @('dotnet ') }
        @{ Name = 'échec de dotnet tool restore'; Script = $db; Args = @('scaffold'); Tables = 'public.invoice'; Fail = 'tool restore'; Reason = 'dotnet tool restore a échoué (code 3)'; Absent = @('dotnet ef') }
        @{ Name = 'échec de dotnet restore'; Script = $db; Args = @('scaffold'); Tables = 'public.invoice'; Fail = 'dotnet restore '; Reason = 'dotnet restore a échoué (code 3)'; Absent = @('dotnet ef') }
        @{ Name = 'échec de dotnet ef'; Script = $db; Args = @('scaffold'); Tables = 'public.invoice'; Fail = 'dotnet ef'; Reason = 'dotnet ef dbcontext scaffold a échoué (code 3)'; Out = 'échec simulé : dotnet ef' }
        @{ Name = 'update'; Script = $db; Args = @('update'); Tables = 'public.invoice'; Calls = @(($migrate -f 'testapp'), 'dotnet ef dbcontext scaffold') }
        @{ Name = 'launch avec compose.yaml'; Script = $launch; Args = @('-DryRun'); Out = 'base : scripts/db.ps1 migrate'; Absent = @('docker') }
        @{ Name = 'launch sans compose.yaml'; Script = $launch; Args = @('-DryRun'); NoCompose = $true; NotOut = 'db.ps1' }
        @{ Name = 'launch, migration en échec'; Script = $launch; Args = @(); Fail = ' run '; Reason = 'docker compose run a échoué'; Calls = @(($migrate -f 'testapp')); Absent = @('dotnet watch') }
        @{ Name = 'launch, migration réussie'; Script = $launch; Args = @(); Calls = @(($migrate -f 'testapp'), 'dotnet watch') }
    )
    New-Item -ItemType Directory -Force (Join-Path $Project 'backend' 'src' 'Test.Data'), (Join-Path $Project 'backend' 'src' 'Test.Api') | Out-Null
    $path = $env:PATH
    $errors = 0
    foreach ($c in $cases) {
        $log = Join-Path $Dir 'calls.log'
        Set-Content -LiteralPath $log ''
        if ($c.NoCompose) { Remove-Item -LiteralPath $compose -ErrorAction SilentlyContinue } else { Set-Content -LiteralPath $compose 'name: testapp' }
        if ($c.ExtraData) { New-Item -ItemType Directory -Force $extraData | Out-Null }
        $env:PATH = $c.NoTools ? $empty : "$bin$([IO.Path]::PathSeparator)$path"
        $env:FAKE_LOG = $log; $env:FAKE_TABLES = $c.Tables; $env:FAKE_CONFIG = $c.Config; $env:FAKE_FAIL = $c.Fail
        try { $out = & $pwsh -NoProfile -File $c.Script @($c.Args) 2>&1 | Out-String; $code = $LASTEXITCODE }
        finally {
            $env:PATH = $path
            Remove-Item Env:FAKE_LOG, Env:FAKE_TABLES, Env:FAKE_CONFIG, Env:FAKE_FAIL -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $extraData -ErrorAction SilentlyContinue
        }
        $calls = (Get-Content -LiteralPath $log) -join "`n"
        $ok = ($c.Reason ? ($code -ne 0 -and $out.Contains($c.Reason)) : $code -eq 0) -and
            -not @($c.Calls | Where-Object { -not $calls.Contains($_) }) -and -not @($c.Absent | Where-Object { $calls.Contains($_) }) -and
            (-not $c.Out -or $out.Contains($c.Out)) -and (-not $c.NotOut -or -not $out.Contains($c.NotOut))
        if ($ok) { Write-Host "db.ps1, $($c.Name) : OK" }
        else { Write-Host "db.ps1, $($c.Name) : obtenu (code $code) $out / appels : $calls" -ForegroundColor Red; $errors++ }
    }
    Remove-Item -LiteralPath (Join-Path $Project 'backend') -Recurse -Force
    $errors
}

# Les workflows que le harness pose pour la mise à jour des paquets, et les droits que chacun donne au workflow réutilisable.
$callers = @(
    @{ Name = 'packages.yml'; Uses = 'update-packages.yml'; Rights = 'contents: write', 'pull-requests: write', 'statuses: write', 'issues: read', 'actions: write' }
    @{ Name = 'checks.yml'; Uses = 'check-repo.yml'; Rights = 'contents: read', 'statuses: write' }
)

# Ce plafond est exactement ce que demandent les jobs du workflow réutilisable (« read » compris dans « write »).
function Test-CallerRights {
    $errors = 0
    foreach ($file in $callers) {
        $asked = @(Select-String -Path (Join-Path $repo '.github' 'workflows' $file.Uses) -Pattern '^      ([a-z-]+: (?:read|write))$' | ForEach-Object { $_.Matches[0].Groups[1].Value } | Sort-Object -Unique)
        $asked = @($asked | Where-Object { $_ -notlike '*: read' -or ($_ -replace 'read$', 'write') -notin $asked })
        if (Compare-Object $asked $file.Rights) { Write-Host "$($file.Uses) : droits demandés par ses jobs ($($asked -join ', ')) différents du plafond de $($file.Name)" -ForegroundColor Red; $errors++ }
        else { Write-Host "$($file.Uses), droits de ses jobs : OK" }
    }
    $errors
}

# Un projet généré par une version publiée, puis mis à jour vers l'état courant : les migrations tournent, le travail du
# projet reste, et le doctor passe. L'état courant (modifications non commitées comprises) devient une version v999.0.0
# dans une copie du dépôt : Copier ne joue une migration que d'une version à une autre.
function Test-Migration([string] $Dir) {
    $source = Join-Path $Dir 'source'
    $project = Join-Path $Dir 'project'
    $git = '-c', 'core.autocrlf=false', '-c', 'core.safecrlf=false', '-c', 'commit.gpgsign=false', '-c', 'user.name=harness-test', '-c', 'user.email=harness-test@example.invalid'
    git clone -q $repo $source
    if (-not (git -C $source tag --list v0.7.2)) { Write-Host 'migration : étiquette v0.7.2 absente (git fetch --tags)' -ForegroundColor Red; return 1 }
    Get-ChildItem $source -Force | Where-Object Name -ne '.git' | Remove-Item -Recurse -Force
    foreach ($file in git -C $repo -c core.quotePath=false ls-files --cached --others --exclude-standard) {
        $from = Join-Path $repo $file
        if (-not (Test-Path -LiteralPath $from)) { continue }
        $to = Join-Path $source $file
        New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
        Copy-Item -LiteralPath $from -Destination $to
    }
    git -C $source @git add -A
    git -C $source @git commit -q --allow-empty --no-verify -m 'test: current state'
    git -C $source @git tag v999.0.0

    New-Item -ItemType Directory -Force $project | Out-Null
    git -C $project init -q -b main
    copier copy --quiet --trust --defaults --vcs-ref v0.7.2 --data kind=app --data 'modules=["react", "dotnet"]' --data 'description=Projet à migrer' $source $project 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { Write-Host 'migration : la v0.7.2 ne se génère pas' -ForegroundColor Red; return 1 }
    $agents = Join-Path $project 'AGENTS.md'
    [IO.File]::AppendAllText($agents, "`n- Règle du projet, à garder.`n")
    $before = [IO.File]::ReadAllText($agents)
    # Un ARCHITECTURE.md en Windows-1252 et en CRLF, qui cite l'ancien chemin : seul le chemin change.
    $architecture = Join-Path $project 'ARCHITECTURE.md'
    $old = [Text.Encoding]::Latin1.GetBytes("clé : .harness/agents/core.md`r`n")
    [IO.File]::WriteAllBytes($architecture, $old)
    # Le projet a déjà son backend/AGENTS.md, sans l'import des conventions, et pas de frontend/.
    $ownAgents = Join-Path $project 'backend' 'AGENTS.md'
    New-Item -ItemType Directory -Force (Split-Path $ownAgents) | Out-Null
    [IO.File]::WriteAllText($ownAgents, "# Mon back`n")
    # Un opencode.json et un .agents/skills.json au projet : la mise à jour doit les signaler en conflit.
    $ownConfig = Join-Path $project 'opencode.json'
    [IO.File]::WriteAllText($ownConfig, "{`n  `"model`": `"essai/projet`"`n}`n")
    $ownSkills = Join-Path $project '.agents' 'skills.json'
    New-Item -ItemType Directory -Force (Split-Path $ownSkills) | Out-Null
    [IO.File]::WriteAllText($ownSkills, "{ `"entries`": [] }`n")
    # Un fichier du harness effacé à la main avant la mise à jour : le doctor doit encore le réclamer après.
    $deleted = '.harness/tools/board.ps1'
    Remove-Item -LiteralPath (Join-Path $project $deleted)
    git -C $project @git add -A
    git -C $project @git commit -q --no-verify -m 'chore: init'
    Push-Location $project
    try { copier update --quiet --trust --defaults --conflict inline --vcs-ref v999.0.0 --answers-file .copier-answers.harness.yml 2>&1 | Out-Host }
    finally { Pop-Location }
    $problems = @(
        if ($LASTEXITCODE -ne 0) { "copier update : code $LASTEXITCODE" }
        if ([IO.File]::ReadAllText($agents) -cne $before.Replace('.harness/agents/', '.harness/conventions/')) { 'AGENTS.md mal migré' }
        if ([Convert]::ToHexString([IO.File]::ReadAllBytes($architecture)) -ne [Convert]::ToHexString([Text.Encoding]::Latin1.GetBytes("clé : .harness/conventions/core.md`r`n"))) { 'ARCHITECTURE.md mal migré' }
        if ([IO.File]::ReadAllText($ownAgents) -cne "# Mon back`n") { 'backend/AGENTS.md du projet écrasé' }
        foreach ($file in 'backend/CLAUDE.md', 'frontend/CLAUDE.md', 'frontend/AGENTS.md') { if (-not (Test-Path (Join-Path $project $file))) { "$file absent" } }
        if (Test-Path (Join-Path $project '.harness' 'agents')) { '.harness/agents est resté' }
        if ((git -C $project diff --name-only --diff-filter=U) -join ' ' -cne '.agents/skills.json opencode.json') { 'conflits : opencode.json et .agents/skills.json du projet attendus, et eux seuls' }
        if (-not [IO.File]::ReadAllText($ownConfig).Contains('essai/projet')) { 'opencode.json du projet écrasé' }
    )
    $doctor = Join-Path $project '.harness' 'tools' 'doctor.ps1'
    $out = pwsh -NoProfile -File $doctor -Offline | Out-String
    # Sans blancs : le tableau du doctor coupe ses lignes à la largeur de la console, au milieu d'un mot.
    $flat = $out -replace '\s+'
    if ($flat -notmatch "absents:$([regex]::Escape(($deleted -replace '\s+')))\(") { $problems += "le doctor doit réclamer $deleted, et lui seul : $out" }
    if ($flat -notmatch 'modifiés:\.agents/skills\.json,opencode\.json') { $problems += "le doctor doit signaler les conflits : $out" }
    if ($flat -notmatch 'importsFAILconventionsdotnetjamaischargées') { $problems += "le doctor doit réclamer l'import de backend/AGENTS.md : $out" }
    [IO.File]::AppendAllText($ownAgents, "`n@../.harness/modules/dotnet/conventions.md`n")
    git -C $project checkout -q --theirs -- opencode.json .agents/skills.json
    # Remis en place, plus rien ne manque : la mise à jour n'a pas laissé d'entrée d'un fichier retiré du harness.
    Copy-Item -LiteralPath (Join-Path $source 'template' $deleted) -Destination (Join-Path $project $deleted)
    $out = pwsh -NoProfile -File $doctor -Offline | Out-String
    if ($LASTEXITCODE -ne 0) { $problems += "doctor en échec : $out" }
    # Rejouées, les migrations ne changent plus rien.
    $state = git -C $project status --porcelain | Out-String
    $sums = { (Get-FileHash $agents, $architecture, (Join-Path $project '.harness' 'manifest.json')).Hash -join ' ' }
    $first = & $sums
    Push-Location $project
    try { foreach ($script in 'conventions-folder', 'clean-manifest') { pwsh -NoProfile -File (Join-Path $source 'migrations' "$script.ps1") | Out-Host } }
    finally { Pop-Location }
    if ((& $sums) -ne $first -or (git -C $project status --porcelain | Out-String) -ne $state) { $problems += 'une migration rejouée change le projet' }
    if ($problems) { Write-Host "migration depuis la v0.7.2 : $($problems -join ' ; ')" -ForegroundColor Red; return 1 }
    Write-Host 'migration depuis la v0.7.2 : OK'
    0
}

foreach ($name in $Scenario) {
    if ($name -eq 'migration') {
        Write-Host "`n=== migration" -ForegroundColor Cyan
        if (Test-Migration (Join-Path $work 'migration')) { $failed++ }
        continue
    }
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

    # La racine services a son propre scripts/launch.ps1 : les autotests ne le prennent pas pour celui du harness.
    $foreign = Join-Path $dest 'scripts' 'launch.ps1'
    if ($k -eq 'root') { New-Item -ItemType File -Force $foreign -Value "throw 'pas celui du harness'" | Out-Null }
    pwsh -NoProfile -File (Join-Path $dest '.harness' 'tools' 'doctor.ps1') -Deep -Offline
    if ($LASTEXITCODE -ne 0) { $failed++ }

    # Ses autotests tournent là où le harness pose le script, et là seulement : un test sauté ne se voit pas dans le doctor.
    $config = New-PesterConfiguration
    $config.Run.Path = Join-Path $dest '.harness' 'tests' 'Hooks.Tests.ps1'
    $config.Run.SkipRun = $true
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'None'
    $launchTests = @((Invoke-Pester -Configuration $config).Tests | Where-Object Name -like 'launch.ps1 refuse*')
    $expected = $k -in 'app', 'game', 'sandbox', 'libs' -and ($s.Modules -match '"(react|dotnet)"')
    if ($launchTests.Count -eq 1 -and $launchTests[0].Skip -ne $expected) { Write-Host "autotests de launch.ps1 $($expected ? 'joués' : 'sautés') : OK" }
    else { Write-Host "autotests de launch.ps1 $($expected ? 'sautés à tort' : 'joués à tort'), ou introuvables (kind=$k)" -ForegroundColor Red; $failed++ }
    if ($k -eq 'root') {
        Remove-Item -LiteralPath $foreign
        if (-not (Get-ChildItem (Split-Path $foreign))) { Remove-Item (Split-Path $foreign) }
    }

    # Les autotests lisent ces réglages et sautent ceux qui manquent : leur perte ne se verrait pas dans le doctor.
    $isApp = $k -in 'app', 'game', 'sandbox'
    $rules = Get-Content (Join-Path $dest '.harness' 'harness.json') -Raw | ConvertFrom-Json
    if ($rules.requireIssueRef -eq $isApp -and ('main' -in $rules.protectedBranches) -eq ($isApp -or $k -eq 'infra')) { Write-Host 'protection de main et numéro d''issue : OK' }
    else { Write-Host "protection de main ou numéro d'issue mal réglés (kind=$k)" -ForegroundColor Red; $failed++ }

    # Le modèle de PR demande l'issue liée, sauf dans le dépôt d'idées, qui n'en a pas.
    $linked = (Get-Content (Join-Path $dest '.github' 'pull_request_template.md') -Raw).StartsWith('Closes #')
    if ($linked -eq ($k -ne 'ideas')) { Write-Host 'modèle de PR : OK' }
    else { Write-Host "modèle de PR : « Closes # » $($linked ? 'en trop' : 'manquant') (kind=$k)" -ForegroundColor Red; $failed++ }

    # Les conventions react et dotnet se chargent par frontend/ et backend/ dans une app, un jeu ou le bac à sable, et
    # par core.md ailleurs : jamais par les deux.
    $core = Get-Content (Join-Path $dest '.harness' 'conventions' 'core.md') -Raw
    foreach ($pair in @('frontend', 'react'), @('backend', 'dotnet')) {
        $folder, $module = $pair
        $installed = $s.Modules -match "`"$module`""
        $byFolder = $installed -and $k -in 'app', 'game', 'sandbox'
        $ok = $core.Contains("@../modules/$module/conventions.md") -eq ($installed -and -not $byFolder)
        foreach ($file in 'CLAUDE.md', 'AGENTS.md') { $ok = $ok -and (Test-Path (Join-Path $dest $folder $file)) -eq $byFolder }
        if ($ok) { Write-Host "conventions $module $($byFolder ? "par $folder/" : $installed ? 'par core.md' : 'absentes') : OK" }
        else { Write-Host "conventions $module mal chargées (kind=$k)" -ForegroundColor Red; $failed++ }

        # Biome formate aussi le Markdown de frontend/ et veut « _…_ » : la CI du front échouerait sur « *…* ». Contrôle de
        # texte, car un projet généré ici n'a ni package.json ni Biome. backend/ suit la même écriture.
        # shortcut: ne voit que l'italique, lancer Biome si un autre écart de format passe.
        if ($byFolder) {
            $starred = @(Get-ChildItem (Join-Path $dest $folder) -Filter *.md -Recurse | Select-String '(?<![*\w])\*[^*\s][^*]*\*(?!\*)')
            if (-not $starred) { Write-Host "italique de $folder/ : OK" }
            else { Write-Host "italique « *…* » dans $folder/, écrire « _…_ » : $($starred -join ', ')" -ForegroundColor Red; $failed++ }
        }
    }

    # scripts/launch.ps1 est posé dans une app, un jeu, le bac à sable ou libs qui a un module
    # lançable (react ou dotnet), et nulle part ailleurs.
    $launchable = $k -in 'app', 'game', 'sandbox', 'libs' -and ($s.Modules -match '"(react|dotnet)"')
    if ((Test-Path (Join-Path $dest 'scripts' 'launch.ps1')) -eq $launchable) { Write-Host "scripts/launch.ps1 $($launchable ? 'posé' : 'absent') : OK" }
    else { Write-Host "scripts/launch.ps1 $($launchable ? 'manquant' : 'posé à tort') (kind=$k)" -ForegroundColor Red; $failed++ }

    # scripts/db.ps1 : seulement dans une app, un jeu ou le bac à sable qui a le module dotnet.
    $hasDb = $k -in 'app', 'game', 'sandbox' -and ($s.Modules -match '"dotnet"')
    if ((Test-Path (Join-Path $dest 'scripts' 'db.ps1')) -eq $hasDb) { Write-Host "scripts/db.ps1 $($hasDb ? 'posé' : 'absent') : OK" }
    else { Write-Host "scripts/db.ps1 $($hasDb ? 'manquant' : 'posé à tort') (kind=$k)" -ForegroundColor Red; $failed++ }
    if ($name -eq 'dotnet' -and (Test-DbScript $dest (Join-Path $work 'db-script'))) { $failed++ }

    # Le workflow des images n'existe que dans une app, un jeu ou le bac à sable qui a un front React ou un back .NET.
    $images = Join-Path $dest '.github' 'workflows' 'images.yml'
    $hasImages = $k -in 'app', 'game', 'sandbox' -and ($s.Modules -match '"(react|dotnet)"')
    $content = (Test-Path $images) ? (Get-Content $images -Raw) : ''
    $ok = $hasImages ? ($content -match 'uses: etienneamiche/harness/\.github/workflows/publish-app\.yml@(main|v\d+\.\d+\.\d+)\r?\n' -and $content.Contains('packages: write')) : (-not (Test-Path $images))
    if ($ok) { Write-Host "workflow des images $($hasImages ? 'posé' : 'absent') : OK" }
    else { Write-Host "workflow des images $($hasImages ? 'absent ou mal rendu' : 'posé à tort') (kind=$k)" -ForegroundColor Red; $failed++ }
    if ($name -eq 'dotnet') {
        if (Test-AppResolve (Join-Path $work 'app-resolve')) { $failed++ }
        if (Test-AppPush (Join-Path $work 'app-push')) { $failed++ }
        if (Test-CheckBricks (Join-Path $work 'check-bricks')) { $failed++ }
        if (Test-CheckReport (Join-Path $work 'check-report')) { $failed++ }
        if (Test-PackageDispatch (Join-Path $work 'package-dispatch')) { $failed++ }
        if (Test-PackageMerge (Join-Path $work 'package-merge')) { $failed++ }
        if (Test-RenovateConfig) { $failed++ }
        if (Test-CallerRights) { $failed++ }
    }

    # La mise à jour des paquets et ses contrôles : libs, un template, ou une app qui a un front React ou un back .NET.
    $hasPackages = $hasImages -or $k -in 'libs', 'template'
    foreach ($file in $callers) {
        $path = Join-Path $dest '.github' 'workflows' $file.Name
        $content = (Test-Path $path) ? (Get-Content $path -Raw) : ''
        # Les droits de l'appelant : il en manque un, et GitHub refuse de démarrer le workflow réutilisable.
        $rights = [regex]::Matches($content, '(?m)^      ([a-z-]+: (?:read|write))\r?$') | ForEach-Object { $_.Groups[1].Value }
        $ok = $hasPackages ? (($rights -join '|') -ceq ($file.Rights -join '|') -and $content -match "uses: etienneamiche/harness/\.github/workflows/$([regex]::Escape($file.Uses))@(main|v\d+\.\d+\.\d+)\r?\n") : (-not (Test-Path $path))
        if ($ok) { Write-Host "$($file.Name) $($hasPackages ? 'posé' : 'absent') : OK" }
        else { Write-Host "$($file.Name) $($hasPackages ? 'absent ou mal rendu' : 'posé à tort') (kind=$k)" -ForegroundColor Red; $failed++ }
    }

    # Le workflow de publication n'existe que dans libs. Il appelle le workflow réutilisable du
    # harness, épinglé sur la version installée (main pour une version de développement), et
    # garde l'expression GitHub intacte (le rendu Jinja ne doit pas la consommer).
    $publish = Join-Path $dest '.github' 'workflows' 'publish.yml'
    if ($k -eq 'libs') {
        $content = (Test-Path $publish) ? (Get-Content $publish -Raw) : ''
        $ok = $content -match 'uses: etienneamiche/harness/\.github/workflows/publish-libs\.yml@(main|v\d+\.\d+\.\d+)\r?\n' -and
            $content.Contains('user: ${{ vars.NUGET_USER }}') -and $content.Contains('path: ${{ runner.temp }}/nupkg') -and $content.Contains('id-token: write') -and
            $content.Contains('packages: write')
        if ($ok) { Write-Host 'workflow de publication : OK' }
        else { Write-Host 'workflow de publication absent ou mal rendu' -ForegroundColor Red; $failed++ }
        if (Test-DefaultBranchCheck (Join-Path $work 'default-branch-check')) { $failed++ }
        if (Test-PackageResolve (Join-Path $work 'package-resolve')) { $failed++ }
        if (Test-ImagePush (Join-Path $work 'image-push')) { $failed++ }
    }
    elseif ((Test-Path $publish) -or (-not $hasPackages -and (Test-Path (Join-Path $dest '.github' 'workflows')))) {
        Write-Host "workflow posé à tort (kind=$k)" -ForegroundColor Red; $failed++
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
