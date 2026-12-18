# Lehrplan: Traffic Analysis (Flow und Paket: NetFlow, Wireshark, tcpdump)

| Eigenschaft | Details |
| :--- | :--- |
| **Zielgruppe** | Netzwerk- und Systemadministratoren, Mitarbeitende im Betrieb und Sicherheitsanalysten (Raum Österreich/EU) |
| **Vorkenntnisse** | Netzwerkgrundlagen (IP, TCP, UDP, DNS), Umgang mit der Linux-Kommandozeile, Grundkenntnisse in Python |
| **Gesamtumfang** | 12 Module, 108 UE (zu 45 Minuten; 81 Stunden) |
| **Fokus-Technologien** | Wireshark/tshark, tcpdump, BPF- und Display-Filter, NetFlow v5/v9, IPFIX, Flow-Auswertung, TCP-Analyse, Sicherheitsanalyse, Datenschutz |
| **Thematische Abgrenzung (Out of Scope)** | Keine Entschlüsselung von TLS-Verkehr, keine Produktschulung für einen Flow-Analyzer oder ein SIEM, keine Netzwerkgeräte-Konfiguration, keine Rechtsberatung. Es wird kein fremdes Netz untersucht. |

## A. Kursübersicht & Metadaten

### 1. Tabellarische Gesamtübersicht (Master-Tabelle)

| Modul-Nr. | Modultitel | Priorität (1/2/3) | Stunden (UE) |
|---|---|---|---|
| 1 | Grundlagen, Zielbild und Baseline | 1 | 9 |
| 2 | Netzwerk- und Protokollgrundlagen für die Analyse | 1 | 9 |
| 3 | Datenquellen, Messpunkte und Mitschnitte mit tcpdump | 1 | 9 |
| 4 | Wireshark/tshark: Analyse-Workflow, Display-Filter und Profile | 1 | 9 |
| 5 | Flow-Datensätze, Felder und Metriken | 1 | 9 |
| 6 | NetFlow, IPFIX, Exporter und Sampling | 1 | 9 |
| 7 | Flow-basierte Analyse, Collector und Kapazität | 1 | 9 |
| 8 | TCP-Analyse, Latenz und Leistung | 1 | 9 |
| 9 | Sicherheitsanalyse und Anomalien im Verkehr | 1 | 9 |
| 10 | Anwendungsverkehr: HTTP, TLS, DNS und Firewall-Fehlersuche | 1 | 9 |
| 11 | Cloud, Hybrid, Dashboards, Berichte und Alarme | 2 | 9 |
| 12 | Datenschutz, Governance, Automation und Roadmap | 2 | 9 |
| **Gesamt** | 12 Module | | **108** |

### 2. Quellen

**Verwendet:** die Excel-Vorlage „Lehrplan - Traffic Analysis (Flow & Packet - NetFlow, Wireshark, tcpdump).xlsx“ (Modul- und Detail-Blatt). **Nicht gelesen:** RFC 3954 und RFC 7011, Wireshark-Benutzerhandbuch, `pcap-filter`-Handbuch, Anbieterdokumentation. Die Aussagen zu Protokollen, NetFlow-v5-Aufbau und Wireshark-Menüs sind Allgemeinwissen; der v5-Aufbau wurde mit dem Dekoder von `tshark` gegengeprüft. Alle Ausgaben stammen aus Läufen im Container.

### 3. Labor-Setup & Rahmenbedingungen

Eine Linux-Umgebung (Ubuntu 24.04 in VM oder WSL) mit `tshark`, `tcpdump`, Python 3, `openssl` und `curl`. Ein privater Hyper-V-Switch ist nicht nötig; alle Mitschnitte stammen vom Loopback oder aus selbst erzeugten Dateien.

## B. Detaillierter Modulaufbau

