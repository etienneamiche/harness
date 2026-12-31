# Changelog

Format : [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/). Versions : [semver](https://semver.org/lang/fr/).

## [0.11.4] - 2026-12-31

Corrige le contrôle `Test-Recut` sur les here-strings PowerShell (LF/CRLF) dans `git-guard`, ainsi que trois cas limites relevés sur la 0.11.3 (`memory-guard`, `secret-guard`, `git-guard`). **À la mise à jour** : rien à faire.

### Corrigé
- **`git-guard` (`Test-Recut` et `Test-Inert`)** (#223) : retire les délimiteurs `@'\r?\n` / `(\r?\n)?'@` des here-strings PowerShell (LF et CRLF) et ancre la détection du `\` final avec `\z` ; limite l'exception de redirection `$env:TEMP`/`$env:TMP` à PowerShell et filtre les here-strings dans les redirections et dans l'option `-C` de `git`. **À la mise à jour** : rien à faire.
- **`memory-guard`** (#223) : restreint le suivi de `-t`/`--target-directory` à `cp`/`mv` et ignore la valeur du suffixe `-S` séparé (`cp -S -t`, `cp -bS -t`, `cp -t <dir> -S -t`). **À la mise à jour** : rien à faire.
- **`secret-guard`** (#223) : écarte les paramètres de cible abrégés répétés (`-Pa … -Pa …`) avant `StaticParameterBinder::BindCommand` (refus propre `fichier secret` sans erreur interne). **À la mise à jour** : rien à faire.

## [0.11.3] - 2026-12-31

Durcit `destructive-guard`, `git-guard`, `secret-guard`, `auditor-write` et `memory-guard` sur les cas limites relevés lors des revues de la 0.11.2. **À la mise à jour** : rien à faire.

### Corrigé
- **`destructive-guard` (`Get-BashTarget` et `Get-PowerShellTarget`)** (#221) : `--` clôt l'analyse des options de `rm` (un nom comme `-r`, `-rf`, `--force` ou `--` placé après `--` est traité comme cible), les affectations à des variables d'environnement, spéciales ou en lecture seule (`PATH`, `LD_PRELOAD`, `IFS`, `BASH_ENV`, `HOME`, `UID`, `EUID`, `PPID`, etc.) sont refusées, et la lecture `$elements[$i + 1]` est bornée. **À la mise à jour** : rien à faire.
- **`git-guard` (`Test-Inert`)** (#221) : la boucle `git -C` applique `Test-Recut` et refuse variables/here-strings dans le chemin, une réaffectation PowerShell sans espace (`$body='…'`) met à jour `$literals` avec `Test-Recut`, et une redirection indirecte par variable (`> $x.md`) n'est plus ignorée. **À la mise à jour** : rien à faire.
- **`secret-guard`** (#221) : la branche Bash (`cat > fichier <<'EOF'`) interdit les `:` hors lettre de lecteur en tête (flux NTFS) et accepte les fins de ligne CRLF ; côté PowerShell, `$isCodeFile` restreint la lettre de lecteur aux positions d'ouverture, `WriteAllText()` vérifie le nombre d'arguments, et `Set-Content`/`Add-Content`/`Out-File` exige un seul paramètre de cible. **À la mise à jour** : rien à faire.
- **`auditor-write` et `memory-guard`** (#221) : `auditor-write` rejette `..` dans `$ctx.Cwd` sur chemin relatif, rejette `claude-harness ` (espace/point final) et ancre l'extension avec `\z` ; `memory-guard` reconnaît `cp -t<dir>` collé côté Bash. **À la mise à jour** : rien à faire.

## [0.11.2] - 2026-12-31

Durcit trois règles de garde (`memory-guard`, `auditor-write`, `secret-guard`) sur des cas limites relevés en revue. **À la mise à jour** : rien à faire.

### Corrigé
- **`memory-guard` sous `StrictMode`, `--` et paramètres PowerShell `:`** (#219) : les lectures `$words[++$i]` sont bornées (`$i + 1 -lt $words.Count`), `--` clôt l'analyse des options, les paramètres PowerShell avec `:valeur` (y compris multilignes et paramètres communs comme `-Debug:$false`, `-ProgressAction:Ignore`, `-PipelineVariable:pv`, `-Path:'…'`, `-Destination:'…'`) sont correctement reconnus, et les motifs jokers dans les noms d'options sont échappés. **À la mise à jour** : rien à faire.
- **`auditor-write` face aux traversées `lien/../…` sur POSIX** (#219) : tout segment `..` dans le chemin brut est refusé avant `[IO.Path]::GetFullPath`. **À la mise à jour** : rien à faire.
- **`secret-guard` et flux NTFS dans `$isCodeFile`** (#219) : interdit tout `:` hors lettre de lecteur suivie d'un séparateur de chemin (ex. `'src/a.ps1:b.cs'`, `'C:/src/a.ps1:b.cs'`), tout en gardant `(Join-Path 'C:/app' 'a.cs')`. **À la mise à jour** : rien à faire.

## [0.11.1] - 2026-12-30

Le `frontend/AGENTS.md` livré par la 0.11.0 faisait échouer la CI du front. **À la mise à jour** : corriger ce fichier à la main dans un projet déjà passé en 0.11.0.

### Corrigé
- **Format de `frontend/AGENTS.md`** (#217) : Biome formate aussi le Markdown et veut l'italique en `_…_`, le texte livré était en `*…*`, et `pnpm lint` échouait. Même correction dans `backend/AGENTS.md`, que Biome ne lit pas. **À la mise à jour** :
  - depuis la 0.11.0, le fichier appartient au projet et n'est pas réécrit : dans `frontend/AGENTS.md`, remplacer `*À compléter : ce qui ne vaut que pour ce dossier.*` par `_À compléter : ce qui ne vaut que pour ce dossier._`, ou par les commandes et pièges du dossier. `pnpm --dir frontend lint:fix` fait aussi la correction ;
  - dans `backend/AGENTS.md`, la même correction est facultative ;
  - depuis une version plus ancienne, rien à faire si ces fichiers n'existent pas encore : ils arrivent corrigés.

## [0.11.0] - 2026-12-30

Tous les dépôts vivent sur `main` seul, les conventions de stack se chargent par dossier, et OpenCode et Antigravity reçoivent les mêmes règles et skills que Claude Code. **À la mise à jour** : finir de quitter `develop` avant de commencer, commiter le harness avant les briques, et avoir Copier 9.5 ou plus (détails ci-dessous).

### Ajouté
- **Règles et skills lisibles par OpenCode et Antigravity** (#207) : `opencode.json` et `.agents/` renvoient vers les mêmes conventions et les mêmes skills, sans copie. Ils sont protégés et contrôlés par le doctor. `core.md` dit quoi faire sans subagents ni hooks, et reçoit les règles de travail avec l'utilisateur. Claude Code reste la référence : les garde-fous n'existent que là, et ces fichiers n'ont pas encore été essayés dans les deux outils. Copier 9.5 au minimum. **À la mise à jour** :
  - un `opencode.json` ou un fichier de `.agents/` du même nom déjà présent sort en conflit : garder la version du harness, sinon le doctor échoue. Les réglages OpenCode propres au projet vont dans `.opencode/opencode.json`, qu'OpenCode fusionne avec l'autre ;
  - tout le dossier `.agents/` devient protégé et contrôlé par le doctor, y compris les règles et skills que le projet y avait déjà ;
  - à la racine `services`, ajouter `!/.agents/` et `!/opencode.json` à la liste blanche du `.gitignore` ;
  - reprendre dans l'`AGENTS.md` de la racine, et dans celui de `frontend/` ou de `backend/` s'il existait déjà, la phrase « Si ton outil ne charge pas la ligne `@…` ». Facultatif pour OpenCode et Antigravity ; pour tout autre outil, c'est le seul chemin vers les conventions.
- **Règle `memory-guard`** (#213) : écrire dans la mémoire automatique de Claude Code est refusé, sauf `poste-local.md` et `MEMORY.md`, et le refus dit où ranger l'information dans le dépôt. Lire et supprimer une fiche restent permis. Dans un shell, seules les écritures reconnaissables sont vues. **À la mise à jour** : rien à faire ; les fiches existantes restent en place, à trier vers les dépôts.
- **Donnée manquante** (#197) : les conventions demandent de l'afficher comme inconnue, avec un test, et `auditor` le vérifie. **À la mise à jour** : rien à faire.

### Modifié
- **`main` seul, sans gitflow** (#206) : une app, un jeu et un bac à sable suivent le même circuit que les autres dépôts. Une branche courte part de `main`, sa PR s'y fusionne en squash, release comprise, et une version est un tag. `/release` n'a plus ni hotfix ni report : un correctif urgent est un `fix/<n>-<slug>`, suivi d'une version. `main` reste protégée et le numéro d'issue exigé. `merge-pr.ps1 -Strategy merge` ne sert plus qu'à fusionner un ancien `develop`. **À la mise à jour** : rien à faire dans un dépôt sans `develop`. Dans un dépôt qui l'a encore, `/feature`, `/ship` (sauf pour une PR déjà ouverte) et `/release` s'arrêtent, et `/review` comme `/lint` comptent aussi les fichiers venus de `develop`. De préférence avant la mise à jour :
  - finir la release ou le hotfix en cours, et fusionner ou fermer les PR ouvertes vers `develop` ;
  - sur GitHub, faire de `main` la branche par défaut ;
  - ouvrir une PR de `develop` vers `main`, liée à une issue, puis après `/audit-pr` la fusionner par `merge-pr.ps1 -Pr <n> -Strategy merge` ;
  - supprimer `develop` sur GitHub, puis, en local, repasser sur `main` à jour.
- **Conventions de stack chargées par dossier** (#195) : dans une app, un jeu ou un bac à sable, celles de `react` et de `dotnet` ne sont plus importées par `core.md`. Claude Code les charge quand il lit ou crée un fichier de `frontend/` ou de `backend/`, par deux fichiers nouveaux : `<dossier>/CLAUDE.md`, au harness, et `<dossier>/AGENTS.md`, au projet, où vont aussi les commandes et pièges du dossier. Les autres types de dépôt et les autres modules ne changent pas. Le doctor échoue si ces conventions ne sont chargées par aucun fichier, et avertit si un fichier est importé à la racine et par le dossier. **À la mise à jour** :
  - commiter la mise à jour du harness **avant** celle des briques : Copier refuse de mettre à jour `frontend/` ou `backend/` tant que ces nouveaux fichiers n'y sont pas commités, et `update-project.ps1` s'arrête alors après le harness. Commiter, puis le relancer ;
  - un `frontend/AGENTS.md` ou `backend/AGENTS.md` déjà présent n'est pas écrasé : y ajouter la ligne que le doctor réclame, `@../.harness/modules/<module>/conventions.md` ;
  - un `CLAUDE.md` déjà présent dans l'un de ces dossiers appartient désormais au harness : déplacer d'abord son contenu dans l'`AGENTS.md` du dossier.

### Corrigé
- **Lire ou citer une opération réservée** (#57) : `git-guard` ne refuse plus la lecture simple d'un script réservé, ni la plupart des textes qui citent une opération réservée, ni `helm template -f` à la ligne après `gh api`. Dans le doute, il refuse encore. Les lancer reste réservé. **À la mise à jour** : rien à faire.
- **`auditor` écrit son commentaire avec l'outil `Write`** (#57), limité à un `.md` ou un `.json` du dossier temporaire du système. **À la mise à jour** : rien à faire.
- **Propriétés `Key` et `Pem`** (#198) : `secret-guard` ne prend plus pour un fichier de clé une propriété PowerShell, ni un accès à une propriété dans une commande qui ne fait qu'écrire un fichier de code. **À la mise à jour** : rien à faire.
- **Suppression dans le dossier temporaire de la session** (#199) : `destructive-guard` laisse passer du premier coup une commande qui ne fait que supprimer des chemins absolus et littéraux sous ce dossier. **À la mise à jour** : rien à faire ; demande Claude Code 2.1.257 ou plus, sinon rien ne change.

## [0.10.0] - 2026-12-28

Les mineures npm et NuGet se fusionnent seules quand leurs contrôles sont verts, et chaque projet est invité à remplir les spécificités de son `AGENTS.md`. **À la mise à jour** : remplir cette section si le doctor la signale.

### Ajouté
- **Spécificités d'`AGENTS.md`** (#190) : le doctor donne un avertissement quand la section « Spécificités de ce projet » est vide ou contient encore le texte livré, et `/start-project` la rédige dans `drafts/<app>/AGENTS.md`, validée avec les autres documents. **À la mise à jour** : un `AGENTS.md` jamais rempli donne cet avertissement, sans faire échouer le doctor ; remplir la section.

### Modifié
- **Renovate fusionne aussi seul les mineures npm et NuGet** (#189) quand leurs contrôles sont verts, y compris dans les templates. Une mineure d'un paquet en `0.x` hors dépendances de dev, une mineure d'image, de Node ou du SDK .NET et une version majeure attendent toujours une revue ; dans un template, où Renovate ne reconnaît pas les dépendances de dev, leurs mineures en `0.x` aussi. Un saut de majeure NuGet que Renovate présente comme une petite mise à jour attend désormais une revue, correctifs compris. **À la mise à jour** : rien à faire ; les PR de Renovate déjà ouvertes sont refaites au passage suivant.

## [0.9.1] - 2026-12-26

Ce que les premiers essais réels de la 0.9.0 ont montré. **À la mise à jour** : rien à faire, sauf un `.claude/settings.local.json` déjà suivi (ci-dessous).

### Modifié
- **`/evolve` sans nouvel ADR** (#187) quand la décision est déjà écrite et que sa condition est remplie : il passe à l'issue. **À la mise à jour** : rien à faire.

### Corrigé
- **PR de Renovate jamais contrôlées** (#185) : depuis la 0.9.0, GitHub crée pour elles un passage en attente d'approbation, que `packages.yml` prenait pour un contrôle fait. Il lance de nouveau leurs contrôles, et la PR des correctifs se fusionne seule. **À la mise à jour** : rien à faire.
- **Autotests à la racine `services`** (#182) : `doctor.ps1 -Deep` y prenait le `scripts/launch.ps1` de `services` pour celui du harness, et 18 tests échouaient. **À la mise à jour** : rien à faire.
- **Réglages locaux de Claude Code** (#182) : `.claude/settings.local.json` entre dans le bloc du `.gitignore` géré par le harness. **À la mise à jour** : s'il est déjà suivi dans un dépôt, le retirer de Git.

## [0.9.0] - 2026-12-26

La racine `services` a ses propres skills, chaque PR est contrôlée par la CI, les petites mises à jour vertes se fusionnent seules, et `/release` ouvre la PR de version dans `homelab`. **À la mise à jour** : une fois la version installée dans un dépôt public, exiger les statuts `checks` et `auditor` sur `main` (README, « À faire une fois par dépôt »).

### Ajouté
- **Skill `/audit-all`** (#170), à la racine `services` : synthèse de `scripts/audit.ps1`, par ordre d'urgence, avec la cause de chaque échec. **À la mise à jour** : rien à faire.
- **Skill `/integrate`** (#169), à la racine `services` : analyse un site développé à côté, en lecture seule, et rend un rapport puis un plan d'issues, sans réécrire le code métier. **À la mise à jour** : rien à faire.
- **Skill `/start-project`** (#168), à la racine `services` : démarre un projet depuis une idée ou une description. Spécification, archi, roadmap et infra se valident dans `drafts/<app>/`, puis `new-project.ps1` crée le dépôt et ouvre une issue par feature. **À la mise à jour** : rien à faire.
- **Skill `/evolve`** (#167), à la racine `services` : pour un besoin que l'écosystème ne couvre pas. Il compare au catalogue, fait rédiger un ADR par `architect`, attend la décision, puis ouvre une issue par dépôt à modifier. **À la mise à jour** : rien à faire.
- **`/release` ouvre la PR de version dans `homelab`** (#178) : une fois les images du tag publiées, `open-version-pr.ps1` change la version déployée de l'app, sur une branche. La fusion, qui déploie, reste à l'utilisateur. **À la mise à jour** : rien à faire.
- **Renovate fusionne seul les correctifs et les dépendances de dev** (#177) quand leurs contrôles sont verts, dans une PR à part, et suit les images de base des `Dockerfile` et des fichiers compose. **À la mise à jour** : rien à faire ; une PR `renovate/non-major` déjà ouverte est refaite au passage suivant.
- **`checks.yml` tourne sur chaque PR** (#176), et plus seulement sur celles de Renovate. Il contrôle aussi les secrets de l'historique (gitleaks) et le harness du dépôt (doctor). **À la mise à jour** : dans un dépôt privé, ces minutes comptent dans le quota de GitHub.
- **Statut `auditor`** (#176) : le verdict de l'auditeur se voit sur la PR, posé par `/audit-pr` (`merge-pr.ps1 -StatusOnly`), et au plus tard par `merge-pr.ps1` avant la fusion. **À la mise à jour** : rien à faire.

### Modifié
- **`/doctor` à la racine `services`** (#170) passe par `scripts/harness-doctor.ps1`, qui contrôle le poste, la racine et chaque dépôt.
- **`architect` lit le catalogue** de `services` (#167) avant de proposer une archi ou une infra, et dit quand il manque. **À la mise à jour** : dans une app clonée sous `services`, Claude Code peut demander une fois l'accès à `../docs/catalog/`.
- **Modèle de PR sans `Closes #`** (#161) dans le dépôt d'idées, dont les PR n'ont pas d'issue. **À la mise à jour** : rien à faire.

### Corrigé
- **Dépôt sans front ni back** (#161) : `checks.yml` y échouait. Il passe, et le statut posé sur le commit dit qu'il n'y avait rien à contrôler. Le bac à sable garde ses workflows d'app, même vide : il existe pour essayer le harness. **À la mise à jour** : rien à faire.
- **Autotests d'un projet sans module** (#160) : quatre tests de `doctor.ps1 -Deep` échouaient dans un tel dépôt cloné, comme la racine `services` ou un template.
- **Hook `pre-commit` ignoré hors de Windows** (#172) : son fichier n'était pas exécutable, et Git le sautait sans arrêter le commit. **À la mise à jour**, sur Linux ou macOS : si `ls -l .harness/githooks/pre-commit` ne montre pas de `x`, lancer `git update-index --chmod=+x .harness/githooks/pre-commit`, puis `chmod +x` sur le fichier.
- **Autotests sur Linux** (#172) : ils y passent aussi. Ceux du lint du module `infra` y sont sautés, ils demandent Windows.

## [0.8.1] - 2026-12-25

Les conventions décrivent la plateforme réelle : Authelia pour la connexion, et un chart commun dans `homelab`. **À la mise à jour** : une app en `forward-auth` monte `MarbleStudio.Hosting`, et un projet `infra` remplace `required_version` (détails ci-dessous).

### Modifié
- **`deploy/` ne contient que `values.yaml`** (#165) : les réglages de l'app, pour le chart commun que `homelab` héberge. `structural-watch` ne prend plus un `deploy/Chart.yaml` pour un bloc venu d'un template. **À la mise à jour** : un projet qui a ce fichier le garde tant qu'il n'est pas passé au chart commun.
- **Authelia au lieu d'Authentik** (#163) : les conventions `dotnet`, `react` et `game` décrivent le SSO du homelab tel qu'il est, réservé aux apps privées. L'option `google` du front est à refuser, car sans effet avec Authelia, et la connexion des joueurs passe par le back. En `forward-auth`, l'API lit les quatre en-têtes `Remote-*`, avec `MarbleStudio.Hosting` 0.5.0 ou plus. **À la mise à jour** : une app en `forward-auth` monte cette bibliothèque en même temps. L'identifiant de l'utilisateur y devient le nom de son compte Authelia : les identifiants déjà enregistrés par l'app ne correspondent plus.

### Corrigé
- **Version d'OpenTofu dans le module `infra`** (#162) : les conventions demandaient `required_version`, qu'OpenTofu ignore dans un `.tf` depuis la 1.12. Elles demandent `language { compatible_with { opentofu = "~> 1.13.0" } }`, et le lint ne lance plus la règle `terraform_required_version` de tflint, qui refusait un module sans `required_version`. **À la mise à jour** : dans un projet `infra`, remplacer `required_version` par ce bloc dans chaque module de `tofu/` ; il demande OpenTofu 1.12 ou plus.

## [0.8.0] - 2026-12-22

La mise à jour d'un projet devient fiable de bout en bout, un changement utile remonte vers son template par `/upstream`, et les défauts trouvés en équipant un poste neuf sont corrigés. **À la mise à jour** : `.harness/agents/` devient `.harness/conventions/` ; la mise à jour corrige elle-même l'import dans `AGENTS.md`, et le doctor échoue si cet import ne mène à rien. La commande complète est dans le README, « Mettre à jour un projet ». Un projet en retard de plusieurs versions applique aussi les notes des versions traversées, dont celle de la 0.7.0 (réglage Actions du dépôt).

### Ajouté
- **Skill `/upstream`** (#154) : remonte vers son template, ou vers le harness, un changement fait dans un projet. Il trie ce qui vaut pour tous, le fait valider, le porte dans la source et y ouvre une PR. L'outil `.harness/tools/upstream-diff.ps1` montre ce que le projet a changé par rapport à la version installée, sans rien écrire. **À la mise à jour** : rien à faire.

### Modifié
- **`.harness/agents/` devient `.harness/conventions/`** (#156) : ce dossier contient les conventions, et se confondait avec `.claude/agents/`, celui des subagents. Le doctor signale désormais un import qui ne mène à rien, dans `AGENTS.md` ou dans un fichier qu'il importe. **À la mise à jour** : une migration (`--trust`) corrige l'import dans `AGENTS.md` et `ARCHITECTURE.md`. Un autre fichier du projet qui cite l'ancien chemin se corrige à la main.

### Corrigé
- **Fichier retiré du harness** (#156) : après une mise à jour qui supprime un fichier, le doctor le croyait effacé à la main. Le manifeste oublie maintenant les fichiers que la mise à jour a retirés, et eux seuls.
- **Installation des plugins** (#4) : `claude plugin install` réécrivait `.claude/settings.json` dans une autre mise en forme, ce que la mise à jour suivante prenait pour une modification du projet. `post-install.ps1` et `doctor.ps1 -Fix` remettent le fichier tel qu'il était.
- **Avis de nouvelle version** (#56, #50) : le doctor et le message de début de session n'annoncent plus une mise à jour à un projet en avance sur le dernier tag, ni d'après les tags d'un autre dépôt source.
- **Mise à jour d'un projet** (#3, #11) : le README et le fichier de réponses donnent la commande complète, la branche à créer et le sort du manifeste.
- **Mises à jour de paquets d'un dépôt privé** (#149) : Renovate s'arrêtait au démarrage, faute de pouvoir lire les issues du dépôt. Le workflow et le `packages.yml` des projets donnent maintenant `issues: read`. **À la mise à jour** : rien à faire pour un projet installé depuis une version publiée. Un projet installé depuis une version de développement appelle le workflow de `main` : GitHub refuse de démarrer son passage tant que `copier update` n'a pas ajouté ce droit à son `packages.yml`.
- **Scripts `test`, `lint` et `build`** (#150) : les conventions les annonçaient comme des fichiers du harness, qui ne les livre pas. Ils sont propres au projet, et facultatifs, sauf `scripts/test.ps1` dans un template, et `structural-watch` ne les prend plus pour des blocs venus d'un template.
- **Premier envoi des images d'une app** (#147) : `publish-app.yml` retente deux fois un envoi refusé par GHCR, qui refuse souvent le premier envoi d'un nouveau paquet. Un refus durable arrête toujours le workflow, en nommant l'image.
- **Plugins sur un poste neuf** (#142) : `doctor.ps1 -Fix` et l'installation du harness ajoutent les marketplaces déclarées dans `settings.json` avant d'installer les plugins ; sans elles, l'installation échouait. Après `-Fix`, le doctor relit le registre au lieu d'afficher « OK » d'office : un plugin toujours absent reste un échec, avec la raison donnée par `claude`. La marketplace officielle d'Anthropic est désormais déclarée.
- **Autotest des secrets avec age 1.4** (#144) : `doctor.ps1 -Deep` échouait sur un poste équipé de `sops` et d'age 1.4, qui crée par défaut une clé post-quantique. L'autotest demande une clé classique, et accepte aussi une version d'age plus ancienne.
- **Garde-fous coupés par un réglage local** (#53) : `config-protection` protège aussi `.claude/settings.local.json` et le `.claude/settings.json` d'un dossier parent. Un agent ne peut plus y écrire `disableAllHooks`, `HARNESS_HOOK_PROFILE` ou `HARNESS_DISABLED_HOOKS` pour lever un refus. Le doctor avertit quand un de ces réglages est présent dans le réglage local du projet ou dans le réglage utilisateur, et nomme le fichier.

## [0.7.2] - 2026-12-17

Les conventions .NET suivent l'ADR 0001 de `services` : minimal APIs en tranches verticales, comme `template-dotnet`. Livrable de la phase 6, permis pendant le gel du harness. **À la mise à jour** : rien à faire.

### Modifié
- **Conventions du module `dotnet` et skill `dotnet-webapi`** (#138) : ils décrivent les minimal APIs en tranches verticales de `template-dotnet` (ADR 0001 de `services`) à la place des contrôleurs et des couches `Service` et `Dal`. Le mode `forward-auth` énonce ses deux conditions de confiance : la NetworkPolicy, et le middleware sur chaque route de Traefik. Elles ne disent plus que les dépôts d'apps sont publics.
- **Conventions du module `react`** (#138) : avec `auth`, y compris `forward-auth`, le front contient l'utilisateur courant, les permissions et l'impersonation ; seuls la page de connexion et le jeton sont propres à `oidc`.
- **Conventions du module `game`** (#138) : les projets `Services` et `Dal` sont propres aux jeux, et le skill `dotnet-webapi` cède à ces conventions.
- **Conventions communes** (#138) : la base Postgres des tests d'intégration est recréée et migrée avant chaque série de tests.

## [0.7.1] - 2026-12-17

Correctif de la 0.7.0 : dans un template, Renovate propose enfin les mises à jour des paquets NuGet. **À la mise à jour** : rien à faire.

### Corrigé
- **Mise à jour des paquets NuGet d'un template** (#134) : Renovate n'en proposait aucune pour `Directory.Packages.props.jinja`, car il lisait chaque version comme un minimum. `libs` et les apps n'étaient pas touchés. Le quatrième chiffre d'une version (`3.7.0.1`) est ignoré : un paquet numéroté ainsi se suit à la main. La suite de test vérifie ce réglage.
- **Conventions du module `dotnet`** (#134) : la version du migrateur commun se monte à la main, dans `backend/compose.yaml` et `backend/Dockerfile.migrations` ; Renovate ne met pas encore à jour les images.

## [0.7.0] - 2026-12-16

La CI minimale des apps : à chaque tag, une app construit ses images et les pousse, privées, sur GHCR ; chaque lundi, Renovate propose les mises à jour des paquets npm et NuGet, contrôlées avant revue. Livrable de la phase 6, permis pendant le gel du harness. **À la mise à jour** : cocher « Allow GitHub Actions to create and approve pull requests » dans les réglages Actions du dépôt, sinon `packages.yml` échoue dès qu'il a une PR à ouvrir. Une app, un jeu ou un bac à sable créé avant la v0.6.0 de `template-react` ou de `template-dotnet` reçoit d'abord leurs Dockerfiles (`update-project.ps1` de `services`), sinon son prochain tag `vX.Y.Z` échoue, sans rien publier. Une app, un jeu ou un bac à sable avec un front React et un back Python voit chacun de ses tags échouer, quelle que soit la version de ses templates, tant qu'aucun template ne livre son image. Un dépôt qui n'est ni `libs`, ni un template, ni une app, un jeu ou un bac à sable avec `react` ou `dotnet`, ne reçoit aucun workflow.

### Ajouté
- **Images des apps** (#128) : à chaque tag `vX.Y.Z`, une app construit ses images (front, back, migrations) et les pousse, privées, sur GHCR. Le workflow réutilisable `publish-app.yml` les déduit des Dockerfiles des templates (v0.6.0 et suivantes), refuse un tag posé hors de `main` (ou de `release/*` pour une préversion) et ne remplace jamais une version publiée ; un envoi interrompu se reprend. Le harness pose `.github/workflows/images.yml` dans les apps, jeux et bacs à sable qui ont le module `react` ou `dotnet`.
- **Mise à jour hebdomadaire des paquets npm et NuGet** (#130) : chaque lundi, Renovate ouvre une PR pour les versions mineures et les correctifs, et une par version majeure, trois jours après leur parution (sans délai pour les paquets de `libs`), puis les contrôles du dépôt tournent sur chaque PR. Jamais de fusion automatique, aucun jeton stocké. Le harness pose `packages.yml` et `checks.yml` dans `libs`, les templates, et les apps, jeux et bacs à sable qui ont le module `react` ou `dotnet` ; ils appellent `update-packages.yml` et `check-repo.yml`.
- Suite de test : les étapes de `publish-app.yml`, `update-packages.yml` et `check-repo.yml` sont jouées par bash (docker et gh simulés), et la configuration de Renovate est relue.

### Modifié
- **Conventions et guide de revue, « Une PR = une issue »** (#130) : une PR de mise à jour des paquets, ouverte par Renovate, n'a pas d'issue ; son titre de fusion porte le numéro de la PR.

## [0.6.8] - 2026-12-12

Le lancement groupé d'une app front + back : `scripts/launch.ps1` lance ensemble le front React et le back .NET, et le module `react` régénère le client de l'API quand le back change (`api: openapi` de `template-react`). Livrable de la phase 6, permis pendant le gel du harness. **À la mise à jour** : un projet front + back, qui ne se lançait plus depuis la 0.6.4, se relance par `scripts/launch.ps1`, qui démarre aussi le back (et migre la base si `backend/compose.yaml` existe) : le lancement du front à la main n'est plus nécessaire. Un front lancé seul ne reçoit plus les secrets de dev ; un module hors du harness qui veut les secrets déclare `secrets: true` dans son bloc `launch`.

### Ajouté
- **Lancement groupé** (#124) : devant `frontend/` et `backend/`, `scripts/launch.ps1` applique les migrations (si `backend/compose.yaml` existe), passe les installations, démarre le back en tâche de fond dans la même console, puis le front au premier plan. Quand le front s'arrête, le back est arrêté avec ses processus enfants. Une brique de fond déjà arrêtée est signalée avec son code ; après un Ctrl+C, seulement si elle s'est arrêtée plus de 5 s avant la fin. Le bloc `launch` d'un module gagne `foreground` (react) ; deux premiers plans sont refusés.
- **Régénération du client de l'API** (#124) : contrôle de fin de tour « client de l'API » du module `react`. Quand `backend/openapi.json` ou un `.cs` du back change, et que le front a `orval.config.ts` et ses dépendances installées, il lance `pnpm api:generate` puis `pnpm typecheck`, après le build du back qui réécrit `openapi.json`.
- Suite de test : lancement groupé réel avec des modules et un sops factices (ordre, secrets, back arrêté, back mort tôt, codes de Ctrl+C), et régénération du client avec un pnpm et un dotnet factices.

### Modifié
- **Secrets de dev pour les seules briques qui les déclarent** (#124) : le champ `secrets` du bloc `launch` (dotnet) fait passer la commande par `sops exec-env`. Le front ne les reçoit plus, même lancé seul. Un `-SecretsFile` qui ne sert à aucune brique est signalé.
- **Conventions des modules `react` et `dotnet`** (#124) : `api:generate` rejoint les scripts attendus du `package.json` du front avec `api: openapi`, le contrôle de fin de tour régénère le client, et le lancement groupé est décrit (front au premier plan, back en tâche de fond, secrets au seul back).
- **Ordre des contrôles de fin de tour** (#124) : les modules passent dans l'ordre de leur nom, sur tout système (dotnet avant react).

## [0.6.7] - 2026-12-10

La base locale des apps .NET : `scripts/db.ps1` tient le Postgres local que déclare `backend/compose.yaml` (option postgres de `template-dotnet`), avec le migrateur commun de `libs`, et `scripts/launch.ps1` migre la base avant l'app. Les conventions Données suivent. Livrable de la phase 6, permis pendant le gel du harness. **À la mise à jour** : rien à faire tant que l'app n'a pas de `backend/compose.yaml`.

### Ajouté
- **`scripts/db.ps1`** (#120), dans une app, un jeu ou le bac à sable qui a le module `dotnet` : il tient le Postgres local que déclare `backend/compose.yaml`, posé par l'option postgres de `template-dotnet` (service `db`, Postgres sur `127.0.0.1` sans mot de passe, et service `migrator`, l'image du migrateur commun de `libs`, qui peut être rangé sous un profil). `up` démarre Postgres et attend qu'il soit prêt ; `migrate` applique les migrations, la base étant créée si elle manque ; `scaffold` régénère le code EF dans `backend/src/*.Data/Generated/` par l'outil local `dotnet-ef`, sans le journal du migrateur ; `update` enchaîne les deux ; `reset` supprime la base puis la migre. `-Database` vise une autre base que celle du compose, celle des tests par exemple. Livrable de la phase 6, permis pendant le gel du harness.
- **Base locale au lancement** (#120) : quand `backend/compose.yaml` existe, `scripts/launch.ps1` lance `db.ps1 migrate` avant l'app, et s'arrête si la migration échoue.
- Suite de test : `scripts/db.ps1` et le passage de `launch.ps1` par lui, joués dans un projet généré avec un docker et un dotnet simulés, chemins d'erreur compris ; `db.ps1` n'est posé que là où il sert.

### Modifié
- **Conventions du module `dotnet`, section Données** (#120) : le code EF généré vit dans `MyApp.Data/Generated/`, et les migrations passent par le migrateur commun (image GHCR, version figée dans `backend/compose.yaml`) au lieu d'un exécutable `MyApp.Migrations` propre à l'app. L'agent `db-ops` passe par `scripts/db.ps1 update`. `backend/compose.yaml` devient un fichier structurel à la place de `*.Migrations/`. Le reste de l'architecture suit l'ADR 0001 de `services` à l'étape 8 de la phase 6.

## [0.6.6] - 2026-12-10

La publication d'une image sur GHCR depuis `libs`, pour l'exécutable de migration commun de l'option postgres ; la publication refuse désormais un chemin de paquet qui contient `..`, pour tous les registres. Livrable de la phase 6, permis pendant le gel du harness. **À la mise à jour** de `libs` : `publish.yml` accorde `packages: write` au workflow réutilisable.

### Ajouté
- **Publication d'une image sur GHCR** (#116) : le workflow réutilisable de publication de `libs` accepte un registre `ghcr` dans `release.json` (`path` sous `dotnet/` avec un `.csproj` et un `Dockerfile`, et `image`). Il vérifie et construit l'image sans droit d'écriture, puis la pousse en `ghcr.io/<propriétaire>/<image>:<version>` (et `latest` hors préversion) depuis un job qui porte seul `packages: write`, avec le `GITHUB_TOKEN`. Une version déjà publiée est refusée. Le `publish.yml` de `libs` accorde désormais `packages: write` au workflow réutilisable. Pour l'exécutable de migration commun, livrable de la phase 6, permis pendant le gel du harness.
- Suite de test : l'étape de résolution du paquet est jouée par bash sur un dépôt jetable (registre `ghcr`, ses refus, et un paquet NuGet), et l'étape de push avec un docker simulé (version nouvelle sous ses deux messages d'absence, préversion sans `latest`, version déjà publiée, réponse inattendue de GHCR, déconnexion dans tous les cas).

### Modifié
- La publication refuse un chemin de paquet qui contient un segment `..`, pour tous les registres.

## [0.6.5] - 2026-12-09

Les secrets de dev injectés au lancement : `scripts/launch.ps1` passe par `sops exec-env` quand l'app a un fichier de secrets de dev, et s'arrête si ce fichier existe sans `sops` installé. Livrable de la phase 6, permis pendant le gel du harness.

### Ajouté
- **Secrets de dev au lancement** (#112) : `scripts/launch.ps1` fait passer la commande de lancement par `sops exec-env` quand l'app a un fichier de secrets de dev, `homelab/secrets/dev/<project_name>.sops.yaml` dans le dossier voisin du projet, ou celui de `-SecretsFile`. Les valeurs n'arrivent que dans l'environnement du processus lancé ; l'installation ne les reçoit pas, et `-DryRun` ne déchiffre rien. Sans fichier (ou sans `project_name` reconnu), rien ne change. **Un fichier présent sans `sops` installé arrête le lancement** : `sops` vient du profil admin de `setup-workstation.ps1`. Livrable de la phase 6, permis pendant le gel du harness.

## [0.6.4] - 2026-12-09

Le lancement de l'API .NET par `scripts/launch.ps1`, pour les apps « .NET seul » de `template-dotnet` ; un projet qui a `frontend/` et `backend/` ne lance plus son front, jusqu'au lancement groupé. Livrable de la phase 6, permis pendant le gel du harness.

### Ajouté
- **Lancement de l'API .NET** (#108) : le module `dotnet` déclare un bloc `launch` qui lance l'unique projet `backend/src/*.Api` par `dotnet watch --non-interactive`, et refuse s'il n'y en a aucun ou plusieurs ; il ne vise pas `dotnet/` de `libs`, qui n'a rien à lancer. `scripts/launch.ps1` est posé dans une app, un jeu, le bac à sable ou `libs` qui a le module `react` ou `dotnet`, donc aussi dans une app « .NET seul ». Livrable de la phase 6, permis pendant le gel du harness.
- Scénario `dotnet` (app « .NET seul ») dans la suite de test du harness, qui vérifie aussi, pour chaque scénario, que `scripts/launch.ps1` n'est posé que là où un module se lance.

### Modifié
- **Un projet qui a `frontend/` et `backend/` ne se lance plus** (#108) : un jeu, le bac à sable ou une app React et .NET lançait son front ; `scripts/launch.ps1` y trouve désormais deux briques et refuse, jusqu'au lancement groupé du front et du back, prévu plus tard dans la phase 6. **À la mise à jour** d'un tel projet : lancer le front à la main (`pnpm --dir frontend dev`) en attendant.

## [0.6.3] - 2026-12-08

La publication des paquets de `libs` réservée aux commits fusionnés : un tag posé hors de la branche par défaut ne publie plus rien. Exception au gel du harness pendant les phases 5 et 6.

### Corrigé
- **Publication de `libs` réservée aux commits fusionnés** (#104) : `publish-libs.yml` refuse, dès son premier job, un tag `<paquet>-v<version>` posé sur un commit absent de la branche par défaut du dépôt. Un tag sur une branche de travail publiait le paquet sans revue. Le contrôle est joué par la suite de test (scénario `libs`). Exception au gel du harness pendant les phases 5 et 6.

## [0.6.2] - 2026-12-08

La publication des paquets de `libs` par la CI, sans jeton stocké : un tag par paquet déclenche un workflow réutilisable du harness, appelé depuis `libs`. Exception au gel du harness pendant les phases 5 et 6.

### Ajouté
- **Publication des paquets de `libs` par la CI** (#100) : un dépôt de type `libs` reçoit `.github/workflows/publish.yml`, qui appelle le workflow réutilisable `publish-libs.yml` du harness, épinglé sur la version installée. Un tag `<paquet>-v<version>`, déclaré dans `release.json`, vérifie et empaquette le paquet sans droit OIDC, puis le publie dans un job à part : sur npm par `npm stage publish` (approbation du mainteneur sur npmjs.com), sur nuget.org par `NuGet/login`, depuis `publish.yml`, car nuget.org n'accepte que des jetons émis par un workflow du dépôt. Les deux passent par *trusted publishing* (OIDC), sans jeton stocké. Exception au gel du harness pendant les phases 5 et 6. **À la mise à jour** de `libs` : ajouter `release.json`, la variable de dépôt `NUGET_USER`, et déclarer le workflow `publish.yml` comme éditeur de confiance sur npm et nuget.org.
- Scénario `libs` dans la suite de test du harness.

## [0.6.1] - 2026-12-07

Le module `dotnet` prêt pour `MarbleStudio.Hosting`, qui arrive dans `dotnet/` de `libs` : ses contrôles de fin de tour visent aussi ce dossier, et ses conventions passent à .NET 11. Exception au gel du harness pendant les phases 5 et 6.

### Modifié
- **Contrôles du module `dotnet` par dossier** (#96) : `dotnet format` et le build passent par `roots` et visent `backend/` d'une app et `dotnet/` de `libs`, où arrive `MarbleStudio.Hosting`. Le contrôle des numéros de migration reste sur `backend/`. `dotnet/Directory.Build.props` est protégé comme celui de `backend/`.
- **.NET 11** (#96) : les conventions du module `dotnet` passent de .NET 10 LTS à .NET 11 (STS, supportée jusqu'au 14 novembre 2028, comme .NET 10 LTS). **À la mise à jour** : un projet resté en .NET 10 lit désormais « .NET 11 » dans ses conventions ; monter son `global.json` et ses `TargetFramework`.

## [0.6.0] - 2026-12-06

Le module `react` à jour pour les premiers vrais projets de la phase 5 : contrôles de fin de tour dans `frontend/` et `node/`, Biome sans réglage déprécié, et le lancement d'un front par `scripts/launch.ps1`. Exception au gel du harness pendant les phases 5 et 6.

### Ajouté
- **`scripts/launch.ps1`** (#92), dans une app (et `libs`) qui a le module `react` : il lance la brique que déclare le bloc `launch` d'un `module.json`, après son installation si besoin (`pnpm install` quand `node_modules` manque, puis `pnpm dev`). `-DryRun` affiche les commandes sans les lancer. Plusieurs briques ensemble et les secrets de dev viendront en phase 6.

### Modifié
- **Contrôles de fin de tour par dossier** (#92) : un contrôle de `stopChecks` peut déclarer `roots`, la liste des dossiers où il s'applique ; `files` porte alors sur le chemin sous ce dossier, et `{root}` est remplacé par son nom. Le module `react` vise `frontend/` et `node/` : les contrôles voient enfin le code de `libs`.
- **Typecheck du module `react`** (#92) : il lance le script `typecheck` du projet au lieu de `tsc -b`. **À la mise à jour** : le `package.json` du front doit avoir les scripts `typecheck` et `dev` (c'est le cas d'un front généré par `template-react` et de `libs`). Dans un front généré par `template-react`, ce script réécrit l'arbre des routes avant `tsc` : une route ajoutée ne bloque plus la fin du tour.
- **Biome du module `react`** (#92) : `preset: "recommended"` remplace `recommended: true`, déprécié par Biome 2.6, et `css.parser.tailwindDirectives` est activé (Tailwind v4 dans les CSS).

## [0.5.0] - 2026-12-03

La revue `/audit-pr` proportionnée au risque de la PR, avant le gel du harness pendant les phases 5 et 6 de la roadmap.

### Modifié
- **Revue proportionnée** (#87) : `/audit-pr` donne une portée à `auditor`, et le guide de revue dit ce que chacune lit et exécute.
  - **suivi** : dès qu'une revue précédente existe, `auditor` vérifie chacun de ses constats dans le code et relit le diff depuis le commit revu, avec les appelants et les contrats de ce qu'il modifie et les conventions des modules touchés, sans relire le reste de la PR. Il lance les tests des fichiers touchés et de leurs appelants (la suite entière si un contrat change), le lint si le diff touche du code, le doctor s'il touche `.harness/`, `.claude/` ou `template/` ou si la revue précédente en dépendait. Il repasse en revue complète si le diff dépasse les corrections demandées, ou si aucune revue précédente n'était complète et que le diff sort du périmètre doc.
  - **doc** : une PR de Markdown seul (hors `.claude/`, `.harness/`, `template/`, `AGENTS.md` et `CLAUDE.md`) est revue sur son diff et les fichiers qu'il cite, sans tests ni doctor. `auditor` repasse en revue complète si un fichier sort de ce périmètre.
  - **complète** : les autres premiers passages, ou sur demande (`/audit-pr <n> complète`). Après une revue précédente, elle vérifie d'abord chacun de ses constats, comme un suivi.

  Les mineurs restent à corriger avant fusion. Le marqueur et `merge-pr.ps1` ne changent pas.
- **`/audit-pr` en Sonnet** (#87) : le skill déclare `model: sonnet`, car la préparation ne fait que lire l'état de la PR et transmettre. `auditor` reste en Opus. Sur 213 passages mesurés, la préparation consommait 38 % des tokens d'entrée, en Opus.

## [0.4.0] - 2026-11-20

Le module `infra`, préalable de H1 dans la piste homelab de la roadmap.

### Ajouté
- **Module `infra`** (#71), réservé au type `infra` (refusé ailleurs par Copier). Ses conventions couvrent le rangement du dépôt, l'accord explicite de l'utilisateur avant toute action qui modifie l'infra, le contexte de cluster toujours nommé, le plan OpenTofu enregistré avant l'apply, les versions figées, Ansible dans WSL Ubuntu, les manifestes en GitOps et les secrets SOPS + age. Elles précisent qu'un fichier de secrets est chiffré en entier, sauf les manifestes `Secret` de Kubernetes, et que la lecture des secrets n'est jamais libre (`kubectl get secret -o yaml`, `tofu output`, `tofu state pull`, `helm get values`, `--diff` d'Ansible sans `no_log` ni `diff: false`). Avec ce module, `doc-sprawl` accepte les notes d'une machine, `hosts/<hôte>/<fichier>.md` (#5). Un autotest vérifie que les conventions de chaque module installé sont importées par `core.md`. `tools/test.ps1` génère un projet `infra` et refuse `infra` dans une app.
- **Secrets d'infra**, dans tous les projets (la racine clone aussi le dépôt d'infra) (#6) :
  - `secret-guard` et `permissions.deny` refusent la lecture d'une clé age `keys.txt`, de l'état OpenTofu (`*.tfstate`), de ses variables (`*.tfvars`, `*.tfvars.json`), des kubeconfig (`kubeconfig`, `*.kubeconfig`, `kubeconfig.yaml`, `k3s.yaml`, tout `~/.kube/`) et des jetons de jonction de k3s (`rancher/k3s/server/token`, `node-token`, `agent-token`) ;
  - un plan `*.tfplan` est refusé en lecture par `permissions.deny`, à l'extraction (`unzip`, `tar`, `7z`, `Expand-Archive`) par `secret-guard`, et à l'indexation par le `pre-commit`. `tofu plan -out=<périmètre>.tfplan` et `tofu apply <périmètre>.tfplan` restent permis ;
  - `secret-guard` refuse les commandes qui affichent un secret, quel que soit l'ordre des options : `kubectl config view --raw` ou `--flatten`, `kubectl get` d'un secret (la ressource `secret`, pas un namespace ni un label qui contient le mot) avec une sortie `-o yaml|kyaml|json|jsonpath|go-template|template|custom-columns` (et leurs variantes `-file`) ou `--template`, `kubectl get --raw` d'un chemin `/secrets`, `kubectl edit` d'un secret, `tofu output`, `tofu show -json` ou `--json`, `tofu state pull`, l'option `-show-sensitive` de `tofu plan`, `show` et `state show` (`tofu.exe` aussi), et `helm get` sauf `notes` et `metadata` ;
  - le `pre-commit` refuse un `*.sops.yaml` qui n'est pas chiffré, document YAML par document, jusqu'à la fin du fichier : sans bloc `sops:` avec un `mac` chiffré, avec une valeur ou un commentaire en clair, ou avec une ligne étrangère au bloc `sops:` (seules les clés de SOPS y sont admises). Un manifeste `Secret` de Kubernetes (`apiVersion: v1`, `kind: Secret`) n'a besoin que de `data` et `stringData` chiffrés, tout autre fichier l'est en entier. Les valeurs vides que SOPS laisse en clair (`""`, `null`, `~`, `{}`, `[]`) sont acceptées ;
  - le `pre-commit` lit les noms de fichiers indexés sans les citer (`core.quotePath=false`, `-z`) : un nom non ASCII n'échappe plus au contrôle des noms ni à celui de SOPS.
- **Accord avant une action sur l'infra** (module `infra`, #72), dans tous les profils de hooks :
  - `infra-guard` refuse par défaut tout appel à `kubectl`, `helm`, `tofu`, `terraform`, `argocd` et `ansible*`, et donne un code, sauf une lecture reconnue : `kubectl get`, `describe`, `logs`, `diff`, `rollout status`, `auth can-i`, `config view`…, ou toute action avec `--dry-run=client|server` ; `helm template`, `lint`, `list`, `status`, `history`, `get`, `show`, `repo`, `dependency`…, ou `install|upgrade --dry-run` ; `tofu plan`, `show`, `validate`, `fmt`, `init` (sans `-migrate-state`), `providers`, `state list|show`, `workspace list|show|select` ; `ansible-playbook --check`, `--syntax-check` ou `--list-*` ; `ansible --version` ou `--list-hosts`, `ansible-lint`, `ansible-inventory`… ; `argocd app list|get|diff|history|manifests…`, ou une aide (`--help`). L'utilisateur écrit `ok infra <code>`, seul dans son message, et `infra-approval` enregistre l'accord : la même commande, relancée à l'identique, passe une fois. Un message qui contient autre chose (« pas ok infra 1234 ») n'autorise rien. La garde refuse, au mieux de ses moyens, ce qui donnerait un accord sans l'utilisateur : citer un code, toucher l'état des accords (`claude-harness`, aussi refusé en lecture et en écriture), rejouer un message (`UserPromptSubmit`, `claude --resume`). L'agent tourne sous le même compte que l'utilisateur : un détour assez déterminé reste possible ;
  - une action `kubectl` ou `helm` doit nommer son cluster en clair (`--context home`, `--kube-context home`, ni variable ni substitution) ; `tofu apply` doit viser un plan enregistré (`*.tfplan`), et `tofu destroy` passe par `tofu plan -destroy -out=…` ;
  - la commande est découpée selon son shell : Bash pour l'outil Bash, `bash -c` et `ssh` ; PowerShell pour l'outil PowerShell, `pwsh -c` et `iex` ; `cmd /c`. Chaque dialecte a ses guillemets (`$'…'` et `${…}` en Bash, here-strings `@'…'@` en PowerShell), son échappement, sa continuation de ligne (`\`, `` ` ``, `^`) et ses commentaires. Une substitution (`$(…)`, `` `…` ``, `(…)`, `{…}` en PowerShell) et le corps d'un heredoc sont lus comme des commandes à part. Après les affectations et les préfixes (`wsl`, `sudo`, `timeout`, `xargs`, `k3s`…), le programme décide. Pour `kubectl`, `helm` et `argocd`, le verbe est lu comme le lit cobra, leur analyseur d'options. Le script confié à un shell est relu de la même façon. Un nom de programme d'infra n'est libre que dans une lecture reconnue, ou dans le texte d'un programme de texte (`git`, `rg`, `cat`, `echo`, `Select-String`…) ou d'une expression PowerShell, et seulement si ce texte ne part pas vers un shell, un script ou un autre programme. La commande qu'un programme de texte lance est relue comme un script : `find -exec` (avec ses guillemets), `git submodule foreach`, `git bisect run` et `git rebase --exec`. Une clé de configuration de `git` hors des clés sûres (`user.*`, `core.quotePath`, `safe.directory`…), par `-c` avant la sous-commande, `git config` ou `git clone -c`, et `--upload-pack`, `--receive-pack`, `git clone -u` ou une URL `ext::` font de `git` un programme qui n'est plus du texte. La valeur donnée à une variable qui fournit un programme à `git`, à `gh` ou à un pager se lit comme une commande : `GIT_EXTERNAL_DIFF`, `GIT_PAGER`, `GIT_EDITOR`, `GIT_SEQUENCE_EDITOR`, `GIT_SSH`, `GIT_SSH_COMMAND`, `GIT_ASKPASS`, `GIT_CONFIG_*`, `GIT_PROXY_COMMAND`, `GIT_ALLOW_PROTOCOL`, `GH_PAGER`, `GH_EDITOR`, `GH_BROWSER`, `PAGER`, `MANPAGER`, `EDITOR`, `VISUAL`, `BROWSER`, `SSH_ASKPASS`, `LESSOPEN` et `LESSCLOSE`, en Bash (`VAR=…`, `export VAR=…`) comme en PowerShell (`$env:VAR = …`, `SetEnvironmentVariable`). L'écriture d'un script (`New-Item x.ps1 -Value …`, `> x.sh`) n'est pas du texte. Une commande PowerShell qui lance un processus par .NET (`[Diagnostics.Process]::Start`, `StartInfo`, `.Start()`, `InvokeScript`) demande un code dès qu'elle nomme un programme d'infra. En PowerShell, la commande d'une affectation est lue à droite de l'opérateur, quelle que soit la forme du côté gauche (`[string] $x = …`, `$a, $b = …`, `$a[0]=…`, `${x} = …`, `$x ??= …`). Ailleurs, il demande un code : une forme mal lue tombe du côté sûr. Un programme ou un script donné par une variable demande un code dès que la commande nomme un programme d'infra. Rejouer un hook pour l'expliquer (`/help-harness`) reste permis, sauf `UserPromptSubmit`. Écrire un fichier qui nomme un hook est refusé quand un autre programme peut l'exécuter : un script, un fichier de `.git/`, `.githooks/` ou `.husky/`, un `.gitconfig`, un `Makefile`, un `package.json`, un `justfile` ou un `Taskfile`. Par le shell, toute commande qui nomme un hook et un de ces fichiers est refusée, lecture comprise.
- **Lint d'infra en fin de tour** (module `infra`, #73) : `stop-checks` lance `.harness/modules/infra/lint.ps1` sur les fichiers modifiés. `tofu fmt -check` lit les `.tf` modifiés, `tofu validate` et `tflint` tournent dans chaque dossier de `tofu/` où un `.tf` a été modifié, ajouté, supprimé ou renommé. `kubeconform -strict` lit les manifestes de `clusters/` (schémas des CRD du catalogue datree), `yamllint` le YAML (config du dépôt, sinon une config compatible avec ansible-lint), `ansible-lint --offline` le YAML d'`ansible/` dans WSL (`HARNESS_WSL_DISTRO`, `Ubuntu` par défaut). Les fichiers de `protectedPaths` et `secretPaths`, les `*.sops.yaml` et les dossiers `templates/` sont écartés : une mise à jour du harness, qui réécrit `.copier-answers.harness.yml`, ne bloque pas la fin du tour. Une sortie d'OpenTofu ou de tflint qui cite un `*.tfvars` est masquée. Un outil absent fait échouer le lint dès qu'il a un fichier à lire, avec la façon de l'installer, et une distribution WSL absente est nommée comme telle. `tofu validate` sans `tofu init`, et `ansible-lint` sans les collections de `ansible/requirements.yml`, disent quoi lancer, sans le lancer. Le doctor signale les outils absents (`lint infra`).
- **Bloc `.gitignore` du harness** (#71) : `*.tfstate`, `*.tfstate.*`, `*.tfplan`, `*.tfvars`, `*.tfvars.json` et `.terraform/` y sont ignorés, dans tous les projets.

### Modifié
- **ponytail** (#69) : `settings.json` impose le mode `full` (`PONYTAIL_DEFAULT_MODE`), qu'une config personnelle ne coupe plus. Ses règles ne vont qu'aux subagents qui conçoivent, écrivent ou relisent du code : `dev`, `reviewer`, `auditor`, `architect` et `db-ops` (`PONYTAIL_SUBAGENT_MATCHER`). `git-ops`, `explorer` et `cartographer` ne les reçoivent plus, ni `linter`, dont les corrections sont mécaniques.
- **Revues** (#69) : `reviewer`, `/review` et le guide d'`auditor` signalent la sur-ingénierie. Pour `auditor`, c'est un constat mineur, ou important pour une dépendance ajoutée sans besoin ou une couche que les conventions n'appellent pas.

### Corrigé
- **`/homelab`** : il ne promet plus une lecture de l'état réel par des wrappers du module `infra`, qui n'existent pas. Il donne la commande à lancer soi-même ; une lecture par le skill attend la phase 11 de la roadmap de `services` (#80).
- **Règles des modules** : le dispatcher ne les chargeait jamais. `Get-ChildItem` sur `.harness/modules/*/rules/<Événement>` avec `-Filter` rendait le dossier lui-même, pas ses fichiers. Aucun module n'avait encore de règle ; `infra-guard` est la première (#72).

## [0.3.0] - 2026-11-11

Les skills du workflow (phase 4 de la roadmap).

### Ajouté
- **Skill `/audit-pr`** : la revue complète d'une PR avant sa fusion, confiée à `auditor`, qui publie son verdict en commentaire. Le skill distingue le premier passage de la revue après corrections, prépare la copie locale, et propose un mode essai qui ne publie rien. Son guide (`references/review-guide.md`) fixe la méthode, la gravité, le format du commentaire et la publication du marqueur.
- **Skill `/ship`** : envoie le travail terminé d'une branche en revue. La session principale contrôle les fichiers (secrets et fichiers de travail écartés), les tests et le lint, puis rédige le commit et la PR (modèle de PR, critères de l'issue) ; `git-ops` commite, pousse, ouvre ou met à jour la PR et passe la carte en « En revue ». Le skill refuse de commiter sur `main` ou `develop`, signale qu'un nouveau commit annule une approbation `auditor`, et propose un mode essai qui ne publie rien.
- **Skill `/review`** : relit le travail en cours pendant le développement (commits de la branche, modifications non commitées, nouveaux fichiers), avec `reviewer`. La session vérifie chaque constat dans le code, écarte les faux positifs en le disant, puis rend « À corriger » / « À voir » avec `fichier:ligne`. Les critères de l'issue liée sont transmis, et un gros diff est découpé. Rien n'est modifié ni publié.
- **Skill `/feature`** : mène une issue jusqu'au travail prêt à envoyer. Sans critères d'acceptation, il les demande. `git-ops` crée la branche, sans qu'elle suive la base, et passe la carte en « En cours ». La session fait valider un plan court, `dev` implémente le code et les tests jusqu'au vert, puis `/review` (deux tours de corrections au plus) et `/lint` passent. Le skill s'arrête avant `/ship` et le propose. Mode essai sans geste GitHub.
- **Skill `/lint`** : fait passer au vert le lint, le format et le typecheck avec `linter`, par `scripts/lint.ps1` ou les vérifications des modules. Les corrections à la main se limitent aux fichiers de la branche. La session contrôle ensuite le diff de `linter`, puis relance les tests : elle refuse et fait restaurer toute suppression d'avertissement et tout changement de comportement. Rien n'est commité.
- **Skill `/idea`** : transforme une idée en issue `feature`, carte en « Idée ». La session cherche d'abord les issues ouvertes proches et propose de compléter un doublon plutôt que d'en créer un. Elle ne pose ensuite que les questions qui manquent, en un seul message, et attend la réponse. Au-delà d'une PR, elle propose un découpage. Le brouillon suit le modèle d'issue `feature` et l'utilisateur le valide, puis `git-ops` crée l'issue et place la carte. Un bug est renvoyé vers le modèle `bug`. Mode essai sans geste GitHub.
- **Skill `/spec`** : rend une issue prête à développer. `architect` rédige les critères d'acceptation vérifiables, les impacts, un plan court avec sa taille et le hors-périmètre, sans rien écrire dans le dépôt. Un choix structurant donne 2 ou 3 options que l'utilisateur tranche, et l'ADR devient un critère de l'issue. Une issue déjà en cours (branche ou PR) demande l'accord de l'utilisateur. Après validation, `git-ops` met à jour l'issue, en gardant le besoin d'origine, et passe la carte en « Prêt ». Mode essai sans geste GitHub.
- **Skill `/release`** et **`cliff.toml`** (types `app`, `game`, `sandbox` et `template`) : publie une version en local. git-cliff propose la version et rédige la section du CHANGELOG depuis les commits, et l'utilisateur les valide. Les tests, le lint, `ARCHITECTURE.md` (par `cartographer`) et le milestone sont contrôlés avant. `git-ops` ouvre la branche `release/x.y.z`, la PR passe par `/audit-pr`, puis `git-ops` fusionne, tague `vX.Y.Z` et crée la release GitHub. En gitflow, `main` est ensuite reporté dans `develop` par une PR. Le skill gère aussi les hotfix et la reprise d'une release commencée. Mode essai sans geste GitHub. L'image et la PR de version dans `homelab` attendent la phase 10.
- **Skill `/retro`** : la rétrospective du travail récent, appuyée sur des preuves. Un script en lecture seule relève dans les transcripts du projet les refus de hooks, les commandes qui échouent plusieurs fois et les corrections de l'utilisateur, ainsi que les constats d'`auditor` des PR fusionnées sur la période. La session écarte le bruit et range chaque constat : une règle d'`AGENTS.md` (par une issue du projet, puis `/feature`), une issue `harness-update` sur `harness`, ou une issue pour `/evolve` sur `services`. L'utilisateur valide, puis `git-ops` crée les issues. Aucun fichier du dépôt n'est modifié. Le script ne lit que les messages du projet (d'après leur dossier de travail), compte une session reprise une seule fois et masque les secrets ; des autotests le couvrent. Mode essai sans geste GitHub.
- **Skill `/doctor`** : lance le doctor du projet et explique chaque écart : la cause, vérifiée par un contrôle ciblé (`git log` et `git diff` d'un fichier du harness modifié, `settings.json`, autotest relancé seul), l'effet concret et la correction. Les corrections sont rangées en trois groupes : sans risque (`-Fix`, lancé après accord, puis le doctor relancé), à la main de l'utilisateur (restaurer un fichier du harness, installer un outil, mettre à jour), destructrices (`copier recopy`, jamais lancé). Les fichiers du harness modifiés sont présentés en premier. Une modification voulue d'un fichier du harness se remonte par une issue `harness-update`. Dans un projet du harness, `/doctor` désigne ce skill et masque la commande `/doctor` intégrée à Claude Code, qui vérifie et répare l'installation de Claude Code. `claude doctor`, dans un terminal, en fait la vérification sans les réparations.
- **Skill `/help-harness`** : l'expert du harness installé, qui répond à partir des fichiers de la version du projet et ne modifie rien. Il explique un refus de hook : la règle et le motif en cause (le hook rejoué sur une entrée écrite dans un fichier), la façon légitime de faire, et s'il s'agit d'un faux positif ou d'un refus qui joue son rôle. Il dit ce que coûtent `HARNESS_HOOK_PROFILE` et `HARNESS_DISABLED_HOOKS`, sans jamais les régler. Il donne ce qu'apporte une version (le CHANGELOG du dépôt source, lu au tag) et la procédure de mise à jour, sans la lancer. Un besoin propre au projet devient une règle d'`AGENTS.md` (par une issue, puis `/feature`), un besoin commun une issue `harness-update` créée par `git-ops` après accord. À la racine `services`, il couvre aussi les scripts de l'écosystème.
- **Skill `/homelab`** (racine `services` seulement) : répond sur l'infra du homelab à partir de `homelab/docs/`. Chaque fait cite son fichier, sa section et sa date. Le skill sépare ce qui est fait de ce qui est prévu (phases H0 à H5), fait primer les décisions datées et signale les docs qui se contredisent ou les renvois cassés. Il ne lance aucune commande vers l'infra : pour l'état réel, il dit ce qu'affirment les docs et donne la commande à lancer soi-même. Les détails d'infra restent dans la session : un problème devient une issue de `homelab`, et une issue sur un dépôt public est rédigée sans adresse ni nom d'hôte.
- **Skill `/project-idea`** (racine `services` seulement) : tient les idées de nouveaux projets du dépôt `project-ideas`. Il note une idée en une phrase par `scripts/idea.ps1 -NoCommit` et signale les idées proches. Il crée la page d'une idée après quelques questions, d'après `_template.md`, et passe une idée `brute` en `décrite`. Il change un statut (`retenue`, `en pause`, `abandonnée` avec sa raison). `lancée` reste à `/start-project`. `git-ops` commite seulement les fichiers touchés et pousse sur `main`. À la racine, `doc-sprawl` laisse passer `IDEAS.md`, `_template.md` et `ideas/` de `project-ideas/`.
- **`.harness/tools/board.ps1`**, réservé à `git-ops` : place la carte d'une issue dans une colonne du Project « services », et l'y ajoute si besoin. Les écritures `gh project` sont réservées à `git-ops` elles aussi.
- **Modèles d'issue et de PR** (`.github/`) : `feature` et `bug`, avec leurs critères d'acceptation, et un modèle de PR que remplit `/ship`.

### Modifié
- Convention de branches : `chore/harness-vX.Y.Z` pour une mise à jour du harness.
- Sans gitflow, une release se fusionne en squash, comme une feature, et sa branche est supprimée à la fusion : `-Strategy merge` est réservé au gitflow (`release/*`, `hotfix/*` et report de `main` dans `develop`). Conventions, `git-ops` et `/release`.
- La taille cible d'une PR passe de 400 à 1 500 lignes modifiées, hors fichiers générés et lockfiles : conventions, `/feature`, `/ship`, guide de `/audit-pr` et modèle d'issue `feature`.
- `auditor` renvoie au guide de `/audit-pr` pour la méthode et le format, et ne garde que les règles non négociables.

### Corrigé
- **`doctor -Fix` ne réécrit plus le manifeste** en réparant `.gitignore` : `post-install.ps1` prend `-SkipManifest`, que le doctor lui passe. Un fichier du harness modifié restait sinon invisible au doctor suivant. Un autotest le vérifie.
- **`doctor -Fix` respecte `HARNESS_SKIP_PLUGINS`** : il installait quand même les plugins manquants, et `claude plugin install` réécrit `.claude/settings.json` (harness#4), que le doctor voyait ensuite comme un fichier du harness modifié.
- `git-guard` ne prend plus le texte d'un message de commit pour des options : un corps qui cite `-Days` ou `--no-verify` n'est plus refusé comme un `git commit -a`. `git commit --all` est refusé, comme `-a`.
- `git-guard` ne prend plus `git merge-base` ni `git merge-tree`, des lectures, pour une fusion réservée à `git-ops`.
- `git-guard` voit les interdits confiés à un autre programme (`bash -c '…'`, `pwsh -Command`, `iex`, `trap`, `awk`, un tube ou un heredoc vers un shell). La commande est découpée hors des chaînes, et seul le texte d'un programme identifié échappe à l'analyse : les options de texte de `git`, de `gh` et de `merge-pr.ps1`, selon la sous-commande, recherches comprises (`git log -S`, `--grep`, `gh issue list --search`), une variable de texte seule dans sa commande (`$body = …`, `msg='…'`), et ce qui part vers `-F -` ou dans un fichier `.md` ou `.txt`. Ailleurs, une chaîne qui cite un interdit est refusée, avec un motif qui dit où écrire ou chercher ce texte : `grep 'git add -A' fichier` passe par l'outil Grep. Encore possible : `$body = '…'; iex $body`, un fichier `.md` écrit puis exécuté, et la sortie d'une commande envoyée à un shell (`git commit -m '…' | bash`). `(git add -A)`, `$(git add .)`, `git add -A>x`, `& { git add -A}` et `git add ./` sont refusés, comme `git add -A`.
- `destructive-guard` retient chaque commande destructive confirmée dans une session, et plus seulement la première : les suivantes étaient refusées à chaque essai. Un état écrit par l'ancienne version ne bloque pas ; une commande déjà confirmée est refusée une fois de plus.
- `Get-Help` affiche enfin l'aide des outils du harness (`doctor`, `post-install`, `board`, `merge-pr`, `write-manifest`, `tools/test.ps1`) : leur bloc d'aide, collé à la ligne `#Requires`, n'était pas reconnu. `write-manifest.ps1` reçoit une aide, et un autotest vérifie celle de chaque outil de `.harness/tools/`.
- `/audit-pr` et le refus de `gh pr merge` par `git-guard` réservent `-Strategy merge` au gitflow : sans `develop`, ils proposaient de fusionner une release en merge, alors qu'elle se fusionne en squash.

## [0.2.0] - 2026-10-14

Les conventions de code (phase 3 de la roadmap) et le système de modules.

### Ajouté
- **Système de modules** : question `modules` (`react`, `dotnet`, `python`, `game`). Chaque module installe `.harness/modules/<nom>/` (conventions, vérifications de fin de tour, blocs structurels), importé automatiquement par `core.md`.
- **Conventions communes** (`.harness/agents/conventions.md`) : langues (code et Git en anglais, docs et suivi en français), i18n dès le départ, structure, branches, PR, Conventional Commits, ADR, tests, logs et OpenTelemetry, Problem Details, API tierces via le backend, accessibilité.
- **Module `react`** : Vite, React 19 + React Compiler, TanStack Router et Query, Orval (`*.queries.ts`), react-hook-form + zod, shadcn, react-i18next, options `api` / `auth` / `google` / `realtime`, impersonation, Biome, Vitest + Testing Library + MSW, Playwright + axe.
- **Module `dotnet`** : Controller → Service → Dal / Clients en projets séparés, database-first + migrations SQL DbUp, immuabilité, clients Refit + résilience standard + HybridCache, FluentValidation, `ICurrentUser`, permissions, impersonation, `analyzers.globalconfig`, xUnit v3 + Shouldly + NSubstitute.
- **Module `python`** : petits modules FastAPI, traitements longs (file en processus, état SQLite, progression SSE), exposition `internal`, ruff + pyright.
- **Module `game`** : serveur qui fait autorité, règles pures, salles avec file par salle, reconnexion, sauvegardes de partie versionnées.
- **Subagent `db-ops`** (Haiku), avec le module `dotnet` : migrations locales et scaffolding EF.
- **Skills** adaptés de dotnet/skills (MIT), avec le module `dotnet` : `dotnet-webapi`, `optimizing-ef-core-queries`.
- **Plugins LSP** selon les modules : `csharp-lsp`, `typescript-lsp`, `pyright-lsp`.

### Modifié
- `git-ops` : messages de commit en anglais ; le message du commit fusionné est donné explicitement, en anglais (le titre de la PR reste en français).
- **La fusion passe par `.harness/tools/merge-pr.ps1`**, réservé à `git-ops` : paramètres typés, revue `auditor` vérifiée, fusion du seul commit revu (`--match-head-commit`), squash avec message obligatoire ou `merge` pour une release. `git-guard` refuse tout `gh pr merge` direct.
- `structural-watch` lit aussi les blocs structurels déclarés par les modules.
- `stop-checks` voit les fichiers à l'intérieur d'un dossier non suivi (`--untracked-files=all`).
- Chemins protégés : `backend/Directory.Build.props`, `tsconfig*.json`, `pyrightconfig.json`.
- Copier refuse les combinaisons de modules incohérentes ; `tools/test.ps1` fonctionne par scénarios, dont un scénario invalide qui doit échouer.

### Revue avant fusion
La revue `auditor` de la PR #1 a relevé 7 constats importants et 15 mineurs, corrigés avant la fusion. Les principaux :
- la vérification TypeScript ne compilait rien (`tsc -b`) ;
- les règles de style .NET n'étaient pas évaluées au build (`EnforceCodeStyleInBuild`) ;
- le module `game` contredisait les couches .NET ;
- la licence MIT des skills adaptés était incomplète (fichier `LICENSE` ajouté) ;
- les commits fusionnés auraient été en français.

La deuxième revue a trouvé deux défauts introduits par ces corrections, eux aussi corrigés :
- **`git-guard` pouvait vérifier la revue d'une autre PR** : il prenait le premier nombre de la commande, y compris dans le texte de `--subject`. La troisième revue a montré qu'aucune analyse de la ligne de commande ne serait fiable (échappements, commandes enchaînées, `--repo`) : la fusion directe est désormais interdite, au profit de `merge-pr.ps1` ;
- **un test lançait le vrai hook `Stop` sur le projet réel** : il tourne désormais dans une copie jetable du harness.

La quatrième revue a éprouvé `merge-pr.ps1` (18 commandes de contournement essayées sur le vrai hook) et relevé cinq points, corrigés :
- seul le marqueur de revue posé par **le compte GitHub courant** compte (les dépôts sont publics), et `git-guard` refuse le marqueur à tout autre agent qu'`auditor`, y compris par `--body-file` ;
- la règle `homelab` se juge sur l'URL de la PR lue (une variable `GH_REPO` ne la contourne plus), et le dépôt est imposé à `gh` ;
- la branche n'est supprimée qu'en squash (une `release/*` doit encore aller dans `develop`) ;
- `git-guard` retire les options globales de git (`-C`, `-c`, `--git-dir`…) avant l'analyse ;
- toute écriture par `gh api` (`--method=`, `-f`, `-F`, `--input`, `graphql`) est réservée à l'utilisateur.

La cinquième revue a relevé que `-R` / `--repo` de `gh` peut se placer avant la sous-commande (`gh pr -R x merge`) : il est désormais retiré avant l'analyse, comme les options globales de git. Dans la même passe :
- `git -p` / `--paginate` sont vus, et un alias git défini en ligne (`-c alias.…`) est refusé ;
- `gh api -X GET … -f` (une lecture) n'est plus refusé, et un champ collé (`-fclé=valeur`) est vu.

Ce qu'aucun hook ne peut fermer (mot cité ou découpé, alias, `curl` avec un jeton) relève d'une protection côté GitHub : voir la roadmap de `services`, phase 10.

En les corrigeant, un troisième défaut est apparu : **le doctor affichait vert alors qu'un fichier de tests ne pouvait pas s'exécuter**. Il signale désormais tout fichier ou bloc de tests en erreur.

## [0.1.1] - 2026-10-14

### Corrigé
- Le premier commit d'un projet était refusé par le hook `pre-commit` : gitleaks prenait les empreintes du manifeste (`secret-guard.ps1`, `secret-prompt.ps1`) pour des clés d'API. Ajout d'un `.gitleaks.toml` qui n'exclut que `.harness/manifest.json`.
- Fins de ligne : ajout d'un `.gitattributes` géré par le harness, prioritaire sur `core.autocrlf=true` (réglage par défaut de Git pour Windows).

### Ajouté
- `tools/test.ps1` commite chaque projet généré : le hook `pre-commit` est désormais testé sur les fichiers du harness eux-mêmes.
- Autotest : le manifeste passe le `pre-commit`.

## [0.1.0] - 2026-10-14

Première version : le cœur du harness, sans module de techno.

### Ajouté
- Template Copier avec les types de dépôt `app`, `game`, `sandbox`, `root`, `ideas`, `libs`, `template`, `infra`, et trois profils de hooks.
- `CLAUDE.md` → `AGENTS.md` (au projet) → `.harness/agents/core.md` (conventions communes).
- 8 subagents à modèle imposé : `dev`, `architect`, `auditor` (Opus) ; `explorer`, `linter`, `git-ops`, `reviewer`, `cartographer` (Haiku).
- Dispatcher de hooks PowerShell unique, règles rangées par événement : `model-guard`, `git-guard` (dont la revue `auditor` obligatoire avant fusion), `secret-guard`, `destructive-guard`, `config-protection`, `secret-prompt`, `doc-sprawl`, `structural-watch`, `stop-checks`, `session-info`.
- Hook Git `pre-commit` : gitleaks et noms de fichiers secrets.
- `settings.json` : modèle Opus, `CLAUDE_CODE_SUBAGENT_MODEL=haiku`, `permissions.deny` sur les secrets et `EnterWorktree`, `claudeMdExcludes`, plugin ponytail.
- `post-install.ps1`, `doctor.ps1` (dont `-Fix`, `-Deep`), manifeste d'intégrité.
- Autotests Pester des hooks (87 tests), `tools/test.ps1`.
