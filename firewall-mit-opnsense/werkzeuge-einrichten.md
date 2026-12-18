# Werkzeuge einrichten (P08)

*Erstellt am 18.12.2026.*

## Was du brauchst

| Was | Wofür |
|---|---|
| Ubuntu 24.04 (VM, Container oder WSL), `bash`, `python3`, `nftables`, `dnsmasq`, `suricata`, `keepalived`, `openssl`, `wireguard-tools`, `tcpdump` | die Skripte, sie arbeiten als root in Namensräumen |
| optional: OPNsense in einer Test-VM | Schritte „Auf einem echten System“, im Kurs nicht ausgeführt |

## Regeln

Nur in einer eigenen Test-VM oder einem Container ausführen; die Firewall-Regeln der Übungen nie auf einer produktiven Firewall einspielen.

## Aufräumen

Die Skripte räumen ihre Namensräume am Ende selbst auf.