### Modul 1: Grundlagen, Zielbild und Baseline
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: traffic-Analyse in Fluss-Daten (Flow) und Paketmitschnitt (Packet Capture) einordnen.
  * Nach Abschluss dieses Moduls kann der Lernende: verkehr nach Nord-Süd und Ost-West klassifizieren.
  * Nach Abschluss dieses Moduls kann der Lernende: aus einem Mitschnitt eine Baseline (Normalverhalten) ableiten.
  * Nach Abschluss dieses Moduls kann der Lernende: grenzen der Analyse (Verschlüsselung, Messpunkt, Zeitstempel) benennen.
* **Voraussetzungen:** Netzwerkgrundlagen (IP, TCP, UDP); `tshark`, `tcpdump` und Python 3. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 1.1 | Traffic-Analyse-Überblick: Transparenz, Leistung, Sicherheit | 1 |
| 1.2 | Verkehr und Telemetrie: Flow, Paketmitschnitt, SNMP, Protokolle | 1 |
| 1.3 | Nord-Süd- und Ost-West-Verkehr | 1 |
| 1.4 | Baseline und Normalverhalten | 1.5 |
| 1.5 | Einsatzfälle im Betrieb | 1 |
| 1.6 | Verkehrsquellen und Messpunkte | 1 |
| 1.7 | Analysegrenzen: Verschlüsselung, Messpunkt, Zeit | 1 |
| 1.8 | Fehlersuche der Grundlagen: Datenquelle, Zeitstempel, Pfad | 1.5 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Mitschnitt ansehen:** Erzeuge `basis.pcap` und lies Eckdaten (Paketzahl, Dauer).
2. **Gespräche zählen:** Liste die Gespräche (Conversations) mit Paketen und Bytes.
3. **Richtung klassifizieren:** Ordne Verbindungen Nord-Süd oder Ost-West zu.
4. **Baseline bilden:** Berechne je Gesprächspartner Mittelwert und Schwelle.
5. **Grenze der Analyse:** Zeige, was bei verschlüsseltem Verkehr sichtbar bleibt.

Die ausgearbeitete Übung mit Schritten steht in `01-grundlagen-zielbild-und-baseline/01.1-grundlagen-zielbild-und-baseline.md`.

#### Kontrollfragen
1. Worin unterscheiden sich Flow-Daten und Paketmitschnitt?
2. Was ist Nord-Süd- und was Ost-West-Verkehr?
3. Wozu braucht man eine Baseline?
4. Was bleibt bei TLS-Verkehr sichtbar?

---

### Modul 2: Netzwerk- und Protokollgrundlagen für die Analyse
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: einen IPv4-Kopf von Hand aus den Bytes eines Mitschnitts lesen.
  * Nach Abschluss dieses Moduls kann der Lernende: den TCP-Dreiwege-Handshake, DNS und ICMP im Mitschnitt zuordnen.
  * Nach Abschluss dieses Moduls kann der Lernende: antwortzeiten (DNS, TCP-Handshake, Ping) aus Zeitstempeln bestimmen.
  * Nach Abschluss dieses Moduls kann der Lernende: protokollhierarchie eines Mitschnitts lesen.
* **Voraussetzungen:** Modul 01.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 2.1 | Ethernet und ARP: Rahmen, MAC-Adressen | 1 |
| 2.2 | IP: Kopf, TTL, Fragmentierung | 1.5 |
| 2.3 | TCP: Handshake, Flags, Folge- und Bestätigungsnummern | 1.5 |
| 2.4 | UDP und ICMP | 1 |
| 2.5 | DNS: Anfrage, Antwort, Antwortzeit | 1 |
| 2.6 | HTTP und TLS im Überblick | 1 |
| 2.7 | Typische Protokollabläufe zeitlich lesen | 1 |
| 2.8 | Fehlersuche: falsche Prüfsumme, fehlende Antworten | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **IP-Kopf von Hand:** Lies Version, Länge, TTL, Protokoll und Adressen des ersten Pakets aus den Bytes.
2. **Protokollhierarchie:** Bestimme die Anteile von TCP, UDP und ICMP.
3. **Handshake:** Bestimme die TCP-Umlaufzeit aus SYN und SYN-ACK.
4. **DNS und Ping:** Bestimme DNS-Antwortzeit, Ping-RTT und TTL der Antwort.
5. **Felder ausgeben:** Gib Adressen, Ports und Flags tabellarisch aus.

