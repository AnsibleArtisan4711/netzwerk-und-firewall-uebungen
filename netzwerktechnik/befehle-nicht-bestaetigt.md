# Befehle und Aussagen, die nicht bestätigt sind

Prüfliste für den ersten Durchlauf in den Hyper-V-VMs: Befund und Datum eintragen, danach den Hinweis in der Übung entfernen. Legende: **Q** = gegen Quelle gelesen; **L** = im Labor (Container) ausgeführt; **–** = weder noch.

| Modul | Befehl oder Aussage | Status | Nächster Schritt |
|---|---|---|---|
| alle | Aufbau eines Netzwerklabors mit echten Switches, Routern und Zugangspunkten | – | nach Wunsch aufbauen; die Skripte brauchen es nicht |
| alle | Alle **Herstellerbefehle** und **Normangaben** in Aufgaben und Texten (z. B. Switch- und Router-CLI, 802.1X-Konfiguration, WLAN-Controller, Cloud-Konsole, SD-WAN-Portal) | **nicht ausgeführt, nicht bestätigt**; Fachwissen | am Gerät und in der Herstellerdokumentation prüfen |
| 01 | `ip netns`, `ip link/addr`, `tcpdump`, `tshark`, `ss`, `curl`, Python 3 | **echt** ausgeführt (Ubuntu 24.04.5, Container) | Ports und Dienste mit der IANA-Liste vergleichen |
| 02 | `ip link`, `bridge fdb`, `tcpdump`, `ethtool`, `ip neigh` | **echt** ausgeführt; Switch ist eine Linux-Bridge; `ethtool` meldet bei virtuellen Paaren feste Werte; `arping` im Container nicht installiert (nur genannt) | Duplex- und Speed-Aushandlung an echter Hardware prüfen |
| 03 | Python `ipaddress`, `ip addr/route`, `traceroute` | **echt** ausgeführt; **IPv6 nur Rechnung** (Kernel ohne IPv6); IPAM als eigene Python-Prüfung, kein IPAM-Produkt | IPv6 und IPAM-Produkt auf einem anderen System prüfen |
| 04 | FRRouting (`zebra`, `ospfd`, `bgpd`, `vtysh`), `ip route`, `traceroute`, `sysctl` | **echt** ausgeführt (FRR aus `/usr/lib/frr`); Umschaltzeit nur mit abgeschalteter Schnittstelle gemessen; ECMP-Hash ist kernelabhängig | Dead-Intervall, BFD und Routenfilter am Gerät prüfen |
| 05 | `ip link`, `bridge`, `nft`, `tcpdump`, Python (AF_PACKET) | **echt**/**Modell**: Kernelmodul `8021q` und VLAN-Filterung der Bridge **fehlen**; VLANs als getrennte Bridges, Tags von Hand gebaut; Trunk-Port **nicht** ausgeführt; Double-Tagging **nicht** nachgestellt | Trunks, Native VLAN und erlaubte VLANs am Switch prüfen |
| 06 | `dnsmasq` (DHCP, DNS, Relay), `dhclient`, `dig`, `chronyd`, `tshark` | **echt** ausgeführt; Active Directory nur über SRV-Einträge angedeutet (kein Domänencontroller); Zeitserver ohne Referenzuhr | echten Domänencontroller und NTP-Pool/Referenz prüfen |
| 07 | Python (Rechnung), `nft` (Bridge-Familie), `hashlib.pbkdf2_hmac` | **Rechnung**/**Modell**: **kein Funk, keine WLAN-Hardware**; Client-Isolation als Bridge-Filter; PMK mit Testvektor geprüft; Kanal- und Leistungsregeln nicht bestätigt | mit WLAN-Hardware und aktuellen Landesregeln prüfen |
| 08 | `nft`, `ss`, `openvpn` (2.6.19), `openssl`, `tcpdump`, Python | **echt** ausgeführt; **WireGuard nicht verfügbar** (Kernel), stattdessen OpenVPN mit Laborzertifikaten; 802.1X nur **Modell**; Regeln sind Beispiele | WireGuard, 802.1X mit RADIUS und Baselines prüfen |
| 09 | `snmpd`, `snmpget`, `snmpwalk`, `rsyslogd`, `logger`, `conntrack`, `nft`, `tshark` | **echt** ausgeführt; **NetFlow/IPFIX und Monitoring-Produkte nicht ausgeführt**; Messreihen für Alarm und Flapping **erfunden** | Flow-Export und ein Monitoring-System prüfen |
| 10 | Bridge mit STP (`stp_state`), `keepalived`, `tc` (tbf), Python | **echt** ausgeführt mit verkürzten STP-Zeitgebern; **Bonding/LACP nicht verfügbar** (Hash-Modell); Verfügbarkeitsrechnung ist ein Beispiel; Umschaltzeiten einmal gemessen | RSTP/MST, LACP und `htb`/Priorisierung am Gerät prüfen |
| 11 | `ip link add type vxlan`, `nft` (NAT), `conntrack`, `tcpdump`, Python | **echt** für VXLAN und NAT; **Cloud, SD-WAN und Kubernetes nicht ausgeführt**; Modelle und Preise **erfunden** | in einer echten Cloud-Umgebung mit aktuellen Preislisten prüfen |
| 12 | PyYAML, Jinja2, `ansible-playbook` (ansible-core 2.22.0, lokal), Bash | **echt** ausgeführt gegen `localhost`; keine Netzwerkgeräte; Bewertungen und Kosten **erfunden** | Playbooks gegen Testgeräte und ein echtes IPAM/CMDB prüfen |
