# Guide d'installation du SOC depuis zéro sur OVHcloud

Ce guide reconstruit l'infrastructure décrite dans le mémoire, avec les **mêmes versions** que le mémoire : Wazuh 4.7, Suricata 8.0, Elasticsearch/Logstash/Kibana 8.19, Ubuntu 22.04. Une fois terminé, tu enchaînes avec `guide-demo-ovh.md`.

**Temps total : environ 3 heures**, à faire au plus tard **3 jours avant** la soutenance (pour avoir de la marge en cas de problème).

Comme dans le guide de démo, chaque étape te dit :

- **Fais** : ce que tu tapes ou cliques
- **Tu dois voir** : le résultat normal
- **Si ça ne marche pas** : quoi faire

Chaque bloc de commande indique où le taper : **[MAC]**, **[VPS1]** ou **[VPS2]**. Si tu ne sais plus comment ouvrir le Terminal, copier-coller ou savoir sur quelle machine tu es, relis la **Partie 0 du guide de démo** avant de commencer.

**Règle d'or** : ne passe jamais à l'étape suivante si le « Tu dois voir » n'est pas obtenu. Note la sortie du terminal.

---

## Étape 1 — Créer ta clé SSH sur le Mac (5 min)

La clé SSH remplace le mot de passe pour te connecter aux serveurs. C'est plus sûr.

**Fais** : regarde d'abord si tu en as déjà une.

**[MAC]**
```bash
ls ~/.ssh/id_ed25519.pub
```

- Si tu vois `/Users/ton-nom/.ssh/id_ed25519.pub` → tu as déjà une clé, passe directement à « Afficher ta clé ».
- Si tu vois `No such file or directory` → crée-la :

**[MAC]**
```bash
ssh-keygen -t ed25519 -C "soc-memoire"
```

Le terminal te pose 3 questions : appuie simplement sur **Entrée** à chaque fois (emplacement par défaut, pas de phrase de passe).

**Tu dois voir** : un dessin en caractères (« randomart ») et le message `Your public key has been saved in /Users/.../.ssh/id_ed25519.pub`.

