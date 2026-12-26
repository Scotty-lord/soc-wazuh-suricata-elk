# Déploiement SOC réel (OVHcloud)

## 1. Infrastructure

| Élément | Détail |
|---|---|
| Fournisseur | OVHcloud, datacenter Gravelines (GRA) — conformité RGPD |
| VPS1 "SOC-Core" | VPS-2 : 6 vCores, 12 GB RAM, 100 GB SSD NVMe, Ubuntu 22.04 LTS — héberge Wazuh Manager + Suricata |
| VPS2 "SOC-ELK" | VPS-2 : 6 vCores, 12 GB RAM, 100 GB SSD NVMe, Ubuntu 22.04 LTS — héberge Elasticsearch + Logstash + Kibana |
| Coût | ~32 €HT/mois pour les deux VPS |
| Lien | VPS1 → VPS2 via Filebeat, port 5044/TCP (Logstash) |

Composant abandonné : **TheHive + Cassandra** — cohabitation avec Elasticsearch impossible sur une VPS à 7,6 GB RAM (OOM-killer récurrent). Décision documentée dans le rapport plutôt que dissimulée.

## 2. Étapes de déploiement (ordre réel, avec pièges rencontrés)

1. **Provisionnement des 2 VPS OVHcloud**, accès SSH par clé publique ed25519.
2. **Installation Wazuh** (`wazuh-install.sh -a` sur VPS1) → Manager + Indexer + Dashboard en une commande.
   - ⚠️ Piège : ce script écrase `/etc/filebeat/filebeat.yml` avec une config pointant vers l'Indexer Wazuh local (127.0.0.1:9200 HTTPS), même si on veut envoyer vers un ELK distant. **Fix** : réécrire entièrement `filebeat.yml` avec `output.logstash: hosts: ["<IP_VPS2>:5044"]`.
3. **Installation Suricata + suricata-update** sur VPS1.
   - ⚠️ Piège : erreurs dpkg en cascade. **Fix** : `dpkg --configure -a` puis `apt --fix-broken install -y`, réinstaller `suricata` seul, puis `suricata-update` via `pip3`.
4. **Installation Elasticsearch 8.19 + Logstash + Kibana** sur VPS2.
   - ⚠️ Piège majeur : Elasticsearch 8.x active automatiquement `xpack.security` et génère ses propres certificats TLS **à l'installation**, quelle que soit la config `elasticsearch.yml` fournie en amont. Symptôme : `received plaintext http traffic on an https channel`. **Fix** : réécrire `elasticsearch.yml` après l'installation avec explicitement `xpack.security.enabled: false`, `xpack.security.enrollment.enabled: false`, `xpack.security.http.ssl.enabled: false`, `xpack.security.transport.ssl.enabled: false`, puis redémarrer le service.
5. **Tentative TheHive + Cassandra** sur VPS2 — abandonnée (voir ci-dessus) après plusieurs correctifs (secret Play manquant, DNS du repo StrangeBee indisponible, Cassandra "actif" en façade mais pas réellement démarré).
6. **Validation du pipeline** : vérification dans Kibana Discover que les alertes Wazuh réelles (brute force SSH externe) remontent correctement avec le bon mapping MITRE ATT&CK.

## 3. Scénarios testés réellement

### Scénario 1 — Brute force SSH
- Commande : `hydra -l testattack -P /tmp/wordlist.txt ssh://localhost -t 4 -V`
- Mesure via script `mesure_mttd.sh` (tail en temps réel de `/var/ossec/logs/alerts/alerts.log`, horodatage relatif)
- ⚠️ Piège : le script doit être lancé avec `sudo` (permission denied sinon)
- **Résultat réel : MTTD = 69,15 secondes**, règle Wazuh 5763 (sévérité 10, T1110.001)

### Scénario 4 (volet FIM) — Exfiltration
- 47 fichiers CSV (2 Mo chacun, 95 Mo au total) dans un dossier surveillé par syscheck
- ⚠️ Piège découvert en direct : Wazuh FIM ne déclenche **pas** sur une simple lecture (`cat`) — seulement sur une modification. **Fix** : `touch "$f" && cat "$f"` sur chaque fichier.
- **Résultat réel : MTTD = 436,6 secondes (7,3 min)**, règle Wazuh 550 (niveau 7)

### Non testés en réel (raisons éthiques/matérielles, à expliquer en soutenance)
- **Scénario 2** (Meterpreter/Metasploit) : non rejoué avec un vrai payload — limite assumée.
- **Scénario 3** (pass-the-hash) : pas de second contrôleur AD sur l'infra à 2 VPS.
- **Scénario 4, volet DNS** (iodine) : non testé avec un outil de tunneling réel.

## 4. Commandes utiles de gestion des VPS

- Arrêt/pause facturée au mois (abonnement fixe) : éteindre les VPS ne réduit pas la facture, mais évite une exposition inutile pendant les pauses.
- `ssh-keygen -R <IP>` après chaque réinitialisation de VPS (mismatch de clé d'hôte).
- Mode Netboot : repasser sur "Disque dur" après tout passage en mode Rescue pour redémarrer normalement.