Die ausgearbeitete Übung mit Schritten steht in `02-netzwerk-und-protokollgrundlagen/02.1-netzwerk-und-protokollgrundlagen.md`.

#### Kontrollfragen
1. Welche Protokollnummern haben ICMP, TCP und UDP?
2. Wie bestimmt man die RTT aus dem Handshake?
3. Was sagt die TTL der Antwort?
4. Warum kann ein Mitschnitt am Sender „falsche Prüfsummen“ zeigen?

---

### Modul 3: Datenquellen, Messpunkte und Mitschnitte mit tcpdump
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: einen Messpunkt auswählen und begründen.
  * Nach Abschluss dieses Moduls kann der Lernende: mit `tcpdump` live mitschneiden, mit Capture-Filter (BPF) einschränken und in eine Datei schreiben.
  * Nach Abschluss dieses Moduls kann der Lernende: snaplen und Dateirotation einsetzen.
  * Nach Abschluss dieses Moduls kann der Lernende: einen Mitschnitt per Pipe an `tshark` übergeben (lokale Nachbildung eines Remote-Mitschnitts).
* **Voraussetzungen:** Module 01 und 02; Administratorrechte für `tcpdump` (auf dem Loopback).

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 3.1 | Datenquellen: Mitschnitt, Flow, Protokolle, SNMP, Telemetrie | 1 |
| 3.2 | Messpunkte: Endgerät, SPAN, TAP, Router | 1.5 |
| 3.3 | Planung eines Mitschnitts: Ziel, Dauer, Speicher, Erlaubnis | 1 |
| 3.4 | tcpdump: Schalter, Schnittstellen, Ausgabe | 1.5 |
| 3.5 | Capture-Filter (BPF) | 1 |
| 3.6 | Snaplen, Rotation, Ringpuffer | 1 |
| 3.7 | Remote-Mitschnitt mit SSH und Pipe | 1 |
| 3.8 | Fehlerbilder: Paketverluste im Puffer, falscher Messpunkt | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Schnittstellen:** Liste die Schnittstellen auf.
2. **Mitschnitt mit Filter:** Schneide den Verkehr zu Port 8082 mit und zähle die Pakete.
3. **Snaplen:** Vergleiche die Dateigrößen bei vollem und bei gekürztem Snaplen.
4. **Rotation:** Schreibe in mehrere Dateien.
5. **Pipe:** Gib den Mitschnitt direkt an `tshark` weiter.

Die ausgearbeitete Übung mit Schritten steht in `03-messpunkte-und-mitschnitte-mit-tcpdump/03.1-messpunkte-und-mitschnitte-mit-tcpdump.md`.

#### Kontrollfragen
1. Welche Messpunkte gibt es, und was sieht man jeweils?
2. Warum entscheidet der Capture-Filter endgültig?
3. Was bewirkt `-s 64`?
4. Wie funktioniert die Rotation mit `-C` und `-W`?

---

### Modul 4: Wireshark/tshark: Analyse-Workflow, Display-Filter und Profile
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: capture-Filter und Display-Filter unterscheiden.
  * Nach Abschluss dieses Moduls kann der Lernende: mit Display-Filtern Pakete eingrenzen und Felder ausgeben.
  * Nach Abschluss dieses Moduls kann der Lernende: statistiken (Gespräche, Expertenmeldungen) aufrufen.
  * Nach Abschluss dieses Moduls kann der Lernende: einen reproduzierbaren Analyse-Ablauf als Skript festhalten und ein Profil anlegen.
