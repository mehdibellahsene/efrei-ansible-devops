#!/bin/bash
# =============================================================================
# DEMO INTERACTIVE — TP DevOps S8
# Usage : bash demo/demo.sh  (depuis /opt/efrei-tp, en root dans WSL)
#
# Le script avance étape par étape :
#   - affiche l'explication (en bleu)
#   - affiche la commande qui va être lancée (en jaune)
#   - attend que tu appuies sur Entrée
#   - exécute, montre le résultat
#   - passe à la suite
# =============================================================================
set +e

# ---------- couleurs ----------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
CYAN='\033[1;36m'
BOLD='\033[1m'
NC='\033[0m'

# ---------- utilitaires ----------
PROJECT_DIR="${PROJECT_DIR:-/opt/efrei-tp}"
cd "$PROJECT_DIR" 2>/dev/null || { echo -e "${RED}Le dossier $PROJECT_DIR n'existe pas. Adapte PROJECT_DIR.${NC}"; exit 1; }

step() {
    local title="$1"
    echo
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${CYAN}  $title${NC}"
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
}

say() {
    echo -e "${BLUE}  ▶ $1${NC}"
}

run() {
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

         Démo Ansible — Flask + PostgreSQL + Nginx
EOF
    echo -e "${NC}"
    echo -e "${BLUE}  Projet : $PROJECT_DIR${NC}"
    echo -e "${BLUE}  Inventaire : hosts/hosts_local (ansible_connection=local)${NC}"
    echo
    pause
}

# =============================================================================
# DEBUT
# =============================================================================

banner

# ---------- ACTE 1 — Contexte ----------
step "ACTE 1/8 — Présentation du projet"
say "Application déployée : API REST Flask + gunicorn"
say "Persistance : PostgreSQL local"
say "Frontend : Nginx en reverse-proxy (port 80 → 8000)"
say "Bonus : MailDev (SMTP de dev), Backup automatisé, Vault, Multi-env"
pause

# ---------- ACTE 2 — Tour du code ----------
step "ACTE 2/8 — Tour du code Ansible"

say "Structure du projet : 6 rôles + 4 inventaires + group_vars par environnement"
run "tree -L 2 -I '.git|.ansible|venv|collections|__pycache__|logs|demo' || ls -la"
pause

say "Le playbook principal — 5 plays orchestrent les rôles"
run "cat playbook_install.yml"
pause

say "Exemple de template Jinja2 : le vhost nginx, paramétrable par variables"
run "cat roles/webserver/templates/app_vhost.conf.j2"
pause

say "Les variables sont surchargées par environnement (dev vs prod)"
run "diff -u group_vars/local/vars.yml group_vars/production/vars.yml"
pause

say "Les secrets (mot de passe BDD) sont CHIFFRÉS avec Ansible Vault"
run "head -1 group_vars/devops_dev/vault.yml"
say "Et on peut le lire avec la clé (./.devops_vault_pass.txt)"
run "ansible-vault view group_vars/devops_dev/vault.yml"
pause

# ---------- ACTE 3 — Déploiement live ----------
step "ACTE 3/8 — Déploiement complet (système vierge)"

say "On vérifie d'abord la connectivité Ansible"
run "ansible -i hosts/hosts_local local -m ansible.builtin.ping"
pause

say "On lance le playbook complet — 5 plays, ~73 tâches"
say "Pendant que ça tourne, observer les noms des plays/rôles à gauche"
run "ansible-playbook -i hosts/hosts_local playbook_install.yml"
echo
echo -e "${GREEN}  ✓ Pointer le PLAY RECAP : ok=N changed=N failed=0${NC}"
pause

# ---------- ACTE 4 — Idempotence ----------
step "ACTE 4/8 — Idempotence (critère obligatoire du TP)"

say "On relance EXACTEMENT le même playbook tout de suite"
say "Attendu : changed proche de 0 (sauf init schema BDD)"
run "ansible-playbook -i hosts/hosts_local playbook_install.yml"
echo
echo -e "${GREEN}  ✓ changed=1 = seul l'init du schéma BDD (changed_when documenté)${NC}"
echo -e "${GREEN}  ✓ Tout le reste est strictement idempotent${NC}"
pause

# ---------- ACTE 5 — L'app fonctionne ----------
step "ACTE 5/8 — Vérifications fonctionnelles"

