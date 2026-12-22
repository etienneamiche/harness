#Requires -Version 7.4
# .harness/agents/ est devenu .harness/conventions/ (v0.8.0). Copier renomme les fichiers du harness, mais n'écrit jamais
# dans AGENTS.md et ARCHITECTURE.md, qui sont au projet : sans ceci, l'import des conventions ne mènerait à rien, sans signal.
# Lancé par Copier à la racine du projet, à chaque mise à jour (_migrations de copier.yml) : ne change rien ensuite.

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
# Latin-1 associe un caractère à chaque octet : tout ce qui n'est pas le chemin ressort à l'identique, quel que soit
# l'encodage du fichier, BOM et fins de ligne compris.
$bytes = [Text.Encoding]::Latin1
foreach ($name in 'AGENTS.md', 'ARCHITECTURE.md') {
    $file = Join-Path $PWD $name
    if (-not (Test-Path -LiteralPath $file)) { continue }
    $text = $bytes.GetString([IO.File]::ReadAllBytes($file))
    $new = $text.Replace('.harness/agents/', '.harness/conventions/')
    if ($new -ceq $text) { continue }
    [IO.File]::WriteAllBytes($file, $bytes.GetBytes($new))
    Write-Host "harness : $name cite maintenant .harness/conventions/"
}
