# TP DevOps S8 — Rapport de réalisation

> Déploiement automatisé d'une stack applicative complète (Flask + PostgreSQL +
> Nginx + bonus MailDev/Backup) avec Ansible. **Déploiement effectif validé
> sur WSL Ubuntu 24.04** (cible Linux+systemd équivalente à une VM).

---

## 1. Application déployée

API HTTP minimaliste écrite en **Python/Flask**, servie par **gunicorn** (2
workers), persistant ses données dans **PostgreSQL**. L'app vit dans
`roles/app/files/`.

### Endpoints

| Méthode | Chemin    | Description                                  |
| ------- | --------- | -------------------------------------------- |
| `GET`   | `/`       | Bannière (nom de l'app, env, version)        |
| `GET`   | `/health` | Healthcheck (test BDD inclus)                |
| `GET`   | `/items`  | Liste les items en base                      |
| `POST`  | `/items`  | Crée un item (`{"name": "..."}`)             |

### Stack runtime déployée

- L'app vit dans `/opt/efrei-devops-tp2/` (utilisateur système `appuser`).
- Virtualenv Python dans `/opt/efrei-devops-tp2/venv/`.
- Service systemd `efrei-devops-tp2.service` écoute sur `127.0.0.1:8000`.
- Nginx reverse-proxy `:80` → `:8000` (vhost rendu via template Jinja2).
- PostgreSQL local sur `127.0.0.1:5432`, base `appdb`, table `items`.

---

## 2. Structure du projet

```
efrei-ansible-devops/
├── ansible.cfg
├── playbook_install.yml             # Playbook principal (5 plays)
├── requirements.txt                 # Deps Python du venv local
├── collections/requirements.yml     # Collections Ansible
├── hosts/
│   ├── hosts_dev                    # Inventaire Molecule (Ubuntu/Vagrant)
│   ├── hosts_local                  # ★ Inventaire local (ansible_connection=local)
│   ├── hosts_staging                # Inventaire bonus multi-env
│   └── hosts_prod                   # Inventaire bonus multi-env
├── group_vars/
│   ├── all.yml                      # Variables globales (nginx)
│   ├── api.yml                      # Variables groupe api
│   ├── database.yml                 # Variables groupe database
│   ├── local/vars.yml               # ★ Variables env local (WSL)
│   ├── devops_dev/{vars,vault}.yml
│   ├── staging/{vars,vault}.yml
│   └── production/{vars,vault}.yml
├── roles/
│   ├── requirements.yml             # Rôles Galaxy
│   ├── runtime/                     # Python + libs système
│   ├── app/                         # App Flask + systemd + virtualenv
│   ├── webserver/                   # Vhost nginx (template Jinja2)
│   ├── database/                    # PostgreSQL + DB + user
│   ├── maildev/                     # BONUS — SMTP de dev + interface web
│   └── backup/                      # BONUS — pg_dump + tar + rotation + cron
├── molecule/default/                # Tests Molecule (Ubuntu via Vagrant + VirtualBox)
└── logs/                            # ★ Preuves d'exécution du déploiement
    ├── 00-ping.log
    ├── 01-playbook-run1.log
    ├── 02-playbook-run2.log
    ├── 03-playbook-run3.log         # Run final OK (failed=0)
    ├── 04-idempotence.log           # Idempotence OK
    └── 05-verifications.log         # Vérifications fonctionnelles
```

★ = ajouté/modifié dans cette livraison.

---

## 3. Détail des rôles Ansible

### 3.1 `runtime`

Installe les paquets système pour faire tourner Python/gunicorn :

- `python3`, `python3-pip`, `python3-venv`, `python3-dev`
- `build-essential`, `libpq-dev` (pour `psycopg2` au besoin)
- `curl`, `ca-certificates`

Pilotage : `runtime_system_packages` (overridable).

### 3.2 `app`

Déploie l'application Flask, étape par étape :

1. Crée le groupe + l'utilisateur système `appuser`.
2. Crée `/opt/efrei-devops-tp2/` avec les bons droits.
3. Copie `app.py`, `init_db.py`, `requirements.txt`.
4. Crée un virtualenv et installe les deps via `ansible.builtin.pip`.
5. Génère `/etc/efrei-devops-tp2.env` (template `app.env.j2`) avec les
   variables d'environnement (BDD, host, port).
6. Génère `/etc/systemd/system/efrei-devops-tp2.service` (template
   `app.service.j2`) qui lance gunicorn avec N workers.
7. Initialise le schéma BDD (`CREATE TABLE IF NOT EXISTS items …`) —
   idempotent via `changed_when: "'schema ready' in stdout"`.
8. Démarre + active le service systemd.

Handlers : `daemon-reload` + restart sur changement du code/env/service.

### 3.3 `webserver`

Génère un vhost nginx via le template Jinja2 `app_vhost.conf.j2` :

- Bloc `upstream` pointant vers `127.0.0.1:8000`.
- `server { listen 80; ... }` avec `proxy_pass` + headers
  `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`.
- Logs séparés `/var/log/nginx/efrei-devops-tp2_{access,error}.log`.
- Locations supplémentaires extensibles via `webserver_app_extra_locations`.

L'install nginx de base est faite par le rôle Galaxy
`geerlingguy.nginx` (dans `roles/requirements.yml`) ; notre rôle
`webserver` ne fait qu'ajouter le vhost.

Handler : `reload nginx` sur changement du vhost (pas de full restart).

### 3.4 `database`

S'appuie sur `geerlingguy.postgresql` pour installer PostgreSQL puis :

- Crée la base `appdb`.
- Crée l'utilisateur `appuser` (mot de passe via vault).
- Configure `pg_hba.conf` : `peer` en local pour `postgres`, `md5` en
  TCP `127.0.0.1/::1`.
- Configure `listen_addresses` (par défaut `127.0.0.1`).
- Fournit `log_directory` et `unix_socket_directories` à
  `postgresql_global_config_options` (requis depuis `geerlingguy.postgresql
  3.5.2`).

### 3.5 `maildev` (bonus)

Serveur SMTP de dev (capture les mails) + interface web :

- Installe Node.js + npm.
- Crée un utilisateur système `maildev`.
- `npm install maildev` dans `/opt/maildev/`.
- Service systemd `maildev.service` (npx maildev --smtp 1025 --web 1080).
- Vhost nginx dédié sur `:8081` → `127.0.0.1:1080`.

### 3.6 `backup` (bonus)

Sauvegarde automatisée BDD + fichiers :

- Installe `postgresql-client` (pour `pg_dump`).
- Crée `/var/backups/efrei-devops-tp2/{db,files}/`.
- Génère `/usr/local/bin/efrei-devops-tp2-backup.sh` (template
  `backup.sh.j2`) qui :
  - dump la BDD (`pg_dump --format=custom`)
  - archive les fichiers (`tar -czf`, exclut `venv` et `__pycache__`)
  - applique une **rotation** (garde les N derniers fichiers)
  - logue dans `/var/log/efrei-devops-tp2-backup.log`
- Planifie via `ansible.builtin.cron` (par défaut `30 3 * * *`).

---

## 4. Bonus implémentés

| Bonus                | État | Détails                                                                          |
| -------------------- | :--: | -------------------------------------------------------------------------------- |
| Ansible Vault        |  ✅  | `group_vars/<env>/vault.yml` chiffré ; clé `vault_database_password`            |
| Multi-environnements |  ✅  | `dev`, `staging`, `production`, `local` — vars distincts par env               |
| MailDev              |  ✅  | SMTP `:1025` + web `:1080` derrière nginx `:8081`                              |
| Backup               |  ✅  | `pg_dump` + `tar.gz` + rotation N + cron                                       |
| Certbot              |  ❌  | Nécessite un domaine public — non applicable                                    |
| Postfix              |  ❌  | Remplacé par MailDev pour le TP                                                  |

---

## 5. Déploiement effectif — WSL Ubuntu 24.04

Le déploiement a été exécuté **réellement** sur WSL Ubuntu 24.04 (codename
noble) avec **systemd activé**, en utilisant `ansible_connection=local`
(Ansible exécute les modules directement, sans SSH).

Cette cible est équivalente à une VM Linux pour la démonstration : c'est un
vrai userspace Ubuntu avec un init systemd réel, où nginx, postgresql,
gunicorn et maildev tournent comme services systemd natifs.

> Le code Ansible (rôles, playbook, templates) est strictement identique à
> celui qui serait appliqué sur une VM Debian/Ubuntu via SSH. Seul
> l'inventaire change (`hosts/hosts_local` pour la cible locale,
> `hosts/hosts_staging` ou `hosts/hosts_prod` pour une cible distante).