say "Les 4 services systemd qu'on a déployés"
run "systemctl is-active postgresql nginx efrei-devops-tp2 maildev"
pause

say "Les ports en écoute (nginx, gunicorn, postgres, maildev)"
run "ss -tlnp | grep -E ':80|:8000|:5432|:1025|:1080|:8081' | awk '{print \$4, \$7}' | sort -u"
pause

say "Bannière de l'API (passe par nginx → gunicorn → Flask)"
run "curl -s http://127.0.0.1/ | python3 -m json.tool"
pause

say "Healthcheck — teste aussi la connexion BDD"
run "curl -s http://127.0.0.1/health | python3 -m json.tool"
echo -e "${GREEN}  ✓ db: up → la chaîne complète marche${NC}"
pause

say "On crée des items via l'API (POST)"
run "curl -s -X POST -H 'Content-Type: application/json' -d '{\"name\":\"demo-prof\"}' http://127.0.0.1/items"
echo
run "curl -s -X POST -H 'Content-Type: application/json' -d '{\"name\":\"second-item\"}' http://127.0.0.1/items"
pause

say "On les lit via l'API (GET)"
run "curl -s http://127.0.0.1/items | python3 -m json.tool"
pause

say "Et on vérifie en SQL direct que c'est bien persisté en base"
run "sudo -u postgres psql -d appdb -c 'SELECT id, name, created_at FROM items;'"
pause

# ---------- ACTE 6 — Bonus ----------
step "ACTE 6/8 — Bonus en action — MailDev"

say "MailDev : serveur SMTP de dev qui capture les emails"
say "Ports : 1025 (SMTP) et 1080 (web). Le web est exposé via nginx :8081"

say "On installe un client SMTP rapide (swaks)"
run "DEBIAN_FRONTEND=noninteractive apt install -y swaks -qq 2>&1 | tail -1"

say "On envoie un email à MailDev"
run "swaks --to test@example.com --from app@efrei.local --server 127.0.0.1:1025 --header 'Subject: Demo MailDev' --body 'Email de demo capture par MailDev' | tail -10"

say "Le vhost nginx :8081 répond (interface web MailDev visible côté navigateur)"
run "curl -sI http://127.0.0.1:8081/ | head -5"
echo -e "${GREEN}  ✓ → Bascule sur le navigateur : http://localhost:8081/${NC}"
pause

step "ACTE 6/8 (suite) — Bonus Backup"

say "La cron a été ajoutée par Ansible"
run "crontab -u root -l"
pause

say "On exécute le script à la main pour la démo"
run "/usr/local/bin/efrei-devops-tp2-backup.sh"
pause

say "Les artefacts générés : dump SQL + tar.gz des fichiers"
run "ls -la /var/backups/efrei-devops-tp2/db/ /var/backups/efrei-devops-tp2/files/"
echo -e "${GREEN}  ✓ pg_dump format custom + tar.gz + rotation N (configurable par env)${NC}"
pause

# ---------- ACTE 7 — Multi-env ----------
step "ACTE 7/8 — Multi-environnements"

say "Le MÊME playbook tourne sur 4 environnements différents"
run "ls hosts/"
pause

say "Chaque env a ses propres variables (workers, backup, server_name…)"
run "cat group_vars/production/vars.yml"
pause

say "Et son propre vault (clé séparée par env)"
run "ls -la group_vars/*/vault.yml 2>/dev/null"
echo -e "${GREEN}  ✓ Aucune modification des rôles → vraie réutilisabilité${NC}"
pause

# ---------- ACTE 8 — Conclusion ----------
step "ACTE 8/8 — Conclusion"

cat <<'EOF'

   ✓ 6 rôles Ansible réutilisables (runtime, app, webserver, database,
                                    maildev, backup)
   ✓ Template Jinja2 paramétrable pour la conf nginx
   ✓ 4 inventaires (dev, local, staging, prod)
   ✓ 4 bonus implémentés : Vault, Multi-env, MailDev, Backup
   ✓ Idempotence prouvée
   ✓ ansible-lint clean
   ✓ Tests Molecule + testinfra dispo (20 assertions)
     Détails Molecule : section 9 de TP-REPORT.md

   📂 Tous les logs des runs réels sont dans  logs/
   📄 Rapport complet :  TP-REPORT.md
   📄 README synthétique :  README.md

EOF
echo -e "${BOLD}${GREEN}  Fin de la démo. Questions ?${NC}"
echo
