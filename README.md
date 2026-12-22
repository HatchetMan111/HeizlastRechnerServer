# 🔥 HeizlastRechner - Proxmox VE Installer

One-Click-Installer für die **HeizlastRechner** Web-App (Heizlastberechnung nach DIN EN 12831-1) als unprivilegierter LXC-Container auf Proxmox VE.

App-Repo: https://github.com/MerowingerX/HeizlastRechner

## Quick Start

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh)"
```

Das Script:
1. Fragt nach CT-ID, Ressourcen, Storage und Netzwerk
2. Prüft/Lädt ein Debian-12-Template
3. Erstellt einen unprivilegierten LXC-Container
4. Installiert Node.js 22, git, klont das App-Repo, baut die App
5. Richtet einen systemd-Service ein (`vite preview` auf Port 8080)
6. Verifiziert die Installation per HTTP-Check

## Ressourcen

| Parameter | Default | Beschreibung |
|-----------|---------|--------------|
| vCPUs | 2 | CPU-Kerne im CT |
| RAM | 2048 MB | Arbeitsspeicher |
| Disk | 8 GB | Virtual Disk |
| Storage | Auto (Thin-Pool) | Ziel-Storage |
| Netzwerk | DHCP | oder statische IP |
| Port | 8080 | Web-UI |

## Optionen

```bash
# Interaktiv (Default)
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash

# Non-interaktiv mit Optionen
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --non-interactive --id 150

# Mit Env-Vars
CT_ID=150 CT_CORES=2 CT_RAM=2048 CT_DISK=8 \
  curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --non-interactive

# Update bestehende Installation
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --update --id 150

# Mit Debug-Trace
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --debug
```

### Kommandozeilen-Optionen

| Option | Beschreibung |
|--------|--------------|
| `--id <CTID>` | Konkrete CT-ID verwenden |
| `--hostname <name>` | CT-Hostname setzen |
| `--cores <n>` | Anzahl vCPUs |
| `--ram <MB>` | RAM in MB |
| `--disk <GB>` | Disk-Größe in GB |
| `--storage <name>` | Storage (z.B. local-lvm) |
| `--ip <addr>` | Statische IP (z.B. 10.0.0.50/24) |
| `--gw <addr>` | Gateway |
| `--password <pw>` | Root-Passwort |
| `--non-interactive` | Keine Abfragen |
| `--update` | Bestehende Installation aktualisieren |
| `--debug` | bash -x Trace |
| `--help` | Hilfe |

## Nach der Installation

- **URL**: `http://<CT-IP>:8080`
- **Service**: `heizlastrechner.service` (aktiv, enabled)
- **Logs**: `pct exec <CTID> -- journalctl -u heizlastrechner -f`
- **Update**: `curl -fsSL <url> | bash -s -- --update --id <CTID>`
- **Stop**: `pct stop <CTID>`
- **Start**: `pct start <CTID>`
- **Destroy**: `pct destroy <CTID> --purge`

## Klimadaten (optional)

Die Norm-Außentemperatur-Tabelle (`normaussentemperatur.json`) ist lizenzrechtlich nicht im App-Repo. Die App funktioniert ohne sie (Standard: -14°C, Braunschweig).

Optional herunterladen im CT:

```bash
pct exec <CTID> -- bash -c "
  curl -o /opt/heizlastrechner/src/core/data/normaussentemperatur.json \
    https://raw.githubusercontent.com/mylius/heizlast-web/main/src/data/normaussentemperatur.json
"
```

Danach Service neu starten:

```bash
pct exec <CTID> -- systemctl restart heizlastrechner
```

## Projektdateien

Projekt-JSON-Dateien werden im CT unter `/opt/heizlastrechner/projekte/` gespeichert. Die App stellt sie über die `/api/projekte`-Endpoints bereit (GET/Liste, GET/Datei, PUT/Speichern).

## Sicherheit

- Container läuft **unprivilegiert**
- App läuft als **eigener Dienstuser** `heizlast` (nicht root)
- Port 8080 ist nur im LAN erreichbar (keine Internet-Freigabe)
- Vor Änderungen an bestehenden CTs/VMs: **Backup/Snapshot** erstellen

## Stolpersteine

| Thema | Hinweis |
|-------|---------|
| Fehlende Klimadaten | App nutzt Default -14°C; optional selbst herunterladen (siehe oben) |
| `vite preview` | Nicht für Produktiv-Clusters gedacht, für Private Homelab ausreichend |
| Mobile UI | React-App sollte responsive sein; bei iOS-Zoom-Problemen: Input-Fontsize ≥ 16px |
| Storage-Reserve | Script prüft: nach Installation müssen mind. 5GB (oder 25% der Disk) frei bleiben |

## Tests / Verifikation

**Live-Test auf ProxSmartHome (10.120.1.11), PVE 9.1.1**

| Test | Ergebnis |
|------|----------|
| Installation (non-interactive, CT-ID 999) | ✅ Exit 0, CT erstellt, App gebaut |
| HTTP-Check `http://10.120.1.151:8080/` | ✅ 200 |
| Service `heizlastrechner.service` | ✅ active |
| Reboot-Test (`pct reboot 999`) | ✅ Service active, IP unverändert, HTTP 200, onboot=1 |
| Update-Test (`--update --id 999`) | ✅ git pull, npm ci, rebuild, Service restart, HTTP 200 |
| `bash -n` | ✅ OK |
| `shellcheck -S warning` | ✅ keine Warnungen |

**Datum**: 2026-12-22
**Commit**: 9153a9dd9e99882c0662a1baee3a8ffda4ebc2a2
**CT-ID**: 999 (Hostname: heizlastrechner)
**IP**: 10.120.1.151
**Port**: 8080

## Repo

- Installer: https://github.com/HatchetMan111/HeizlastRechnerServer
- App: https://github.com/MerowingerX/HeizlastRechner