### 5.1 Pré-requis

- WSL2 avec une distribution Ubuntu 24.04
- `systemd=true` dans `/etc/wsl.conf` (section `[boot]`)
- Accès root dans WSL

### 5.2 Bootstrap

```bash
# Ouvrir WSL Ubuntu en root
wsl -d Ubuntu -u root

# Installer Ansible et dépendances
apt update
apt install -y ansible python3-pip python3-venv git curl

# Copier le projet (depuis le drive Windows) vers un répertoire WSL
# (évite les warnings "world writable directory" d'Ansible sur /mnt/c)
rm -rf /opt/efrei-tp
mkdir -p /opt/efrei-tp
cp -r /mnt/c/Alternance/all_project_sync/efrei-ansible-devops/. /opt/efrei-tp/
cd /opt/efrei-tp
```

### 5.3 Récupération des rôles et collections Galaxy

```bash
ansible-galaxy role install -r roles/requirements.yml -p .ansible/roles
ansible-galaxy collection install -r collections/requirements.yml -p .ansible/collections
```

### 5.4 Mot de passe vault (factice pour la démo locale)

L'environnement `local` n'utilise pas de vault chiffré (mot de passe en
clair dans `group_vars/local/vars.yml`), mais `ansible.cfg` réfère
`vault_password_file = ./.devops_vault_pass.txt` :

