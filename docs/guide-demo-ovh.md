# Guide détaillé de la démo SOC sur les VPS OVHcloud

> **Pas encore de VPS ?** Suis d'abord `guide-installation-ovh.md` (installation depuis zéro). Après cette installation, le dossier FIM s'appelle `/opt/techbio/donnees_patients` (à mettre partout à la place de `DOSSIER_FIM`), et les étapes 13 et 14 ci-dessous sont déjà faites : relis-les seulement pour vérifier.
>
> **Important** : avec cette architecture, Filebeat envoie les alertes vers Kibana (VPS2). Les nouvelles alertes s'affichent donc dans le terminal et dans **Kibana**, pas dans le tableau de bord Wazuh. Pendant la démo, montre les alertes dans Kibana.

Ce guide se suit **ligne par ligne**, sans rien sauter. Chaque étape te dit :

- **Fais** : ce que tu tapes ou cliques
- **Tu dois voir** : le résultat normal
- **Si ça ne marche pas** : quoi faire

Ne passe jamais à l'étape suivante tant que tu n'as pas obtenu le « Tu dois voir ». En cas de doute, copie-colle la sortie du terminal et envoie-la-moi.

Le guide a 4 parties :

1. **La veille (J-1)** : tout remettre en marche et faire une répétition complète (compte 1 h 30)
2. **Le jour J, 1 h avant** : vérification rapide (15 min)
3. **Pendant la soutenance** : le déroulé de la démo, avec les phrases à dire (10 min)
4. **Après** : éteindre et nettoyer

À la fin : un **tableau de dépannage** et une **fiche résumé** à imprimer.

---

## Partie 0 — Les bases à connaître avant de commencer

### 0.1 Ouvrir le Terminal sur ton Mac

Appuie sur **Cmd + Espace**, tape `Terminal`, appuie sur **Entrée**. Une fenêtre s'ouvre : c'est là que tu tapes les commandes.

Pour ouvrir **un nouvel onglet** de terminal : **Cmd + T**. Tu en auras besoin de plusieurs pendant la démo.

### 0.2 Règles de copier-coller

- Copie **un bloc gris à la fois**, colle avec **Cmd + V**, puis appuie sur **Entrée**.
- Les lignes qui commencent par `#` sont des commentaires : elles ne font rien, tu peux les coller sans risque.
- Pour **arrêter** une commande qui tourne en continu (comme `tail` ou le script de mesure) : **Ctrl + C** (la touche Control, pas Cmd).
- Pour **quitter** une connexion SSH et revenir sur ton Mac : tape `exit` puis Entrée.
- Quand une commande avec `sudo` te demande un mot de passe et que rien ne s'affiche pendant que tu tapes, c'est normal : tape-le quand même et appuie sur Entrée.

### 0.3 Savoir sur quelle machine tu es

