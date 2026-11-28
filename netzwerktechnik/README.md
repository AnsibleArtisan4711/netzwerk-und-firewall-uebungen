# Netzwerktechnik (A23)

Übungsreihe zur Netzwerktechnik: Modelle und Schichten, Ethernet und Switching, IP-Adressierung und IPv6, Routing, VLANs, Netzwerkdienste, WLAN, Sicherheit, Monitoring, Hochverfügbarkeit, Cloud und Overlay sowie Dokumentation und Automation. 12 Module, 116 Unterrichtseinheiten zu 45 Minuten, davon 2 Module mit Priorität 2 (Vertiefung). Keine Prüfungsfragen. Die Aufgabentexte und Kontrollfragen stammen aus dem Lehrplan A23 (Reihe „Lehrplan-Prompts“, Datei `A23-netzwerktechnik.md`) und sind unverändert; Hinweise, Musterlösungen und Ergänzungen sind Teil der Ausarbeitung und gekennzeichnet.

> **Prüfstand, ehrlich:** **Im Cloud-Container ausgeführt (Ubuntu 24.04.5), nicht auf Netzwerkhardware.** Die Skripte bauen Netze aus Linux-Namensräumen; Funk, 802.1X, LACP, Cloud und SD-WAN sind als Rechnung oder Modell beschrieben. Die Ausgaben in den Ordnern `beispiele/` stammen von echten Läufen dieser Werkzeuge; Herstellerbefehle sind Fachwissen und nicht bestätigt. Es wurde keine externe Quelle gelesen, nur der Excel-Lehrplan. Offene Punkte: [`befehle-nicht-bestaetigt.md`](befehle-nicht-bestaetigt.md); Anmerkungen zum Lehrplan: [`lehrplan-korrekturen.md`](lehrplan-korrekturen.md).

## Umgebung

Es ist kein eigenes Labor vorgegeben; ein Netzwerklabor mit echten Geräten wurde **nicht** aufgebaut. Die Skripte arbeiten als root unter `/tmp/nt23`.

## Module

| Nr. | Modul | Zeit | Prüfstand |
|---|---|---|---|
| 01 | [Grundlagen, Netzwerkmodelle und Zielbild](01-grundlagen-und-modelle/) | 6 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 02 | [Ethernet, Switching und Layer-2-Betrieb](02-ethernet-und-switching/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 03 | [IP-Adressierung, Subnetting und IPv6](03-ip-adressierung-und-ipv6/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 04 | [Routing, Gateways und Pfadsteuerung](04-routing-und-pfadsteuerung/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 05 | [VLANs, Trunks und Segmentierung](05-vlans-und-segmentierung/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 06 | [Dienste DHCP DNS NTP und Verzeichnisintegration](06-netzwerkdienste/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 07 | [Wireless LAN und Access-Netze](07-wlan-und-access-netze/) | 6,75 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 08 | [Netzwerksicherheit, Firewalling und NAC](08-netzwerksicherheit/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 09 | [Monitoring, Logging und Traffic Analysis](09-monitoring-und-logging/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 10 | [High Availability, Redundanz und Performance](10-hochverfuegbarkeit-und-qualitaet/) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 11 | [Cloud, SD-WAN und moderne Netzwerkarchitekturen](11-cloud-sd-wan-und-overlay/) (Priorität 2) | 7,5 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |
| 12 | [Dokumentation, Automation, Migration und Roadmap](12-dokumentation-automation-und-roadmap/) (Priorität 2) | 6,75 h | Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk. |

Summe 87 Stunden.

## Aufbau eines Moduls

Ordner `NN-kurzname/` mit `README.md`, der Übung `NN.1-….md` (Lernziele, Voraussetzungen, Grundbegriffe, Aufgaben, Hinweise, Kontrollfragen, einklappbare Musterlösung, Erweiterungen, Quellen), den Skripten und Beispieldaten des Moduls und einem Ordner `beispiele/` mit den echten Ausgaben der Läufe. Die Skripte der Module liegen im jeweiligen Modulordner und binden `../lab.sh` ein. Benötigt: Bash, iproute2, tcpdump/tshark, Python 3 mit PyYAML und Jinja2, FRRouting, dnsmasq, isc-dhcp-client, dnsutils, chrony, nftables, conntrack, Net-SNMP (snmpd, snmp), rsyslog, keepalived, OpenVPN, OpenSSL, traceroute, ansible-core (siehe `befehle-nicht-bestaetigt.md`).

## Hinweise

- Alle Namen, Adressen und Schlüssel sind erfunden (Laborwerte).
- Die Skripte arbeiten unter `/tmp/nt23` und räumen am Ende auf; nie auf einem Produktivsystem ausführen.
- Die Ausgaben stammen aus dem Cloud-Container; Adressen, MAC-Adressen, Zähler und Zeiten weichen ab.

## Lizenz

- Skripte: MIT, siehe [`LICENSE`](LICENSE)
- Texte: CC BY 4.0, siehe [`LICENSE-DOCS.md`](LICENSE-DOCS.md)

*Lizenz: Text CC BY 4.0, Skripte MIT, siehe `LICENSE-DOCS.md` und `LICENSE` im Kursordner. Alle Personen, Firmen, Zahlen und Termine sind frei erfunden. Ubuntu ist eine Marke von Canonical Ltd.; Linux ist eine Marke von Linus Torvalds; weitere genannte Produkt- und Firmennamen sind Marken der jeweiligen Inhaber; dieses Dokument steht in keiner Verbindung zu diesen Herstellern und enthält keine Prüfungsfragen.*