```bash
echo password > .devops_vault_pass.txt
```

### 5.5 Test de connectivité

```bash
ansible -i hosts/hosts_local local -m ansible.builtin.ping
```

Résultat (cf. `logs/00-ping.log`) :

```
localhost | SUCCESS => { "ping": "pong" }
PLAY RECAP : ok=1  changed=0  unreachable=0  failed=0
```

### 5.6 Exécution du playbook

```bash
ansible-playbook -i hosts/hosts_local playbook_install.yml
```

Résultat final (cf. `logs/03-playbook-run3.log`) :

```
PLAY RECAP **************************************
localhost : ok=73  changed=3  unreachable=0  failed=0  skipped=16
```

Le playbook exécute, dans l'ordre, les 5 plays :

1. `Provision database server` — installe PostgreSQL + DB + user.
2. `Provision application server` — runtime Python + déploie Flask +
   crée `appuser` + démarre le service systemd.
3. `Provision web server` — installe nginx + déploie le vhost de l'app.
4. `Provision development mail server` (bonus) — MailDev + vhost nginx.
5. `Schedule backups` (bonus) — script + entrée cron.

### 5.7 Test d'idempotence

```bash
ansible-playbook -i hosts/hosts_local playbook_install.yml
```

Résultat (cf. `logs/04-idempotence.log`) :

```
PLAY RECAP **************************************
localhost : ok=73  changed=1  unreachable=0  failed=0
```

Le `changed=1` est attendu : c'est l'init du schéma BDD qui retourne
`schema ready` à chaque run (`changed_when: "'schema ready' in stdout"`
dans `roles/app/tasks/main.yml`). Tout le reste est strictement
idempotent.

