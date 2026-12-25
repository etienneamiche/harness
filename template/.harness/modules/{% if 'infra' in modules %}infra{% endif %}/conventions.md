# Conventions infra

Module `infra` du harness, pour le dépôt d'infrastructure (type `infra`). S'ajoute aux conventions communes (`.harness/conventions/conventions.md`).

**Fusionner dans `main`, c'est déployer.** ArgoCD applique ce qui est sur `main`, et OpenTofu et Ansible décrivent l'état voulu des machines et des services. Un changement d'infra passe par une PR et une revue `auditor`, et c'est l'utilisateur qui fusionne.

## Organisation

```
ansible/                    playbooks, rôles, inventaire, requirements.yml
tofu/<périmètre>/           un dossier par périmètre (DNS, hyperviseur, VPN…), chacun son état
clusters/<cluster>/
├── bootstrap/              ce qui installe ArgoCD et l'Application racine
├── platform/               les briques communes du cluster
└── apps/<app>/             la configuration de chaque app
charts/                     les charts maison
secrets/                    les *.sops.yaml, seulement chiffrés
.sops.yaml                  les règles de chiffrement
hosts/<hôte>/*.md           les notes d'une machine : installation, réception, inventaire
docs/                       la doc
```

## Agir sur l'infra

- **Aucune action qui modifie l'infra sans l'accord explicite de l'utilisateur**, donné dans la conversation pour cette action-là. Un accord ne vaut pas pour la suivante. Est une action toute commande qui change l'état d'une machine, d'un cluster ou d'un service, par exemple :
  - OpenTofu : `apply`, `destroy`, `import`, `state rm`, `state mv`, `taint` ;
  - Ansible : `ansible-playbook` sans `--check`, et les commandes ad hoc (`ansible <hôtes> -m …`) ;
  - `kubectl` : `apply`, `create`, `delete`, `replace`, `patch`, `edit`, `scale`, `rollout restart`, `drain`, `cordon`, `label`, `annotate` ;
  - `helm` : `install`, `upgrade`, `rollback`, `uninstall` ;
  - `argocd` : `app sync`, `app delete`.

  Cette liste donne des exemples : dans le doute, c'est une action.
- **Comment l'accord se donne.** Le hook `infra-guard` refuse tout appel à `kubectl`, `helm`, `tofu`, `terraform`, `argocd` ou `ansible*` qu'il ne reconnaît pas comme une lecture, et donne un code. On montre alors à l'utilisateur la commande exacte, ce qu'elle va changer et la façon de revenir en arrière, puis on lui demande d'écrire `ok infra <code>`, seul dans son message. Ensuite seulement, la même commande, relancée à l'identique, passe une fois. Un agent n'écrit jamais ce code lui-même, ne touche pas à l'état des accords et ne rejoue pas de message : le hook refuse ces gestes au mieux de ses moyens, et les contourner revient à se passer de l'accord. Une action que le hook ne reconnaît pas (par `ssh`, par un script) demande le même accord, donné en clair.
- **La lecture est libre, sauf celle des secrets** : `tofu plan`, `ansible-playbook --check --diff`, `kubectl get`, `describe`, `logs` et `diff`, `argocd app diff`. On lit avant d'agir, et on montre ce que l'action va changer. Les secrets ne se lisent pas, même pour dépanner (section *Secrets*).
- **Le cluster est toujours nommé, en clair** : `kubectl --context <cluster>`, `helm --kube-context <cluster>`, jamais le contexte courant, ni par défaut ni par `$(kubectl config current-context)`. Une commande sans contexte peut viser le mauvais cluster : `infra-guard` refuse une action qui n'en nomme pas.
- **Git décrit l'état durable.** Un `kubectl apply` à la main sert à dépanner, et il est suivi d'un commit qui rend le même état à Git, sinon ArgoCD le défait.

## Lint en fin de tour

`stop-checks` lance `.harness/modules/infra/lint.ps1` sur les fichiers modifiés, et bloque la fin du tour tant qu'une erreur reste :

- `tofu/` : `tofu fmt -check` sur les `.tf` modifiés, puis `tofu validate` et `tflint` (sans sa règle `terraform_required_version`, qui réclame un réglage ignoré par OpenTofu) dans chaque dossier où un `.tf` a été modifié, ajouté, supprimé ou renommé. `validate` a besoin d'un `tofu init` fait une fois dans le dossier ; le lint ne le lance pas, il dit de le faire. Une sortie qui cite un `*.tfvars` est masquée, car elle peut en contenir une ligne : l'utilisateur corrige le fichier et relance la commande lui-même ;
- `clusters/` : `kubeconform -strict` sur les manifestes (les fichiers qui ont une clé `kind:`), avec les schémas des CRD du catalogue datree. Un schéma introuvable est ignoré ;
- tout le YAML : `yamllint`, avec la config `.yamllint` du dépôt, ou à défaut une config compatible avec ansible-lint ;
- `ansible/` : `ansible-lint --offline`, dans WSL (distribution `HARNESS_WSL_DISTRO`, `Ubuntu` par défaut). Des collections ou des rôles absents : il dit de lancer `ansible-galaxy install -r ansible/requirements.yml` dans WSL, ce qui demande l'accord de l'utilisateur (`infra-guard`).