* **Voraussetzungen:** Module 01 bis 03.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 4.1 | Wireshark-Oberfläche: Paketliste, Details, Bytes | 1 |
| 4.2 | Display-Filter: Syntax und Operatoren | 1.5 |
| 4.3 | Capture-Filter und Display-Filter im Vergleich | 1 |
| 4.4 | Statistiken: Conversations, Protokollhierarchie, I/O | 1 |
| 4.5 | Expert Information und Fehlerkennzeichen | 1 |
| 4.6 | Profile, Spalten, Farbregeln | 1 |
| 4.7 | tshark: Feldausgabe und Automatisierung | 1.5 |
| 4.8 | Fehlersuche: Filter ohne Treffer, falsche Version | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Display-Filter:** Filtere nach Protokoll, Adresse und Flags.
2. **Felder ausgeben:** Gib DNS-Namen als Tabelle aus.
3. **Expertenmeldungen:** Lies die Expert-Info-Zusammenfassung des Mitschnitts `retrans.pcap`.
4. **Filterarten vergleichen:** Wende denselben Gedanken als BPF und als Display-Filter an.
5. **Ablauf als Skript und Profil:** Halte den Ablauf in einem Skript fest und lege ein Profil an.

Die ausgearbeitete Übung mit Schritten steht in `04-wireshark-tshark-workflow-und-filter/04.1-wireshark-tshark-workflow-und-filter.md`.

#### Kontrollfragen
1. Worin unterscheiden sich Capture- und Display-Filter?
2. Wie gibt man bestimmte Felder als Tabelle aus?
3. Was zeigt die Expert Information?
4. Wozu dienen Profile?

---

### Modul 5: Flow-Datensätze, Felder und Metriken
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: aus einem Paketmitschnitt Flow-Datensätze (5-Tuple) bilden.
  * Nach Abschluss dieses Moduls kann der Lernende: felder eines Flow-Datensatzes (Pakete, Bytes, Zeiten, Flags) deuten.
  * Nach Abschluss dieses Moduls kann der Lernende: die Wirkung von Active- und Inactive-Timeout zeigen.
  * Nach Abschluss dieses Moduls kann der Lernende: flow-Summen mit dem Mitschnitt gegenprüfen.
* **Voraussetzungen:** Module 01 bis 04; Python 3. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 5.1 | Flow-Konzept: Schlüsselfelder, Richtung | 1 |
| 5.2 | Zähler und Zeitstempel | 1 |
| 5.3 | TCP-Flags im Flow | 1 |
| 5.4 | Active- und Inactive-Timeout | 1.5 |
| 5.5 | Bidirektionale und unidirektionale Flows | 1 |
| 5.6 | Weitere Felder: Schnittstellen, AS, ToS, VLAN | 1 |
| 5.7 | Metriken: Bytes, Pakete, Dauer, Rate | 1.5 |
| 5.8 | Fehlersuche: unvollständige Flows, falsche Zeiten | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Paketliste als CSV:** Exportiere die Felder je Paket.
2. **Flows bilden:** Aggregiere nach 5-Tuple.
3. **Summen prüfen:** Vergleiche Paket- und Bytesummen mit dem Mitschnitt.
4. **Timeouts:** Zerlege einen langen Flow mit Active-Timeout 2 s.
5. **Flags deuten:** Erkenne unvollständige Verbindungen.

Die ausgearbeitete Übung mit Schritten steht in `05-flow-datensaetze-felder-und-metriken/05.1-flow-datensaetze-felder-und-metriken.md`.

#### Kontrollfragen
1. Woraus besteht der Schlüssel eines Flows?
2. Welche Zähler und Zeiten enthält ein Datensatz?
3. Warum können lange Verbindungen mehrere Datensätze erzeugen?
4. Was sagt eine Flag-Summe von nur SYN aus?

---

### Modul 6: NetFlow, IPFIX, Exporter und Sampling
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: netFlow v5, v9 und IPFIX unterscheiden.
  * Nach Abschluss dieses Moduls kann der Lernende: ein NetFlow-v5-Paket aus den Bytes aufbauen und mit `tshark` dekodieren.
  * Nach Abschluss dieses Moduls kann der Lernende: einen Datensatz selbst parsen.
  * Nach Abschluss dieses Moduls kann der Lernende: die Wirkung von Sampling auf Genauigkeit und Sichtbarkeit abschätzen.
