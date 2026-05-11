# Scripts de démo — TP DevOps S8

Deux scripts pour faire une démo live propre devant le prof.

## Fichiers

| Fichier                     | Rôle                                                              |
| --------------------------- | ----------------------------------------------------------------- |
| `reset.sh`                  | Remet la cible à zéro (à lancer **avant** une démo with install)  |
| `demo.sh`                   | Démo complète (8 actes, ~12 min) — inclut le déploiement live     |
| `demo_without_install.sh`   | Démo courte (6 actes, ~7 min) — tests fonctionnels uniquement     |

### Lequel choisir ?

- **`demo.sh`** — pour montrer aussi l'installation : `reset.sh` puis
  `demo.sh`. Le prof voit le playbook tourner du début à la fin. Plus
  long (12 min) mais plus impressionnant.

- **`demo_without_install.sh`** — quand la stack est **déjà déployée**
  (pas de reset). Tu sautes l'install et tu te concentres sur les
  preuves : services up, API fonctionnelle, BDD persistée, MailDev,
  Backup, Vault, Multi-env. Plus rapide (7 min) et zéro risque que le
  playbook plante en live (tu montres les logs commités comme preuve
  du déploiement réussi).

## Pré-requis

- WSL Ubuntu 24.04 avec `systemd=true` dans `/etc/wsl.conf`
- Le projet doit être copié dans `/opt/efrei-tp/` (voir
  `TP-REPORT.md` section 5.2)
- Ansible-galaxy : rôles + collections installés
- `.devops_vault_pass.txt` présent (mot de passe : `password`)

## Procédure conseillée

### 5 min avant la démo

Dans un terminal WSL Ubuntu **en root** :

```bash
wsl -d Ubuntu -u root
cd /opt/efrei-tp

# 1) Reset complet
bash demo/reset.sh

# 2) Vérifier que rien n'écoute plus sur les ports métier
ss -tlnp | grep -E ':80|:8000|:5432|:1025|:1080|:8081'
# (postgres et nginx peuvent rester actifs ; les autres doivent être absents)
```

### Pendant la démo

```bash
# Version avec déploiement live (12 min)
bash demo/demo.sh

# OU version sans install (7 min) — la stack doit déjà être déployée
bash demo/demo_without_install.sh
```

Le script affiche en couleurs :

- **bleu** ▶ : ce que tu expliques au prof
- **jaune** `$ ...` : la commande à venir
- **vert** : les points clés à pointer du doigt

Entre chaque commande, **appuie sur Entrée** pour avancer. Tu contrôles
le rythme — tu peux t'arrêter et expliquer à n'importe quel moment.

### Si une commande plante en live

Tous les logs des runs réels sont commités dans `logs/`. Tu peux montrer :

- `logs/03-playbook-run3.log` — un run complet réussi
- `logs/04-idempotence.log` — preuve d'idempotence
- `logs/05-verifications.log` — vérifications fonctionnelles
- `logs/06-final-idempotence.log` — re-validation depuis le projet à jour

## Fenêtres recommandées

Pour fluidifier la démo, avoir ouvert :

1. **Terminal WSL en plein écran** — pour lancer `demo.sh`
2. **VS Code** sur le projet — pour montrer le code à la volée
3. **Navigateur** sur `http://localhost:8081` — interface MailDev (Acte 6)

## Durée estimée

### `demo.sh` (avec install)

| Acte | Sujet                                | Durée |
| ---- | ------------------------------------ | ----- |
| 1    | Présentation du projet               | 1 min |
| 2    | Tour du code                         | 2 min |
| 3    | Déploiement complet                  | 2 min |
| 4    | Idempotence                          | 1 min |
| 5    | Vérifications fonctionnelles         | 2 min |
| 6    | Bonus MailDev + Backup               | 2 min |
| 7    | Multi-environnements                 | 1 min |
| 8    | Conclusion                           | 30 s  |
| **Total**                                   | **~12 min** |

### `demo_without_install.sh` (sans install)

| Acte | Sujet                                       | Durée |
| ---- | ------------------------------------------- | ----- |
| 1    | Présentation rapide                         | 1 min |
| 2    | Preuves du déploiement (logs)               | 1 min |
| 3    | Services + ports                            | 1 min |
| 4    | API HTTP + BDD                              | 2 min |
| 5    | Bonus MailDev + Backup + Vault              | 2 min |
| 6    | Multi-env                                   | 1 min |
| **Total**                                          | **~7 min** |

Prévoir 3-5 min de Q&R après.

## Variables d'environnement

Si le projet n'est pas dans `/opt/efrei-tp` :

```bash
PROJECT_DIR=/chemin/vers/projet bash demo/demo.sh
```
