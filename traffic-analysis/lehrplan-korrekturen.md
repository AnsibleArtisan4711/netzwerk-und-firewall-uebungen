# Anmerkungen zum Lehrplan Traffic Analysis (A25)

Beim Ausarbeiten aufgefallene Punkte zur Excel-Vorlage „Lehrplan - Traffic Analysis (Flow & Packet - NetFlow, Wireshark, tcpdump).xlsx“. Die Vorlage hat **22 Module mit 266,75 Stunden** und wurde auf zwölf Module verdichtet, damit der Umfang der übrigen Kurse (108 Unterrichtseinheiten zu 45 Minuten) erreicht wird.

| Nr. | Modul | Befund | Vorschlag |
|---|---|---|---|
| 1 | alle | **Umfang:** Die Vorlage nennt 22 Module und 266,75 Stunden; das ist mehr als doppelt so viel wie die anderen Kurse. Die Modulbeschreibungen enthalten dieselben Themen mehrfach (Flow, Wireshark und tcpdump wurden aus drei Kursen zusammengelegt). | Verdichtung auf zwölf Module; die Zuordnung steht unten. |
| 2 | 1 (alt) → 01 | Grundlagen, Zielbild, Einsatzszenarien enthielt drei Überblicke (Flow, NetFlow, Wireshark/tcpdump) mit 21 Stunden. | zu Modul 01 (Grundlagen und Baseline) zusammengeführt. |
| 3 | 2 → 02 | Netzwerk- und Protokollgrundlagen | Modul 02. |
| 4 | 4, 13 → 03 | Datenquellen und Messpunkte; tcpdump-Praxis | Modul 03. |
| 5 | 7, 11 → 04 | Wireshark-Bedienung und Filter (Display-Filter, Capture-Filter, BPF) | Modul 04; Capture-Filter auch in Modul 03. |
| 6 | 3 → 05 | Flow-Datensätze | Modul 05. |
| 7 | 5, 6 → 06 | NetFlow v5/v9/IPFIX; Exporter und Sampling | Modul 06. |
| 8 | 8, 10 → 07 | Flow-basierte Analyse; Collector und Plattform | Modul 07. |
| 9 | 9, 12, 14 → 08 | Packet-basierte Analyse; Performance und Latenz; TCP-Analyse | Modul 08. |
| 10 | 15 → 09 | Security Traffic Analysis | Modul 09. |
| 11 | 16, 18 → 10 | Applikationsverkehr; VLAN/Trunk/Routing/Firewall-Fehlersuche | Modul 10; VLAN und Trunk nur als Einheit (kein Switch im Labor). |
| 12 | 17, 19 → 11 | Cloud, Datacenter und Hybrid; Dashboards, Reporting, Alerting | Modul 11. |
| 13 | 20, 21, 22 → 12 | Datenschutz und Governance; Automation und APIs; Toolchain, Kosten, Roadmap | Modul 12. |
| 14 | alle | **Prioritäten:** Alle Module bis auf 17, 21 und 22 haben Priorität 1. | Module 11 und 12 (aus 17/19 bzw. 20 bis 22) erhalten Priorität 2, die übrigen 1. |
| 15 | alle | **Kein Laborgerät:** Die Vorlage setzt Router mit Flow-Export, SPAN/TAP und Dashboard-Plattform voraus; ein Labor dafür ist hier nicht vorhanden. Wiederholungen und Verluste lassen sich auf dem Loopback nicht erzeugen (`tc netem` ist im Container nicht verfügbar). | Künstlich erzeugte Mitschnitte (`pcapgen.py`) und selbst gebaute NetFlow-Pakete; echte Geräte stehen als offener Punkt. |
| 16 | alle | **Fachliche Durchsicht:** Die Texte wurden nicht von einer Fachperson durchgesehen; RFCs (NetFlow, IPFIX), Wireshark-Handbuch und Datenschutzrecht wurden nicht gelesen. | Durchsicht durch eine Fachperson. |
