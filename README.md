# harness

Le cadre de travail commun à tous les projets de l'écosystème `services` : conventions pour les agents, subagents à modèle imposé, hooks de garde, protection des secrets, doctor.

C'est un **template [Copier](https://copier.readthedocs.io) versionné**. Chaque projet sait quelle version il a reçue (`.copier-answers.harness.yml`) et peut être mis à jour sans écraser ses spécificités.

## Installer dans un projet

```powershell
copier copy --trust gh:etienneamiche/harness <dossier-du-projet>
```

`--trust` est nécessaire : l'installation lance `.harness/tools/post-install.ps1`, qui active le hook Git `pre-commit`, complète `.gitignore`, installe les plugins Claude Code du projet et écrit le manifeste.

Questions posées : nom, description, **type de dépôt** (`app`, `game`, `sandbox`, `root`, `ideas`, `libs`, `template`, `infra`), **modules** et **profil des hooks** (`minimal`, `standard`, `strict`).

## Modules

| Module | Pour | Apporte |
|---|---|---|
| `react` | Un front | Conventions React, config Biome, vérifications Biome + `tsc`, plugin `typescript-lsp` |
| `dotnet` | Un backend .NET | Conventions .NET, `analyzers.globalconfig`, vérifications `dotnet format` + build (`backend/` d'une app, `dotnet/` de `libs`) + numéros de migration, subagent `db-ops`, skills `dotnet-webapi` et `optimizing-ef-core-queries`, plugin `csharp-lsp` |
| `python` | Un petit module Python | Conventions Python, vérifications ruff + pyright, plugin `pyright-lsp` |
| `game` | Un jeu multijoueur (avec `react` et `dotnet`) | Conventions jeu : serveur qui fait autorité, règles pures, salles, sauvegardes |
| `infra` | Le dépôt d'infrastructure (type `infra`) | Conventions OpenTofu, Ansible (dans WSL), Kubernetes en GitOps et SOPS + age, accord de l'utilisateur avant toute action sur l'infra (règles `infra-guard` et `infra-approval`), notes `hosts/<hôte>/*.md` acceptées par `doc-sprawl` |

Un module vit dans `template/.harness/modules/{% if '<nom>' in modules %}<nom>{% endif %}/` (le nom conditionnel fait qu'il n'est créé que si le module est choisi) : `conventions.md` (importé par `core.md`, ou par le dossier de la brique : voir ci-dessous), `module.json` (vérifications de fin de tour `stopChecks`, lancement `launch`, blocs structurels `structural`), et ses fichiers de configuration. `roots` liste les dossiers visés (`frontend/` ou `backend/` d'une app, `node/` ou `dotnet/` de `libs`) : un contrôle tourne dans chaque dossier présent qui a des fichiers modifiés, `files` portant sur le chemin sous ce dossier ; un lancement prend le premier dossier présent. `{root}` est remplacé par le nom du dossier dans la commande. `scripts/launch.ps1`, posé dans une app, un jeu, le bac à sable ou `libs` qui a le module `react` ou `dotnet`, lance les briques déclarées par `launch` (le front de `react`, l'API `backend/src/*.Api` de `dotnet`), après leur commande `install` si le dossier `installed` manque. Un projet qui a `frontend/` et `backend/` les lance ensemble, dans la même console : les installations, puis le back en tâche de fond, enfin le front au premier plan (`foreground`) ; arrêter le front (Ctrl+C) arrête le back et ses processus enfants. Seules les briques qui déclarent `secrets` (le back) reçoivent les secrets de dev : si l'app en a (`homelab/secrets/dev/<project_name>.sops.yaml`, `homelab` étant voisin du projet, ou `-SecretsFile`), leur commande de lancement passe par `sops exec-env` : les valeurs n'arrivent que dans l'environnement du processus, jamais dans un fichier ni dans la sortie ; l'installation ne les reçoit pas. `scripts/db.ps1`, posé dans une app, un jeu ou le bac à sable qui a le module `dotnet`, tient le Postgres local que déclare `backend/compose.yaml` (option postgres de `template-dotnet` : services `db` et `migrator`, l'image du migrateur commun de `libs`) : `up`, `migrate`, `scaffold` (code EF dans `backend/src/*.Data/Generated/`, sans le journal du migrateur), `update` (`migrate` puis `scaffold`) et `reset`, sur la base du compose ou celle de `-Database`. Quand `backend/compose.yaml` existe, `scripts/launch.ps1` lance `db.ps1 migrate` avant l'app.

**Conventions chargées par dossier.** Dans une app, un jeu ou un bac à sable, les conventions de `react` et de `dotnet` ne sont pas dans `core.md` : Claude Code les charge quand il lit ou crée un fichier de `frontend/` ou de `backend/`, par `<dossier>/CLAUDE.md`, qui importe `<dossier>/AGENTS.md`. Un commit ou une issue ne les paie donc pas. La liste est `folder_modules`, dans `copier.yml`. Les deux fichiers sont posés dès que le module est choisi, même avant la brique : `scripts/launch.ps1` ignore un dossier qui n'a qu'eux.

**Ajouter une techno**, c'est ajouter un module, sans toucher aux hooks ni au dispatcher. Il faut aussi :
- l'ajouter aux `choices` de la question `modules` dans `copier.yml`, et à son `validator` s'il est incompatible avec un autre ;
- déclarer son plugin LSP dans `template/.claude/settings.json.jinja`, s'il en a un ;
- l'ajouter à un scénario de `tools/test.ps1`.

Combinaisons refusées par Copier : `game` sans `dotnet` et `react` ; `python` avec `dotnet` (un dépôt n'a qu'un seul backend) ; `infra` hors du type `infra`.

## Mettre à jour un projet

La mise à jour se fait sur une branche `chore/harness-vX.Y.Z`, et sa PR est liée à une issue.

```powershell
# dans le dossier du projet, sans changement en cours
copier update --trust --answers-file .copier-answers.harness.yml
pwsh -NoProfile -File .harness/tools/doctor.ps1           # vérifier le résultat
```

- **Lire les notes « À la mise à jour » du [CHANGELOG](CHANGELOG.md)** de chaque version traversée, pas seulement de la dernière : certaines demandent un geste à la main.
- **`--answers-file` est obligatoire** : sans cette option, Copier cherche `.copier-answers.yml` et s'arrête.
- **`.harness/manifest.json` sort souvent en conflit.** Il contient l'empreinte des fichiers du harness, écrite à la fin de chaque rendu : il se régénère, il ne se fusionne pas. **Seulement dans ce cas**, résoudre d'abord les conflits des autres fichiers, vérifier qu'aucun fichier du harness ne garde une modification du projet ni ne manque, puis lancer `pwsh -NoProfile -File .harness/tools/write-manifest.ps1` : ce script signe l'état présent, et le doctor ne verrait plus l'écart.

## Ce que le harness installe

```
CLAUDE.md                    @AGENTS.md
opencode.json                OpenCode : conventions à charger (il lit .claude/skills/ seul)
.agents/skills.json          Antigravity : renvoi vers .claude/skills/
.agents/rules/               Antigravity : renvois vers les conventions communes (toujours) et vers celles de chaque module (à la lecture de son dossier, s'il en a un)
AGENTS.md                    au projet (jamais écrasé), importe .harness/conventions/core.md
ARCHITECTURE.md              au projet (jamais écrasé)
frontend/, backend/          dans une app, selon ses modules : CLAUDE.md (@AGENTS.md) et AGENTS.md, au projet (jamais écrasé), qui importe les conventions du module
.gitattributes               fins de ligne (prioritaire sur core.autocrlf)
.gitleaks.toml               règles gitleaks par défaut + exclusion du manifeste
cliff.toml                   config git-cliff du CHANGELOG (app, game, sandbox, template)
.claude/settings.json        modèle, permissions, hooks, plugins, claudeMdExcludes
.claude/agents/              8 subagents à modèle imposé
.claude/skills/              skills du harness (/idea, /spec, /feature, /review, /lint, /ship, /audit-pr, /release, /retro, /upstream, /doctor, /help-harness ; /homelab, /project-idea, /start-project, /integrate, /evolve et /audit-all à la racine), plus ceux des modules
.github/                     modèles d'issue (feature, bug) et de PR ; workflows/images.yml dans une app (images), workflows/publish.yml dans libs (paquets), workflows/packages.yml et checks.yml dans libs, un template ou une app (mise à jour des paquets)
.harness/
  conventions/               conventions communes : core.md, qui importe conventions.md et celles des modules que leur dossier ne charge pas
  harness.json               configuration des règles, selon le type de dépôt
  hooks/dispatch.ps1         point d'entrée unique des hooks
  hooks/rules/<Événement>/   une règle par fichier
  githooks/pre-commit        noms de fichiers secrets, chiffrement des *.sops.yaml, gitleaks
  tools/                     post-install, doctor, manifeste, merge-pr (seul chemin de fusion), open-version-pr (PR de version dans homelab, pour /release), board (carte sur le Project), upstream-diff (écart avec les sources, pour /upstream)
  tests/                     autotests Pester des hooks
```

## Construire les images d'une app

Dans une app, un jeu ou un bac à sable qui a le module `react` ou `dotnet`, le harness pose `.github/workflows/images.yml`. À chaque tag `vX.Y.Z`, il appelle le workflow réutilisable [`publish-app.yml`](.github/workflows/publish-app.yml) de ce dépôt, épinglé sur la version du harness installée (`main` pour une version de développement).

| Image | Construite quand l'app a | Depuis |
|---|---|---|
| `ghcr.io/<propriétaire>/<dépôt>-front` | `frontend/package.json` | `frontend/Dockerfile` |
| `ghcr.io/<propriétaire>/<dépôt>-back` | un `backend/*.slnx` | `backend/Dockerfile` |
| `ghcr.io/<propriétaire>/<dépôt>-migrations` | `backend/db/migrations/` | `backend/Dockerfile.migrations` |

- **Les Dockerfiles viennent des templates** (`template-react` et `template-dotnet`, v0.6.0 et suivantes). Une brique sans le sien arrête le workflow : l'app partirait sinon en production sans cette image. Un back Python est refusé tant qu'aucun template ne livre son image.
- **Le tag vise un commit de `main`.** Une préversion (`v1.4.0-rc.1`) peut aussi viser une branche `release/*`. L'image porte la version sans le `v` (`1.4.0`) ; il n'y a pas d'étiquette `latest`, un déploiement nomme sa version.
- **Construire, puis pousser, dans des jobs distincts** : la construction exécute le code des dépendances, sans droit d'écriture. Le job d'envoi, qui n'exécute aucun code du dépôt, porte seul `packages: write`. Aucun jeton stocké : c'est le `GITHUB_TOKEN` du workflow.
- **Une version publiée ne se remplace jamais.** Toutes les images sont contrôlées avant le premier envoi. Un envoi interrompu se reprend en relançant le workflow : une image déjà poussée par le même commit est gardée.
- **Un envoi refusé est retenté deux fois**, après 10 puis 30 secondes : GHCR refuse souvent le premier envoi d'un nouveau paquet, tout en le créant.
- **Une image poussée la première fois est privée**, même depuis un dépôt public. Elle le reste.
- **Les tests ne sont pas relancés** : `checks.yml` les a passés sur la PR, avant le tag.

## Mettre à jour les paquets et les images de base

Dans `libs`, un template, et une app, un jeu ou un bac à sable qui a le module `react` ou `dotnet`, le harness pose deux workflows, épinglés sur la version du harness installée :

| Fichier | Quand | Appelle |
|---|---|---|
| `.github/workflows/packages.yml` | chaque lundi, ou à la main | [`update-packages.yml`](.github/workflows/update-packages.yml) : Renovate ouvre les PR, puis leurs contrôles sont lancés |
| `.github/workflows/checks.yml` | chaque PR, ou à la main ; `packages.yml` le lance sur celles de Renovate | [`check-repo.yml`](.github/workflows/check-repo.yml) : secrets de l'historique (gitleaks), harness du dépôt (doctor), lint, types, build et tests, sur la base Postgres de test si l'app en a une ; `scripts/test.ps1` dans un template |

- **Une PR pour les correctifs, les mineures npm et NuGet et les dépendances de dev** (branche `renovate/automerge`) : `packages.yml` la fusionne seul, sans revue, quand tous ses contrôles sont verts, et pose alors le statut `auditor` « dispensée de revue ». Un contrôle en échec, ou un commit d'un autre auteur sur la branche, et elle attend une revue comme les autres.
- **Une PR pour les autres versions mineures, une par version majeure**, cinq ouvertes au plus. Ces mineures sont celles des paquets en `0.x` hors dépendances de dev (dans un template, Renovate ne reconnaît pas ces dernières : elles attendent aussi), qui peuvent rompre la compatibilité, et celles des images, de Node et du SDK .NET. Elles se relisent et se fusionnent comme toute PR.
- **Trois jours de délai** après la parution d'une version, pour laisser le temps de retirer un paquet piégé. Les paquets de `libs` (`@marblestudio/*`, `MarbleStudio.*`) n'attendent pas.
- **Une PR de Renovate n'a pas d'issue** : son titre de fusion porte le numéro de la PR, `chore(deps): update minor and patch updates (#42)`.
- **Aucun jeton stocké** : Renovate tourne dans le workflow du dépôt, avec son `GITHUB_TOKEN`. GitHub ne lance aucun workflow pour une PR ouverte avec ce jeton, sauf à la demande : `packages.yml` lance donc `checks.yml` lui-même, et `checks.yml` pose son résultat sur la PR (statut `checks`), où GitHub ne l'afficherait pas sinon. Un commit ajouté ensuite à la branche se contrôle en relançant `checks.yml` sur elle.
- **Les contrôles exécutent du code de paquets nouveaux** : en lecture seule, sans secret. Le job qui pose le résultat, seul à écrire, n'exécute aucun code du dépôt.
- **Les templates Copier** sont couverts : leurs `package.json.jinja` et `Directory.Packages.props.jinja` sont lus par expressions régulières. Le quatrième chiffre d'une version NuGet (`3.7.0.1`) y est ignoré : un paquet numéroté ainsi se suit à la main.
- **La configuration est commune**, dans `update-packages.yml` : elle suit la version du harness. Un dépôt l'ajuste, s'il le faut, par un `renovate.json` à sa racine.
- **Les images de base** des `Dockerfile` et des fichiers compose sont suivies aussi. Dans un template, seuls les `Dockerfile` le sont : un `compose.yaml.jinja` n'est pas du YAML valide.
- **Les actions GitHub ne sont pas suivies** : le jeton d'un workflow n'a pas le droit d'en modifier un. Elles sont toutes dans `harness`, où elles se montent à la main, comme la version de l'image de Renovate, figée par son empreinte.

**À faire une fois par dépôt** : Settings, Actions, General, cocher « Allow GitHub Actions to create and approve pull requests ». Sans ce réglage, `packages.yml` échoue et le dit. Dans un dépôt public, exiger aussi les statuts `checks` et `auditor` sur `main` : Settings, Rules, Rulesets, la règle de `main`, « Require status checks to pass », et ces deux noms. Un dépôt sans `checks.yml` (racine, idées, `infra`) n'exige que `auditor`, s'il est public. Sans cette règle, ou dans un dépôt privé en offre gratuite, les deux statuts informent sans rien bloquer. Une PR venue d'un fork ne peut pas recevoir son statut : reprendre son travail sur une branche du dépôt.

## Publier les paquets de `libs`

Dans un dépôt de type `libs`, le harness pose `.github/workflows/publish.yml`. Il appelle le workflow réutilisable [`publish-libs.yml`](.github/workflows/publish-libs.yml) de ce dépôt, épinglé sur la version du harness installée (`main` pour une version de développement) : `copier update` fait suivre l'épingle.

- **Un tag par paquet**, `<paquet>-v<version>` (`ui-v1.2.0`, `hosting-v0.3.0` ; une préversion comme `ui-v1.3.0-rc.1` prend l'étiquette npm `next`). Le paquet est déclaré dans `release.json`, à la racine du dépôt :

  ```json
  { "packages": {
      "ui":      { "registry": "npm",   "path": "node/ui" },
      "hosting": { "registry": "nuget", "path": "dotnet/src/MarbleStudio.Hosting" },
      "migrator": { "registry": "ghcr", "path": "dotnet/src/MarbleStudio.Migrator", "image": "marblestudio-migrator" } } }
  ```

  Le workflow refuse un tag absent du fichier, dont la version diffère de celle du manifeste (`package.json`, `<Version>` du `.csproj`), ou posé sur un commit absent de la branche par défaut : seul un commit fusionné se publie.
- **Vérifier, puis publier, dans des jobs distincts.** La vérification et l'empaquetage exécutent le code des dépendances : ils tournent sans droit OIDC et déposent l'archive en artefact. Seuls les jobs de publication, qui n'exécutent aucun code du dépôt, portent `id-token: write`.
- **npm** : lint, types, tests et build de `node/`, `pnpm pack` (protocoles `workspace:` et `catalog:` réécrits), puis `npm stage publish` de l'archive (provenance), dans le workflow réutilisable. La version attend l'approbation du mainteneur sur npmjs.com, avec sa 2FA.
- **nuget.org** : format, build et tests de `dotnet/` et `dotnet pack` dans le workflow réutilisable ; `NuGet/login` et `dotnet nuget push` dans `publish.yml` du dépôt, car nuget.org n'accepte que des jetons émis par un workflow du dépôt déclaré dans sa règle.
- **GHCR** (registre `ghcr`, une image) : le dossier du paquet, sous `dotnet/`, a un seul `.csproj`, dont la `<Version>` est celle du tag, et un `Dockerfile`, construit depuis `dotnet/`. Format, build et tests de `dotnet/`, puis `docker build` et l'archive de l'image, sans droit d'écriture. Le job de publication, seul à porter `packages: write`, charge l'archive et pousse `ghcr.io/<propriétaire>/<image>:<version>`, plus `latest` hors préversion, avec le `GITHUB_TOKEN` du dépôt. Une version déjà publiée est refusée : si le push de `latest` échoue après celui de la version, `latest` reste en retard jusqu'à la version suivante. Le workflow retire les `bin/` et `obj/` du build de vérification avant `docker build` ; le Dockerfile copie ses sources et les restaure lui-même, et un `.dockerignore` (`dotnet/.dockerignore`) garde le contexte propre en local.
- **Aucun jeton stocké** : npm et nuget.org font confiance à `publish.yml` par *trusted publishing* (OIDC), et GHCR au `GITHUB_TOKEN` du workflow. Le nom du compte nuget.org, qui n'est pas un secret, est la variable de dépôt `NUGET_USER`.

**À faire sur les registres, par le mainteneur** :
- npm n'accepte un éditeur de confiance que pour un paquet qui existe : la première version se publie à la main. Ensuite, déclarer le dépôt, le workflow `publish.yml` et l'action « stage publish », puis publier une version par la CI dans les deux jours : sinon la configuration expire.
- nuget.org : une règle de *trusted publishing* sur le dépôt `libs` et le workflow `publish.yml`, active pour 7 jours jusqu'à la première publication.
- GHCR : une image poussée la première fois est privée. La rendre publique dans les réglages du paquet, sur GitHub, pour qu'elle se tire sans jeton.

## Subagents

| Agent | Modèle | Rôle |
|---|---|---|
| `dev` | Opus | Écrire le code et ses tests |
| `architect` | Opus | Spécification, architecture, roadmap |
| `auditor` | Opus | Revue avant fusion (`/audit-pr`), complète, de doc ou de suivi ; audits |
| `explorer` | Haiku | Explorer le code |
| `linter` | Haiku | Nettoyer le lint (`/lint`) |
| `git-ops` | Haiku | Toutes les écritures Git et GitHub |
| `reviewer` | Haiku | Relire un diff (`/review`) |
| `cartographer` | Haiku | Résumer l'architecture existante |

## Règles des hooks

| Règle | Événement | Profils | Effet |
|---|---|---|---|
| `model-guard` | PreToolUse | tous | Agents hors liste blanche refusés ; paramètre `model` refusé |
| `git-guard` | PreToolUse | tous | Écritures Git/GitHub réservées à `git-ops` ; worktree, rebase -i, push forcé, `--no-verify`, `git add -A` interdits ; branches protégées ; numéro d'issue ; revue `auditor` avant fusion |
| `secret-guard` | PreToolUse | tous | Fichiers et commandes qui exposeraient un secret |
| `destructive-guard` | PreToolUse | standard, strict | Commande destructive refusée au premier essai, sauf une suppression simple dans le dossier temporaire de la session |
| `config-protection` | PreToolUse | standard, strict | Configs de lint, harness, CI, `.gitignore`, SOPS protégés |
| `secret-prompt` | UserPromptSubmit | tous | Message contenant un jeton bloqué |
| `infra-guard` (module `infra`) | PreToolUse | tous | Appel à `kubectl`, `helm`, `tofu`, `terraform`, `argocd` ou `ansible*` refusé avec un code, sauf une lecture reconnue (`kubectl get`, `tofu plan`, `ansible-playbook --check`…), jusqu'à l'accord de l'utilisateur ; cluster nommé et plan enregistré exigés ; état des accords protégé, au mieux |
| `infra-approval` (module `infra`) | UserPromptSubmit | tous | `ok infra <code>` écrit par l'utilisateur, seul dans son message : la commande de ce code passe une fois |
| `auditor-write` | PreToolUse | tous | `auditor` n'écrit qu'un `.md` ou un `.json` du dossier temporaire du système, hors de tout dépôt : son commentaire de revue |
| `memory-guard` | PreToolUse | tous | Écriture dans la mémoire automatique de Claude Code refusée (au mieux dans un shell), sauf `poste-local.md` et `MEMORY.md` ; lecture et suppression permises |
| `doc-sprawl` | PostToolUse | standard, strict | Markdown écrit hors de `docs/` signalé |
| `structural-watch` | PostToolUse | standard, strict | Bloc venu d'un template modifié → `/upstream` |
| `stop-checks` | Stop | standard, strict | Vérifications des modules ; traces de debug (strict) |
| `session-info` | SessionStart | tous | Version du harness, index codegraph |

Réglages à la volée : `HARNESS_HOOK_PROFILE=minimal|standard|strict`, `HARNESS_DISABLED_HOOKS=regle1,regle2`.

**Latence.** Chaque hook lance `pwsh` : ~220 ms incompressibles, ~390 ms au total par appel. Les hooks ne sont branchés que sur les outils où une règle s'applique (`Agent`, `Bash`, `PowerShell`, `Edit`, `Write`). `Read`, l'outil le plus appelé, est couvert nativement par `permissions.deny`.

## Ajouter une règle

Un fichier `.ps1` dans `template/.harness/hooks/rules/<Événement>/`, qui renvoie :

```powershell
@{
    Name     = 'ma-regle'
    Event    = 'PreToolUse'
    Tools    = 'Bash|PowerShell'          # facultatif : outils concernés
    Profiles = 'standard', 'strict'
    Kind     = 'guard'                    # guard : échoue fermé ; info : échoue ouvert
    Run      = { param($ctx) if (...) { @{ Decision = 'deny'; Reason = '...' } } }
}
```

Décisions possibles : `deny` (PreToolUse), `block` (UserPromptSubmit, Stop), `context` (information ajoutée au contexte de l'agent). Les modules par techno ajoutent leurs règles dans `.harness/modules/<nom>/rules/<Événement>/`.

Toute règle nouvelle s'accompagne de ses tests dans `template/.harness/tests/Hooks.Tests.ps1`.

## Écrire une migration

Copier ajoute, renomme et supprime seul les fichiers du harness. Une migration sert au reste : un fichier **du projet** (`AGENTS.md`, `ARCHITECTURE.md`) qui cite un chemin renommé, une réponse ou un réglage à convertir.

- Un script `migrations/<sujet>.ps1`, déclaré dans `_migrations` de `copier.yml`. Copier le lance à la racine du projet, à la fin de la mise à jour. Il exige `--trust`, et `--skip-tasks` ne l'arrête pas.
- **Sans version, de préférence** : le script tourne à chaque mise à jour et ne change rien quand il n'y a rien à faire. Avec `version: vX.Y.Z` et `command:`, il ne tourne qu'au franchissement de cette version : pour un geste qu'on ne peut pas répéter. Un projet mis à jour vers `main` avant la publication ne le reçoit alors pas.
- Une migration sans version se retire quand `scripts/harness-status.ps1` de `services` montre tous les projets à cette version ou au-delà.
- Le script ne change que ce qu'il doit, et garde l'encodage et les fins de ligne.
- Le CHANGELOG dit, dans « À la mise à jour », ce que la migration fait et ce qu'elle laisse.
- `./tools/test.ps1 -Scenario migration` met à jour un projet généré par la v0.7.2 : y ajouter ce que la migration doit produire.

## Développer le harness

```powershell
./tools/test.ps1                  # génère un projet de chaque type, puis doctor -Deep dans chacun
./tools/test.ps1 -Scenario sandbox -Keep
```

Sur chaque PR et sur `main`, [`checks.yml`](.github/workflows/checks.yml) de ce dépôt rejoue ces scénarios sur Linux, deux d'entre eux sur Windows, puis les tests de `template-react` et `template-dotnet` avec le harness de la PR. À ne pas confondre avec le `checks.yml` que le harness pose dans un projet.

## Quand lancer quels tests

- **La suite complète, `tools/test.ps1` (~40 min)** : seulement si la PR touche les hooks, leurs règles ou les questions Copier, une fois, par l'auteur. Sinon, les seuls tests concernés. `auditor` ne la relance pas.
- **Une règle de hook se teste aussi sous Linux** avant d'ouvrir la PR : l'image Docker du SDK .NET contient `pwsh`.
- **À l'installation du harness dans un dépôt** : `doctor.ps1` sans `-Deep`. Les autotests sont déjà passés avant la version.
- **Lire la dernière ligne de `tools/test.ps1` et son code de sortie**, pas les comptes d'autotests.
- **Un faux secret de test s'assemble à l'exécution**, jamais en littéral : gitleaks refuserait le commit des projets générés.
- **Un essai réel ciblé** (installer dans un vrai dépôt) trouve ce que la suite ne voit pas.

## Versions

Semver, tags `vX.Y.Z` sur `main`, notes dans [CHANGELOG.md](CHANGELOG.md).
