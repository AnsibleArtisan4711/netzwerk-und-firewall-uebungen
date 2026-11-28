# Anmerkungen zum Lehrplan A22

Beim Ausarbeiten und Testen aufgefallene Punkte. Der Lehrplan folgt dem Excel-Lehrplan; Rahmen (Module, Prioritäten, UE je Modul) sind **nicht** verändert, nur gerundete Einheitenstunden (siehe unten).

| Nr. | Modul | Befund | Vorschlag |
|---|---|---|---|
| 1 | alle | **Ausführung:** Die Skripte liefen im Cloud-Container (Ubuntu 24.04.5, root, ohne systemd als Init, ohne KVM, ohne IPv6), nicht auf Firewall-Hardware. Zonen und Hosts sind Namensräume mit virtuellen Ethernet-Paaren. Teile mit Inline-IPS, IPsec, Zustandsabgleich, Cloud, Kubernetes, SIEM und Herstellerprodukten sind Rechnung oder Modell und **nicht ausgeführt**. | Auf echter Hardware oder im Herstellerlabor wiederholen. |
| 2 | alle | **Stunden:** Das Excel-Blatt summiert sich auf 181,75 UE (15 Module). Die „h“-Angaben sind als Unterrichtseinheiten zu 45 Minuten gelesen. Einige Einheitenstunden haben mehr als zwei Nachkommastellen (z. B. 1,09375); sie sind kumuliert auf zwei Stellen gerundet, damit die Einheiten die Modulsumme ergeben. Modul- und Kurssummen sind unverändert. | Bei Bedarf im Excel angleichen. |
| 3 | alle | **Einheitentitel:** Die Titel im Excel sind schematisch formuliert (Name plus immer derselbe Zusatz). Der Lehrplan zeigt sie gekürzt; die Aufgaben konkretisieren sie. Einige Titel passen nur lose zum Inhalt (z. B. „Reverse Proxy Bezug“, „Hairpin NAT Bezug“, „Ansible und Terraform Bezug“): Sie sind als Fachwissen erwähnt und nicht in vollem Umfang ausgeführt. Einige Einheitennamen wiederholen sich (z. B. „Zero Trust Bezug“ in Modul 6 und 7, „Jump Hosts und Bastionen“). | Titel im Excel präzisieren oder bestätigen. |
| 4 | alle | **Quellen:** Es wurde keine externe Quelle gelesen. Normen, Hersteller- und Cloud-Angaben sind Fachwissen und nicht bestätigt; Preise und Kosten sind erfunden. | Vor Nutzung im Unterricht aktuelle Quellen lesen. |
| 5 | alle | **Prioritäten:** Unverändert aus dem Excel: Priorität 1 sind die Module 1 bis 9 und 11 bis 14 (159 UE), Priorität 2 die Module 10 und 15 (22,75 UE). | – |
| 6 | alle | **Sicherheit:** Die Übungen enthalten Scans, Angriffsmuster und ein Zugriffsmodell nur gegen eigene Laborrechner. Nicht auf fremden Systemen oder Produktivnetzen anwenden. | – |
| 7 | 02 | **ICMP und Path-MTU:** Das Verwerfen der ICMP-Meldung wurde auf dem Sender nachgestellt, weil die Prüfung der MTU vor dem Forward-Hook liegt; ein Verwerfen auf dem Firewall-Forward-Hook würde die Meldung hier nicht aufhalten. | Am echten Gerät prüfen. |
| 8 | 05 | **br_netfilter:** Im Container ist `br_netfilter` aktiv, sodass Bridge-Verkehr durch die Hooks der Firewall läuft. Die Hairpin- und Isolationsbeispiele nutzen deshalb einen eigenen Switch-Namensraum. | Auf einem System ohne `br_netfilter` wiederholen. |
| 9 | 07 | **IPsec und WireGuard:** strongSwan ist nicht installiert, WireGuard fehlt im Kernel. Schritt 7 ist ein Modell. Die Zertifikate haben eine Laufzeit von 30 Tagen und werden am Ende gelöscht. | IPsec/IKE und WireGuard auf einem Standardsystem prüfen. |
| 10 | 08 | **Inline-IPS:** Die Warteschlange `nfqueue` fehlt im Kernel; IPS ist als Modell beschrieben. Suricata wertet Mitschnitte aus. | IPS im Datenweg am Gerät prüfen. |
| 11 | 10 | **Cloud und Kubernetes:** Kein Konto, kein Cluster; alle Beispiele sind Modelle mit erfundenen Netzen und Regeln. | Mit einem echten Konto und aktueller Dokumentation prüfen. |
| 12 | 12 | **Zeitmessungen und Zahlen:** Umschaltlücke, Anzahl gescheiterter Verbindungen bei Active/Active und Durchsatz schwanken von Lauf zu Lauf; sie sind keine Benchmarks. `conntrackd` ist nicht installiert. | Mit Herstellerangaben und eigenen Messungen am Gerät wiederholen. |
| 13 | 13 | **Kataloge:** Anforderungskatalog und Baseline sind erfunden; das Review nutzt ein festes Datum (2026-11-28). | Gegen echte Normen prüfen. |
| 14 | 15 | **Terraform:** nicht installiert, nicht ausgeführt; Ansible lief lokal gegen `localhost`. | Terraform und Herstellermodule getrennt prüfen. |
