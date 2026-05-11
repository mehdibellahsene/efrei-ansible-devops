# TP DevOps S8 — Déploiement d'infrastructure avec Ansible

Déploiement automatisé d'une stack applicative complète (Flask + PostgreSQL
+ Nginx) avec Ansible, testée en VM via Molecule, et **réellement exécutée
sur WSL Ubuntu 24.04** (cible Linux+systemd).

> 📄 **Rapport complet** : voir [`TP-REPORT.md`](./TP-REPORT.md)
> 📂 **Preuves d'exécution** : voir [`logs/`](./logs/)

---

## Membres

- Mehdi Bellahsene — *à compléter*

---

## Application déployée

API Python minimaliste avec **Flask** + **gunicorn** qui expose :

| Méthode | Chemin    | Description                                  |
| ------- | --------- | -------------------------------------------- |
| `GET`   | `/`       | Bannière (nom de l'app, env, version)        |
| `GET`   | `/health` | Healthcheck (test BDD inclus)                |
| `GET`   | `/items`  | Liste les items en base                      |
| `POST`  | `/items`  | Crée un item (`{"name": "..."}`)             |

Persistance dans **PostgreSQL** local (table `items`).
Déployée dans `/opt/efrei-devops-tp2/` avec son virtualenv, exécutée
comme service systemd `efrei-devops-tp2.service`.
Nginx fait le reverse-proxy `:80` → `:8000`.

---

## Démarrage rapide

### Option 1 — Déploiement local (WSL Ubuntu 24.04 ou Linux natif)

```bash
# 1. Prérequis (une fois)
sudo apt update
sudo apt install -y ansible python3-pip python3-venv git curl

# 2. Cloner / aller dans le projet
cd efrei-ansible-devops

# 3. Récupérer rôles et collections
ansible-galaxy role install -r roles/requirements.yml -p .ansible/roles
ansible-galaxy collection install -r collections/requirements.yml -p .ansible/collections

# 4. Mot de passe vault (factice pour la démo locale)
echo password > .devops_vault_pass.txt

# 5. Test connectivité
ansible -i hosts/hosts_local local -m ansible.builtin.ping

# 6. Run du playbook
ansible-playbook -i hosts/hosts_local playbook_install.yml

# 7. Vérification fonctionnelle
curl http://127.0.0.1/health
curl -X POST -H 'Content-Type: application/json' \
     -d '{"name":"hello"}' http://127.0.0.1/items
curl http://127.0.0.1/items
```

### Option 2 — Tests Molecule (Ubuntu via Vagrant + VirtualBox)

```bash
source venv.sh        # active le venv Python du projet
molecule test         # create + converge + idempotence + verify + destroy
```

Détails sur Molecule : voir section 9 du [`TP-REPORT.md`](./TP-REPORT.md)
(architecture du scénario, 5 phases, 20 tests testinfra, intégration vault).

---

## Structure du projet

```
efrei-ansible-devops/
├── ansible.cfg
├── playbook_install.yml          # Playbook principal (5 plays)
├── hosts/
│   ├── hosts_local               # ★ Déploiement local (WSL/Linux natif)
│   ├── hosts_dev                 # Inventaire Molecule
│   ├── hosts_staging             # Bonus multi-env
│   └── hosts_prod                # Bonus multi-env
├── group_vars/
│   ├── all.yml | api.yml | database.yml
│   ├── local/vars.yml            # ★ Env local
│   └── {devops_dev,staging,production}/{vars,vault}.yml
├── roles/
│   ├── requirements.yml          # geerlingguy.{nginx,postgresql}
│   ├── runtime/                  # Python + libs système
│   ├── app/                      # App Flask + systemd
│   ├── webserver/                # Vhost nginx (template Jinja2)
│   ├── database/                 # PostgreSQL + DB + user
│   ├── maildev/                  # BONUS — SMTP de dev
│   └── backup/                   # BONUS — pg_dump + tar + cron
├── molecule/default/             # Tests Molecule (testinfra)
└── logs/                         # ★ Preuves de l'exécution réelle
```

---

## Bonus implémentés

- ✅ **Ansible Vault** — `group_vars/<env>/vault.yml` chiffrés
- ✅ **Multi-environnements** — `dev`, `staging`, `production`, `local`
- ✅ **MailDev** — SMTP `:1025` + interface web `:1080` + vhost nginx `:8081`
- ✅ **Backup** — `pg_dump` + `tar.gz` + rotation + cron
- ❌ Certbot (pas de domaine public)
- ❌ Postfix (remplacé par MailDev)

---

## Résultat de la dernière exécution

| Métrique                    | Valeur                                            |
| --------------------------- | ------------------------------------------------- |
| Cible                       | WSL Ubuntu 24.04 (noble), systemd activé          |
| Plays exécutés              | 5 (database, app, nginx, maildev, backup)         |
| Tâches OK                   | 73                                                |
| Failed                      | 0                                                 |
| Idempotence (re-run)        | `changed=1` (init schema, attendu)                |
| Services systemd actifs     | postgresql, nginx, efrei-devops-tp2, maildev (4/4)|
| API HTTP via nginx          | `GET /`, `/health`, `/items`, `POST /items` → 200 |
| BDD persistée               | Table `items` avec données via l'API              |

Détails complets : [`TP-REPORT.md`](./TP-REPORT.md) — section 6.

---

## Qualité de code

```bash
ansible-lint -c .ansible-lint.yml
flake8 -v
```

---

## Gestion des vaults

```bash
ansible-vault view group_vars/devops_dev/vault.yml
ansible-vault edit group_vars/staging/vault.yml
ansible-vault rekey group_vars/production/vault.yml
```

> ⚠️ `.vault_pass` et `.devops_vault_pass.txt` sont dans `.gitignore` —
> ils ne doivent **jamais** être commités.
