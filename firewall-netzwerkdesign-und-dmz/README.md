# Firewall, Netzwerkdesign und DMZ (A22)

Übungsreihe zu Firewall, Netzwerkdesign und DMZ: Rollen und Grundlagen, Regelwerke, DMZ-Konzepte, NAT und Publishing, Zonen und Segmentierung, VPN, Next-Generation-Funktionen, Services in der DMZ, Cloud- und Container-Modelle, Logging, Hochverfügbarkeit, Change und Audit, Praxislabs sowie Automation und Roadmap. 15 Module, 181,75 Unterrichtseinheiten zu 45 Minuten, davon 2 Module mit Priorität 2 (Vertiefung). Keine Prüfungsfragen. Die Aufgabentexte und Kontrollfragen stammen aus dem Lehrplan A22 (Reihe „Lehrplan-Prompts“, Datei `A22-firewall-netzwerkdesign-und-dmz.md`) und sind unverändert; Hinweise, Musterlösungen und Ergänzungen sind Teil der Ausarbeitung und gekennzeichnet.

> **Prüfstand, ehrlich:** **Im Cloud-Container ausgeführt (Ubuntu 24.04.5), nicht auf Firewall-Hardware.** Die Skripte bauen Zonen, DMZ, NAT, VPN und Hochverfügbarkeit aus Linux-Werkzeugen; Inline-IPS, IPsec, Zustandsabgleich, Cloud, Kubernetes, SIEM und Herstellerprodukte sind als Rechnung oder Modell beschrieben. Es wurde keine externe Quelle gelesen, nur der Excel-Lehrplan. Offene Punkte: [`befehle-nicht-bestaetigt.md`](befehle-nicht-bestaetigt.md); Anmerkungen zum Lehrplan: [`lehrplan-korrekturen.md`](lehrplan-korrekturen.md).

## Umgebung

Es ist kein eigenes Labor vorgegeben; ein Labor mit Hersteller-Firewalls wurde **nicht** aufgebaut. Die Skripte arbeiten als root unter `/tmp/fw22`.

## Module

| Nr. | Modul | Zeit | Prüfstand |
|---|---|---|---|
| 01 | [Grundlagen, Sicherheitszielbild und Firewall-Rolle](01-grundlagen-und-firewall-rolle/) | 10,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 02 | [Netzwerkgrundlagen für Firewalling](02-netzwerkgrundlagen-fuer-firewalling/) | 13,12 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 03 | [Regelwerke, Policies und Rule Design](03-regelwerke-policies-und-rule-design/) | 13,12 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 04 | [DMZ-Konzepte und Perimeterdesign](04-dmz-konzepte-und-perimeterdesign/) | 6,56 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 05 | [NAT, Port Forwarding und Publishing](05-nat-port-forwarding-und-publishing/) | 9 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 06 | [Zonen, Segmentierung und Zero-Trust-Bezug](06-zonen-segmentierung-und-zero-trust-bezug/) | 6,56 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 07 | [VPN, Remote Access und Site-to-Site-Kopplung](07-vpn-remote-access-und-site-to-site/) | 11,25 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 08 | [Next-Generation Firewall und Security Services](08-next-generation-firewall-und-security-services/) | 6,56 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 09 | [Services in der DMZ und Publishing-Patterns](09-services-in-der-dmz-und-publishing-patterns/) | 6,56 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 10 | [Cloud, Container und hybride Firewall-Modelle](10-cloud-container-und-hybride-firewall-modelle/) (Priorität 2) | 6,56 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 11 | [Monitoring, Logging und Traffic-Analyse](11-monitoring-logging-und-traffic-analyse/) | 9 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 12 | [High Availability, Performance und Skalierung](12-high-availability-performance-und-skalierung/) | 9,75 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 13 | [Change Management, Compliance und Audit](13-change-management-compliance-und-audit/) | 11,25 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 14 | [Praxislabs und typische Fehlerbilder](14-praxislabs-und-typische-fehlerbilder/) | 6 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |
| 15 | [Automation, Migration, Kosten und Roadmap](15-automation-migration-kosten-und-roadmap/) (Priorität 2) | 10,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS. |

Summe 136,31 Stunden.

## Weitere Dateien

- [werkzeuge-einrichten.md](werkzeuge-einrichten.md): benötigte Werkzeuge für das Linux-Labor.
- [befehle-nicht-bestaetigt.md](befehle-nicht-bestaetigt.md) und [lehrplan-korrekturen.md](lehrplan-korrekturen.md).
- Seit dem 18.12.2026 hat jedes Modul „Hintergrund“ und „Schritt für Schritt“ mit der Kennzeichnung ausgeführt oder nicht ausgeführt je Aufgabe.

## Aufbau eines Moduls

Ordner `NN-kurzname/` mit `README.md`, der Übung `NN.1-….md` (Lernziele, Voraussetzungen, Grundbegriffe, Aufgaben, Hinweise, Kontrollfragen, einklappbare Musterlösung, Erweiterungen, Quellen), den Skripten und Beispieldaten des Moduls und einem Ordner `beispiele/` mit den echten Ausgaben der Läufe. Die Skripte der Module liegen im jeweiligen Modulordner und binden `../lab.sh` ein. Benötigt: Bash, iproute2, nftables, conntrack, tcpdump, nmap, nginx, haproxy, dnsmasq, swaks, OpenVPN, OpenSSL, Suricata, keepalived, curl, Python 3 mit PyYAML, ansible-core, Graphviz (siehe `befehle-nicht-bestaetigt.md`).

## Hinweise

- Alle Namen, Adressen und Schlüssel sind erfunden (Laborwerte).
- Die Skripte arbeiten unter `/tmp/fw22` und räumen am Ende auf; nie auf einem Produktivsystem ausführen.
- Die Ausgaben stammen aus dem Cloud-Container; Adressen, Zähler und Zeiten weichen ab.

## Lizenz

- Skripte: MIT, siehe [`LICENSE`](LICENSE)
- Texte: CC BY 4.0, siehe [`LICENSE-DOCS.md`](LICENSE-DOCS.md)

*Lizenz: Text CC BY 4.0, Skripte MIT, siehe `LICENSE-DOCS.md` und `LICENSE` im Kursordner. Alle Personen, Firmen, Zahlen und Termine sind frei erfunden. Ubuntu ist eine Marke von Canonical Ltd.; Linux ist eine Marke von Linus Torvalds; weitere genannte Produkt- und Firmennamen sind Marken der jeweiligen Inhaber; dieses Dokument steht in keiner Verbindung zu diesen Herstellern und enthält keine Prüfungsfragen.*
