# Werkzeuge einrichten (A22)

*Erstellt am 18.12.2026. Die Skripte wurden im Container ausgeführt, nicht auf Hersteller-Firewalls.*

## Was du brauchst

| Was | Wofür |
|---|---|
| Ubuntu 24.04 (VM oder WSL mit Netzwerk-Namensräumen, `root`) | alle Skripte |
| `nftables`, `iproute2`, `conntrack`, `tcpdump`, `nmap` | Module 1 bis 6, 11, 13 |
| `nginx`, `haproxy`, `dnsmasq` | Module 4, 9 |
| `openvpn`, `openssl` | Modul 7 |
| `suricata` | Module 8, 11 |
| `keepalived` | Modul 12 |
| `ansible-core` (pip) | Modul 15 |
| `bsdextrautils` (liefert `column`) | Modul 13 |

Fehlende Pakete lassen einzelne Schritte scheitern oder (Modul 12 ohne `keepalived`) hängen; installiere sie vor dem Lauf mit `apt`.

## Vorbereiten

1. Prüfe `command -v nft openvpn keepalived suricata` und `python3 --version`.
2. Alle Skripte: `sudo bash run_all.sh` im Kursordner; Dateien nur unter `/tmp/fw22`.
3. **Nur im Testlabor ausführen**, nie auf einem produktiven Gerät: Die Skripte legen Namensräume an und ändern Firewall-Regeln im Namensraum.

## Aufräumen

Prüfe nach den Läufen: `ls /tmp/fw22` (muss fehlen) und `ip netns list` (keine `fw…`-Namensräume).
