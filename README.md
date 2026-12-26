# SOC open source pour PME

Mise en place d'un SOC (Security Operations Center) avec **Wazuh**, **Suricata** et la **suite Elastic**, dans le cadre de mon mémoire de Master Expert en Système Informatique, spécialité Cybersécurité & IA (Ecole-IT Bruxelles).

La question de départ : une PME peut-elle détecter les attaques courantes avec des outils gratuits et un petit budget ? L'entreprise étudiée, TechBio Solutions, est fictive. Le déploiement et les mesures ci-dessous sont réels.

## Architecture déployée

```mermaid
flowchart LR
  subgraph VPS1["VPS1 · soc-core"]
    W[Wazuh Manager 4.7]
    S[Suricata 8.0]
    F[Filebeat]
    S --> W --> F
  end
  subgraph VPS2["VPS2 · soc-elk"]
    L[Logstash] --> E[Elasticsearch 8.19] --> K[Kibana]
  end
  F -->|5044/TCP| L
```

Deux VPS OVHcloud sous Ubuntu 22.04 (6 vCores, 12 Go de RAM chacun), environ 32 € HT par mois lors du premier déploiement.

## Résultats mesurés

| Scénario | MITRE ATT&CK | Règle Wazuh | Délai de détection (mémoire) | Redéploiement du 21/12/2026 |
|---|---|---|---|---|
| Brute force SSH (Hydra) | T1110.001 | 5763 | 69,15 s | 16,2 s et 18,0 s |
| Exfiltration, volet FIM (47 CSV, 95 Mo) | T1048.002 | 550 | 436,6 s | 276,8 s |

Les scénarios Meterpreter, pass-the-hash et tunnel DNS sont décrits dans le mémoire mais **n'ont pas été testés en réel**.

## Contenu

| Dossier | Contenu |
|---|---|
| [`docs/`](docs/) | [Installation pas à pas](docs/guide-installation-ovh.md), [guide de démonstration](docs/guide-demo-ovh.md), [journal du déploiement et pièges rencontrés](docs/deploiement.md) |
| [`demo/`](demo/) | [Script attaque + détection](demo/demo-soc.sh) et son [mode d'emploi](demo/mode-emploi-demo-soc.md), [playbooks de réponse à incident](demo/playbooks-reponse-incident.md), [reconstitution interactive](demo/index.html) à ouvrir dans un navigateur |

## Lancer la démonstration

Sur le VPS1, une fois l'installation terminée :

```bash
sudo IP_VPS1=<ip-soc-core> IP_VPS2=<ip-soc-elk> bash demo/demo-soc.sh
```

## Sécurité

- Les adresses `203.0.113.x` sont des adresses d'exemple (RFC 5737). Aucun identifiant réel ne figure dans ce dépôt.
- N'utilisez les outils d'attaque (Hydra, nmap) que sur des machines qui vous appartiennent ou avec une autorisation écrite.
- C'est une configuration de **laboratoire** : la sécurité et le TLS d'Elasticsearch y sont désactivés. Réactivez-les avant toute mise en production, et n'exposez jamais les ports 9200, 5601 et 5044 sur Internet.
- Après une démonstration, supprimez le compte `testattack` et le fichier `/etc/sudoers.d/demo-nmap`.

## Vos retours sont les bienvenus

Ce SOC est appelé à évoluer et je suis ouvert à toutes les critiques, qu'elles portent sur l'architecture, les règles de détection, la sécurité ou la documentation. Pour signaler une erreur ou proposer une amélioration, ouvrez une [issue](https://github.com/Scotty-lord/soc-wazuh-suricata-elk/issues) ou une pull request.

## Auteur

Scoth Donald Franck GOUIFE DONG · [Portfolio](https://scotty-lord.github.io/portfolio)
