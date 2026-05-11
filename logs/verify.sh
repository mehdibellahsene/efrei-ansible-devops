#!/bin/bash
cd /opt/efrei-tp || exit 1
mkdir -p logs

{
echo '############################################################'
echo '# 1. SERVICES SYSTEMD'
echo '############################################################'
for svc in postgresql nginx efrei-devops-tp2 maildev; do
    printf '%-25s ' "$svc:"
    systemctl is-active "$svc"
done
echo
echo '############################################################'
echo '# 2. PORTS EN ECOUTE'
echo '############################################################'
ss -tlnp | grep -E ':80|:8000|:5432|:1025|:1080|:8081|:8080' | sort
echo
echo '############################################################'
echo '# 3. CURL - API derriere nginx (port 80)'
echo '############################################################'
echo '--- GET / ---'
curl -s http://127.0.0.1/
echo
echo '--- GET /health ---'
curl -s http://127.0.0.1/health
echo
echo '--- POST /items {"name":"hello-wsl"} ---'
curl -s -X POST -H 'Content-Type: application/json' -d '{"name":"hello-wsl"}' http://127.0.0.1/items
echo
echo '--- POST /items {"name":"second"} ---'
curl -s -X POST -H 'Content-Type: application/json' -d '{"name":"second"}' http://127.0.0.1/items
echo
echo '--- GET /items ---'
curl -s http://127.0.0.1/items
echo
echo '--- Headers nginx ---'
curl -sI http://127.0.0.1/ | head -5
echo
echo '############################################################'
echo '# 4. POSTGRESQL'
echo '############################################################'
echo "Base appdb:"
sudo -u postgres psql -tAc "SELECT datname FROM pg_database WHERE datname='appdb'"
echo "Table items:"
sudo -u postgres psql -d appdb -tAc "SELECT to_regclass('public.items')"
echo "Contenu items:"
sudo -u postgres psql -d appdb -c "SELECT * FROM items;"
echo
echo '############################################################'
echo '# 5. FICHIERS DEPLOYES'
echo '############################################################'
ls -la /opt/efrei-devops-tp2/
echo '--- env file ---'
cat /etc/efrei-devops-tp2.env
echo '--- vhost nginx ---'
cat /etc/nginx/conf.d/efrei-devops-tp2.conf
echo '--- systemd unit ---'
cat /etc/systemd/system/efrei-devops-tp2.service
echo
echo '############################################################'
echo '# 6. BACKUP'
echo '############################################################'
echo '--- Cron entry ---'
crontab -u root -l
echo '--- Backup script ---'
ls -la /usr/local/bin/efrei-devops-tp2-backup.sh
echo '--- Test execution manuelle ---'
/usr/local/bin/efrei-devops-tp2-backup.sh
echo '--- Artefacts DB ---'
ls -la /var/backups/efrei-devops-tp2/db/
echo '--- Artefacts fichiers ---'
ls -la /var/backups/efrei-devops-tp2/files/
echo
echo '############################################################'
echo '# 7. MAILDEV (bonus)'
echo '############################################################'
ss -tlnp | grep -E ':1025|:1080'
echo '--- Interface web maildev via vhost nginx (port 8081) ---'
curl -sI http://127.0.0.1:8081/ | head -3
} 2>&1 | tee logs/05-verifications.log