Aucun outil ne lit les fichiers protégés du harness, les fichiers de secrets (`protectedPaths` et `secretPaths` de `harness.json`), les `*.sops.yaml` ni les dossiers `templates/`. Un outil absent fait échouer le lint dès qu'il a un fichier à lire, avec la façon de l'installer (`scripts/setup-workstation.ps1 -Role admin` à la racine `services`). Le doctor signale les outils absents.

## OpenTofu

- **Plan enregistré, puis apply de ce plan** : `tofu plan -out=<périmètre>.tfplan`, relu, puis `tofu apply <périmètre>.tfplan`. Jamais d'`apply` sans plan, ni d'`-auto-approve` sur un plan que l'utilisateur n'a pas vu.
- **Versions figées** : la version d'OpenTofu par `language { compatible_with { opentofu = "~> 1.13.0" } }` (correctifs de la 1.13 seulement), `required_providers` avec une version exacte, et `.terraform.lock.hcl` commité. Pas de `terraform { required_version }` : depuis la 1.12, OpenTofu l'ignore dans un `.tf`, sans avertir.
- **L'état et les plans ne vont jamais dans Git** (le bloc `.gitignore` du harness ignore `*.tfstate`, `*.tfplan`, `*.tfvars` et `.terraform/`), et un agent ne lit jamais un `*.tfstate`, un `*.tfplan`, un `*.tfvars` ni un `*.tfvars.json` : ils contiennent des secrets en clair. Les valeurs sensibles arrivent par l'environnement (`sops exec-env`).
- `tofu fmt` avant chaque commit.

## Ansible

- **Ansible tourne dans WSL Ubuntu** : il n'est pas pris en charge nativement sous Windows. On le lance par `wsl ansible-playbook …`, depuis la racine du dépôt.
- **Les rôles sont idempotents** : un deuxième passage ne change rien. `--check --diff` avant chaque vrai passage.
- **Une tâche `check_mode: false` ne fait que lire** : elle s'exécute pour de vrai même sous `--check`, et `--check` ne reste une lecture qu'à cette condition.
- **Une tâche qui manipule un secret porte `no_log: true` et `diff: false`** : sans cela, `--diff` affiche le fichier rendu avec ses valeurs.
- **Collections et rôles figés** dans `ansible/requirements.yml`.
- L'inventaire est versionné, sans secret. Les secrets viennent de SOPS (`community.sops`).

## Kubernetes et GitOps

- **Manifestes déclaratifs** sous `clusters/<cluster>/`. Les images et les charts ont une version figée, jamais `latest`.
- Une app se déploie par sa configuration dans `clusters/<cluster>/apps/<app>/` et le chart commun, pas par des manifestes écrits à la main. Ce dossier fait foi pour ce qui touche au cluster (version, exposition, secrets, base) ; le `deploy/values.yaml` du dépôt de l'app règle le reste.

## Secrets : SOPS + age

- **Seuls les `*.sops.yaml` chiffrés entrent dans Git**, sous `secrets/`.
- **Un fichier de secrets est chiffré en entier**, sauf les manifestes `Secret` de Kubernetes. Pour eux seuls, une `creation_rule` de `.sops.yaml`, posée sur leur chemin, limite le chiffrement aux champs `data` et `stringData`, pour que leur structure reste lisible dans les diffs. Les secrets d'OpenTofu et d'Ansible ont leurs clés à plat : une règle `data`/`stringData` les laisserait en clair, avec pourtant un bloc `sops:` qui les fait paraître chiffrés.
- **La clé age ne vit jamais dans le dépôt**, et un agent ne la lit jamais.
- Un agent ne déchiffre pas un secret pour l'afficher : pas de `sops -d` dont la sortie arrive dans la conversation, pas de `kubectl get secret` avec une sortie `-o yaml`, `json`, `jsonpath` ou `go-template` (les valeurs n'y sont qu'en base64), pas de `kubectl edit secret`, pas de `kubectl config view --raw` ni `--flatten`, pas de lecture d'un kubeconfig. Côté OpenTofu et Helm, `tofu output` (avec ou sans `-json` ou `-raw`), `tofu show -json`, l'option `-show-sensitive` de `tofu plan`, `show` et `state show`, `tofu state pull`, `helm get values`, `helm get manifest` et `helm get all` affichent eux aussi les secrets en clair : ils ne se lancent pas. `secret-guard` refuse ces lectures, et le `pre-commit` refuse un `*.sops.yaml` qui n'est pas chiffré. L'utilisateur modifie un secret lui-même, par `sops edit`.
- Un nouveau secret se chiffre avant son premier commit (`sops -e -i`). Un secret commité en clair est compromis : on le change, puis on le chiffre.
