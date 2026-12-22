#!/usr/bin/env bash
# ============================================================================
# HeizlastRechner - Proxmox VE LXC Installer
# ============================================================================
# Installiert die HeizlastRechner Web-App (React + Vite) in einem
# unprivilegierten LXC-Container auf Proxmox VE.
#
# usage: bash -c "$(curl -fsSL https://raw.githubusercontent.com/<owner>/<repo>/main/install/heizlastrechner.sh)"
# ============================================================================
set -Eeuo pipefail

# ---------- Fehlerbehandlung ----------
trap 'on_error $? $LINENO "$BASH_COMMAND"' ERR

on_error() {
  local exit_code=$1
  local line_no=$2
  local command=$3
  echo ""
  echo "❌ FEHLER in Phase: $PHASE"
  echo "   Exit-Code: $exit_code"
  echo "   Zeile: $line_no"
  echo "   Befehl: $command"
  if [[ -n ${CTID:-} ]]; then
    echo "   CTID: $CTID"
    echo ""
    echo "--- CT-Status ---"
    pct exec "$CTID" -- systemctl status heizlastrechner --no-pager -l 2>/dev/null || true
    echo ""
    echo "--- Letzte Log-Einträge ---"
    pct exec "$CTID" -- journalctl -u heizlastrechner -n 50 --no-pager 2>/dev/null || true
  fi
  exit "$exit_code"
}

# ---------- Variablen ----------
APP_NAME="HeizlastRechner"
SLUG="heizlastrechner"
PORT=8080
REPO_URL="https://github.com/MerowingerX/HeizlastRechner"
REPO_BRANCH="main"
INSTALL_DIR="/opt/heizlastrechner"
SERVICE_NAME="heizlastrechner"
HEALTH_PATH="/"

# Ressourcen-Defaults
DEFAULT_CORES=2
DEFAULT_RAM=2048
DEFAULT_DISK=8

# Farben
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()  { echo -e "${BLUE}ℹ${NC}  $*"; }
log_ok()    { echo -e "${GREEN}✓${NC}  $*"; }
log_warn()  { echo -e "${YELLOW}⚠${NC}  $*"; }
log_error() { echo -e "${RED}✗${NC}  $*"; }
log_step()  { echo -e "\n${BLUE}≫${NC}  $*"; }

PHASE="Initialisierung"

# ---------- Help (vor Root-Check) ----------
if [[ ${1:-} == "--help" || ${1:-} == "-h" ]]; then
  cat <<'EOF'
HeizlastRechner - Proxmox VE LXC Installer

Verwendung:
  curl -fsSL <url> | bash                    # Interaktiv
  curl -fsSL <url> | bash -s -- --non-interactive
  curl -fsSL <url> | bash -s -- --update     # Update bestehende Installation
  curl -fsSL <url> | bash -s -- --debug      # Mit bash -x Trace

Optionen:
  --non-interactive   Keine interativen Abfragen (verwendet Defaults/Env)
  --update            Bestehende Installation aktualisieren
  --debug             Vollständiger bash -x Trace
  --id <CTID>         Konkrete CT-ID verwenden
  --hostname <name>   CT-Hostname setzen
  --cores <n>         Anzahl vCPUs
  --ram <MB>          RAM in MB
  --disk <GB>         Disk-Größe in GB
  --storage <name>    Storage (z.B. local-lvm)
  --ip <addr>         Statische IP (z.B. 10.0.0.50/24)
  --gw <addr>         Gateway
  --help              Diese Hilfe

Umgebungsvariablen (für --non-interactive):
  CT_ID, CT_CORES, CT_RAM, CT_DISK, CT_STORAGE, CT_IP, CT_GW, CT_PASSWORD
EOF
  exit 0
fi

# ---------- Root-Check ----------
if [[ $EUID -ne 0 ]]; then
  log_error "Dieses Script muss als root laufen."
  exit 1
fi

# ---------- pct-Check ----------
if ! command -v pct &>/dev/null; then
  log_error "pct ist nicht verfügbar. Läuft das auf einem Proxmox VE Host?"
  exit 1
fi

# ---------- Debug ----------
NON_INTERACTIVE=0
UPDATE_MODE=0
# Kommandozeilen-Argumente parsen
while [[ $# -gt 0 ]]; do
  case $1 in
    --debug) set -x; shift ;;
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --update) UPDATE_MODE=1; shift ;;
    --id) CT_ID="$2"; shift 2 ;;
    --hostname) SLUG="$2"; shift 2 ;;
    --cores) CT_CORES="$2"; shift 2 ;;
    --ram) CT_RAM="$2"; shift 2 ;;
    --disk) CT_DISK="$2"; shift 2 ;;
    --storage) CT_STORAGE="$2"; shift 2 ;;
    --ip) CT_IP="$2"; shift 2 ;;
    --gw) CT_GW="$2"; shift 2 ;;
    --password) CT_PASSWORD="$2"; shift 2 ;;
    *) shift ;;
  esac
