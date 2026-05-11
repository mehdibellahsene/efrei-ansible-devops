#!/bin/bash
# =============================================================================
# DEMO INTERACTIVE — TP DevOps S8 — VERSION SANS INSTALL
#
# Suppose que tout est déjà déployé et en marche.
# Cette démo montre que la stack fonctionne, les bonus actifs,
# et utilise les LOGS commités comme preuves du déploiement.
#
# Usage : bash demo/demo_without_install.sh
# =============================================================================
set +e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
CYAN='\033[1;36m'
BOLD='\033[1m'
NC='\033[0m'

PROJECT_DIR="${PROJECT_DIR:-/opt/efrei-tp}"
cd "$PROJECT_DIR" 2>/dev/null || { echo -e "${RED}Le dossier $PROJECT_DIR n'existe pas.${NC}"; exit 1; }

step() {
    local title="$1"
    echo
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${CYAN}  $title${NC}"
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
}

say()   { echo -e "${BLUE}  ▶ $1${NC}"; }
note()  { echo -e "${GREEN}  ✓ $1${NC}"; }
run()   {
    local cmd="$1"
    echo
    echo -e "${YELLOW}\$ $cmd${NC}"
    read -p "$(echo -e ${BOLD}'  [Entrée pour exécuter]'${NC})"
    eval "$cmd"
}
pause() {
    echo
    read -p "$(echo -e ${BOLD}${GREEN}'  [Entrée pour continuer]'${NC})"
}

banner() {
    clear
    echo -e "${BOLD}${CYAN}"
    cat <<'EOF'
   _____ ____    ____             ___          ___
  |_   _|  _ \  |  _ \  _____   _/ _ \ _ __  ___( _ )
    | | | |_) | | | | |/ _ \ \ / / | | | '_ \/ __/ _ \
    | | |  __/  | |_| |  __/\ V /| |_| | |_) \__ \ (_) |
    |_| |_|     |____/ \___| \_/  \___/| .__/|___/\___/
                                       |_|

      Démo — tests fonctionnels (déploiement déjà effectué)
EOF
    echo -e "${NC}"
    echo -e "${BLUE}  Projet : $PROJECT_DIR${NC}"
    echo -e "${BLUE}  Cible  : WSL Ubuntu 24.04 (équivalent VM Linux+systemd)${NC}"
    echo
    pause
}

banner

# =============================================================================
# ACTE 1 — Présentation rapide
# =============================================================================
step "ACTE 1/6 — Le projet"

say "Application déployée : API REST Flask + gunicorn"
say "Persistance : PostgreSQL local"
say "Frontend : Nginx en reverse-proxy (port 80 → 8000)"
say "Bonus : MailDev (SMTP de dev), Backup automatisé, Vault, Multi-env"
echo
say "6 rôles Ansible, 4 inventaires (dev/local/staging/prod)"
say "Le déploiement a déjà été effectué — on vérifie maintenant que TOUT marche."
pause

# =============================================================================
# ACTE 2 — Preuves du déploiement (logs commités)
# =============================================================================
step "ACTE 2/6 — Preuves du déploiement (logs)"

say "Les logs des runs réels sont commités dans logs/"
run "ls -la logs/"
pause

say "Le run final du playbook — pointer le PLAY RECAP"
run "tail -5 logs/07-after-reset.log"
note "ok=79  changed=25  failed=0 → déploiement complet réussi"
pause

say "Test d'idempotence — re-run sans rien changer"
run "tail -5 logs/04-idempotence.log"
note "ok=73  changed=1  failed=0 → idempotence prouvée"
note "Le 'changed=1' est l'init du schéma BDD (changed_when documenté)"
pause

# =============================================================================
# ACTE 3 — Services et ports
# =============================================================================
step "ACTE 3/6 — La stack tourne réellement"

say "Les 4 services systemd qu'on a déployés"
run "systemctl is-active postgresql nginx efrei-devops-tp2 maildev"
note "4 services actifs"
pause

say "Les ports en écoute (nginx, gunicorn, postgres, maildev)"
run "ss -tlnp 2>/dev/null | grep -E ':80|:8000|:5432|:1025|:1080|:8081' | awk '{print \$4, \$7}' | sort -u"
note "nginx :80 + :8081 (vhost maildev) | gunicorn :8000 | postgres :5432 | maildev :1025 SMTP + :1080 web"
pause

# =============================================================================
# ACTE 4 — L'API fonctionne de bout en bout
# =============================================================================
step "ACTE 4/6 — L'API fonctionne (HTTP → nginx → gunicorn → postgres)"

