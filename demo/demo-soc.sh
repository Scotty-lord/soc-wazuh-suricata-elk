#!/bin/bash
# =============================================================================
#  demo-soc.sh — Démonstration SOC : attaque + détection en direct
# -----------------------------------------------------------------------------
#  Outil COMPLÉMENTAIRE de démonstration pour la soutenance.
#  Il ne remplace NI ne modifie les résultats mesurés dans le mémoire.
#
#  Principe : pour chaque scénario, le script lance une attaque de démo puis
#  surveille le journal d'alertes de Wazuh et affiche l'alerte correspondante
#  avec le délai de détection, avec des pauses lisibles pour le jury.
#
#  OÙ LE LANCER : sur le VPS1 « soc-core » (Wazuh Manager + Suricata).
#  COMMANDES    :
#     sudo bash ~/demo-soc.sh          -> menu : tu choisis les attaques
#     sudo bash ~/demo-soc.sh 1 2      -> lance directement les scénarios 1 et 2
#     sudo bash ~/demo-soc.sh T        -> lance tous les scénarios
#     sudo AUTO=1 bash ~/demo-soc.sh   -> tous, sans pauses (test rapide)
# =============================================================================

set -u

# ------------------------- PARAMÈTRES À VÉRIFIER -----------------------------
# Adresses d’exemple (RFC 5737) : passe les tiennes en variables, par exemple
#   sudo IP_VPS1=<ip> IP_VPS2=<ip> bash demo-soc.sh
IP_VPS1="${IP_VPS1:-203.0.113.10}"   # soc-core (ce serveur) — cible du scan
IP_VPS2="${IP_VPS2:-203.0.113.20}"   # soc-elk — source du scan réseau
USER_VPS2="${USER_VPS2:-ubuntu}"       # compte SSH sur le VPS2
DOSSIER_FIM="${DOSSIER_FIM:-/opt/techbio/donnees_patients}"  # dossier surveillé par le FIM
ALERTS="${ALERTS:-/var/ossec/logs/alerts/alerts.log}"
AUTO="${AUTO:-0}"                       # AUTO=1 : enchaîne tout sans pauses
# -----------------------------------------------------------------------------

# Couleurs
VERT=$'\e[32m'; ROUGE=$'\e[31m'; JAUNE=$'\e[33m'; BLEU=$'\e[36m'
GRIS=$'\e[90m'; GRAS=$'\e[1m'; RAZ=$'\e[0m'

titre() {
  echo
  echo "${BLEU}${GRAS}============================================================${RAZ}"
  echo "${BLEU}${GRAS}  $*${RAZ}"
  echo "${BLEU}${GRAS}============================================================${RAZ}"
}

pause() {
  [ "$AUTO" = "1" ] && { echo; return; }
  echo
  read -rp "  ${GRAS}↵ Entrée pour continuer...${RAZ} " _
  echo
}

# Attend qu'une alerte correspondant au motif apparaisse dans alerts.log.
#   $1 motif (regex egrep)   $2 libellé lisible   $3 délai max en secondes
attendre_alerte() {
  local motif="$1" libelle="$2" timeout="${3:-180}"
  local depart debut fin ecoule trouve mttd
  debut=$(date +%s.%N)
  depart=$(wc -l < "$ALERTS" 2>/dev/null || echo 0)
  ecoule=0
  echo "  ${JAUNE}⏳ Surveillance du SOC — en attente de : ${libelle}...${RAZ}"
  while [ "$ecoule" -lt "$timeout" ]; do
    trouve=$(tail -n +"$((depart + 1))" "$ALERTS" 2>/dev/null | grep -E "$motif" | head -n1)
    if [ -n "$trouve" ]; then
      fin=$(date +%s.%N)
      mttd=$(echo "$fin - $debut" | bc 2>/dev/null)
      echo "  ${VERT}${GRAS}✔ ALERTE DÉTECTÉE${RAZ}${VERT} — ${libelle} — en ${mttd} s${RAZ}"
      echo "  ${GRIS}$(echo "$trouve" | sed 's/^/    /')${RAZ}"
      return 0
    fi
    sleep 2; ecoule=$((ecoule + 2))
    printf "\r  ${JAUNE}   ... %ss écoulées${RAZ}        " "$ecoule"
  done
  echo
  echo "  ${ROUGE}✘ Aucune alerte « ${libelle} » après ${timeout} s.${RAZ}"
  echo "  ${ROUGE}  → Passe au plan B (captures ou vidéo) et enchaîne sur les résultats du mémoire.${RAZ}"
  return 1
}

