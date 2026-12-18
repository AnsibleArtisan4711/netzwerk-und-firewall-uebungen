# Traffic Analysis (A25): Flow und Paket (NetFlow, Wireshark, tcpdump)

Zwölf Module zur Verkehrsanalyse: Grundlagen und Baseline, Protokolle, Messpunkte und Mitschnitte mit tcpdump, Wireshark/tshark und Filter, Flow-Datensätze, NetFlow/IPFIX und Sampling, Flow-Analyse und Kapazität, TCP-Analyse, Sicherheitsanalyse, Anwendungsverkehr (HTTP, TLS, DNS), Cloud und Berichte, Datenschutz und Automation. Die Excel-Vorlage mit 22 Modulen wurde auf zwölf verdichtet (Zuordnung in [lehrplan-korrekturen.md](lehrplan-korrekturen.md)). Zu jedem Modul gehört eine Übung mit Hintergrund, Grundbegriffen, Aufgaben und nummerierten Schritten (Oberfläche: Wireshark, nach Wissensstand beschrieben; Kommandozeile: `tshark`, `tcpdump`, Python).

> **Prüfstand, ehrlich:** **Die Kommandozeilenbefehle wurden im Cloud-Container ausgeführt** (Ubuntu 24.04, tshark 4.2.2, tcpdump 4.99.4): echte Mitschnitte auf dem Loopback (HTTP, TLS, NetFlow-Paket) und mit `material/pcapgen.py` selbst erzeugte Mitschnitte für Wiederholungen, Scans, Beaconing, Abfluss und DNS. **Nicht ausgeführt:** die Oberfläche von Wireshark (Menüpfade nach Wissensstand genannt), Mitschnitte über SSH, SPAN/TAP, NetFlow/IPFIX auf echten Routern, IPFIX und NetFlow v9 (nur beschrieben), Cloud-Konsolen, Dashboard-Produkte. Die Übungen wurden mit keinem Lernenden erprobt und nicht von einer Fachperson durchgesehen. Offene Punkte: [befehle-nicht-bestaetigt.md](befehle-nicht-bestaetigt.md) und [lehrplan-korrekturen.md](lehrplan-korrekturen.md).

## Umgebung

Eine Linux-Umgebung (Ubuntu 24.04 in VM oder WSL) mit Wireshark-Kommandozeilenwerkzeugen (`tshark`, `capinfos`), `tcpdump`, Python 3, `openssl`, `curl` und Administratorrechten für Mitschnitte auf dem Loopback. Wer die Oberfläche von Wireshark nutzt, öffnet dieselben Mitschnitte dort. Die Übungen setzen die Variable `KURS` auf den Ordner dieses Kurses; die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte. Einrichtung: [werkzeuge-einrichten.md](werkzeuge-einrichten.md).

## Module

| Nr. | Thema | Dauer | Prio | Prüfstand |
|---|---|---|---|---|
| [01](01-grundlagen-zielbild-und-baseline/) | Grundlagen, Zielbild und Baseline | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [02](02-netzwerk-und-protokollgrundlagen/) | Netzwerk- und Protokollgrundlagen für die Analyse | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [03](03-messpunkte-und-mitschnitte-mit-tcpdump/) | Datenquellen, Messpunkte und Mitschnitte mit tcpdump | 6,75 h (9 UE) | 1 | im Container ausgeführt; SSH-Pipe nicht |
| [04](04-wireshark-tshark-workflow-und-filter/) | Wireshark/tshark: Analyse-Workflow, Display-Filter und Profile | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [05](05-flow-datensaetze-felder-und-metriken/) | Flow-Datensätze, Felder und Metriken | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [06](06-netflow-ipfix-exporter-und-sampling/) | NetFlow, IPFIX, Exporter und Sampling | 6,75 h (9 UE) | 1 | im Container ausgeführt; IPFIX/v9 nicht |
| [07](07-flow-analyse-collector-und-kapazitaet/) | Flow-basierte Analyse, Collector und Kapazität | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [08](08-tcp-analyse-latenz-und-leistung/) | TCP-Analyse, Latenz und Leistung | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [09](09-sicherheitsanalyse-und-anomalien/) | Sicherheitsanalyse und Anomalien im Verkehr | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [10](10-anwendungsverkehr-dns-http-tls/) | Anwendungsverkehr: HTTP, TLS, DNS und Firewall-Fehlersuche | 6,75 h (9 UE) | 1 | Kommandozeile im Container ausgeführt; Oberfläche nicht |
| [11](11-cloud-hybrid-dashboards-und-alarme/) | Cloud, Hybrid, Dashboards, Berichte und Alarme | 6,75 h (9 UE) | 2 | mit Python nachgebildet; keine Cloud |
| [12](12-datenschutz-governance-automation-und-roadmap/) | Datenschutz, Governance, Automation und Roadmap | 6,75 h (9 UE) | 2 | im Container ausgeführt; kein Zeitplan |

Summe: 108 Unterrichtseinheiten zu 45 Minuten (81 Stunden). Priorität 1 = Pflicht, 2 = Vertiefung, 3 = bei Zeit. 

## Weitere Dateien

- [lehrplan.md](lehrplan.md): der überarbeitete Lehrplan mit zwölf Modulen.
- [material/pcapgen.py](material/pcapgen.py): erzeugt die Übungs-Mitschnitte (nur Standardbibliothek).
- [werkzeuge-einrichten.md](werkzeuge-einrichten.md): Installation, Regeln, Aufräumen.
- [befehle-nicht-bestaetigt.md](befehle-nicht-bestaetigt.md) und [lehrplan-korrekturen.md](lehrplan-korrekturen.md).

## Aufbau eines Moduls

Ordner `NN-kurzname/` mit `README.md` und der Übung `NN.1-kurzname.md` (Hintergrund, Grundbegriffe, Aufgaben, Schritt für Schritt, Hinweise, Kontrollfragen, Musterlösung eingeklappt, Erweiterungen, Quellen).

## Hinweise

- Alle Adressen und Namen sind erfunden (`192.168.10.0/24`, `198.51.100.0/24`, `203.0.113.0/24`, `example.com`).
- Mitschneiden nur im eigenen Netz oder mit schriftlicher Erlaubnis; Mitschnitte können Kennwörter und personenbezogene Daten enthalten (Modul 12).
- Es wird nichts gescannt; die Scan-Beispiele sind selbst erzeugte Dateien.
- Die Übungen schreiben nur in `~/ta-NN`; jede endet mit „Aufräumen“.

## Lizenz

- **Code** (Beispieldateien und Skripte): [MIT-Lizenz](LICENSE)
- **Texte**: [CC BY 4.0](LICENSE-DOCS.md)
- Wireshark ist eine Marke der Wireshark Foundation, NetFlow eine Marke von Cisco Systems, Inc. Dieses Repository steht in keiner Verbindung zu ihnen.

Autor: AnsibleArtisan4711