say "Bannière de l'API (passe par nginx → gunicorn → Flask)"
run "curl -s http://127.0.0.1/ | python3 -m json.tool"
pause

say "Healthcheck — teste aussi la connexion BDD"
run "curl -s http://127.0.0.1/health | python3 -m json.tool"
note "db: up → la chaîne complète marche (Flask sait parler à PostgreSQL)"
pause

say "On crée 2 items via l'API (POST)"
run "curl -s -X POST -H 'Content-Type: application/json' -d '{\"name\":\"demo-prof\"}' http://127.0.0.1/items"
echo
run "curl -s -X POST -H 'Content-Type: application/json' -d '{\"name\":\"second-item\"}' http://127.0.0.1/items"
pause

say "On les lit via l'API (GET)"
run "curl -s http://127.0.0.1/items | python3 -m json.tool"
pause

say "Et on vérifie en SQL DIRECT que c'est bien persisté en base"
run "sudo -u postgres psql -d appdb -c 'SELECT id, name, created_at FROM items;'"
note "Les données sont vraiment en PostgreSQL, pas un mock"
pause

say "Headers HTTP — c'est bien nginx qui répond"
run "curl -sI http://127.0.0.1/ | head -5"
pause

# =============================================================================
# ACTE 5 — Bonus en action
# =============================================================================
step "ACTE 5/6 — Bonus MailDev"

say "MailDev : serveur SMTP de dev qui capture les emails"
say "Web sur :1080, exposé via vhost nginx sur :8081"

say "On installe un client SMTP rapide (si pas déjà là)"
run "command -v swaks >/dev/null || DEBIAN_FRONTEND=noninteractive apt install -y swaks -qq >/dev/null 2>&1; command -v swaks"

say "On envoie un email à MailDev"
run "swaks --to test@example.com --from app@efrei.local --server 127.0.0.1:1025 --header 'Subject: Demo MailDev' --body 'Capture par MailDev' 2>&1 | tail -5"
pause

say "Le vhost nginx :8081 répond (interface web MailDev)"
run "curl -sI http://127.0.0.1:8081/ | head -5"
note "Bascule sur le navigateur : http://localhost:8081/"
pause

step "ACTE 5/6 (suite) — Bonus Backup"

say "La cron est gérée par Ansible (module ansible.builtin.cron)"
run "crontab -u root -l"
pause

say "Exécution manuelle du script pour la démo"
run "/usr/local/bin/efrei-devops-tp2-backup.sh"
pause

say "Les artefacts générés : dump SQL + tar.gz des fichiers"
run "ls -la /var/backups/efrei-devops-tp2/db/ /var/backups/efrei-devops-tp2/files/"
note "pg_dump format custom + tar.gz + rotation N configurable par env"
pause

step "ACTE 5/6 (suite) — Bonus Vault"

say "Le mot de passe BDD est chiffré dans le dépôt"
run "head -1 group_vars/devops_dev/vault.yml"
note "Format \$ANSIBLE_VAULT;1.1;AES256"

say "Et on peut le lire avec la clé"
run "ansible-vault view group_vars/devops_dev/vault.yml"
pause

# =============================================================================
# ACTE 6 — Multi-env
# =============================================================================
step "ACTE 6/6 — Multi-environnements"

say "4 inventaires : le MÊME playbook pour 4 cibles différentes"
run "ls hosts/"
pause

say "Diff prod vs local — workers, server_name, backups, vault"
run "diff -u group_vars/local/vars.yml group_vars/production/vars.yml"
note "Aucune modification des rôles → vraie réutilisabilité"
pause

# =============================================================================
# CONCLUSION
# =============================================================================
step "Conclusion"

cat <<'EOF'

   ✓ Stack complète déployée et fonctionnelle :
       postgresql + nginx + gunicorn + flask + maildev
   ✓ API HTTP testée bout-en-bout (GET /, /health, POST /items, GET /items)
   ✓ Données persistées en PostgreSQL (vérifié en SQL direct)
   ✓ 4 bonus implémentés : Vault, Multi-env, MailDev, Backup
   ✓ Idempotence prouvée (logs/04-idempotence.log)
   ✓ Cycle complet from-scratch validé (logs/07-after-reset.log)
   ✓ Tests Molecule + testinfra disponibles (20 assertions)
     → architecture détaillée dans la section 9 de TP-REPORT.md

   📂 Logs des runs réels :  logs/
   📄 Rapport complet :     TP-REPORT.md
   📄 README synthétique :  README.md

EOF
echo -e "${BOLD}${GREEN}  Fin de la démo. Questions ?${NC}"
echo