# =============================================================================
#  LES QUATRE SCÉNARIOS (une fonction chacun)
# =============================================================================

# Attend une NOUVELLE alerte Suricata (eve.json) provenant d'une IP source donnée.
#   $1 IP source   $2 délai max   $3 n° de ligne de départ   $4 instant de départ
attendre_suricata() {
  local src="$1" timeout="${2:-90}" base="${3:-0}" debut="${4:-$(date +%s.%N)}"
  local eve="/var/log/suricata/eve.json"
  local fin ecoule trouve mttd sig
  ecoule=0
  echo "  ${JAUNE}⏳ Surveillance du SOC — en attente d'une alerte Suricata depuis $src...${RAZ}"
  while [ "$ecoule" -lt "$timeout" ]; do
    trouve=$(tail -n +"$((base + 1))" "$eve" 2>/dev/null | grep '"event_type":"alert"' | grep "\"src_ip\":\"$src\"" | tail -n1)
    if [ -n "$trouve" ]; then
      fin=$(date +%s.%N); mttd=$(echo "$fin - $debut" | bc 2>/dev/null)
      sig=$(echo "$trouve" | grep -oE '"signature":"[^"]*"' | head -n1 | sed 's/"signature":"//; s/"$//')
      echo "  ${VERT}${GRAS}✔ ALERTE DÉTECTÉE${RAZ}${VERT} — Scan réseau (Suricata) — en ${mttd} s${RAZ}"
      echo "  ${GRIS}    $sig  [source : $src]${RAZ}"
      return 0
    fi
    sleep 2; ecoule=$((ecoule + 2))
    printf "\r  ${JAUNE}   ... %ss écoulées${RAZ}        " "$ecoule"
  done
  echo
  echo "  ${ROUGE}✘ Aucune alerte Suricata depuis $src après ${timeout} s — voir plan B.${RAZ}"
  return 1
}

scenario1() {
  titre "SCAN RÉSEAU depuis le VPS2 vers le VPS1 (Suricata)"
  echo "  ${GRAS}Attaque${RAZ} : nmap (scan SYN complet) lancé depuis $IP_VPS2 vers $IP_VPS1."
  echo "  ${GRAS}Défense${RAZ} : Suricata inspecte le trafic réseau du VPS1 et lève des"
  echo "            alertes « ET SCAN » (sondage des ports MSSQL, MySQL, VNC...),"
  echo "            reconnaissables à l'IP source du VPS2. Elles remontent aussi dans Kibana."
  pause
  local eve="/var/log/suricata/eve.json" base debut
  base=$(wc -l < "$eve" 2>/dev/null || echo 0)   # on ne comptera que les alertes postérieures au scan
  debut=$(date +%s.%N)
  echo "  ${BLEU}→ Lancement du scan...${RAZ}"
  ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "$USER_VPS2@$IP_VPS2" \
      "sudo -n nmap -sS -T4 $IP_VPS1 >/dev/null 2>&1" \
      && echo "  ${GRIS}  (scan envoyé depuis le VPS2)${RAZ}" \
      || echo "  ${ROUGE}  Scan non lancé — vérifie SSH vers le VPS2 et sudo nmap (voir note en bas du script).${RAZ}"
  attendre_suricata "$IP_VPS2" 90 "$base" "$debut"
  pause
}