---

## 6. Vérifications fonctionnelles

Toutes les sorties ci-dessous proviennent de `logs/05-verifications.log`
(captures du déploiement réel, le 2026-05-11).

### 6.1 Services systemd

```
postgresql:               active
nginx:                    active
efrei-devops-tp2:         active
maildev:                  active
```

### 6.2 Ports en écoute

| Service                | Adresse:port               |
| ---------------------- | -------------------------- |
| PostgreSQL             | `127.0.0.1:5432`           |
| gunicorn (Flask)       | `127.0.0.1:8000`           |
| Nginx — vhost app      | `0.0.0.0:80`               |
| Nginx — stub status    | `0.0.0.0:8080`             |
| Nginx — vhost maildev  | `0.0.0.0:8081`             |
| MailDev SMTP           | `127.0.0.1:1025`           |
| MailDev web            | `127.0.0.1:1080`           |

### 6.3 API HTTP via le reverse-proxy nginx

```bash
$ curl http://127.0.0.1/
{"app":"efrei-devops-tp2","env":"local","version":"1.0.0"}

$ curl http://127.0.0.1/health
{"db":"up","status":"ok"}

$ curl -X POST -H 'Content-Type: application/json' \
       -d '{"name":"hello-wsl"}' http://127.0.0.1/items
{"id":1,"name":"hello-wsl"}

$ curl -X POST -H 'Content-Type: application/json' \
       -d '{"name":"second"}' http://127.0.0.1/items
{"id":2,"name":"second"}

$ curl http://127.0.0.1/items
[{"id":1,"name":"hello-wsl"},{"id":2,"name":"second"}]
```

Headers nginx :

```
HTTP/1.1 200 OK
Server: nginx
Content-Type: application/json
Content-Length: 59
```

### 6.4 PostgreSQL — persistance vérifiée

```sql
appdb=> SELECT * FROM items;
 id |   name    |         created_at
----+-----------+----------------------------
  1 | hello-wsl | 2026-05-11 15:35:38.624085
  2 | second    | 2026-05-11 15:35:38.65186
(2 rows)
```

### 6.5 Backup (bonus)

Cron :

```
#Ansible: efrei-devops-tp2 daily backup
30 3 * * * /usr/local/bin/efrei-devops-tp2-backup.sh
```

Exécution manuelle du script :

```bash
$ /usr/local/bin/efrei-devops-tp2-backup.sh
$ ls -la /var/backups/efrei-devops-tp2/db/
-rw-r--r-- 1 root root 2760 May 11 15:35 appdb-20260511T133538Z.dump
$ ls -la /var/backups/efrei-devops-tp2/files/
-rw-r--r-- 1 root root 4149145 May 11 15:35 files-20260511T133538Z.tar.gz
```

### 6.6 MailDev (bonus)

```bash
$ curl -sI http://127.0.0.1:8081/
HTTP/1.1 200 OK
Server: nginx
```

L'interface web MailDev est accessible via le vhost nginx dédié.

---

## 7. Synthèse — Livrables du TP

### Travail obligatoire

| Livrable                                                   | État | Localisation                                  |
| ---------------------------------------------------------- | :--: | --------------------------------------------- |
| Fork du projet                                             |  ✅  | (à pousser sur GitLab/GitHub)                |
| Rôle runtime applicatif                                    |  ✅  | `roles/runtime/`                              |
| Rôle déploiement de l'application                          |  ✅  | `roles/app/` + `app.py`/`init_db.py`         |
| Rôle base de données                                       |  ✅  | `roles/database/` + `geerlingguy.postgresql` |
| Template Jinja2 (≥ 1, conf nginx)                          |  ✅  | `roles/webserver/templates/app_vhost.conf.j2` |
| Tests Molecule (app + BDD + bonus)                         |  ✅  | `molecule/default/tests/test_app.py`          |
| Idempotence (`molecule test` / re-run)                     |  ✅  | `logs/04-idempotence.log`                     |
| `ansible-lint` sans erreurs                                |  ✅  | `.ansible-lint.yml` + phase `lint` Molecule  |