done

# ---------- Interaktive Abfragen ----------
echo ""
echo "============================================================"
echo -e "  ${BLUE}🔥 HeizlastRechner Installer${NC}"
echo "============================================================"
echo ""

# CT-ID
if [[ -n ${CT_ID:-} ]]; then
  CTID=$CT_ID
elif [[ $NON_INTERACTIVE -eq 1 ]]; then
  CTID=$(pvesh get /cluster/nextid)
  log_info "Automatische CT-ID: $CTID"
else
  read -p "CT-ID [$(pvesh get /cluster/nextid)]: " CTID
  CTID=${CTID:-$(pvesh get /cluster/nextid)}
fi

# Validierung CT-ID
if ! [[ "$CTID" =~ ^[0-9]+$ ]]; then
  log_error "CT-ID muss numerisch sein: $CTID"
  exit 1
fi

if pct list | awk '{print $1}' | grep -q "^${CTID}$"; then
  log_warn "CT $CTID existiert bereits."
  if [[ $UPDATE_MODE -eq 1 ]]; then
    log_info "Update-Modus: Führe Update für CT $CTID durch..."
  elif [[ $NON_INTERACTIVE -eq 1 ]]; then
    log_error "CT $CTID existiert bereits und --non-interactive ist aktiv."
    exit 1
  else
    read -p "Existierenden CT aktualisieren? [j/N]: " UPDATE_CT
    if [[ "$UPDATE_CT" =~ ^[Jj]$ ]]; then
      UPDATE_MODE=1
    else
      log_error "Abbruch."
      exit 1
    fi
  fi
fi

# Ressourcen
if [[ -n ${CT_CORES:-} ]]; then CORES=$CT_CORES
elif [[ $NON_INTERACTIVE -eq 1 ]]; then CORES=$DEFAULT_CORES
else read -p "vCPUs [$DEFAULT_CORES]: " CORES; CORES=${CORES:-$DEFAULT_CORES}; fi

if [[ -n ${CT_RAM:-} ]]; then RAM=$CT_RAM
elif [[ $NON_INTERACTIVE -eq 1 ]]; then RAM=$DEFAULT_RAM
else read -p "RAM (MB) [$DEFAULT_RAM]: " RAM; RAM=${RAM:-$DEFAULT_RAM}; fi

if [[ -n ${CT_DISK:-} ]]; then DISK=$CT_DISK
elif [[ $NON_INTERACTIVE -eq 1 ]]; then DISK=$DEFAULT_DISK
else read -p "Disk (GB) [$DEFAULT_DISK]: " DISK; DISK=${DISK:-$DEFAULT_DISK}; fi

# Storage-Auswahl
if [[ -n ${CT_STORAGE:-} ]]; then
  STORAGE=$CT_STORAGE
else
  # Thin-Pools zuerst suchen (Spalte 2 = Type)
  STORAGE=$(pvesm status --content rootdir 2>/dev/null | awk 'NR>1 && ($2 ~ /lvmthin|zfspool|btrfs/) {print $1; exit}')
  if [[ -z "$STORAGE" ]]; then
    STORAGE=$(pvesm status --content rootdir 2>/dev/null | awk 'NR>1 {print $1; exit}')
  fi
  if [[ $NON_INTERACTIVE -eq 1 ]]; then
    log_info "Automatischer Storage: $STORAGE"
  else
    read -p "Storage [$STORAGE]: " STORAGE_INPUT
    STORAGE=${STORAGE_INPUT:-$STORAGE}
  fi
fi