scenario2() {
  titre "CRÉATION D'UN COMPTE SUSPECT sur le VPS1 (Wazuh)"
  echo "  ${GRAS}Attaque${RAZ} : un attaquant qui a pris pied crée un compte « intrus_demo »."
  echo "  ${GRAS}Défense${RAZ} : Wazuh lit /var/log/auth.log et lève la règle 5902"
  echo "            (« New user added to the system »)."
  pause
  echo "  ${BLEU}→ Création du compte intrus_demo...${RAZ}"
  userdel -r intrus_demo 2>/dev/null
  useradd -m -s /bin/bash intrus_demo && echo "  ${GRIS}  (compte créé)${RAZ}"
  attendre_alerte "Rule: 5902 |New user added" "Création d'utilisateur (règle 5902)" 60
  pause
}

scenario3() {
  titre "BRUTE FORCE SSH sur le VPS1 (Wazuh)"
  echo "  ${GRAS}Attaque${RAZ} : Hydra teste une liste de mots de passe sur le compte testattack."
  echo "  ${GRAS}Défense${RAZ} : Wazuh corrèle les échecs répétés et lève la règle 5763 (niveau 10)."
  echo "  ${JAUNE}  Durée : environ 1 minute (c'est le scénario 1 du mémoire).${RAZ}"
  pause
  if ! id testattack >/dev/null 2>&1 || [ ! -f /tmp/wordlist.txt ] || ! command -v hydra >/dev/null 2>&1; then
    echo "  ${ROUGE}Préparation manquante (compte testattack, /tmp/wordlist.txt ou hydra).${RAZ}"
    echo "  ${ROUGE}Voir l'étape 13 du guide-demo-ovh.md. Scénario ignoré.${RAZ}"
    pause; return
  fi
  echo "  ${BLEU}→ Lancement de Hydra...${RAZ}"
  hydra -l testattack -P /tmp/wordlist.txt ssh://127.0.0.1 -t 4 >/dev/null 2>&1 &
  local pid=$!
  attendre_alerte "Rule: 5763 " "Brute force SSH (règle 5763)" 150
  kill "$pid" 2>/dev/null
  pause
}

