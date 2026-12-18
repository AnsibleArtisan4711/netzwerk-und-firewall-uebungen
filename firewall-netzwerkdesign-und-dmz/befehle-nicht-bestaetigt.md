# Befehle und Aussagen, die nicht bestätigt sind

Prüfliste für den ersten Durchlauf in den Hyper-V-VMs: Befund und Datum eintragen, danach den Hinweis in der Übung entfernen. Legende: **Q** = gegen Quelle gelesen; **L** = im Labor (Container) ausgeführt; **–** = weder noch.

| Modul | Befehl oder Aussage | Status | Nächster Schritt |
|---|---|---|---|
| alle | Aufbau eines Labors mit **Hersteller-Firewalls** (z. B. Palo Alto, Fortinet, Check Point, Cisco, Sophos, Juniper) sowie Azure Firewall und AWS-Dienste | – | nach Wunsch aufbauen; die Skripte brauchen es nicht |
| alle | Alle **Herstellerbefehle**, Produktnamen, Normangaben (ISO 27001, BSI, PCI DSS, RFCs) und Preise in Aufgaben und Texten | **nicht ausgeführt, nicht bestätigt**; Fachwissen | am Gerät und in der Herstellerdokumentation prüfen |
| 01 | `nft`, `nmap`, `conntrack`, `ip netns`, Python 3 | **echt** ausgeführt (Ubuntu 24.04.5, Container); ACK-Scan nur im Labor | Rollen und Ziele sind Fachwissen |
| 02 | `tcpdump`, `conntrack`, `ss`, `ip route`, Python `ipaddress` | **echt** ausgeführt; ICMP-Fehler wurde auf dem Sender verworfen, weil die MTU-Prüfung vor dem Forward-Hook liegt | Path-MTU am echten Gerät prüfen |
| 03 | `nft` (Sets, Zähler, `monitor trace`), Python, PyYAML | **echt** ausgeführt; die Regelprüfung in Python ist eine eigene Hilfe | Review durch Menschen bleibt nötig |
| 04 | `nft`, `nginx` 1.24, `swaks`, Python (SMTP-Modell) | **echt** ausgeführt; **kein echter Mailserver**, SMTP-Gateway ist ein Python-Modell; Jump Host nur an der Quelladresse erkannt | echtes Mail-Gateway und Bastion mit Schlüsseln prüfen |
| 05 | `nft` (NAT), `conntrack`, `tcpdump`, Python | **echt** ausgeführt; Hairpin und Asymmetrie mit eigenem Switch-Namensraum, weil `br_netfilter` aktiv ist | NAT-Reihenfolge am Gerät prüfen |
| 06 | `nft` (inet und bridge), Python, bash | **echt** ausgeführt; Zero-Trust-Entscheidung nur **Modell** mit erfundenen Regeln | Produktimplementierungen prüfen |
| 07 | `openvpn` 2.6.19, `openssl`, `nft`, `tcpdump`, Python (TOTP) | **echt** ausgeführt; **IPsec/IKE nur Modell** (strongSwan fehlt); WireGuard nicht verfügbar; TOTP gegen den Testwert aus RFC 6238 geprüft | IPsec mit strongSwan oder Herstellergerät prüfen |
| 08 | `suricata` 7.0.3 (Mitschnitte), `tcpdump`, `openssl`, `curl`, Python | **echt** ausgeführt (nur Auswertung von Mitschnitten); **IPS im Datenweg nur Modell** (`nfqueue` fehlt); TLS-Inspektion mit eigener Labor-CA; User-ID **Modell** | IPS und TLS-Inspektion am Gerät und rechtlich prüfen |
| 09 | `nginx`, `haproxy` 2.8, `dnsmasq`, `curl`, Python | **echt** ausgeführt; **keine WAF** (ModSecurity nicht installiert), Musterfilter nur Idee; Split-DNS auf Port 5353 | WAF-Produkt prüfen |
| 10 | `nft`, Python (Modelle) | **Modell**: **kein Azure, AWS oder Kubernetes** zugänglich; Produktvergleich ist Fachwissen | in einem echten Cloud-Konto prüfen |
| 11 | `nft` (nflog), `conntrack`, `tcpdump`, `suricata`, Python | **echt** ausgeführt; **kein SIEM, kein NetFlow/IPFIX-Export** (Flussdaten als Modell aus conntrack); Aufbewahrungsrechnung erfunden | SIEM und Flow-Export prüfen |
| 12 | `keepalived`, `nft`, `conntrack`, `ip route`, Python | **echt** ausgeführt; **kein `conntrackd`** (Zustandsabgleich nicht ausgeführt); Messzahlen schwanken stark | Zustandsabgleich und echte Durchsatzwerte am Gerät prüfen |
| 13 | `nft`, Python, PyYAML, `sha256sum`, `sysctl` | **echt** ausgeführt; Katalog und Baseline **erfunden** | gegen echte Normen und Herstellervorgaben prüfen |
| 14 | `nft`, `tcpdump`, `ss`, `openvpn`, `keepalived` | **echt** ausgeführt; sieben absichtlich eingebaute Fehler | – |
| 15 | `ansible-playbook` (ansible-core 2.22, lokal), `dot`, `nft` (JSON), Python | **echt** ausgeführt gegen `localhost`; **Terraform nicht installiert**, nicht ausgeführt; Kosten, Aufwände und Nutzen **erfunden** | Terraform und Herstellermodule prüfen |

**Nachtrag 18.12.2026:** Alle 15 Skripte wurden im Cloud-Container erneut ausgeführt (Modul 12 mit eigenem Zeitlimit). Dabei fehlten im frischen Container die Pakete `openvpn`, `bsdextrautils` (`column`), `keepalived` und `ansible-core`; sie wurden für den Lauf nachinstalliert (Modul 12 hing zuvor ohne `keepalived`). Danach entsprachen die Ausgaben `beispiele/` bis auf Port-, Zeit- und Reihenfolgewerte. `conntrackd` ist weiter nicht installiert (Zustandsabgleich nicht ausgeführt). Nicht ausgeführt: Hersteller-Firewalls, IPsec/IKE, Cloud, Kubernetes, SIEM, NetFlow, Terraform, Planungs- und Schreibaufgaben. Es wurde keine externe Quelle gelesen.