# Speicherplatz-Check: nach Installation müssen mind. 5GB (oder 25% der Disk) frei bleiben
# pvesm status Spalten: 1=Name 2=Type 3=Status 4=Total 5=Used 6=Available 7=%
STORAGE_LINE=$(pvesm status 2>/dev/null | grep -E "^${STORAGE}\s" | head -1)
if [[ -n "$STORAGE_LINE" ]]; then
  FREE_KB=$(echo "$STORAGE_LINE" | awk '{print $6}')
  if [[ -n "$FREE_KB" && "$FREE_KB" != "-" ]]; then
    FREE_GB=$((FREE_KB / 1024 / 1024))
    # Reserve: 25% der Disk-Größe, mindestens 5GB
    RESERVE_GB=$((DISK / 4))
    if (( RESERVE_GB < 5 )); then RESERVE_GB=5; fi
    REQUIRED_GB=$((DISK + RESERVE_GB))
    if (( FREE_GB < REQUIRED_GB )); then
      log_warn "Wenig Speicher auf $STORAGE: ${FREE_GB}GB frei, benötigt ${DISK}GB + ${RESERVE_GB}GB Reserve"
      if [[ $NON_INTERACTIVE -eq 1 ]]; then
        log_error "Nicht genug Speicher für --non-interactive."
        exit 1
      else
        read -p "Trotzdem fortfahren? [j/N]: " FORCE_STORAGE
        if ! [[ "$FORCE_STORAGE" =~ ^[Jj]$ ]]; then
          log_error "Abbruch wegen Speicherplatz."
          exit 1
        fi
      fi
    fi
  fi
fi

# Netzwerk
if [[ -n ${CT_IP:-} ]]; then
  STATIC_IP=$CT_IP
  STATIC_GW=${CT_GW:-}
elif [[ $NON_INTERACTIVE -eq 1 ]]; then
  STATIC_IP=""
  STATIC_GW=""
else
  read -p "Statische IP (leer für DHCP) [Enter]: " STATIC_IP
  if [[ -n "$STATIC_IP" ]]; then
    read -p "Gateway [$STATIC_GW]: " STATIC_GW
  fi
fi

# Passwort
if [[ -n ${CT_PASSWORD:-} ]]; then
  CT_PASS=$CT_PASSWORD
elif [[ $NON_INTERACTIVE -eq 1 ]]; then
  CT_PASS=$(openssl rand -base64 12)
  log_info "Generiertes Passwort: $CT_PASS"
else
  read -s -p "Root-Passwort für CT (Enter für generiertes): " CT_PASS_INPUT
  echo ""
  if [[ -z "$CT_PASS_INPUT" ]]; then
    CT_PASS=$(openssl rand -base64 12)
    log_info "Generiertes Passwort: $CT_PASS"
  else
    CT_PASS=$CT_PASS_INPUT
  fi
fi

# Bestätigung
if [[ $NON_INTERACTIVE -eq 0 && $UPDATE_MODE -eq 0 ]]; then
  echo ""
  echo "============================================================"
  echo "  Konfiguration:"
  echo "  CT-ID:     $CTID"
  echo "  Hostname:  $SLUG"
  echo "  vCPUs:     $CORES"
  echo "  RAM:       ${RAM}MB"
  echo "  Disk:      ${DISK}GB"
  echo "  Storage:   $STORAGE"
  echo "  Netzwerk:  ${STATIC_IP:-DHCP}"
  echo "============================================================"
  echo ""
  read -p "Installation starten? [J/n]: " CONFIRM
  if [[ "$CONFIRM" =~ ^[Nn]$ ]]; then
    log_error "Abbruch."
    exit 1
  fi
fi

# ---------- Update-Modus ----------
if [[ $UPDATE_MODE -eq 1 ]]; then
  PHASE="Update"
  log_step "Update für CT $CTID"
  
  if ! pct list | awk '{print $1}' | grep -q "^${CTID}$"; then
    log_error "CT $CTID existiert nicht."
    exit 1
  fi
  
  # CT starten falls gestoppt
  if ! pct status "$CTID" | grep -q "running"; then
    log_info "Starte CT $CTID..."
    pct start "$CTID"
    sleep 5
  fi
  
  # IP ermitteln
  CT_IP_ADDR=$(pct exec "$CTID" -- hostname -I | awk '{print $1}')
  
  # Update durchführen
  log_info "Pull newer changes..."
  pct exec "$CTID" -- bash -c "cd $INSTALL_DIR && git pull origin $REPO_BRANCH" || {
    log_error "Git pull fehlgeschlagen."
    exit 1
  }
  
  log_info "Rebuild..."
  pct exec "$CTID" -- bash -c "cd $INSTALL_DIR && npm ci && npm run build" || {
    log_error "Build fehlgeschlagen."
    exit 1
  }
  
  log_info "Restart service..."
  pct exec "$CTID" -- systemctl restart "$SERVICE_NAME"
  
  log_ok "Update abgeschlossen!"
  exit 0
fi

# ---------- Installation ----------
PHASE="Template-Download"
log_step "Lade CT-Template herunter..."