* **Voraussetzungen:** Module 01 bis 05; Python 3 (`struct`, `socket`).

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 6.1 | NetFlow v5: Aufbau und Grenzen | 1.5 |
| 6.2 | NetFlow v9 und Templates | 1 |
| 6.3 | IPFIX als Standard | 1 |
| 6.4 | Exporter planen: Router, Switch, Firewall | 1 |
| 6.5 | Collector-Ports und Transport | 1 |
| 6.6 | Sampling und Genauigkeit | 1.5 |
| 6.7 | Datenqualität: Folgenummer, Uhren, Verluste | 1 |
| 6.8 | Fehlersuche: kein Export, falscher Port, Template fehlt | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Paket bauen:** Erzeuge ein NetFlow-v5-Paket mit drei Datensätzen und sende es.
2. **Mit tshark dekodieren:** Schneide den Versand mit und dekodiere ihn als CFLOW.
3. **Selbst parsen:** Lies den Datensatz mit `struct`.
4. **Sampling:** Rechne die Wirkung von 1:10 auf drei Flows nach.
5. **IPFIX und v9:** Ordne Eigenschaften zu (Tabelle).

Die ausgearbeitete Übung mit Schritten steht in `06-netflow-ipfix-exporter-und-sampling/06.1-netflow-ipfix-exporter-und-sampling.md`.

#### Kontrollfragen
1. Wodurch unterscheiden sich NetFlow v5, v9 und IPFIX?
2. Wie ist ein v5-Paket aufgebaut?
3. Wozu dient die Folgenummer?
4. Was geht bei Sampling 1:N verloren, und was bleibt erhalten?

---

### Modul 7: Flow-basierte Analyse, Collector und Kapazität
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: einen minimalen Collector bauen, der Datensätze empfängt und speichert.
  * Nach Abschluss dieses Moduls kann der Lernende: top Talker, Dienste und Gespräche aus Flow-Daten bestimmen.
  * Nach Abschluss dieses Moduls kann der Lernende: eine 95.-Perzentil-Auslastung berechnen.
  * Nach Abschluss dieses Moduls kann der Lernende: speicherbedarf eines Flow-Archivs abschätzen.
* **Voraussetzungen:** Module 05 und 06.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 7.1 | Collector-Aufgaben: Empfang, Prüfung, Speicherung | 1.5 |
| 7.2 | Top Talker, Gespräche, Dienste | 1.5 |
| 7.3 | Standort- und Anwendungsauswertung | 1 |
| 7.4 | Kapazitätsplanung mit Perzentilen | 1.5 |
| 7.5 | Plattformarchitektur: Skalierung, Zeitreihenspeicher | 1 |
| 7.6 | Aufbewahrung und Speicherbedarf | 1 |
| 7.7 | Auswertung vergleichen: Flow gegen Mitschnitt | 1 |
| 7.8 | Fehlersuche: verlorene Pakete, Uhrenabweichung | 0.5 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Collector:** Empfange das NetFlow-v5-Paket aus Modul 06 mit eigenem Collector.
2. **Datenbasis:** Erzeuge 3000 Beispiel-Flows.
3. **Top Talker und Dienste:** Werte nach Bytes aus.
4. **Kapazität:** Berechne das 95. Perzentil der Bitrate.
5. **Speicher:** Schätze den Speicher für 90 Tage.

Die ausgearbeitete Übung mit Schritten steht in `07-flow-analyse-collector-und-kapazitaet/07.1-flow-analyse-collector-und-kapazitaet.md`.

#### Kontrollfragen
1. Welche Aufgaben hat ein Collector?
2. Wie bestimmt man Top Talker und Top-Dienste?
3. Warum nimmt man für Kapazität das 95. Perzentil?
4. Wovon hängt der Speicherbedarf ab?

---

