# Werkzeuge einrichten (A19)

*Erstellt am 18.12.2026.*

## Was du brauchst

| Was | Wofür |
|---|---|
| Ubuntu 24.04 (VM, Container oder WSL), `bash`, `python3`, `iproute2`, `nftables`, `tcpdump`, `dnsmasq`, `ethtool` | die Skripte, sie arbeiten als root in Namensräumen |
| optional: Cisco Packet Tracer oder Testgeräte | Schritte „Auf einem echten System“, im Kurs nicht ausgeführt |

## Regeln

Nur in einer eigenen Test-VM oder einem Container ausführen (Namensräume und Bridges verändern das Netz des Hosts); IOS-Befehle nur auf Testgeräten oder in Packet Tracer.

## Aufräumen

Die Skripte räumen ihre Namensräume am Ende selbst auf.
