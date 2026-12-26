# Mode d'emploi — `demo-soc.sh` (démo attaque + détection)

Script : `demo/demo-soc.sh`. Il lance **4 scénarios**, chacun en deux temps :
une **attaque**, puis la **détection** correspondante dans le SOC (alerte + délai), avec
une pause pour commenter devant le jury.

> **Important** : tout le script se lance **sur le VPS1 « soc-core »** (celui qui porte
> Wazuh et Suricata). C'est lui qui pilote tout. Le seul scénario qui agit sur le VPS2
> (le scan réseau) est déclenché automatiquement par le script via SSH — tu n'as rien à
> taper sur le VPS2 pendant la démo.

---

## A. À préparer une seule fois (à la répétition, la veille)

### 1. Copier le script sur le VPS1

Depuis ton **Mac**, dans un Terminal :

```bash
scp demo-soc.sh ubuntu@203.0.113.10:~/
```

(ou copie-colle le contenu du fichier dans un `nano ~/demo-soc.sh` sur le VPS1).

### 2. Le rendre exécutable — sur le **VPS1**

```bash
ssh ubuntu@203.0.113.10
chmod +x ~/demo-soc.sh
```

### 3. Autoriser le scan réseau depuis le **VPS2** (pour le scénario 1)

Le scan nmap part du VPS2 et a besoin des droits root sans mot de passe. À faire **une fois sur le VPS2** :

```bash
ssh ubuntu@203.0.113.20
echo "ubuntu ALL=(root) NOPASSWD: /usr/bin/nmap" | sudo tee /etc/sudoers.d/demo-nmap
sudo chmod 440 /etc/sudoers.d/demo-nmap
exit
```

(À retirer après la soutenance : `sudo rm /etc/sudoers.d/demo-nmap`.)

### 4. Vérifier que les préparations des scénarios 3 et 4 sont faites

- **Scénario 3 (brute force)** : compte `testattack` + `/tmp/wordlist.txt` + `hydra` → étape 13 du `guide-demo-ovh.md`.
- **Scénario 4 (FIM)** : les 47 fichiers CSV dans `/opt/techbio/donnees_patients` → étape 14 / 7.2 des guides.

Si l'un manque, le script te le dit calmement et saute le scénario concerné.

---

## B. Le jour J — lancer la démo

Sur le **VPS1** :

```bash
ssh ubuntu@203.0.113.10
sudo bash ~/demo-soc.sh
```

Le script affiche un **menu** : tu choisis les attaques à lancer.

- `1`, `2`, `3` ou `4` pour un seul scénario
- plusieurs à la fois, ex. `1 2` ou `124`
- `T` pour tous

Tu peux aussi choisir directement sans passer par le menu :

```bash
sudo bash ~/demo-soc.sh 1 2     # lance seulement les scénarios 1 et 2
sudo bash ~/demo-soc.sh T       # lance tout
```

Ensuite, à chaque étape : tu appuies sur **Entrée** pour lancer l'attaque, tu commentes,
et tu regardes l'alerte apparaître avec son délai de détection.

### En parallèle : Kibana à l'écran

Garde **Kibana** ouvert sur ton navigateur (tunnel SSH, étape 11 du guide de démo :
`ssh -L 5601:localhost:5601 ubuntu@203.0.113.20`, puis `http://localhost:5601`,
vue « Alertes Wazuh », période « Last 15 minutes »). Après chaque détection dans le
terminal, montre la même alerte dans Kibana : c'est la preuve que toute la chaîne
Wazuh → Filebeat → Logstash → Elasticsearch → Kibana fonctionne.

**Isoler ton attaque du bruit Internet** — il y a en permanence des alertes de robots.
Dans la barre de recherche (KQL) de Kibana, tape le filtre du scénario puis Refresh :

- Scénario 1 (scan) → `data.src_ip : "203.0.113.20"`
- Scénario 2 (compte) → `rule.id : 5902`
- Scénario 3 (brute force) → `rule.id : 5763`
- Scénario 4 (exfiltration) → `rule.id : 550`

Clique sur la ligne d'alerte pour la déplier (règle, niveau, technique MITRE).

### Déroulé pas à pas devant le jury (le même geste pour chaque scénario)

1. Lis à voix haute ce que le script annonce (lignes `Attaque :` et `Défense :`), puis **Entrée** pour lancer l'attaque.
2. Montre le terminal : la ligne verte `✔ ALERTE DÉTECTÉE` apparaît avec le délai. Dis-le au jury.
3. Bascule sur Kibana, applique le filtre du scénario (ci-dessus), Refresh, et montre la même alerte dépliée. « La même alerte est remontée au tableau de bord, exploitable par un analyste. »
4. **Entrée** pour passer au scénario suivant.

À la fin : « Le SOC couvre toute la chaîne d'une intrusion — reconnaissance, accès, persistance, exfiltration — et détecte aussi en continu de vraies menaces venues d'Internet. »

---

## C. Les 4 scénarios (ce qui se passe et quoi dire)

| # | Attaque | Lancée sur / depuis | Détection | Règle | Délai |
|---|---------|---------------------|-----------|-------|-------|
| 1 | Scan réseau (nmap -sS complet) | VPS2 → VPS1 (auto via SSH) | Suricata | alertes **ET SCAN** (MSSQL, MySQL, VNC...) depuis l'IP du VPS2 | quelques s |
| 2 | Création de compte (`useradd`) | VPS1 | Wazuh (auth.log) | **5902** | ~4 s |
| 3 | Brute force SSH (Hydra) — *optionnel* | VPS1 (localhost) | Wazuh (corrélation) | **5763** niv. 10 | ~1 min |
| 4 | Exfiltration (lecture + altération des CSV) — *optionnel* | VPS1 | Wazuh FIM (syscheck) | **550** | jusqu'à ~5 min |

**Phrase pour le scénario 4** : « Le module FIM de Wazuh ne détecte pas une simple
lecture, uniquement une modification. J'ajoute donc une altération des fichiers pour
simuler l'exfiltration. La détection tombe au scan suivant — toutes les 300 secondes —
ce qui explique le délai de plusieurs minutes mesuré dans le mémoire (276,8 s). »

---

## D. Options utiles

- **Enchaîner sans pauses** (pour un test rapide) : `sudo AUTO=1 ./demo-soc.sh`
  (en mode AUTO, les scénarios 3 et 4 se lancent aussi — attention à la durée).
- **Changer une adresse ou un chemin** sans toucher au script :
  `sudo IP_VPS2=1.2.3.4 ./demo-soc.sh`
- Si une alerte ne vient pas, le script l'affiche en rouge et te renvoie au **plan B**
  (captures ou vidéo de secours). Il ne bloque jamais : enchaîne alors sur les résultats du mémoire.

---

## E. Conseil de déroulé pour 10 min devant le jury

1. Scénarios **1 et 2** en direct (rapides, spectaculaires, fiables).
2. Scénario **3** si tu as le temps (~1 min de pause à meubler en expliquant Hydra).
3. Scénario **4** : plutôt le **lancer en début de démo** et montrer l'alerte à la fin,
   ou l'expliquer avec la slide du mémoire si les 5 min sont trop longues en direct.