### Modul 8: TCP-Analyse, Latenz und Leistung
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: wiederholungen (Retransmissions), doppelte ACKs und Zero-Window im Mitschnitt erkennen.
  * Nach Abschluss dieses Moduls kann der Lernende: latenz und Jitter aus Ping-Daten berechnen.
  * Nach Abschluss dieses Moduls kann der Lernende: den Durchsatz einer Verbindung bestimmen.
  * Nach Abschluss dieses Moduls kann der Lernende: fehlerbilder der Leistung (Verlust, Empfängerengpass, Serverreaktion) unterscheiden.
* **Voraussetzungen:** Module 02 und 04. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 8.1 | TCP-Verbindungsaufbau und -abbau im Mitschnitt | 1 |
| 8.2 | Retransmissions und Dup ACKs | 1.5 |
| 8.3 | Fenster, Zero-Window, Window Scale | 1.5 |
| 8.4 | Latenz, Jitter, Verlust | 1.5 |
| 8.5 | Durchsatz und Fensterlimit | 1 |
| 8.6 | Serverreaktionszeit gegen Netzzeit | 1 |
| 8.7 | Messpunkt-Effekte: Sender gegen Empfänger | 1 |
| 8.8 | Fehlersuche: MTU, MSS, Prüfsummenabladung | 0.5 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Verlust erkennen:** Finde die Wiederholung und die doppelten ACKs.
2. **Empfängerengpass:** Erkenne Zero-Window und Fensteraktualisierung.
3. **Latenz und Jitter:** Berechne Mittel, Maximum und Jitter.
4. **Durchsatz:** Berechne den Durchsatz aus dem Mitschnitt.
5. **Fensterlimit:** Berechne die Grenze der Rate aus Fenster und RTT.

Die ausgearbeitete Übung mit Schritten steht in `08-tcp-analyse-latenz-und-leistung/08.1-tcp-analyse-latenz-und-leistung.md`.

#### Kontrollfragen
1. Wie unterscheiden sich Zeitüberschreitung und Fast Retransmit?
2. Was bedeutet ein Zero-Window?
3. Wie berechnet man den Jitter?
4. Welche Grenze setzt das Fenster dem Durchsatz?

---

### Modul 9: Sicherheitsanalyse und Anomalien im Verkehr
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: port-Scans (vertikal und horizontal) in Mitschnitten und Flows erkennen.
  * Nach Abschluss dieses Moduls kann der Lernende: regelmäßige Rückmeldungen (Beaconing) an der Gleichmäßigkeit der Abstände erkennen.
  * Nach Abschluss dieses Moduls kann der Lernende: auffälligen Datenabfluss am Verhältnis von gesendeten zu empfangenen Bytes erkennen.
  * Nach Abschluss dieses Moduls kann der Lernende: verdächtige DNS-Namen an Länge und Zufälligkeit (Entropie) erkennen und Fehlalarme einschätzen.
* **Voraussetzungen:** Module 04, 05 und 07. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 9.1 | Scans erkennen: SYN ohne Antwort, Ports und Hosts | 1.5 |
| 9.2 | Beaconing und Steuerverkehr | 1.5 |
| 9.3 | Datenabfluss und Verhältnis hinaus/herein | 1 |
| 9.4 | DNS-Missbrauch: lange Namen, Entropie | 1 |
| 9.5 | Laterale Bewegung: Ost-West auf Verwaltungsports | 1 |
| 9.6 | DDoS-Muster im Flow | 1 |
| 9.7 | Fehlalarme, Ausnahmen, Baseline | 1 |
| 9.8 | Übergabe an die Vorfallsbearbeitung | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Scan:** Zähle Ports und Hosts je Absender mit SYN ohne ACK.
2. **Beaconing:** Berechne Abstände und Variationskoeffizient.
3. **Datenabfluss:** Vergleiche Bytes hinaus und herein je Gespräch.
4. **DNS:** Berechne Länge und Entropie der Namen.
5. **Fehlalarme:** Prüfe die Regeln gegen eine Ausnahmeliste.