pveam update
TEMPLATE=$(pveam available --section system 2>/dev/null | grep -E 'debian-12.*standard' | head -1 | awk '{print $2}')
if [[ -z "$TEMPLATE" ]]; then
  TEMPLATE=$(pveam available --section system 2>/dev/null | grep 'debian-12' | head -1 | awk '{print $2}')
fi
if [[ -z "$TEMPLATE" ]]; then
  log_error "Kein Debian-12-Template gefunden."
  exit 1
fi

log_info "Template: $TEMPLATE"

# Prüfen ob Template bereits heruntergeladen ist
VOLID=$(pveam list local 2>/dev/null | grep "$TEMPLATE" | head -1 | awk '{print $1}')
if [[ -n "$VOLID" ]]; then
  log_ok "Template bereits vorhanden: $VOLID"
else
  pveam download local "$TEMPLATE" || {
    log_error "Template-Download fehlgeschlagen."
    exit 1
  }
  # Vol-ID extrahieren
  VOLID=$(pveam list local | grep "$TEMPLATE" | head -1 | awk '{print $1}')
  if [[ -z "$VOLID" ]]; then
    log_error "Template nicht nach Download gefunden."
    exit 1
  fi
  log_ok "Template bereit: $VOLID"
fi

PHASE="CT-Erstellung"
log_step "Erstelle Container $CTID..."

# Network-Config
NET0="name=eth0,bridge=vmbr0,ip=dhcp"
if [[ -n "$STATIC_IP" ]]; then
  if [[ -n "$STATIC_GW" ]]; then
    NET0="name=eth0,bridge=vmbr0,ip=${STATIC_IP},gw=${STATIC_GW}"
  else
    NET0="name=eth0,bridge=vmbr0,ip=${STATIC_IP}"
  fi
fi

pct create "$CTID" "$VOLID" \
  --hostname "$SLUG" \
  --cores "$CORES" \
  --memory "$RAM" \
  --rootfs "${STORAGE}:${DISK}" \
  --net0 "$NET0" \
  --unprivileged 1 \
  --features nesting=1,keyctl=1 \
  --onboot 1 \
  --start 1 \
  --password "$CT_PASS" || {
  log_error "pct create fehlgeschlagen."
  exit 1
}

log_ok "Container $CTID erstellt."

# Warten auf Start und IP
PHASE="CT-Initialisierung"
log_info "Warte auf Container-Start..."
sleep 10

for _ in {1..30}; do
  CT_IP_ADDR=$(pct exec "$CTID" -- hostname -I 2>/dev/null | awk '{print $1}')
  if [[ -n "$CT_IP_ADDR" ]]; then
    break
  fi
  sleep 2
done

if [[ -z "$CT_IP_ADDR" ]]; then
  log_error "Keine IP-Adresse im Container erhalten."
  exit 1
fi

log_ok "Container IP: $CT_IP_ADDR"

# ---------- App-Installation im CT ----------
PHASE="App-Installation"
log_step "Installiere HeizlastRechner in CT $CTID..."

# System-Paketlisten aktualisieren (kein vollständiges Upgrade – zu langsam)
log_info "Aktualisiere Paketlisten..."
pct exec "$CTID" -- bash -c "apt-get update" || {
  log_error "Paketlisten-Update fehlgeschlagen."
  exit 1
}

# Grundpakete installieren (git, curl, ca-certificates)
log_info "Installiere Grundpakete (git, curl, ca-certificates)..."
pct exec "$CTID" -- bash -c "apt-get install -y git curl ca-certificates" || {
  log_error "Grundpakete-Installation fehlgeschlagen."
  exit 1
}

# Node.js 22 installieren
log_info "Installiere Node.js 22..."
pct exec "$CTID" -- bash -c "
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash - &&
  apt-get install -y nodejs
" || {
  log_error "Node.js-Installation fehlgeschlagen."
  exit 1
}

# Node.js Version verifizieren
NODE_VERSION=$(pct exec "$CTID" -- node --version 2>/dev/null)
log_info "Node.js Version: $NODE_VERSION"

# Dienstuser erstellen
pct exec "$CTID" -- bash -c "
  id -u heizlast &>/dev/null || useradd -r -m -d $INSTALL_DIR -s /usr/sbin/nologin heizlast
" || {
  log_error "Dienstuser-Erstellung fehlgeschlagen."
  exit 1
}

# Repo klonen
log_info "Klone Repository..."
pct exec "$CTID" -- bash -c "
  rm -rf $INSTALL_DIR &&
  git clone --branch $REPO_BRANCH --single-branch $REPO_URL $INSTALL_DIR &&
  chown -R heizlast:heizlast $INSTALL_DIR