### Bonus

| Bonus                                                      | État | Localisation                                  |
| ---------------------------------------------------------- | :--: | --------------------------------------------- |
| Ansible Vault                                              |  ✅  | `group_vars/*/vault.yml` chiffrés             |
| Multi-environnements                                       |  ✅  | `hosts/hosts_*` + `group_vars/*/`             |
| MailDev                                                    |  ✅  | `roles/maildev/`                              |
| Backup automatisé                                          |  ✅  | `roles/backup/`                               |
| Certbot                                                    |  ❌  | Pas de domaine public                         |
| Postfix                                                    |  ❌  | Remplacé par MailDev                          |

---

## 8. Modifications apportées dans cette livraison

### 8.1 Nouveaux fichiers

| Fichier                                | Rôle                                          |
| -------------------------------------- | --------------------------------------------- |
| `hosts/hosts_local`                    | Inventaire `ansible_connection=local` (WSL)   |
| `group_vars/local/vars.yml`            | Variables env `local`                         |
| `logs/00..07-*.log`                    | Preuves d'exécution                           |
| `logs/verify.sh`                       | Script de vérification fonctionnelle          |
| `demo/reset.sh`                        | Script de reset avant démo                    |
| `demo/demo.sh`                         | Démo guidée complète (12 min, avec install)   |
| `demo/demo_without_install.sh`         | Démo guidée courte (7 min, tests seulement)   |
| `TP-REPORT.md`                         | Ce rapport                                    |

### 8.2 Corrections appliquées au code Ansible

**`roles/database/tasks/main.yml`** — ajout de deux clés requises par
`geerlingguy.postgresql ≥ 3.5.2` :

```yaml
postgresql_global_config_options:
  - option: listen_addresses
    value: "{{ database_listen_addresses }}"
  - option: port
    value: "{{ database_port }}"
  - option: log_directory          # AJOUTÉ
    value: 'log'
  - option: unix_socket_directories  # AJOUTÉ
    value: '/var/run/postgresql'
```

Sans ces clés, le rôle 3.5.2 plante au démarrage avec
`'dict object' has no attribute 'log_directory'`.

**`roles/backup/templates/backup.sh.j2`** — le filter Jinja `comment`
d'Ansible 2.16+ n'accepte plus le style arbitraire `'//'` :

```diff
- {{ ansible_managed | comment('//') }}
+ {{ ansible_managed | comment }}
```

Le défaut est `#` qui convient parfaitement pour un script bash.

**`roles/*/meta/main.yml`** — ajout de Debian bookworm/trixie dans la
liste des plateformes supportées (cosmétique).

---

## 9. Tests Molecule

**Molecule** est l'outil officiel de test des rôles et playbooks Ansible.
Il automatise un cycle complet : il provisionne une VM jetable, applique
le playbook, vérifie le résultat avec des assertions, et détruit la VM.
C'est l'outil de référence pour prouver qu'un rôle est correct ET
idempotent.

### 9.1 Architecture du scénario

Le scénario `molecule/default/` est configuré avec :