Die ausgearbeitete Übung mit Schritten steht in `09-sicherheitsanalyse-und-anomalien/09.1-sicherheitsanalyse-und-anomalien.md`.

#### Kontrollfragen
1. Wie unterscheidet man einen vertikalen von einem horizontalen Scan?
2. Woran erkennt man Beaconing?
3. Warum ist das Verhältnis gesendet zu empfangen aufschlussreich?
4. Wie geht man mit Fehlalarmen um?

---

### Modul 10: Anwendungsverkehr: HTTP, TLS, DNS und Firewall-Fehlersuche
* **Priorität:** 1
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: einen HTTP-Abruf mitschneiden und Methode, Adresse, Statuscode und Antwortzeit auslesen.
  * Nach Abschluss dieses Moduls kann der Lernende: eine TLS-Aushandlung lesen (Version, Chiffre, Servername).
  * Nach Abschluss dieses Moduls kann der Lernende: langsame Dienste an der Serverreaktionszeit erkennen.
  * Nach Abschluss dieses Moduls kann der Lernende: firewall-Verhalten (RST gegen Schweigen) unterscheiden.
* **Voraussetzungen:** Module 02 bis 04. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 10.1 | HTTP im Mitschnitt: Methode, Statuscode, Zeiten | 1.5 |
| 10.2 | Serverreaktionszeit gegen Netzzeit | 1 |
| 10.3 | TLS-Aushandlung: Version, Chiffre, SNI | 1.5 |
| 10.4 | DNS-Verkehr und Fehlerbilder | 1 |
| 10.5 | API-Aufrufe und Abhängigkeiten zwischen Diensten | 1 |
| 10.6 | Firewall- und NAT-Fehlersuche: RST gegen Schweigen | 1.5 |
| 10.7 | VLAN, Trunk und Routing im Mitschnitt | 1 |
| 10.8 | Messpunkte vergleichen | 0.5 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **HTTP mitschneiden:** Rufe zwei Pfade ab und lies Statuscode und Antwortzeit.
2. **TLS lesen:** Lies Version, Chiffre und Servername.
3. **Netz oder Anwendung?:** Vergleiche Netzzeit und Serverreaktionszeit.
4. **DNS:** Werte die DNS-Antworten aus.
5. **RST oder Schweigen:** Unterscheide geschlossene und gefilterte Ports im Mitschnitt.

Die ausgearbeitete Übung mit Schritten steht in `10-anwendungsverkehr-dns-http-tls/10.1-anwendungsverkehr-dns-http-tls.md`.

#### Kontrollfragen
1. Wie unterscheidet man Netz- und Anwendungsverzögerung?
2. Was ist beim TLS-Verkehr sichtbar?
3. Was bedeutet RST, was bedeutet keine Antwort?
4. Woran erkennt man DNS-Probleme im Mitschnitt?

---

### Modul 11: Cloud, Hybrid, Dashboards, Berichte und Alarme
* **Priorität:** 2
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: flow-Protokolle von Cloud-Netzen (Zeilenformat) auswerten.
  * Nach Abschluss dieses Moduls kann der Lernende: kennzahlen (KPIs) aus Flow-Daten berechnen.
  * Nach Abschluss dieses Moduls kann der Lernende: einen Bericht als Markdown-Datei erzeugen.
  * Nach Abschluss dieses Moduls kann der Lernende: eine Schwellenwert-Regel für Alarme formulieren und testen.
* **Voraussetzungen:** Module 05 und 07; Python 3.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 11.1 | Cloud-Flow-Protokolle: Felder, Quellen | 1.5 |
| 11.2 | Container, SDN und hybride Netze | 1 |
| 11.3 | Rechenzentrums-Verkehr: Ost-West, Overlay | 1 |
| 11.4 | Dashboards: Kennzahlen, Zeitreihen | 1.5 |
| 11.5 | Berichte: Aufbau, Zielgruppen | 1 |
| 11.6 | Alarme: Schwellen, Kontext, Tests | 1.5 |
| 11.7 | Anbindung an Überwachung und SIEM | 1 |
| 11.8 | Fehlersuche: fehlende Daten, falsche Zeitzonen | 0.5 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Protokoll erzeugen:** Erzeuge 2000 Zeilen im Format eines Cloud-Flow-Protokolls.
2. **Abgelehnte Verbindungen:** Zähle abgelehnte Verbindungen je Quelle und Port.
3. **Kennzahlen und Bericht:** Erzeuge einen Markdown-Bericht.
4. **Alarmregel:** Teste eine Regel mit zwei Testdaten.
5. **Textdiagramm:** Stelle Bytes je Stunde als Balken dar.