**Afficher ta clé** (tu en auras besoin à l'étape 2) :

**[MAC]**
```bash
cat ~/.ssh/id_ed25519.pub
```

**Tu dois voir** une seule longue ligne qui commence par `ssh-ed25519 AAAA...` et finit par `soc-memoire`. Garde cette fenêtre ouverte.

⚠️ Ne partage jamais le fichier **sans** `.pub` (`id_ed25519`) : c'est ta clé privée.

---

## Étape 2 — Commander les 2 VPS chez OVHcloud (20 min)

OVH a renouvelé sa gamme de VPS depuis ton premier déploiement : les noms et les prix ne sont peut-être plus les mêmes que dans le mémoire (« VPS-2, ~32 € HT »). Ce n'est pas grave : le mémoire décrit ton premier déploiement, qui a vraiment eu lieu. Si le jury pose la question, tu dis simplement que tu as redéployé la même architecture pour la démo.

**Fais** :

1. Va sur https://www.ovhcloud.com/fr/vps/ et connecte-toi à ton compte.
2. Modèle retenu : **VPS-3 2027** (6 vCores, 12 Go RAM, 100 Go NVMe), identique à l'ancien VPS-2 du mémoire.
3. Dans le formulaire de commande :
   - **Localisation** : **Pologne (Varsovie)**. Gravelines et les autres datacenters français étaient indisponibles en décembre 2026 ; la Pologne est dans l'UE, donc le cadre RGPD est respecté. Au jury : « j'ai redéployé la même architecture dans un datacenter européen pour la démo ».
   - **Système d'exploitation** : **Ubuntu 22.04**.
   - **Clé SSH** : si le formulaire propose d'ajouter une clé SSH, colle la ligne `ssh-ed25519 AAAA...` de l'étape 1.
   - **Durée d'engagement** : choisis **sans engagement / mensuel** si c'est proposé, pour pouvoir résilier après la soutenance.
4. Valide et paie.
5. **Recommence une deuxième fois** pour le second VPS (même configuration).

**Tu dois voir** : sous quelques minutes à quelques heures, deux e-mails d'OVH « Votre VPS est prêt », chacun avec une **adresse IP**, l'utilisateur `ubuntu` et éventuellement un mot de passe.

Décide maintenant lequel est lequel, et note-le :

- **VPS1 « SOC-Core »** (Wazuh + Suricata) : `IP_VPS1` = ............................
- **VPS2 « SOC-ELK »** (Elasticsearch + Logstash + Kibana) : `IP_VPS2` = ............................

**Dans toutes les commandes, remplace `IP_VPS1` et `IP_VPS2` par ces adresses.**

---

> **Si un serveur est une instance Public Cloud** (solution de secours) : l'utilisateur est aussi `ubuntu`, la clé SSH est déjà installée et le nom est déjà donné. Saute les étapes **3.2** et **3.3** pour cette machine.
>
> **Si tu n'as qu'un seul serveur pour l'instant** : fais-en le VPS2 (soc-elk), fais les étapes 3 et 4 dessus, mais **garde l'étape 4.8 (pare-feu) pour plus tard**, quand tu connaîtras l'IP du VPS1.

## Étape 3 — Première connexion et préparation (à faire sur LES DEUX VPS) (20 min)

On commence par le VPS2, puis on refait exactement la même chose sur le VPS1.

### 3.1 — Se connecter

**[MAC]**
```bash
ssh ubuntu@IP_VPS2
```

- Question `Are you sure you want to continue connecting (yes/no)?` → tape `yes` puis Entrée.
- Si on te demande un **mot de passe** (`ubuntu@...'s password:`), c'est que la clé n'a pas été ajoutée à la commande. Tape le mot de passe reçu par e-mail (rien ne s'affiche, c'est normal). OVH peut te demander de le changer tout de suite : retape l'ancien, puis deux fois un nouveau. Ensuite, voir 3.2.

**Tu dois voir** : « Welcome to Ubuntu 22.04... » et l'invite `ubuntu@vps-xxxx:~$`.

### 3.2 — Installer ta clé (seulement si on t'a demandé un mot de passe en 3.1)

Tape `exit` pour revenir sur le Mac, puis :

**[MAC]**
```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub ubuntu@IP_VPS2
```

Tape le mot de passe une dernière fois. **Tu dois voir** : `Number of key(s) added: 1`. Reconnecte-toi avec `ssh ubuntu@IP_VPS2` : il ne doit plus demander de mot de passe.

### 3.3 — Donner un nom au serveur

Pour toujours savoir sur quelle machine tu es :

Sur le **VPS2** :

**[VPS2]**
```bash
sudo hostnamectl set-hostname soc-elk
```

(Sur le **VPS1**, ce sera `sudo hostnamectl set-hostname soc-core`.)

### 3.4 — Mettre l'heure de Paris

**[VPS2]**
```bash
sudo timedatectl set-timezone Europe/Paris
```

**Tu dois voir** : rien (pas de message = c'est bon). Vérifie avec `date` : l'heure affichée doit être celle de ta montre.

### 3.5 — Mettre à jour le système

**[VPS2]**
```bash
sudo apt update && sudo NEEDRESTART_MODE=a apt -y upgrade
```

Ça peut prendre 2 à 5 minutes. Si un **écran violet** apparaît avec une question (« Which services should be restarted? » ou « Pending kernel upgrade »), appuie sur **Entrée** (ou **Tab** puis **Entrée** sur `<Ok>`).

**Tu dois voir** : l'invite revient sans ligne commençant par `E:` (erreur).

### 3.6 — Redémarrer pour appliquer

**[VPS2]**
```bash
sudo reboot
```

La connexion se coupe, c'est normal. Attends **1 minute**, puis reconnecte-toi :

**[MAC]**
```bash
ssh ubuntu@IP_VPS2
```

**Tu dois voir** l'invite **`ubuntu@soc-elk:~$`**. Le nom a changé : tu sais maintenant que tu es sur le VPS2.

### 3.7 — Refaire 3.1 à 3.6 sur le VPS1

Même chose avec `IP_VPS1`, et le nom `soc-core` à l'étape 3.3. À la fin, l'invite doit être **`ubuntu@soc-core:~$`**.

À partir de maintenant : **`soc-elk` = VPS2**, **`soc-core` = VPS1**.

---

## Étape 4 — Installer Elasticsearch, Logstash et Kibana sur le VPS2 (40 min)

Connecte-toi au VPS2 (`ssh ubuntu@IP_VPS2`, invite `ubuntu@soc-elk`).

### 4.1 — Ajouter le dépôt officiel Elastic (version 8.x)

Une commande à la fois :

**[VPS2]**
```bash
sudo apt install -y apt-transport-https gnupg curl
```

**[VPS2]**
```bash
curl -fsSL https://artifacts.elastic.co/GPG-KEY-elasticsearch | sudo gpg --dearmor -o /usr/share/keyrings/elasticsearch-keyring.gpg
```

**[VPS2]**
```bash
echo "deb [signed-by=/usr/share/keyrings/elasticsearch-keyring.gpg] https://artifacts.elastic.co/packages/8.x/apt stable main" | sudo tee /etc/apt/sources.list.d/elastic-8.x.list
```

**[VPS2]**
```bash
sudo apt update
```

**Tu dois voir** : une ligne contenant `artifacts.elastic.co/packages/8.x/apt stable InRelease` et aucune ligne commençant par `E:` ou `W: GPG error`.

### 4.2 — Installer Elasticsearch

**[VPS2]**
```bash
sudo apt install -y elasticsearch
```

**Tu dois voir**, à la fin, un grand encadré « Security autoconfiguration information » avec un mot de passe pour l'utilisateur `elastic`. **Tu n'en auras pas besoin** : on désactive la sécurité juste après, comme dans le mémoire (c'est le fameux piège xpack).

### 4.3 — Réécrire la configuration d'Elasticsearch (le piège xpack)

On remplace **tout** le fichier de configuration. **Copie tout le bloc d'un coup**, de `sudo tee` jusqu'à `EOF` inclus :

**[VPS2]**
```bash
sudo tee /etc/elasticsearch/elasticsearch.yml > /dev/null <<'EOF'
cluster.name: soc-elk
node.name: soc-elk-1
path.data: /var/lib/elasticsearch
path.logs: /var/log/elasticsearch
network.host: 127.0.0.1
http.port: 9200
discovery.type: single-node
xpack.security.enabled: false
xpack.security.enrollment.enabled: false
xpack.security.http.ssl.enabled: false
xpack.security.transport.ssl.enabled: false
EOF
```

Puis limite la mémoire d'Elasticsearch à 4 Go (le VPS a 12 Go), pour laisser de la place à Logstash et Kibana :

**[VPS2]**
```bash
printf -- "-Xms4g\n-Xmx4g\n" | sudo tee /etc/elasticsearch/jvm.options.d/heap.options
```

**Tu dois voir** : `-Xms4g` et `-Xmx4g` s'affichent.

### 4.4 — Démarrer Elasticsearch

**[VPS2]**
```bash
sudo systemctl daemon-reload
```

**[VPS2]**
```bash
sudo systemctl enable --now elasticsearch
```

(Cette commande peut mettre 1 minute sans rien afficher. `enable` veut dire qu'il redémarrera tout seul si le serveur redémarre.)

Attends 30 secondes, puis :

**[VPS2]**
```bash
curl -s http://localhost:9200
```

**Tu dois voir** un bloc de texte avec `"cluster_name" : "soc-elk"`, `"number" : "8.19.x"` et `"tagline" : "You Know, for Search"`.

**Note la version exacte** affichée (par exemple 8.19.26) : c'est celle que tu pourras citer.

**Si ça ne marche pas** :

- Rien ne s'affiche → attends 1 minute et recommence.
- `Connection refused` après 2 minutes → `sudo journalctl -u elasticsearch -n 40 --no-pager` et note la sortie.

### 4.5 — Installer et configurer Kibana

**[VPS2]**
```bash
sudo apt install -y kibana
```

**[VPS2]**
```bash
sudo tee /etc/kibana/kibana.yml > /dev/null <<'EOF'
server.port: 5601
server.host: "localhost"
elasticsearch.hosts: ["http://localhost:9200"]
EOF
```

**[VPS2]**
```bash
sudo systemctl enable --now kibana
```

Kibana écoute seulement en local (`localhost`) : tu y accéderas par un tunnel SSH, il n'est donc pas exposé sur Internet.

### 4.6 — Installer et configurer Logstash

**[VPS2]**
```bash
sudo apt install -y logstash
```

On crée le « pipeline » : il reçoit les alertes de Filebeat sur le port 5044 et les range dans Elasticsearch, dans des index nommés `wazuh-alerts-AAAA.MM.JJ`. Bloc entier :

**[VPS2]**
```bash
sudo tee /etc/logstash/conf.d/wazuh.conf > /dev/null <<'EOF'
input {
  beats {
    port => 5044
  }
}

output {
  elasticsearch {
    hosts => ["http://localhost:9200"]
    index => "wazuh-alerts-%{+YYYY.MM.dd}"
    data_stream => false
  }
}
EOF
```

Teste la configuration (ça prend environ 1 minute) :

**[VPS2]**
```bash
sudo -u logstash /usr/share/logstash/bin/logstash --path.settings /etc/logstash -t
```

**Tu dois voir**, vers la fin : `Configuration OK`. (Il y a beaucoup de texte avant, et quelques `WARN`, c'est normal.)

**[VPS2]**
```bash
sudo systemctl enable --now logstash
```

### 4.7 — Vérifier les 3 services

Attends **2 minutes** (Logstash est lent), puis :

**[VPS2]**
```bash
sudo systemctl is-active elasticsearch logstash kibana
```

**Tu dois voir** 3 fois `active`.

**[VPS2]**
```bash
sudo ss -tlnp | grep -E ":9200|:5044|:5601"
```

**Tu dois voir 3 lignes** : `:9200` (Elasticsearch), `:5044` (Logstash), `:5601` (Kibana).

**Si ça ne marche pas** : il manque `:5044` → attends encore 1 minute. Toujours rien → `sudo journalctl -u logstash -n 40 --no-pager` et note la sortie.

### 4.8 — Activer le pare-feu du VPS2

On autorise seulement SSH (pour toi) et le port 5044 **uniquement depuis le VPS1**.

⚠️ Tape ces commandes **dans l'ordre exact** : si tu actives le pare-feu avant d'autoriser SSH, tu te bloques dehors.

**[VPS2]**
```bash
sudo ufw allow OpenSSH
```

**[VPS2]**
```bash
sudo ufw allow from IP_VPS1 to any port 5044 proto tcp
```

**[VPS2]**
```bash
sudo ufw --force enable
```

**[VPS2]**
```bash
sudo ufw status
```

**Tu dois voir** :
```
Status: active
To                         Action      From
--                         ------      ----
OpenSSH                    ALLOW       Anywhere
5044/tcp                   ALLOW       IP_VPS1
OpenSSH (v6)               ALLOW       Anywhere (v6)
```

**Test de sécurité** : ouvre un **nouvel onglet** (Cmd + T) et vérifie que tu peux toujours te connecter : `ssh ubuntu@IP_VPS2`. Si oui, ferme cet onglet. Si non, **ne ferme surtout pas l'ancienne session** et écris-moi.

Tu peux quitter le VPS2 : `exit`.

---

## Étape 5 — Installer Wazuh sur le VPS1 (30 min)

Connecte-toi au VPS1 (`ssh ubuntu@IP_VPS1`, invite `ubuntu@soc-core`).

### 5.1 — Lancer l'installation tout-en-un de Wazuh 4.7

**[VPS1]**
```bash
curl -sO https://packages.wazuh.com/4.7/wazuh-install.sh && sudo bash ./wazuh-install.sh -a
```

L'installation dure **10 à 20 minutes**. Ne ferme pas le terminal. Des lignes `INFO:` défilent.

**Tu dois voir**, à la fin :
```
INFO: --- Summary ---
INFO: You can access the web interface https://<IP>:443
    User: admin
    Password: xxxxxxxxxxxxxxxx
INFO: Installation finished.
```

**Recopie le mot de passe `admin` sur papier.** (Si tu le perds, voir l'étape 10 du guide de démo.)

**Si ça ne marche pas** :

- Une ligne `ERROR:` apparaît → copie les 20 dernières lignes et envoie-les-moi. Ne relance pas sans m'en parler (une deuxième installation par-dessus la première pose des problèmes).

### 5.2 — Vérifier Wazuh

**[VPS1]**
```bash
sudo systemctl is-active wazuh-manager wazuh-indexer wazuh-dashboard filebeat
```

**Tu dois voir** 4 fois `active`.

Ouvre ensuite `https://IP_VPS1` dans ton navigateur (accepte l'avertissement de certificat), connecte-toi avec `admin` et le mot de passe noté. **Tu dois voir** le tableau de bord Wazuh.

---

## Étape 6 — Installer Suricata 8 sur le VPS1 (20 min)

On utilise le dépôt officiel de Suricata (OISF), ce qui évite les erreurs dpkg rencontrées lors du premier déploiement.

### 6.1 — Installation

**[VPS1]**
```bash
sudo add-apt-repository -y ppa:oisf/suricata-stable
```

**[VPS1]**
```bash
sudo apt update && sudo apt install -y suricata jq
```

**[VPS1]**
```bash
suricata -V
```

**Tu dois voir** : `This is Suricata version 8.0.x RELEASE`. Note la version.

**Si l'installation affiche des erreurs dpkg** (c'est le piège du mémoire), tape :

**[VPS1]**
```bash
sudo dpkg --configure -a && sudo apt --fix-broken install -y && sudo apt install -y suricata
```

### 6.2 — Trouver le nom de la carte réseau

**[VPS1]**
```bash
ip -br link | grep -v "^lo"
```

**Tu dois voir** une ligne comme `ens3   UP   fa:16:3e:...`. Le premier mot (souvent **`ens3`**) est le nom de ta carte réseau. **Note-le** : dans la suite, remplace `CARTE` par ce nom.

### 6.3 — Configurer Suricata

Ces commandes modifient `/etc/suricata/suricata.yaml`. D'abord une sauvegarde :

**[VPS1]**
```bash
sudo cp /etc/suricata/suricata.yaml /etc/suricata/suricata.yaml.orig
```

Indiquer la carte réseau à surveiller :

**[VPS1]**
```bash
sudo sed -i 's/interface: eth0/interface: CARTE/' /etc/suricata/suricata.yaml
```

Indiquer le réseau à protéger (l'IP du VPS1) :

**[VPS1]**
```bash
sudo sed -i 's|HOME_NET: "\[192.168.0.0/16,10.0.0.0/8,172.16.0.0/12\]"|HOME_NET: "[IP_VPS1/32]"|' /etc/suricata/suricata.yaml
```

Vérifie :

**[VPS1]**
```bash
sudo grep -n -E "^\s+HOME_NET:|- interface:" /etc/suricata/suricata.yaml | head -5
```

**Tu dois voir** une ligne `HOME_NET: "[IP_VPS1/32]"` (avec ta vraie IP) et une ligne `- interface: CARTE` (avec ton vrai nom de carte, par exemple `ens3`).

**Si ça ne marche pas** (les lignes n'ont pas changé) : note la sortie.

Si le fichier `/etc/default/suricata` existe, mets aussi la carte dedans (sans risque s'il n'existe pas) :

**[VPS1]**
```bash
[ -f /etc/default/suricata ] && sudo sed -i 's/^IFACE=.*/IFACE=CARTE/' /etc/default/suricata; echo ok
```

### 6.4 — Télécharger les règles Emerging Threats

**[VPS1]**
```bash
sudo suricata-update
```

**Tu dois voir**, à la fin : `Writing rules to /var/lib/suricata/rules/suricata.rules: total: 4xxxx; enabled: 4xxxx...` puis `Done.`

### 6.5 — Tester puis démarrer Suricata

**[VPS1]**
```bash
sudo suricata -T -c /etc/suricata/suricata.yaml -v
```

**Tu dois voir**, à la fin : `Configuration provided was successfully loaded. Exiting.`

**[VPS1]**
```bash
sudo systemctl enable suricata && sudo systemctl restart suricata
```

**[VPS1]**
```bash
sudo systemctl is-active suricata
```

**Tu dois voir** `active`.

### 6.6 — Vérifier que Suricata détecte

On déclenche une règle de test inoffensive (le site testmynids.org renvoie une réponse que Suricata reconnaît comme suspecte) :

**[VPS1]**
```bash
curl -s http://testmynids.org/uid/index.html
```

Puis, après 5 secondes :

**[VPS1]**
```bash
sudo jq -r 'select(.event_type=="alert") | .alert.signature' /var/log/suricata/eve.json | tail -n 3
```

**Tu dois voir** une ligne du type `GPL ATTACK_RESPONSE id check returned root`.

**Si rien ne s'affiche** : attends 30 secondes et relance la commande `jq`. Toujours rien → note la sortie de `sudo tail -n 20 /var/log/suricata/suricata.log`.

---

## Étape 7 — Configurer Wazuh : Suricata, FIM et envoi vers le VPS2 (30 min)

Toujours sur le **VPS1**. Commence par une sauvegarde de la configuration Wazuh :

**[VPS1]**
```bash
sudo cp /var/ossec/etc/ossec.conf /var/ossec/etc/ossec.conf.orig
```

### 7.1 — Faire lire les alertes Suricata par Wazuh

**[VPS1]**
```bash
sudo tee -a /var/ossec/etc/ossec.conf > /dev/null <<'EOF'

<ossec_config>
  <localfile>
    <log_format>json</log_format>
    <location>/var/log/suricata/eve.json</location>
  </localfile>
</ossec_config>
EOF
```

### 7.2 — Créer le dossier de données « patients » pour le scénario d'exfiltration

On recrée les 47 fichiers CSV d'environ 2 Mo (95 Mo au total), comme dans le mémoire. Bloc entier :

**[VPS1]**
```bash
sudo mkdir -p /opt/techbio/donnees_patients
for i in $(seq 1 47); do head -c 1500000 /dev/urandom | base64 -w 0 | sudo tee /opt/techbio/donnees_patients/patients_$i.csv > /dev/null; done
sudo ls /opt/techbio/donnees_patients | grep -c "\.csv$"
du -sh /opt/techbio/donnees_patients
```

**Tu dois voir** `47`, puis une taille d'environ `95M`.

### 7.3 — Faire surveiller ce dossier par le FIM (syscheck)

Ajouter le dossier à la surveillance :

**[VPS1]**
```bash
sudo sed -i 's|<directories>/etc,/usr/bin,/usr/sbin</directories>|&\n    <directories check_all="yes">/opt/techbio/donnees_patients</directories>|' /var/ossec/etc/ossec.conf
```

Régler la fréquence des scans FIM sur 5 minutes (au lieu de 12 heures par défaut) :

**[VPS1]**
```bash
sudo sed -i 's|<frequency>43200</frequency>|<frequency>300</frequency>|' /var/ossec/etc/ossec.conf
```

Vérifie :

**[VPS1]**
```bash
sudo grep -n -E "donnees_patients|<frequency>" /var/ossec/etc/ossec.conf
```

**Tu dois voir** 2 lignes : une avec `<directories check_all="yes">/opt/techbio/donnees_patients</directories>` et une avec `<frequency>300</frequency>`.

**Si une des deux lignes manque** : note la sortie de `sudo grep -n -A6 "<syscheck>" /var/ossec/etc/ossec.conf`.

**À savoir pour le jury** : le FIM de Wazuh fonctionne ici par **scans périodiques** (toutes les 5 minutes). Le délai de détection dépend donc du moment où le scan passe : c'est ce qui explique un MTTD de plusieurs minutes, comme les 436,6 s mesurées dans le mémoire. Un mode « temps réel » existe aussi (option `realtime="yes"`), mais ce n'est pas celui qui a été mesuré.

### 7.4 — Redémarrer Wazuh et vérifier

**[VPS1]**
```bash
sudo systemctl restart wazuh-manager
```

**[VPS1]**
```bash
sudo /var/ossec/bin/wazuh-control status | grep -E "analysisd|syscheckd|logcollector"
```

**Tu dois voir** 3 lignes finissant par `is running...`.

**Si `wazuh-analysisd` ou un autre est `not running`** : c'est souvent une faute dans `ossec.conf`. Tape `sudo tail -n 20 /var/ossec/logs/ossec.log` et note la sortie. En dernier recours, on peut revenir à la sauvegarde avec `sudo cp /var/ossec/etc/ossec.conf.orig /var/ossec/etc/ossec.conf`.

### 7.5 — Envoyer les alertes vers le VPS2 (le piège Filebeat)

Comme dans le mémoire, le script Wazuh a configuré Filebeat pour envoyer les alertes vers l'indexer Wazuh local. On remplace sa configuration pour qu'il les envoie au Logstash du VPS2.

Sauvegarde :

**[VPS1]**
```bash
sudo cp /etc/filebeat/filebeat.yml /etc/filebeat/filebeat.yml.orig
```

Nouvelle configuration (bloc entier, **remplace `IP_VPS2`** avant d'appuyer sur Entrée) :

**[VPS1]**
```bash
sudo tee /etc/filebeat/filebeat.yml > /dev/null <<'EOF'
filebeat.inputs:
  - type: log
    enabled: true
    paths:
      - /var/ossec/logs/alerts/alerts.json
    json.keys_under_root: true
    json.overwrite_keys: true
    json.add_error_key: true

setup.template.enabled: false
setup.ilm.enabled: false

output.logstash:
  hosts: ["IP_VPS2:5044"]

logging.level: info
EOF
```

Teste :

**[VPS1]**
```bash
sudo filebeat test config && sudo filebeat test output
```

**Tu dois voir** : `Config OK`, puis un bloc commençant par `logstash: IP_VPS2:5044...` et finissant par `talk to server... OK`.

**Si ça ne marche pas** :

- `dial up... ERROR` ou `i/o timeout` → le pare-feu du VPS2 bloque. Vérifie que l'IP mise à l'étape 4.8 est bien celle du VPS1.
- `Config` en erreur → tu as probablement oublié de remplacer `IP_VPS2`, ou le bloc a été mal collé. Recolle-le.

Redémarre Filebeat :

**[VPS1]**
```bash
sudo systemctl restart filebeat && sudo systemctl is-active filebeat
```

**Tu dois voir** `active`.

**Conséquence à connaître** : à partir de maintenant, les **nouvelles alertes** s'affichent dans **Kibana** (VPS2) et dans le fichier d'alertes du VPS1, mais plus dans le tableau de bord Wazuh (qui ne reçoit plus rien de Filebeat). C'est exactement l'architecture du mémoire : Wazuh détecte, la pile Elastic stocke et affiche. Pendant la démo, on montre donc les alertes **dans le terminal puis dans Kibana**.

### 7.6 — Pare-feu du VPS1

⚠️ Même règle qu'au VPS2 : **SSH d'abord**.

**[VPS1]**
```bash
sudo ufw allow OpenSSH
```

**[VPS1]**
```bash
sudo ufw allow 443/tcp
```

**[VPS1]**
```bash
sudo ufw --force enable && sudo ufw status
```

**Tu dois voir** `Status: active` avec `OpenSSH` et `443/tcp` en `ALLOW`.

Teste dans un **nouvel onglet** que `ssh ubuntu@IP_VPS1` marche toujours, puis ferme cet onglet.

---

## Étape 8 — Vérifier la chaîne complète dans Kibana (15 min)

### 8.1 — Ouvrir Kibana

Dans un **nouvel onglet** du Terminal :

**[MAC]**
```bash
ssh -L 5601:localhost:5601 ubuntu@IP_VPS2
```

Laisse cet onglet ouvert, puis dans le navigateur : `http://localhost:5601`.

**Tu dois voir** l'accueil de Kibana. S'il propose « Add integrations » ou « Explore on my own », clique sur **Explore on my own**.

### 8.2 — Vérifier que les alertes arrivent dans Elasticsearch

Dans l'onglet du tunnel (tu es sur `soc-elk`) :

**[VPS2]**
```bash
curl -s "http://localhost:9200/_cat/indices/wazuh-alerts-*?v"
```

**Tu dois voir** au moins une ligne avec `wazuh-alerts-2026.xx.xx` (ou 2027) et un nombre dans la colonne `docs.count`.

**Si rien ne s'affiche** : attends 5 minutes (le temps que des robots d'Internet déclenchent des alertes SSH sur ton VPS1) et recommence. Toujours rien → refais `sudo filebeat test output` sur le VPS1 et note la sortie.

### 8.3 — Créer la vue de données dans Kibana

1. Menu ☰ en haut à gauche → **Stack Management** (tout en bas) → **Data Views**.
2. Clique sur **Create data view**.
3. **Name** : `Alertes Wazuh`. **Index pattern** : `wazuh-alerts-*`. **Timestamp field** : `@timestamp`.
4. Clique sur **Save data view to Kibana**.

### 8.4 — Voir les alertes

1. Menu ☰ → **Discover**.
2. En haut à gauche, choisis **Alertes Wazuh**.
3. Période en haut à droite : **Last 1 hour**.

**Tu dois voir** des alertes. Dans la barre de recherche, tape `rule.groups : suricata` puis Entrée : l'alerte Suricata de l'étape 6.6 doit apparaître (si elle date de moins d'une heure ; sinon refais le `curl` de l'étape 6.6 et attends 1 minute).

Bravo : la chaîne **Suricata → Wazuh → Filebeat → Logstash → Elasticsearch → Kibana** fonctionne.

---

## Étape 9 — Préparer les scénarios de la démo (20 min)

Tout se passe sur le **VPS1**.

### 9.1 — Installer Hydra et bc

**[VPS1]**
```bash
sudo apt install -y hydra bc
```

**[VPS1]**
```bash
hydra -h | head -n 1
```

**Tu dois voir** `Hydra v9.2 ...` (la version du mémoire).

### 9.2 — Créer le compte victime `testattack`

**[VPS1]**
```bash
sudo useradd -m -s /bin/bash testattack
```

**[VPS1]**
```bash
sudo passwd testattack
```

Choisis un mot de passe compliqué, **absent de la wordlist**. Tape-le deux fois (rien ne s'affiche).

### 9.3 — Autoriser les mots de passe SSH, mais seulement en local

OVH désactive souvent la connexion SSH par mot de passe, et c'est bien pour la sécurité. Hydra en a pourtant besoin pour simuler l'attaque. On l'autorise donc **uniquement pour les connexions venant du serveur lui-même** (localhost) : depuis Internet, cela reste interdit.

**[VPS1]**
```bash
printf "\nMatch Address 127.0.0.1,::1\n    PasswordAuthentication yes\n    KbdInteractiveAuthentication yes\n" | sudo tee -a /etc/ssh/sshd_config
```

Vérifie qu'il n'y a pas d'erreur **avant** de redémarrer SSH :

**[VPS1]**
```bash
sudo sshd -t && echo "CONFIG SSH OK"
```

**Tu dois voir** `CONFIG SSH OK`. **Si tu vois autre chose, n'exécute pas la commande suivante** et note la sortie.

**[VPS1]**
```bash
sudo systemctl restart ssh
```

Vérifie le résultat :

**[VPS1]**
```bash
sudo sshd -T -C addr=127.0.0.1,user=testattack,host=localhost | grep -i "^passwordauthentication"
```

**Tu dois voir** `passwordauthentication yes`.

Puis, **dans un nouvel onglet**, vérifie que tu peux toujours te connecter depuis ton Mac (`ssh ubuntu@IP_VPS1`). Ferme ensuite cet onglet.

### 9.4 — Créer la wordlist

**[VPS1]**
```bash
printf "%s\n" 123456 password admin letmein qwerty azerty soleil bonjour techbio welcome 12345678 motdepasse iloveyou princess football monkey dragon sunshine master 111111 abc123 passw0rd paris2026 lyon2026 biotech root toor changeme secret test > /tmp/wordlist.txt && wc -l /tmp/wordlist.txt
```

**Tu dois voir** `30 /tmp/wordlist.txt`. (Rappel : `/tmp` est vidé à chaque redémarrage ; il faudra refaire cette commande si le VPS1 redémarre.)

### 9.5 — Créer le script de mesure `mesure_mttd.sh`

Bloc entier, de `cat` jusqu'à `EOF` inclus :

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
chmod +x ~/mesure_mttd.sh && ls -l ~/mesure_mttd.sh
```

**Tu dois voir** une ligne commençant par `-rwxr-xr-x` qui finit par `mesure_mttd.sh`.

### 9.6 — Test rapide du scénario 1

Onglet 1 **[VPS1]** :
```bash
sudo ~/mesure_mttd.sh 5763
```

Onglet 2 **[VPS1]** (nouvel onglet, `ssh ubuntu@IP_VPS1`) :
```bash
hydra -l testattack -P /tmp/wordlist.txt ssh://localhost -t 4 -V
```

**Tu dois voir** dans l'onglet 1, après quelques dizaines de secondes : `>>> ALERTE DÉTECTÉE : Rule: 5763 (level 10)...` et un MTTD.

**Si Hydra affiche `does not support password authentication`** : l'étape 9.3 n'a pas pris effet, note la sortie.

**Si l'alerte n'arrive pas après 2 minutes** : Ctrl + C dans l'onglet 1, puis `sudo grep "Rule: 57" /var/ossec/logs/alerts/alerts.log | tail -n 5` et note la sortie.

Le scénario 4 (FIM) sera testé pendant la répétition générale.

---

## Étape 10 — Passer au guide de démo

L'installation est terminée. Ouvre `guide-demo-ovh.md` :

- Les **étapes 1 à 12** (redémarrage et vérifications) te serviront si tu éteins les VPS d'ici là. Si tu les laisses allumés, tu peux les sauter.
- Les **étapes 13 et 14** (préparation des scénarios) sont **déjà faites** par ce guide. Le dossier FIM est `/opt/techbio/donnees_patients` : c'est lui qu'il faut mettre à la place de `DOSSIER_FIM`.
- Fais la **répétition générale (étape 15)** et le **plan B (étape 16)**.

Conseil : **laisse les VPS allumés** jusqu'à la soutenance (la facture est mensuelle de toute façon).

---

## Étape 11 — Après la soutenance

1. Supprime le compte de test : `sudo userdel -r testattack` **[VPS1]**.
2. Dans le manager OVH, pour chaque VPS : ouvre le VPS → onglet **Accueil** → encadré **Abonnement** → `...` → **Résilier** (ou « Gérer la résiliation »). Choisis la résiliation à la fin de la période en cours. Vérifie bien que tu ne résilies pas autre chose.

---

## Dépannage rapide

| Symptôme | Solution |
|---|---|
| `Permission denied (publickey)` | `ssh -i ~/.ssh/id_ed25519 ubuntu@IP` ; sinon refais l'étape 3.2 avec le mot de passe reçu par e-mail. |
| Écran violet pendant `apt` | Appuie sur Entrée (ou Tab puis Entrée sur `<Ok>`). |
| `E: Could not get lock /var/lib/dpkg/lock` | Une mise à jour automatique tourne. Attends 5 minutes et recommence. |
| Elasticsearch : erreur TLS / https | La configuration de l'étape 4.3 n'est pas en place. Recolle le bloc puis `sudo systemctl restart elasticsearch`. |
| Logstash : pas de port 5044 | Attends 2 minutes, puis `sudo journalctl -u logstash -n 40 --no-pager`. |
| `filebeat test output` : timeout | Le pare-feu du VPS2 n'autorise pas l'IP du VPS1 (étape 4.8). |
| Wazuh : un démon `not running` | `sudo tail -n 20 /var/ossec/logs/ossec.log` ; revenir à `ossec.conf.orig` si besoin. |
| Kibana « server is not ready yet » | Attends 1 à 2 minutes et recharge. |
| Plus d'accès SSH après le pare-feu | Ne ferme pas une session encore ouverte (tape `sudo ufw disable` dedans). Si tout est fermé, écris-moi : on passera par le mode Rescue d'OVH. |

Pour toute autre erreur : copie les dernières lignes affichées et envoie-les-moi, avec le numéro de l'étape.