" || {
  log_error "Repository-Klon fehlgeschlagen."
  exit 1
}

# Dependencies installieren und Build
log_info "Installiere Dependencies und baue App..."
pct exec "$CTID" -- bash -c "
  cd $INSTALL_DIR &&
  runuser -u heizlast -- npm ci &&
  runuser -u heizlast -- npm run build
" || {
  log_error "Build fehlgeschlagen."
  exit 1
}

#Optional: Klimadaten herunterladen (normaussentemperatur.json)
log_info "Prüfe Klimadaten..."
pct exec "$CTID" -- bash -c "
  if [ ! -f $INSTALL_DIR/src/core/data/normaussentemperatur.json ]; then
    echo 'Hint: Klimadaten (normaussentemperatur.json) fehlen.'
    echo '      Die App funktioniert mit Standardwert -14°C (Braunschweig).'
    echo '      Optional herunterladen von:'
    echo '      https://raw.githubusercontent.com/mylius/heizlast-web/main/src/data/normaussentemperatur.json'
  fi
"

# Projekte-Verzeichnis erstellen
pct exec "$CTID" -- bash -c "
  mkdir -p $INSTALL_DIR/projekte &&
  chown -R heizlast:heizlast $INSTALL_DIR/projekte
"

# ---------- systemd-Service ----------
PHASE="systemd-Service"
log_step "Richte systemd-Service ein..."

# Service-File aus deploy/ verwenden oder inline erstellen
SERVICE_CONTENT=$(cat <<'SERVICE_EOF'
[Unit]
Description=HeizlastRechner - Heating Load Calculator
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=heizlast
WorkingDirectory=/opt/heizlastrechner
ExecStart=/usr/bin/npx vite preview --host 0.0.0.0 --port 8080
Restart=always
RestartSec=10
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
SERVICE_EOF
)

# Service-File in CT schreiben
echo "$SERVICE_CONTENT" | pct exec "$CTID" -- tee /etc/systemd/system/${SERVICE_NAME}.service >/dev/null

pct exec "$CTID" -- systemctl daemon-reload
pct exec "$CTID" -- systemctl enable "$SERVICE_NAME"
pct exec "$CTID" -- systemctl start "$SERVICE_NAME"

# Warten auf Service-Start
sleep 5

if ! pct exec "$CTID" -- systemctl is-active --quiet "$SERVICE_NAME"; then
  log_error "Service startet nicht. Status:"
  pct exec "$CTID" -- systemctl status "$SERVICE_NAME" --no-pager -l
  exit 1
fi

log_ok "Service läuft."

# ---------- Verifikation ----------
PHASE="Verifikation"
log_step "Verifiziere Installation..."

# HTTP-Check
for _ in {1..10}; do
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "http://${CT_IP_ADDR}:${PORT}${HEALTH_PATH}" 2>/dev/null || echo "000")
  if [[ "$HTTP_CODE" == "200" || "$HTTP_CODE" == "302" ]]; then
    break
  fi
  sleep 2
done

if [[ "$HTTP_CODE" != "200" && "$HTTP_CODE" != "302" ]]; then
  log_warn "HTTP-Check: $HTTP_CODE (erwartet 200/302)"
  log_warn "Prüfe manuell: http://${CT_IP_ADDR}:${PORT}"
else
  log_ok "HTTP-Check: $HTTP_CODE ✓"
fi

# ---------- Zusammenfassung ----------
echo ""
echo "============================================================"
echo -e "  ${GREEN}✓ Installation abgeschlossen!${NC}"
echo "============================================================"
echo ""
echo "  App:       $APP_NAME"
echo "  URL:       http://${CT_IP_ADDR}:${PORT}"
echo "  CT-ID:     $CTID"
echo "  Hostname:  $SLUG"
echo "  Ressourcen: $CORES vCPU, ${RAM}MB RAM, ${DISK}GB Disk"
echo "  Storage:   $STORAGE"
echo "  Service:   $SERVICE_NAME (aktiv)"
echo ""
echo "  Root-Passwort: $CT_PASS"
echo "  ${YELLOW}⚠ Passwort sicher aufbewahren und ändern!${NC}"
echo ""
echo "  Update:    bash -c \"\$(curl -fsSL <this-script-url>)\" -- --update"
echo "  Stop:      pct stop $CTID"
echo "  Start:     pct start $CTID"
echo "  Destroy:   pct destroy $CTID --purge"
echo "============================================================"
echo ""

log_ok "Fertig!"
exit 0
