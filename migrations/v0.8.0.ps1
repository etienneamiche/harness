#Requires -Version 7.4
# Migration vers la v0.8.0, lancée par Copier à la racine du projet après la mise à jour (_migrations de copier.yml).
# .harness/agents/ devient .harness/conventions/. Copier renomme les fichiers du harness, mais n'écrit jamais dans
# AGENTS.md et ARCHITECTURE.md, qui sont au projet : sans ceci, l'import des conventions ne mènerait à rien, sans signal.

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
foreach ($name in 'AGENTS.md', 'ARCHITECTURE.md') {
    $file = Join-Path $PWD $name
    if (-not (Test-Path -LiteralPath $file)) { continue }
    $text = [IO.File]::ReadAllText($file)
    $new = $text.Replace('.harness/agents/', '.harness/conventions/')
    if ($new -ceq $text) { continue }
    # UTF-8 sans BOM, fins de ligne du projet gardées.
    [IO.File]::WriteAllText($file, $new, [Text.UTF8Encoding]::new($false))
    Write-Host "harness : $name cite maintenant .harness/conventions/"
}
