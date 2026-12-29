using namespace System.Management.Automation.Language
# secret-guard : un agent ne lit jamais un secret en clair (cadrage §17, couche 3).
# Au mieux de ses moyens : une commande détournée peut passer. Les vraies garanties
# sont l'absence de secret en clair sur le disque et gitleaks au commit.
# L'outil Read n'est pas branché sur ce hook (latence : c'est l'outil le plus appelé) :
# les règles `permissions.deny` de settings.json le couvrent nativement. La règle reste
# capable de le traiter, pour les autotests et si on rebranche Read.
@{
    Name     = 'secret-guard'
    Event    = 'PreToolUse'
    Tools    = 'Read|Edit|Write|MultiEdit|NotebookEdit|Bash|PowerShell'
    Profiles = 'minimal', 'standard', 'strict'
    Kind     = 'guard'
    Run      = {
        param($ctx)
        $config = $ctx.Config
        $secretPaths = @(Get-Value $config 'secretPaths' @())
        $allowPaths = @(Get-Value $config 'secretPathsAllow' @())

        if ($ctx.ToolName -in 'Bash', 'PowerShell') {
            $cmd = Get-Value $ctx.ToolInput 'command' ''
            foreach ($p in @(Get-Value $config 'secretCommands' @())) {
                if ($cmd -match $p) {
                    return @{ Decision = 'deny'; Reason = "cette commande exposerait un secret en clair. Les secrets s'injectent dans le processus qui en a besoin (sops exec-env, launch.ps1), jamais dans la sortie d'une commande." }
                }
            }
            # `$g.Key` ou `_certificates.Pem` ressemble à un fichier de clé. Ce qui est à coup sûr du code est effacé :
            #  - PowerShell : le nom d'une propriété, d'après son analyseur (`Get-Content server.key` et "$d.key" n'en sont pas) ;
            #  - l'accès à une propriété, sans séparateur de chemin, dans le texte qu'une commande écrit dans un fichier de
            #    code. Elle ne doit rien faire d'autre : le fichier écrit pourrait sinon être lancé dans la foulée.
            $text = [Text.StringBuilder]::new($cmd)
            if ($cmd -match '\.(pem|key|pfx|p12)\b') {
                $codeFile = '\.(?:cs|razor|cshtml|[cm]?[jt]s|[jt]sx|ps1|psm1|py|html|s?css|md)'
                $property = '(?<![\w/\\.~*$-])(?:[\w$][\w$.?!\[\]]*|(?<=[)\]])[?!]?)\.(?:pem|key|pfx|p12)(?![\w/\\])'
                $hide = { param([int] $at, [int] $length) [void] $text.Remove($at, $length).Insert($at, ' ', $length) }
                $hideProperties = { param([int] $at, [string] $body) foreach ($m in [regex]::Matches($body, $property, 'IgnoreCase')) { & $hide ($at + $m.Index) $m.Length } }
                if ($ctx.ToolName -eq 'PowerShell') {
                    $errors = $null
                    $ast = [Parser]::ParseInput($cmd, [ref] $null, [ref] $errors)
                    $nodes = @(if (-not $errors) { $ast.FindAll({ $true }, $true) })
                    foreach ($node in $nodes) {
                        if ($node -is [MemberExpressionAst] -and $node.Member -is [StringConstantExpressionAst] -and $node.Member.StringConstantType -eq 'BareWord') {
                            & $hide $node.Member.Extent.StartOffset $node.Member.Extent.Text.Length
                        }
                    }
                    $isCodeFile = { param($node) $node -and $node.Extent.Text -match "^[^@].*$codeFile[`"']?$" }
                    $writes = 0; $others = 0
                    foreach ($node in $nodes) {
                        if ($node -is [CommandAst]) {
                            $name = $node.GetCommandName()
                            if ($name -in 'Set-Location', 'cd', 'Join-Path') { continue }
                            $target = if ($name -in 'Set-Content', 'Add-Content', 'Out-File') {
                                $bound = [StaticParameterBinder]::BindCommand($node, $true).BoundParameters
                                foreach ($p in 'Path', 'LiteralPath', 'FilePath') { if ($bound.ContainsKey($p)) { $bound[$p].Value } }
                            }
                        }
                        elseif ($node -is [InvokeMemberExpressionAst]) {
                            $target = if ($node.Extent.Text -match '^\[(System\.)?IO\.File\]::(Write|Append)AllText\(') { $node.Arguments[0] }
                        }
                        elseif ($node -is [FileRedirectionAst]) { $target = $null }
                        else { continue }
                        if (& $isCodeFile $target) { $writes++ } else { $others++ }
                    }
                    if ($writes -and -not $others) {
                        foreach ($node in $nodes) {
                            if ($node -is [StringConstantExpressionAst] -or $node -is [ExpandableStringExpressionAst]) {
                                if ("$($node.StringConstantType)" -like '*HereString') { & $hideProperties $node.Extent.StartOffset $node.Extent.Text }
                            }
                        }
                    }
                }
                else {
                    # Rien que des `cat > fichier <<'FIN'` à la suite, après un `cd` ou un `mkdir -p` éventuel.
                    $path = '(?:"[\w./:~$@+ \[\]-]+"|[\w./:~$@+-]+)'
                    $file = "(?:`"[\w./:~`$@+ \[\]-]+$codeFile`"|[\w./:~`$@+-]+$codeFile)"
                    $write = "cat (?:>>? ?$file <<'(?<d>\w+)'|<<'(?<d>\w+)' >>? ?$file)\n(?<body>(?>(?:(?!\k<d>\r?(?:\n|\z))[^\n]*\n)*))\k<d>(?:\s*\n\s*|\z)"
                    $written = [regex]::Match($cmd, "\A\s*(?:(?:cd|mkdir -p) $path\s*(?:&&|;|\n)\s*)*(?:$write)+\z")
                    foreach ($body in $written.Groups['body'].Captures) { & $hideProperties $body.Index $body.Value }
                }
            }
            # Le moindre jeton de la commande qui désigne un fichier secret suffit.
            foreach ($token in "$text" -split '[\s"''`;|&<>()]+' | Where-Object { $_ }) {
                $t = $token -replace '\\', '/'
                if ((Test-AnyMatch $t $secretPaths) -and -not (Test-AnyMatch $t $allowPaths)) {
                    return @{ Decision = 'deny'; Reason = "la commande touche un fichier secret ('$token'). Un agent ne lit ni ne manipule les secrets : demander à l'utilisateur." }
                }
            }
            return
        }

        $path = Get-Value $ctx.ToolInput 'file_path' (Get-Value $ctx.ToolInput 'notebook_path' '')
        $full = ($path -replace '\\', '/')
        if ((Test-AnyMatch $full $secretPaths) -and -not (Test-AnyMatch $full $allowPaths)) {
            @{ Decision = 'deny'; Reason = "'$path' est un fichier secret : un agent ne le lit ni ne l'écrit. Demander à l'utilisateur." }
        }
    }
}