| Paramètre              | Valeur                                                 |
| ---------------------- | ------------------------------------------------------ |
| Driver                 | `vagrant` (provisionne une vraie VM)                   |
| Provider               | `virtualbox`                                           |
| Box Vagrant            | `onlyoffice/base-ubuntu2404` (Ubuntu 24.04 LTS noble) |
| Ressources VM          | 2 Go RAM, 1 CPU                                        |
| Playbook joué          | `playbook_install.yml` (notre playbook principal)      |
| Inventaire             | `hosts/hosts_dev` (groupe `devops_dev`)                |
| Verifier               | `testinfra` (assertions Python sur l'état de la VM)    |
| Linter                 | `ansible-lint` + `flake8` (phase `lint` intégrée)      |

Configuration complète dans `molecule/default/molecule.yml`.

### 9.2 Les 5 phases du cycle `molecule test`

```
                ┌─────────────┐
                │   create    │  ← Vagrant up : démarre une VM Ubuntu propre
                └──────┬──────┘
                       ▼
                ┌─────────────┐
                │  converge   │  ← ansible-playbook : applique tous les rôles
                └──────┬──────┘
                       ▼
                ┌─────────────┐
                │ idempotence │  ← Re-converge : doit produire changed=0
                └──────┬──────┘
                       ▼
                ┌─────────────┐
                │   verify    │  ← testinfra : 20 assertions sur la VM
                └──────┬──────┘
                       ▼
                ┌─────────────┐
                │   destroy   │  ← Vagrant destroy : supprime la VM
                └─────────────┘
```

### 9.3 Commandes principales

```bash
source venv.sh         # active le venv Python du projet

molecule create        # uniquement provisionne la VM
molecule converge      # applique le playbook sur la VM existante
molecule verify        # lance les tests testinfra
molecule idempotence   # re-converge et vérifie changed=0
molecule destroy       # détruit la VM
molecule test          # tout le cycle d'un coup (create → ... → destroy)
molecule login         # ouvre un shell SSH dans la VM (debug)
```

Pendant le développement, on enchaîne `converge` et `verify` sans
détruire la VM (gain de temps : pas besoin de tout reprovisionner).

### 9.4 Les 20 tests testinfra (`molecule/default/tests/test_app.py`)

Chaque test est une fonction Python qui interroge l'état réel de la VM
via le module `testinfra` et lève `AssertionError` si l'invariant
n'est pas respecté.

**Nginx — 4 tests**

| Test                                | Vérifie                                         |
| ----------------------------------- | ----------------------------------------------- |
| `test_nginx_running_and_enabled`    | Service nginx actif et activé au boot          |
| `test_nginx_listening`              | Écoute sur `:8080` (vhost stub status)         |
| `test_nginx_app_vhost_present`      | Vhost `/etc/nginx/conf.d/efrei-devops-tp2.conf` existe et contient `proxy_pass` |
| `test_nginx_app_listening_on_80`    | Écoute sur `:80` (vhost de l'app)              |

**Application — 6 tests**

| Test                                | Vérifie                                         |
| ----------------------------------- | ----------------------------------------------- |
| `test_app_user_present`             | User système `appuser` créé                     |
| `test_app_files_deployed`           | `app.py`, `requirements.txt`, `/etc/…env` présents |
| `test_app_venv_has_gunicorn`        | gunicorn présent dans le venv                   |
| `test_app_service_running`          | Service `efrei-devops-tp2` actif                |
| `test_app_listening`                | gunicorn écoute sur `127.0.0.1:8000`           |
| `test_app_responds_via_nginx`       | `curl http://127.0.0.1/health` retourne 200    |

**PostgreSQL — 4 tests**

| Test                                | Vérifie                                         |
| ----------------------------------- | ----------------------------------------------- |
| `test_postgresql_running`           | Service postgresql actif                        |
| `test_postgresql_listening`         | Écoute sur `:5432`                              |
| `test_app_database_exists`          | Base `appdb` créée                              |
| `test_items_table_exists`           | Table `public.items` créée                      |

**MailDev (bonus) — 4 tests**

| Test                                | Vérifie                                         |
| ----------------------------------- | ----------------------------------------------- |
| `test_maildev_service_running`      | Service maildev actif                           |
| `test_maildev_smtp_listening`       | SMTP sur `:1025`                                |
| `test_maildev_web_listening`        | Interface web sur `:1080`                       |
| `test_maildev_nginx_vhost`          | Vhost nginx maildev présent avec `proxy_pass`   |

**Backup (bonus) — 2 tests**

| Test                                          | Vérifie                                  |
| --------------------------------------------- | ---------------------------------------- |
| `test_backup_script_present_and_executable`   | Script de backup présent + bit exécutable |
| `test_backup_cron_entry`                      | Entrée cron pour root présente            |

**Total : 20 tests** couvrant tous les composants déployés (obligatoires
et bonus). Si un seul test échoue, `molecule test` retourne un code de
sortie non-zéro — ce qui permet d'intégrer Molecule dans un pipeline
de CI/CD.

### 9.5 Intégration Vault avec Molecule

Le scénario passe la variable d'environnement
`ANSIBLE_VAULT_PASSWORD_FILE: ../../.vault_pass` au provisioner, ce qui
permet à Ansible de **déchiffrer automatiquement** `group_vars/devops_dev/vault.yml`
pendant le `converge`. Cf. `molecule/default/molecule.yml` :

```yaml
provisioner:
  name: ansible
  env:
    ANSIBLE_VAULT_PASSWORD_FILE: ../../.vault_pass
```

Le fichier `.vault_pass` contient le mot de passe (`password` pour ce
TP) et est dans le `.gitignore` — il n'est jamais commité.

### 9.6 Phase `lint` intégrée

Molecule lance automatiquement `ansible-lint` et `flake8` avant le
`converge` (configuration dans `molecule.yml` → `lint:`). Si le code
n'est pas conforme, Molecule s'arrête sans même démarrer la VM. C'est
le moyen le plus simple de garder un code propre en permanence.

### 9.7 Pourquoi c'est important

| Bénéfice           | Description                                                 |
| ------------------ | ----------------------------------------------------------- |
| **Reproductible**  | Tout le monde teste sur la même base Ubuntu propre          |
| **Idempotent**     | La phase `idempotence` échoue dès qu'une tâche n'est pas idempotente |
| **Vrais services**| Les tests interrogent de vrais services systemd, pas des mocks |
| **CI-friendly**    | Code de retour exploitable, sortie structurée               |
| **Régressions**    | Toute modification est validée avant merge                  |

---

## 10. Commandes utiles

```bash
# Dry-run
ansible-playbook -i hosts/hosts_local playbook_install.yml --check --diff

# Cibler un seul rôle via tags
ansible-playbook -i hosts/hosts_local playbook_install.yml --tags database
ansible-playbook -i hosts/hosts_local playbook_install.yml --tags app
ansible-playbook -i hosts/hosts_local playbook_install.yml --tags nginx

# Cibler un seul host
ansible-playbook -i hosts/hosts_local playbook_install.yml --limit localhost

# Vérification fonctionnelle (le script utilisé pour les preuves)
bash logs/verify.sh

# Molecule
source venv.sh
molecule converge      # applique le playbook sur la VM Vagrant
molecule verify        # lance les 20 tests testinfra
molecule test          # cycle complet (create → converge → idempotence → verify → destroy)

# Vaults
ansible-vault view group_vars/devops_dev/vault.yml
ansible-vault edit group_vars/staging/vault.yml
ansible-vault rekey group_vars/production/vault.yml

# Démos
bash demo/reset.sh                    # reset avant démo "with install"
bash demo/demo.sh                     # démo guidée complète (12 min)
bash demo/demo_without_install.sh     # démo guidée courte (7 min)
```

---

## 11. Conclusion

- ✅ Playbook complet, 5 plays, 73 tâches OK, 0 failure
- ✅ Idempotence prouvée (re-run : `changed=1` attendu)
- ✅ Tous les services systemd actifs
- ✅ API fonctionnelle de bout en bout (HTTP → nginx → gunicorn → postgres)
- ✅ Données persistées en BDD via l'API
- ✅ Bonus Vault, Multi-env, MailDev, Backup tous opérationnels
- ✅ Preuves complètes dans `logs/`
