# Playbooks de réponse à incident — SOC TechBio Solutions

Un *playbook* est une procédure prête à l'emploi décrivant, étape par étape, la
conduite à tenir lorsqu'une alerte précise est levée. Il vise une réaction rapide
et cohérente de l'analyste, sans improvisation.

> **Portée de ce SOC** : la chaîne Wazuh + Suricata + ELK assure la **détection**
> et la **visualisation** des alertes dans Kibana. La **réponse** décrite ci-dessous
> est aujourd'hui **manuelle** (menée par l'analyste). Son automatisation (Active
> Response de Wazuh, ou SOAR type TheHive/Cortex) constitue une évolution ;
> TheHive a été écarté faute de ressources mémoire, limite assumée dans le mémoire.

**Structure commune** : Déclencheur → Détection → Triage → Investigation →
Confinement → Éradication → Rétablissement → Clôture / leçons → Escalade.

---

## Playbook 1 — Scan réseau (reconnaissance)

- **Objectif** : repérer et stopper une cartographie des ports du système.
- **Déclencheur** : alertes Suricata **ET SCAN** (Wazuh règle 86601) répétées depuis une même IP source. MITRE ATT&CK : T1046 (Network Service Discovery).

1. **Détection** — plusieurs alertes ET SCAN (MSSQL, MySQL, VNC…) venant d'une même `src_ip` dans Kibana.
2. **Triage** — IP interne ou externe ? Scan ponctuel ou balayage massif de ports ?
3. **Investigation** — identifier l'IP source, les ports visés, l'horodatage ; vérifier si un scan précède d'autres attaques.
4. **Confinement** — bloquer l'IP source au pare-feu (ufw/iptables) ; renforcer la surveillance de cette source.
5. **Éradication** — s'assurer qu'aucun service exposé n'a été exploité à la suite du scan.
6. **Rétablissement** — lever le blocage si l'IP était légitime (test interne).
7. **Clôture / leçons** — réduire la surface exposée, fermer les ports inutiles.
- **Escalade** : si le scan vient de l'intérieur du réseau → alerter immédiatement (poste potentiellement compromis).

---

## Playbook 2 — Création d'un compte suspect (persistance)

- **Objectif** : détecter et annuler la création d'un compte non autorisé.
- **Déclencheur** : alerte Wazuh **règle 5902** « New user added to the system ». MITRE ATT&CK : T1136 (Create Account).

1. **Détection** — alerte 5902 dans Kibana, avec le nom du compte créé et la machine concernée.
2. **Triage** — la création est-elle prévue (procédure RH/IT) ou hors processus ?
3. **Investigation** — qui a créé le compte (utilisateur/processus), à quelle heure, depuis quelle session ; privilèges accordés.
4. **Confinement** — désactiver ou verrouiller le compte (`usermod -L`), couper ses sessions actives.
5. **Éradication** — supprimer le compte (`userdel -r`) si illégitime ; chercher comment l'attaquant a obtenu les droits.
6. **Rétablissement** — rétablir une configuration saine, vérifier l'absence d'autres comptes douteux.
7. **Clôture / leçons** — encadrer la création de comptes, alerter sur tout `useradd` hors procédure.
- **Escalade** : si le compte a des privilèges `sudo`/root → incident majeur, escalade immédiate.

---

## Playbook 3 — Brute force SSH (accès)

- **Objectif** : contrer une tentative de devinette de mot de passe par force brute.
- **Déclencheur** : alerte Wazuh **règle 5763**, niveau 10 (« sshd: brute force trying to get access »). MITRE ATT&CK : T1110 (Brute Force).

1. **Détection** — alerte 5763 : échecs d'authentification répétés corrélés par Wazuh.
2. **Triage** — nombre de tentatives, compte visé, IP source ; **une connexion a-t-elle finalement réussi ?**
3. **Investigation** — analyser `/var/log/auth.log`, repérer l'IP et le compte, vérifier l'absence de succès.
4. **Confinement** — bloquer l'IP source (pare-feu / fail2ban / Active Response Wazuh) ; verrouiller le compte visé si compromis.
5. **Éradication** — forcer le changement de mot de passe ; vérifier qu'aucun accès n'a abouti ni persisté.
6. **Rétablissement** — rétablir l'accès légitime.
7. **Clôture / leçons** — passer à l'authentification **par clé SSH uniquement**, activer le bannissement automatique.
- **Escalade** : si une connexion réussie est constatée → traiter comme une intrusion avérée.

---

## Playbook 4 — Exfiltration / modification de données sensibles (impact)

- **Objectif** : réagir à une altération de fichiers sensibles (dossier patients).
- **Déclencheur** : alerte Wazuh FIM **règle 550** « Integrity checksum changed » sur `/opt/techbio/donnees_patients`. MITRE ATT&CK : T1565 (Data Manipulation) / exfiltration associée.

1. **Détection** — alertes 550 : le module FIM signale des fichiers modifiés dans le dossier surveillé.
2. **Triage** — modification attendue (maintenance) ou anormale ? combien de fichiers, lesquels ?
3. **Investigation** — identifier l'utilisateur/processus à l'origine, l'heure, et tout transfert réseau associé.
4. **Confinement** — isoler la machine du réseau, suspendre les comptes concernés, couper l'accès au dossier.
5. **Éradication** — restaurer les fichiers depuis une sauvegarde saine, fermer la voie d'accès.
6. **Rétablissement** — remettre la machine en service après vérification d'intégrité.
7. **Clôture / leçons** — chiffrer les données au repos, compléter le FIM par une surveillance réseau (le FIM ne voit que les modifications, pas les lectures seules).
- **Escalade** : données à caractère personnel (santé) → notification RGPD et direction, incident majeur.

---

*Ces playbooks décrivent la couche de réponse qui prolonge la détection assurée
par le SOC. Dans l'état actuel du projet, ils sont exécutés manuellement par
l'analyste ; leur automatisation est une piste d'évolution identifiée.*
