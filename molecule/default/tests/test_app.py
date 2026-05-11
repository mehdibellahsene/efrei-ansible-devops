import os

import testinfra.utils.ansible_runner

testinfra_hosts = testinfra.utils.ansible_runner.AnsibleRunner(
    os.environ['MOLECULE_INVENTORY_FILE']).get_hosts('all')


# --- Nginx -----------------------------------------------------------------

def test_nginx_running_and_enabled(host):
    svc = host.service("nginx")
    assert svc.is_running
    assert svc.is_enabled


def test_nginx_listening(host):
    assert host.socket("tcp://0.0.0.0:8080").is_listening


def test_nginx_app_vhost_present(host):
    vhost = host.file("/etc/nginx/conf.d/efrei-devops-tp2.conf")
    assert vhost.exists
    assert vhost.contains("proxy_pass")
    assert vhost.contains("efrei-devops-tp2_backend")


def test_nginx_app_listening_on_80(host):
    assert host.socket("tcp://0.0.0.0:80").is_listening


# --- Application -----------------------------------------------------------

def test_app_user_present(host):
    user = host.user("appuser")
    assert user.exists


def test_app_files_deployed(host):
    for path in ("/opt/efrei-devops-tp2/app.py",
                 "/opt/efrei-devops-tp2/requirements.txt",
                 "/etc/efrei-devops-tp2.env"):
        assert host.file(path).exists


def test_app_venv_has_gunicorn(host):
    assert host.file("/opt/efrei-devops-tp2/venv/bin/gunicorn").exists


def test_app_service_running(host):
    svc = host.service("efrei-devops-tp2")
    assert svc.is_running
    assert svc.is_enabled


def test_app_listening(host):
    assert host.socket("tcp://127.0.0.1:8000").is_listening


def test_app_responds_via_nginx(host):
    cmd = host.run("curl -fsS -o /dev/null -w '%{http_code}' http://127.0.0.1/health")
    assert cmd.rc == 0
    assert cmd.stdout.strip() in {"200", "503"}


# --- PostgreSQL ------------------------------------------------------------

def test_postgresql_running(host):
    svc = host.service("postgresql")
    assert svc.is_running
    assert svc.is_enabled


def test_postgresql_listening(host):
    assert host.socket("tcp://127.0.0.1:5432").is_listening


def test_app_database_exists(host):
    cmd = host.run(
        "sudo -u postgres psql -tAc \"SELECT 1 FROM pg_database WHERE datname='appdb'\""
    )
    assert cmd.rc == 0
    assert cmd.stdout.strip() == "1"


def test_items_table_exists(host):
    cmd = host.run(
        "sudo -u postgres psql -d appdb -tAc \"SELECT to_regclass('public.items')\""
    )
    assert cmd.rc == 0
    assert "items" in cmd.stdout


# --- MailDev (bonus) -------------------------------------------------------

def test_maildev_service_running(host):
    svc = host.service("maildev")
    assert svc.is_running
    assert svc.is_enabled


def test_maildev_smtp_listening(host):
    assert host.socket("tcp://0.0.0.0:1025").is_listening or \
           host.socket("tcp://127.0.0.1:1025").is_listening


def test_maildev_web_listening(host):
    assert host.socket("tcp://127.0.0.1:1080").is_listening


def test_maildev_nginx_vhost(host):
    vhost = host.file("/etc/nginx/conf.d/maildev.conf")
    assert vhost.exists
    assert vhost.contains("proxy_pass")


# --- Backup (bonus) --------------------------------------------------------

def test_backup_script_present_and_executable(host):
    script = host.file("/usr/local/bin/efrei-devops-tp2-backup.sh")
    assert script.exists
    assert script.mode & 0o111


def test_backup_cron_entry(host):
    cmd = host.run("crontab -u root -l")
    assert "efrei-devops-tp2-backup.sh" in cmd.stdout
