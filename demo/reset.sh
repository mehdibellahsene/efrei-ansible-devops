#!/bin/bash
# =============================================================================
# RESET — remet la cible WSL à zéro avant la démo
# Doit être lancé en ROOT dans WSL Ubuntu
# Usage : sudo bash demo/reset.sh
# =============================================================================
set +e

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

if [ "$(id -u)" -ne 0 ]; then
    echo -e "${RED}Doit être lancé en root. Essayez : sudo bash $0${NC}"
    exit 1
fi

echo -e "${YELLOW}== Arrêt des services ==${NC}"
systemctl stop efrei-devops-tp2 maildev 2>/dev/null
systemctl disable efrei-devops-tp2 maildev 2>/dev/null

echo -e "${YELLOW}== Suppression cron ==${NC}"
crontab -u root -r 2>/dev/null

echo -e "${YELLOW}== Suppression fichiers déployés ==${NC}"
rm -rf /opt/efrei-devops-tp2 /opt/maildev /var/backups/efrei-devops-tp2
rm -f /etc/efrei-devops-tp2.env
rm -f /etc/systemd/system/efrei-devops-tp2.service /etc/systemd/system/maildev.service
rm -f /etc/nginx/conf.d/efrei-devops-tp2.conf /etc/nginx/conf.d/maildev.conf
rm -f /usr/local/bin/efrei-devops-tp2-backup.sh
rm -f /var/log/efrei-devops-tp2-backup.log

systemctl daemon-reload

echo -e "${YELLOW}== Suppression users système ==${NC}"
userdel -r appuser 2>/dev/null
groupdel appuser 2>/dev/null
userdel -r maildev 2>/dev/null
groupdel maildev 2>/dev/null

echo -e "${YELLOW}== Drop BDD ==${NC}"
sudo -u postgres dropdb appdb 2>/dev/null
sudo -u postgres dropuser appuser 2>/dev/null

echo -e "${YELLOW}== Reload nginx (vire les vhosts qui pointaient sur l'upstream supprimé) ==${NC}"
systemctl reload nginx 2>/dev/null || true

echo
echo -e "${GREEN}== Vérification : doit être vide ==${NC}"
ls /opt/efrei-devops-tp2 /opt/maildev 2>&1 | head
echo
systemctl is-active efrei-devops-tp2 maildev 2>&1
echo
echo -e "${GREEN}✓ Reset terminé. La cible est prête pour une démo from scratch.${NC}"