Die ausgearbeitete Übung mit Schritten steht in `11-cloud-hybrid-dashboards-und-alarme/11.1-cloud-hybrid-dashboards-und-alarme.md`.

#### Kontrollfragen
1. Welche Felder enthält ein Cloud-Flow-Protokoll?
2. Wie wertet man abgelehnten Verkehr aus?
3. Wozu gehören Testdaten zu einer Alarmregel?
4. Welche KPIs gehören in einen Verkehrsbericht?

---

### Modul 12: Datenschutz, Governance, Automation und Roadmap
* **Priorität:** 2
* **Zeitaufwand:** 9 UE
* **Überprüfbare Lernziele:**
  * Nach Abschluss dieses Moduls kann der Lernende: iP-Adressen in Mitschnitten und Flows pseudonymisieren.
  * Nach Abschluss dieses Moduls kann der Lernende: aufbewahrungsfristen für Mitschnitte per Skript durchsetzen (erst als Probelauf).
  * Nach Abschluss dieses Moduls kann der Lernende: einen Mitschnitt mit einer Dokumentationsvorlage nachvollziehbar festhalten.
  * Nach Abschluss dieses Moduls kann der Lernende: eine tägliche Auswertung automatisieren und ihre Kosten abschätzen.
* **Voraussetzungen:** Module 01 bis 11. Setze vorher die Variable `KURS` auf den Ordner dieses Kurses (zum Beispiel `KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis`). Die Datei `material/pcapgen.py` erzeugt die Übungs-Mitschnitte.

#### Tabelle „Lerneinheiten laut Lehrplan“
| Einheit | Inhalt | Stunden (UE) |
| :--- | :--- | :--- |
| 12.1 | Datenschutz: Zweck, Datenminimierung, Rechtsgrundlage | 1.5 |
| 12.2 | Pseudonymisierung und Anonymisierung | 1 |
| 12.3 | Aufbewahrung und Löschung | 1 |
| 12.4 | Dokumentation von Mitschnitten | 1 |
| 12.5 | Automatisierung: Skripte, Zeitpläne, Schnittstellen | 1.5 |
| 12.6 | Betriebsprozesse: Wer wertet wann aus, wer reagiert | 1 |
| 12.7 | Kosten und Wirtschaftlichkeit | 1 |
| 12.8 | Roadmap und Kompetenzentwicklung | 1 |

*Summe der Einheiten: 9 UE.*

#### Praxisaufgaben (Hands-on Lab)

1. **Pseudonymisieren:** Ersetze die Adressen in einer Paketliste durch Ersatzwerte.
2. **Aufbewahrung:** Zeige, welche Dateien nach 30 Tagen zu löschen wären.
3. **Dokumentation:** Prüfe eine Mitschnitt-Dokumentation auf Pflichtfelder.
4. **Automation:** Erzeuge einen Tagesbericht per Skript.
5. **Kosten und Roadmap:** Schätze Speicher und plane Ausbaustufen.

Die ausgearbeitete Übung mit Schritten steht in `12-datenschutz-governance-automation-und-roadmap/12.1-datenschutz-governance-automation-und-roadmap.md`.

#### Kontrollfragen
1. Warum sind Mitschnitte datenschutzrelevant?
2. Was leistet Pseudonymisierung, und was nicht?
3. Wozu dient ein Probelauf?
4. Welche Angaben gehören zur Dokumentation eines Mitschnitts?

---