Regarde le début de la ligne où tu tapes (l'« invite ») :

- `ton-nom@MacBook ~ %` → tu es **sur ton Mac**
- `ubuntu@vps-xxxxx:~$` → tu es **sur un VPS**

C'est la principale source d'erreurs : une commande VPS tapée sur le Mac ne marche pas, et inversement. Chaque bloc de ce guide indique **[MAC]**, **[VPS1]** ou **[VPS2]**.

### 0.4 Noter tes deux adresses IP

1. Va sur https://www.ovh.com/manager/ et connecte-toi.
2. En haut, clique sur **Bare Metal Cloud**, puis à gauche sur **Serveurs privés virtuels**.
3. Clique sur chaque VPS et note son **adresse IPv4** (format `51.xx.xx.xx`).

Note-les ici (sur ta version imprimée) :

- VPS1 « SOC-Core » (Wazuh + Suricata) : `IP_VPS1` = ............................
- VPS2 « SOC-ELK » (Elasticsearch + Logstash + Kibana) : `IP_VPS2` = ............................

**Dans toutes les commandes de ce guide, remplace `IP_VPS1` et `IP_VPS2` par ces vraies adresses** (par exemple `ssh ubuntu@IP_VPS2` devient `ssh ubuntu@203.0.113.20`).

---

## Partie 1 — La veille (J-1)

### Étape 1 — Allumer les VPS (VPS2 d'abord)

**Pourquoi cet ordre ?** VPS1 envoie ses alertes à VPS2. Si VPS2 n'est pas prêt, VPS1 ne peut rien lui envoyer.

**Fais** (dans le manager OVH) :

1. Ouvre le **VPS2 (SOC-ELK)**.
2. Dans l'encadré **Boot** (ou « Netboot »), vérifie qu'il est écrit **Disque dur** (ou « Hard disk »). S'il est écrit **Rescue**, clique sur les `...` à côté, choisis **Disque dur** et valide.
3. Clique sur **Démarrer** (si le VPS est arrêté) ou **Redémarrer**.
4. Attends **3 minutes**.
5. Fais la même chose pour le **VPS1 (SOC-Core)**.

**Tu dois voir** : dans le manager, l'état des deux VPS passe à **Démarré** / **Running**.

Puis teste depuis ton Mac :

**[MAC]**
```bash
ping -c 3 IP_VPS2
```

**Tu dois voir** 3 lignes du type `64 bytes from 51.xx.xx.xx: icmp_seq=0 ttl=52 time=12.3 ms`, puis `0.0% packet loss`.

Refais la même chose avec `IP_VPS1`.

**Si ça ne marche pas** : si tu vois `Request timeout` ou `100.0% packet loss`, attends 2 minutes de plus et réessaie. Si ça ne marche toujours pas après 10 minutes, vérifie dans le manager que le VPS n'est pas en mode Rescue (point 2 ci-dessus).

---

### Étape 2 — Se connecter en SSH au VPS2

**[MAC]**
```bash
ssh ubuntu@IP_VPS2
```

**Tu dois voir** : un message d'accueil Ubuntu (« Welcome to Ubuntu... »), puis l'invite devient `ubuntu@...:~$`. Tu es maintenant sur le VPS2.

**Si ça ne marche pas** :

- Message `Are you sure you want to continue connecting (yes/no)?` → tape `yes` puis Entrée. C'est normal la première fois.
- Message `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` → tape ceci sur le Mac, puis relance la commande `ssh` :

  **[MAC]**
  ```bash
  ssh-keygen -R IP_VPS2
  ```
- Message `Permission denied (publickey)` → ton Mac n'utilise pas la bonne clé. Essaie :

  **[MAC]**
  ```bash
  ssh -i ~/.ssh/id_ed25519 ubuntu@IP_VPS2
  ```
  Si ça échoue encore, note le message exact.
- Message `Connection refused`, ou rien ne se passe → le VPS n'a pas fini de démarrer, attends 2 minutes.

---

### Étape 3 — Démarrer Elasticsearch, Logstash et Kibana sur le VPS2

Une commande après l'autre :

**[VPS2]**
```bash
sudo systemctl start elasticsearch
```

Cette commande peut prendre **jusqu'à 1 minute** sans rien afficher. C'est normal, attends que l'invite revienne.

**[VPS2]**
```bash
sudo systemctl start logstash
```

**[VPS2]**
```bash
sudo systemctl start kibana
```

Puis vérifie l'état des trois :

**[VPS2]**
```bash
sudo systemctl is-active elasticsearch logstash kibana
```

**Tu dois voir** exactement :
```
active
active
active
```

**Si ça ne marche pas** :

- Une ligne affiche `activating` → le service démarre encore. Attends 30 secondes et relance la commande `is-active`.
- Une ligne affiche `failed` ou `inactive` → affiche la cause, par exemple pour elasticsearch :

  **[VPS2]**
  ```bash
  sudo journalctl -u elasticsearch -n 30 --no-pager
  ```
  Note la sortie.

---

### Étape 4 — Vérifier qu'Elasticsearch répond

Attends **1 minute** après l'étape 3, puis :

**[VPS2]**
```bash
curl -s "http://localhost:9200/_cluster/health?pretty"
```

**Tu dois voir** un bloc de texte qui contient la ligne `"status" : "green"` ou `"status" : "yellow"`. Les deux sont normaux (yellow est habituel avec un seul serveur).

**Si ça ne marche pas** :

- **Rien ne s'affiche** → Elasticsearch démarre encore. Attends 1 minute et recommence.
- `"status" : "red"` → note la sortie.
- Une erreur qui parle de **TLS**, **SSL**, **https** ou **security** → c'est le piège xpack décrit dans le mémoire. Tape :

  **[VPS2]**
  ```bash
  sudo grep -n "xpack.security" /etc/elasticsearch/elasticsearch.yml
  ```
  Tu dois voir 4 lignes qui finissent toutes par `false`. Si l'une dit `true`, note la sortie.

---

### Étape 5 — Vérifier les 3 ports et la mémoire du VPS2

**[VPS2]**
```bash
sudo ss -tlnp | grep -E ":9200|:5044|:5601"
```

**Tu dois voir 3 lignes** (l'ordre peut varier) :

- une avec `:9200` → Elasticsearch
- une avec `:5044` → Logstash (c'est là que VPS1 envoie les alertes)
- une avec `:5601` → Kibana

**Si ça ne marche pas** :

- Il manque `:5044` → Logstash met parfois **2 minutes** à ouvrir ce port. Attends et relance la commande. Si après 3 minutes il manque toujours, tape `sudo journalctl -u logstash -n 30 --no-pager` et note la sortie.
- Il manque `:5601` → même chose avec `kibana`.

Vérifie aussi la mémoire :

**[VPS2]**
```bash
free -h
```

**Tu dois voir**, sur la ligne `Mem:`, une colonne `available` d'au moins **1,0Gi**. Si c'est moins, note la sortie.

Tu peux maintenant quitter le VPS2 :

**[VPS2]**
```bash
exit
```

---

### Étape 6 — Se connecter au VPS1 et démarrer Wazuh, Suricata et Filebeat

**[MAC]**
```bash
ssh ubuntu@IP_VPS1
```

(Mêmes problèmes possibles et mêmes solutions qu'à l'étape 2, en remplaçant IP_VPS2 par IP_VPS1.)

Puis, une commande après l'autre :

**[VPS1]**
```bash
sudo systemctl start wazuh-indexer
```
(peut prendre 1 minute)

**[VPS1]**
```bash
sudo systemctl start wazuh-manager
```

**[VPS1]**
```bash
sudo systemctl start wazuh-dashboard
```

**[VPS1]**
```bash
sudo systemctl start suricata
```

**[VPS1]**
```bash
sudo systemctl start filebeat
```

Vérifie les cinq :

**[VPS1]**
```bash
sudo systemctl is-active wazuh-indexer wazuh-manager wazuh-dashboard suricata filebeat
```

**Tu dois voir** 5 fois `active`.

**Si ça ne marche pas** : même méthode qu'à l'étape 3 (remplace `elasticsearch` par le nom du service en échec dans la commande `journalctl`).

---

### Étape 7 — Vérifier les démons Wazuh

**[VPS1]**
```bash
sudo /var/ossec/bin/wazuh-control status
```

**Tu dois voir** une liste de lignes du type `wazuh-analysisd is running...`, `wazuh-syscheckd is running...`, etc.

Les trois importantes sont **`wazuh-analysisd`**, **`wazuh-syscheckd`** et **`wazuh-logcollector`** : elles doivent être `is running`. Une ligne `not running` pour `wazuh-clusterd`, `wazuh-maild` ou `wazuh-agentlessd` est normale (non utilisés).

**Si ça ne marche pas** :

**[VPS1]**
```bash
sudo systemctl restart wazuh-manager
```
puis relance la commande `status`. Si le problème persiste, note la sortie.

---

### Étape 8 — Vérifier que Filebeat envoie bien vers le VPS2

C'est **la vérification la plus importante** : c'est le lien entre tes deux serveurs.

**[VPS1]**
```bash
sudo filebeat test output
```

**Tu dois voir** quelque chose qui ressemble à :
```
logstash: IP_VPS2:5044...
  connection...
    parse host... OK
    dns lookup... OK
    addresses: IP_VPS2
    dial up... OK
  TLS... WARN secure connection disabled
  talk to server... OK
```

Les points clés : la première ligne commence par **`logstash:`** avec **l'IP du VPS2**, et la dernière dit **`talk to server... OK`**. Le `WARN` sur TLS est normal.

**Si ça ne marche pas** :

- La première ligne parle de **`elasticsearch: https://127.0.0.1:9200`** → le script Wazuh a réécrit la config (le piège décrit dans le mémoire). Tape :

  **[VPS1]**
  ```bash
  sudo grep -n -A3 "^output" /etc/filebeat/filebeat.yml
  ```
  et note la sortie.
- `dial up... ERROR` ou `connection refused` → Logstash n'écoute pas sur VPS2. Retourne à l'étape 5.
- `i/o timeout` → un pare-feu bloque le port 5044. Note la sortie.

---

### Étape 9 — Vérifier que Wazuh et Suricata produisent des alertes

**[VPS1]**
```bash
sudo tail -n 20 /var/ossec/logs/alerts/alerts.log
```

**Tu dois voir** des blocs d'alertes avec des lignes `** Alert 17...` et `Rule: XXXX (level X) -> '...'`. Comme tes VPS sont sur Internet, des robots tentent sans arrêt de se connecter en SSH : tu verras sûrement des alertes `sshd: authentication failed`. Regarde la date : elles doivent dater d'aujourd'hui.

**[VPS1]**
```bash
sudo tail -n 5 /var/log/suricata/suricata.log
```

**Tu dois voir** des lignes sans le mot `Error`.

**Si ça ne marche pas** : si `alerts.log` est vide ou ne contient que de vieilles dates, attends 5 minutes et recommence (le temps qu'un robot attaque). Sinon note la sortie.

---

### Étape 10 — Retrouver le mot de passe du Wazuh Dashboard

Si tu connais déjà ton mot de passe `admin`, passe à l'étape 11.

**[VPS1]**
```bash
sudo tar -O -xf ~/wazuh-install-files.tar wazuh-install-files/wazuh-passwords.txt | grep -A1 "'admin'"
```

**Tu dois voir** deux lignes : `indexer_username: 'admin'` et `indexer_password: '.....'`. **Note ce mot de passe** sur papier.

**Si ça ne marche pas** (« No such file ») : cherche le fichier :

**[VPS1]**
```bash
sudo find / -name "wazuh-install-files.tar" 2>/dev/null
```
puis remplace `~/wazuh-install-files.tar` par le chemin trouvé dans la commande précédente.

---

### Étape 11 — Ouvrir le Wazuh Dashboard et Kibana dans ton navigateur

**Wazuh Dashboard** :

1. Ouvre ton navigateur et va sur `https://IP_VPS1` (avec **https**).
2. Un avertissement « Connexion non privée » apparaît : c'est normal (certificat auto-signé). Clique sur **Afficher les détails** / **Avancé**, puis **Consulter ce site web** / **Continuer vers le site**.
3. Connecte-toi avec `admin` et le mot de passe de l'étape 10.

**Tu dois voir** : la page d'accueil Wazuh (utile pour montrer l'outil et sa configuration ; les nouvelles alertes, elles, s'affichent dans Kibana).

**Kibana** (par un « tunnel » SSH, pour ne pas exposer Kibana sur Internet) :

1. Ouvre un **nouvel onglet** de Terminal (**Cmd + T**).
2. Tape :

   **[MAC]**
   ```bash
   ssh -L 5601:localhost:5601 ubuntu@IP_VPS2
   ```
3. Tu es connecté au VPS2. **Laisse cet onglet ouvert** : tant qu'il est ouvert, le tunnel marche.
4. Dans le navigateur, va sur `http://localhost:5601` (avec **http**, sans s).

**Tu dois voir** : la page d'accueil de Kibana (peut mettre 30 secondes la première fois).

**Si ça ne marche pas** :

- Page « Kibana server is not ready yet » → attends 1 minute et recharge.
- « Impossible de se connecter » → vérifie que l'onglet du tunnel est toujours ouvert et connecté.

---

### Étape 12 — Vérifier que les alertes arrivent dans Kibana

C'est la preuve que toute la chaîne fonctionne : **Wazuh (VPS1) → Filebeat → Logstash (VPS2) → Elasticsearch → Kibana**.

1. Dans Kibana, clique sur le menu ☰ en haut à gauche, puis **Discover**.
2. En haut à gauche, choisis la vue de données (« data view ») de tes alertes Wazuh.
3. En haut à droite, règle la période sur **Last 15 minutes**.

**Tu dois voir** : une liste de documents récents et un histogramme.

**Si ça ne marche pas** :

- **Aucune vue de données n'existe** → regarde quels index existent :

  **[VPS2]** (dans l'onglet du tunnel)
  ```bash
  curl -s "http://localhost:9200/_cat/indices?v"
  ```
  Repère l'index qui contient tes alertes (souvent `wazuh-...` ou `logstash-...`, ignore ceux qui commencent par un point). Puis dans Kibana : ☰ → **Stack Management** → **Data Views** → **Create data view**, mets le début du nom suivi d'une étoile (par exemple `wazuh-*`), choisis `@timestamp` comme champ de temps, et enregistre.
- **La vue existe mais « No results »** → élargis à **Last 24 hours**. S'il y a des résultats anciens mais rien de récent, refais l'étape 8.

---

### Étape 13 — Préparer le scénario 1 (brute force SSH)

Toutes ces commandes sont sur le **VPS1**.

**13.a — Installer Hydra (l'outil qui simule l'attaquant)**

**[VPS1]**
```bash
which hydra || sudo apt install -y hydra
```

**Tu dois voir** soit un chemin (`/usr/bin/hydra`), soit une installation qui se termine sans erreur.

**13.b — Créer le compte victime `testattack`**

**[VPS1]**
```bash
id testattack || sudo useradd -m -s /bin/bash testattack
```

Puis donne-lui un mot de passe **compliqué** (il ne doit surtout pas être dans la liste de l'étape 13.d, sinon Hydra le trouverait) :

**[VPS1]**
```bash
sudo passwd testattack
```

Tape le mot de passe deux fois (rien ne s'affiche, c'est normal).

**Pourquoi le compte doit exister ?** S'il n'existe pas, Wazuh lève une autre règle (« utilisateur inexistant ») au lieu de la règle **5763** mesurée dans le mémoire.

**13.c — Vérifier que SSH accepte les mots de passe**

**[VPS1]**
```bash
sudo sshd -T -C addr=127.0.0.1,user=testattack,host=localhost | grep -i "^passwordauthentication"
```

**Tu dois voir** `passwordauthentication yes` (les mots de passe sont autorisés en local, pour Hydra ; depuis Internet ils restent interdits, c'est normal).

**Si tu vois `no`** : envoie-le-moi avant de modifier quoi que ce soit (une erreur dans la config SSH peut te bloquer l'accès au serveur).

**13.d — Créer la liste de mots de passe (wordlist)**

**[VPS1]**
```bash
printf "%s\n" 123456 password admin letmein qwerty azerty soleil bonjour techbio welcome 12345678 motdepasse iloveyou princess football monkey dragon sunshine master 111111 abc123 passw0rd paris2026 lyon2026 biotech root toor changeme secret test > /tmp/wordlist.txt
```

Vérifie :

**[VPS1]**
```bash
wc -l /tmp/wordlist.txt
```

**Tu dois voir** `30 /tmp/wordlist.txt`.

⚠️ Le dossier `/tmp` est **vidé à chaque redémarrage** du VPS. Si le VPS1 redémarre entre la veille et la soutenance, refais l'étape 13.d.

**13.e — Vérifier le script de mesure `mesure_mttd.sh`**

**[VPS1]**
```bash
ls -l ~/mesure_mttd.sh
```

Si le fichier existe, passe à l'étape 14. S'il n'existe plus (`No such file`), recrée-le. **Copie tout le bloc ci-dessous d'un coup**, de `cat` jusqu'à `EOF` inclus :

**[VPS1]**
```bash
cat > ~/mesure_mttd.sh <<'EOF'
#!/bin/bash
# Usage : sudo ./mesure_mttd.sh <numero_de_regle>
REGLE="$1"
DEBUT=$(date +%s.%N)
echo "Chrono lancé à $(date +%T), en attente de la règle $REGLE..."
tail -n0 -F /var/ossec/logs/alerts/alerts.log | while read -r ligne; do
  if echo "$ligne" | grep -q "Rule: $REGLE "; then
    FIN=$(date +%s.%N)
    echo ">>> ALERTE DÉTECTÉE : $ligne"
    echo ">>> MTTD = $(echo "$FIN - $DEBUT" | bc) secondes"
    pkill -P $$ tail
    break
  fi
done
EOF
```

Puis :

**[VPS1]**
```bash
chmod +x ~/mesure_mttd.sh
```

**[VPS1]**
```bash
which bc || sudo apt install -y bc
```

---

### Étape 14 — Préparer le scénario 4 (FIM, exfiltration)

**14.a — Trouver le dossier surveillé par Wazuh**

**[VPS1]**
```bash
sudo grep -n "<directories" /var/ossec/etc/ossec.conf
```

**Tu dois voir** une ou plusieurs lignes comme `<directories check_all="yes" realtime="yes">/chemin/du/dossier</directories>`. Repère celle qui correspond au dossier de tes 47 fichiers CSV (celui créé pour le test). **Note ce chemin** : dans la suite du guide, il s'appelle `DOSSIER_FIM` (remplace-le par le vrai chemin, comme pour les IP).

Note aussi si la ligne contient `realtime="yes"` ou non.

**[VPS1]**
```bash
sudo grep -n "<frequency>" /var/ossec/etc/ossec.conf
```

Note le nombre affiché (en secondes). Exemple : `<frequency>43200</frequency>` = un scan toutes les 12 heures.

⚠️ **Important** : si la ligne du dossier n'a **pas** `realtime="yes"` **et** que la fréquence est grande (par exemple 43200), l'alerte FIM risque de ne pas arriver pendant ta soutenance. **Dans ce cas, note ces deux sorties** avant d'aller plus loin : on décidera ensemble quoi faire et ce qu'il faudra dire au jury.

**14.b — Vérifier que les 47 fichiers sont là**

**[VPS1]**
```bash
sudo ls DOSSIER_FIM/ | grep -c "\.csv$"
```

**Tu dois voir** `47`.

**Si tu vois 0 ou une erreur** : recrée-les (bloc entier, une seule fois) :

**[VPS1]**
```bash
sudo mkdir -p DOSSIER_FIM
for i in $(seq 1 47); do sudo head -c 1500000 /dev/urandom | base64 -w 0 | sudo tee DOSSIER_FIM/patients_$i.csv > /dev/null; done
sudo ls DOSSIER_FIM/ | grep -c "\.csv$"
```

⚠️ Si tu viens de créer les fichiers, Wazuh doit d'abord les **mémoriser** (scan de référence) avant de pouvoir détecter une modification. Redémarre Wazuh (`sudo systemctl restart wazuh-manager`) puis attends 10 minutes avant la répétition.

---

### Étape 15 — Répétition générale (OBLIGATOIRE la veille)

Fais exactement le déroulé de la **Partie 3**, comme si le jury était là, chronomètre en main. Note :

- le MTTD obtenu pour le scénario 1 : ............ s
- le MTTD obtenu pour le scénario 4 : ............ s

Si une alerte n'arrive pas, **ne recommence pas 10 fois** : note ce que tu as fait et la sortie.

### Étape 16 — Préparer le plan B

Si le Wi-Fi de la salle tombe, la démo en direct sera impossible. Pendant la répétition :

1. Enregistre ton écran : **Cmd + Maj + 5** → **Enregistrer tout l'écran** → **Enregistrer**. Pour arrêter : clique sur le bouton ⏹ dans la barre du haut.
2. Fais des captures (**Cmd + Maj + 4**) de : l'alerte 5763 dans le terminal, l'alerte 5763 dans Kibana, l'alerte 550 dans le terminal et dans Kibana.
3. Mets la vidéo et les captures sur une clé USB **et** sur ton bureau.
4. Prévois le partage de connexion de ton téléphone comme réseau de secours.

### Étape 17 — Laisser tourner jusqu'au jour J

Laisse les VPS **allumés** jusqu'à la soutenance. Ça évite de tout refaire, et la facture OVH ne change pas (abonnement mensuel).

---

## Partie 2 — Le jour J, 1 h avant

Rapide : on vérifie juste que rien n'a bougé depuis la veille.

**[MAC]**
```bash
ssh ubuntu@IP_VPS2
```
**[VPS2]**
```bash
sudo systemctl is-active elasticsearch logstash kibana
```
→ 3 fois `active`. Puis tape `exit`.

**[MAC]**
```bash
ssh ubuntu@IP_VPS1
```
**[VPS1]**
```bash
sudo systemctl is-active wazuh-indexer wazuh-manager wazuh-dashboard suricata filebeat
```
→ 5 fois `active`.

**[VPS1]**
```bash
sudo filebeat test output
```
→ se termine par `talk to server... OK`.

**[VPS1]**
```bash
ls /tmp/wordlist.txt ~/mesure_mttd.sh
```
→ les deux fichiers sont listés. Si `/tmp/wordlist.txt` manque, refais l'étape 13.d.

Ensuite, **prépare tes fenêtres** avant d'entrer dans la salle :

- **Navigateur, onglet 1** : Wazuh Dashboard, déjà connecté (pour présenter l'outil)
- **Navigateur, onglet 2** : Kibana Discover, période « Last 15 minutes »
- **Terminal, onglet A** : tunnel Kibana (`ssh -L 5601:localhost:5601 ubuntu@IP_VPS2`), on n'y touche plus
- **Terminal, onglets B, C, D, E** : chacun connecté au VPS1 (`ssh ubuntu@IP_VPS1`)

Agrandis le texte du Terminal pour que le jury puisse lire : **Cmd + +** (deux ou trois fois, dans chaque onglet).

Si un service n'est pas `active` : redémarre-le (`sudo systemctl restart nom-du-service`) et refais la vérification. S'il refuse, passe au plan B sans paniquer.

---

## Partie 3 — Pendant la soutenance : le déroulé de la démo

**Durée : environ 10 minutes.**

**Astuce de timing** : la détection FIM (scénario 4) prend plusieurs minutes (436,6 s dans le mémoire). On la **lance en premier**, puis on fait le brute force SSH (scénario 1) pendant l'attente.

### 3.1 — Introduction (30 s)

À dire : « Je vais vous montrer le SOC réellement déployé sur deux VPS OVHcloud à Gravelines. Le premier héberge Wazuh et Suricata, le second la pile Elastic. Je vais rejouer les deux scénarios que j'ai réellement testés et mesurés : le brute force SSH et l'exfiltration détectée par le contrôle d'intégrité des fichiers. »

Montre rapidement l'onglet Wazuh Dashboard, puis l'onglet Kibana.

### 3.2 — Lancer le scénario 4 (FIM)

**Onglet B** — démarre le chrono qui attend la règle 550 :

**[VPS1]**
```bash
sudo ~/mesure_mttd.sh 550
```
**Tu dois voir** : `Chrono lancé à HH:MM:SS, en attente de la règle 550...` Le script attend : c'est normal, ne touche plus à cet onglet.

**Onglet C** — simule l'exfiltration :

**[VPS1]**
```bash
for f in $(sudo ls DOSSIER_FIM/*.csv); do sudo touch "$f" && sudo cat "$f" > /dev/null; done; echo "Exfiltration simulée terminée"
```
**Tu dois voir**, après quelques secondes : `Exfiltration simulée terminée`.

À dire : « Je simule un attaquant qui lit les 47 fichiers de données. Un point important que j'ai découvert pendant les tests : le FIM de Wazuh ne détecte pas une simple lecture, seulement une modification. C'est pour ça que j'ajoute un `touch`. Dans la réalité, une exfiltration en lecture seule passerait inaperçue pour le FIM : c'est une limite que je documente dans le mémoire. Pendant que Wazuh analyse, je passe au deuxième scénario. »

### 3.3 — Scénario 1 : brute force SSH (T1110.001)

**Onglet D** — démarre le chrono qui attend la règle 5763 :

**[VPS1]**
```bash
sudo ~/mesure_mttd.sh 5763
```

**Onglet E** — lance l'attaque :

**[VPS1]**
```bash
hydra -l testattack -P /tmp/wordlist.txt ssh://localhost -t 4 -V
```

**Tu dois voir** : des lignes `[ATTEMPT] target localhost - login "testattack" - pass "123456"...` qui défilent, puis à la fin `0 valid password found` (normal : le vrai mot de passe n'est pas dans la liste).

À dire pendant que ça tourne : « Hydra essaie une liste de mots de passe courants sur le compte testattack. C'est la technique MITRE ATT&CK T1110.001. »

Retourne sur l'**onglet D**. **Tu dois voir** apparaître :
```
>>> ALERTE DÉTECTÉE : Rule: 5763 (level 10) -> 'sshd: brute force trying to get access to the system. Authentication failed.'
>>> MTTD = XX.XX secondes
```

À dire : « Wazuh a levé la règle 5763, niveau 10, en XX secondes. Dans les mesures du mémoire, j'avais obtenu 69,15 secondes. » (Si le chiffre est différent, c'est normal : dis-le simplement.)

Puis montre l'alerte :

- **Kibana Discover** : dans la barre de recherche, tape `rule.id : 5763`, appuie sur Entrée, clique sur un document pour montrer le champ MITRE (T1110.001)

À dire : « L'alerte est partie de Wazuh sur le premier VPS, a transité par Filebeat et Logstash, et elle est maintenant indexée dans Elasticsearch sur le second VPS. »

**Si l'alerte 5763 n'arrive pas après 2 minutes** : relance Hydra une deuxième fois dans l'onglet E (la règle se déclenche après plusieurs échecs rapprochés). Si rien encore, dis calmement : « Je vous montre l'enregistrement fait lors de la répétition », et passe au plan B.

### 3.4 — Retour au scénario 4

Retourne sur l'**onglet B**. Quand l'alerte arrive, **tu dois voir** :
```
>>> ALERTE DÉTECTÉE : Rule: 550 (level 7) -> 'Integrity checksum changed.'
>>> MTTD = XXX.XX secondes
```

Montre-la ensuite dans Kibana avec `rule.id : 550`.

À dire : « La règle 550 a été levée. Dans le mémoire j'avais mesuré 436,6 secondes, soit 7,3 minutes. Ce délai est trop long pour stopper une exfiltration en cours : c'est pour ça que je recommande de compléter le FIM par d'autres sources, comme la surveillance réseau. »

**Si l'alerte 550 tarde** : continue ta présentation et reviens sur l'onglet B plus tard. Si elle n'est pas arrivée à la fin, montre la capture de la répétition.

### 3.5 — Ce qu'il faut dire sur les scénarios non joués

À dire : « Les scénarios 2 (Meterpreter), 3 (pass-the-hash) et le volet DNS du scénario 4 avec iodine sont décrits dans le mémoire de façon théorique. Je ne les ai pas testés en réel, pour des raisons éthiques et matérielles : par exemple, le pass-the-hash nécessite un contrôleur de domaine Active Directory que mon infrastructure à deux VPS ne permet pas d'héberger. »

**Ne jamais les présenter comme démontrés.**

---

## Partie 4 — Après la soutenance

Supprime le compte de test :

**[VPS1]**
```bash
sudo userdel -r testattack
```

Puis éteins les deux VPS dans le manager OVH (bouton **Arrêter**). La facture ne baisse pas, mais tes serveurs ne sont plus exposés sur Internet.

---

## Tableau de dépannage

| Symptôme | Où | Solution |
|---|---|---|
| `command not found` sur une commande `sudo systemctl...` | Mac | Tu n'es pas sur le VPS. Connecte-toi d'abord en SSH (Partie 0.3). |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Mac | `ssh-keygen -R IP_DU_VPS` puis reconnecte-toi. |
| `Permission denied (publickey)` | Mac | `ssh -i ~/.ssh/id_ed25519 ubuntu@IP_DU_VPS` |
| Un service affiche `failed` | VPS | `sudo journalctl -u NOM -n 30 --no-pager` et note la sortie. |
| `curl` sur le port 9200 ne répond pas | VPS2 | Attends 1 minute de plus (Elasticsearch est lent à démarrer). |
| Erreur TLS / https sur Elasticsearch | VPS2 | Piège xpack, voir étape 4. |
| `filebeat test output` parle de `127.0.0.1:9200` | VPS1 | Config Filebeat écrasée, voir étape 8. |
| `filebeat test output` : `connection refused` | VPS1 | Logstash pas prêt sur VPS2, voir étape 5. |
| Kibana : « server is not ready yet » | Navigateur | Attends 1 minute et recharge. |
| Kibana : « Impossible de se connecter » | Navigateur | L'onglet du tunnel SSH est fermé ; relance-le (étape 11). |
| Hydra : `does not support password authentication` | VPS1 | SSH refuse les mots de passe ; note la sortie (étape 13.c). |
| Le script de mesure dit `Permission denied` | VPS1 | Tu as oublié `sudo` devant `~/mesure_mttd.sh`. |
| Le script de mesure attend sans fin | VPS1 | Ctrl + C pour l'arrêter, vérifie le numéro de règle, relance-le **avant** l'attaque. |
| `/tmp/wordlist.txt` introuvable | VPS1 | Le VPS a redémarré ; refais l'étape 13.d. |

---

## Fiche résumé à imprimer (le jour J)

1. Manager OVH : VPS2 puis VPS1 sur **Démarré**.
2. **VPS2** : `sudo systemctl is-active elasticsearch logstash kibana` → 3 × active.
3. **VPS1** : `sudo systemctl is-active wazuh-indexer wazuh-manager wazuh-dashboard suricata filebeat` → 5 × active.
4. **VPS1** : `sudo filebeat test output` → `talk to server... OK`.
5. **Mac** : tunnel `ssh -L 5601:localhost:5601 ubuntu@IP_VPS2`, puis navigateur sur Kibana + Wazuh Dashboard.
6. **Démo** :
   - Onglet B : `sudo ~/mesure_mttd.sh 550`
   - Onglet C : boucle `touch` + `cat` sur les 47 CSV
   - Onglet D : `sudo ~/mesure_mttd.sh 5763`
   - Onglet E : `hydra -l testattack -P /tmp/wordlist.txt ssh://localhost -t 4 -V`
   - Montrer 5763 dans Kibana, puis 550 quand elle arrive.
7. **Chiffres du mémoire** : 5763 → 69,15 s (niveau 10, T1110.001) ; 550 → 436,6 s (niveau 7).
8. **Scénarios 2, 3 et DNS** : théoriques, non testés.
9. **Plan B** : vidéo + captures sur clé USB.