scenario4() {
  titre "EXFILTRATION DE DONNÉES PATIENTS sur le VPS1 (FIM Wazuh)"
  echo "  ${GRAS}Attaque${RAZ} : un attaquant lit puis altère les 47 fichiers CSV du dossier"
  echo "            surveillé ($DOSSIER_FIM)."
  echo "  ${GRAS}Défense${RAZ} : le module FIM (syscheck) de Wazuh repère les modifications au"
  echo "            scan suivant et lève la règle 550 (« Integrity checksum changed »)."
  echo "  ${JAUNE}  Durée : jusqu'à ~5 min (le FIM scanne toutes les 300 s — MTTD mémoire : 276,8 s).${RAZ}"
  echo "  ${GRIS}  Rappel jury : le FIM ne voit pas une simple lecture, seulement une${RAZ}"
  echo "  ${GRIS}  modification — d'où le 'touch' pour simuler l'altération.${RAZ}"
  pause
  local nb
  nb=$(ls "$DOSSIER_FIM"/*.csv 2>/dev/null | wc -l)
  if [ "$nb" -eq 0 ]; then
    echo "  ${ROUGE}Aucun fichier CSV dans $DOSSIER_FIM — voir étape 14 du guide-demo-ovh.md. Scénario ignoré.${RAZ}"
    pause; return
  fi
  echo "  ${BLEU}→ Exfiltration simulée : lecture + altération de $nb fichiers...${RAZ}"
  for f in "$DOSSIER_FIM"/*.csv; do cat "$f" >/dev/null 2>&1; touch "$f"; done
  echo "  ${GRIS}  ($nb fichiers lus et modifiés — en attente du prochain scan FIM)${RAZ}"
  attendre_alerte "Rule: 550 |Integrity checksum changed" "Exfiltration / FIM (règle 550)" 360
  pause
}

# =============================================================================
#  MENU DE CHOIX
# =============================================================================
afficher_menu() {
  echo
  echo "  ${GRAS}Quelles attaques veux-tu lancer ?${RAZ}"
  echo "    ${GRAS}1${RAZ}  Scan réseau (nmap → Suricata)             — quelques secondes"
  echo "    ${GRAS}2${RAZ}  Création de compte (useradd → règle 5902) — ~4 s"
  echo "    ${GRAS}3${RAZ}  Brute force SSH (Hydra → règle 5763)      — ~1 min"
  echo "    ${GRAS}4${RAZ}  Exfiltration FIM (→ règle 550)            — jusqu'à ~5 min"
  echo "    ${GRAS}T${RAZ}  Tous les scénarios"
  echo
  echo "  ${GRIS}Astuce : tu peux en choisir plusieurs, ex. « 1 2 » ou « 124 ».${RAZ}"
}

# --------------------------- VÉRIFICATIONS -----------------------------------
if [ "$(id -u)" -ne 0 ]; then
  echo "${ROUGE}Lance le script avec sudo : sudo bash ~/demo-soc.sh${RAZ}"; exit 1
fi
if [ ! -r "$ALERTS" ]; then
  echo "${ROUGE}Fichier d'alertes introuvable : $ALERTS${RAZ}"
  echo "Es-tu bien sur le VPS1 (soc-core) ? Wazuh Manager est-il démarré ?"; exit 1
fi

trap 'echo; echo "${GRIS}Nettoyage...${RAZ}"; userdel -r intrus_demo 2>/dev/null; echo "Terminé."' EXIT

clear
titre "DÉMONSTRATION SOC — ATTAQUE & DÉTECTION EN DIRECT"
echo "  Architecture : Wazuh 4.7 + Suricata (VPS1 soc-core) → ELK (VPS2 soc-elk)"
echo "  VPS1 (SOC / cible) : $IP_VPS1     VPS2 (source scan) : $IP_VPS2"
echo "  ${GRIS}Les alertes complètes sont aussi visibles dans Kibana (VPS2).${RAZ}"
echo "  ${GRIS}Cet outil complète les mesures du mémoire, il ne les remplace pas.${RAZ}"

# --------------------------- SÉLECTION ---------------------------------------
raw=""
if [ "$AUTO" = "1" ]; then
  raw="1 2 3 4"
elif [ "$#" -gt 0 ]; then
  raw="$*"
else
  afficher_menu
  read -rp "  Ton choix : " raw
fi

# « T », « tous » ou « all » => tous les scénarios
case "${raw,,}" in
  *t*|*tous*|*all*) raw="1 2 3 4" ;;
esac

# Construire la liste ordonnée des scénarios demandés (1 à 4)
CHOIX=""
for n in 1 2 3 4; do
  echo " ${raw//,/ } " | grep -q "$n" && CHOIX="$CHOIX $n"
done

if [ -z "$CHOIX" ]; then
  echo "${ROUGE}Aucun scénario valide choisi (tape 1, 2, 3, 4 ou T). Fin.${RAZ}"
  exit 0
fi

echo "  ${VERT}Scénarios retenus :$CHOIX${RAZ}"
pause

# --------------------------- EXÉCUTION ---------------------------------------
for n in $CHOIX; do
  scenario"$n"
done

titre "FIN DE LA DÉMONSTRATION"
echo "  Les détections ci-dessus sont également consultables dans Kibana (VPS2)"
echo "  dans la vue « Alertes Wazuh »."
echo

# =============================================================================
#  NOTE — scan réseau en sudo sans mot de passe sur le VPS2
# -----------------------------------------------------------------------------
#  Le scan SYN (nmap -sS) exige les privilèges root. Pour que le script puisse
#  le lancer à distance sans mot de passe, exécute UNE FOIS sur le VPS2 :
#     echo "ubuntu ALL=(root) NOPASSWD: /usr/bin/nmap" | sudo tee /etc/sudoers.d/demo-nmap
#     sudo chmod 440 /etc/sudoers.d/demo-nmap
#  (À retirer après la soutenance : sudo rm /etc/sudoers.d/demo-nmap)
# =============================================================================
