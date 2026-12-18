# Ausstattung für das Firewall-Labor

*Erstellt am 18.12.2026. Die Skripte wurden im Container mit Netzwerk-Namespaces geprüft, nicht in Hyper-V.*

## Was du brauchst

| Was | Wofür |
|---|---|
| ein Linux-Rechner (Ubuntu 24.04 im Test), `root` | alle Module (Namespaces brauchen `root`) |
| Pakete `nftables`, `iptables`, `conntrack`, `tcpdump`, `curl`, `iproute2`, `python3` | Module 1 bis 11 und 13 |
| zusätzlich `ufw` und `firewalld` (mit laufendem D-Bus-Systemdienst und der System-Python) | Modul 12 |
| optional drei Hyper-V-VMs `cl01`, `fw01`, `srv01` an zwei privaten Switches | echtes Labor, im Kurs nicht aufgebaut |

## Vorbereiten

1. Installiere: `sudo apt install nftables iptables conntrack tcpdump curl iproute2 python3 ufw firewalld`. Starte `ufw` und `firewalld` nicht dauerhaft auf einem Rechner, den du noch brauchst.
2. Alle Skripte nacheinander: `sudo bash run_all.sh` im Kursordner. `lab.sh` baut drei Namespaces `p09-cl`, `p09-fw`, `p09-srv` mit `10.0.1.0/24` und `10.0.2.0/24` und entfernt sie am Ende (`lab_down`).
3. **Modul 12 verändert `/etc/ufw` und `/etc/firewalld`:** nur in einem Wegwerf-System ausführen. firewalld braucht dort den D-Bus-Systemdienst (`dbus-daemon --system`).

## Testdaten

Adressen wie `10.0.1.2`, `10.0.2.2` und die Namen `cl01`, `fw01`, `srv01` sind erfunden und gelten nur im Labor.

## Aufräumen

Prüfe nach den Läufen: `ip netns list` (keine `p09-`-Einträge), `ls /tmp | grep p09` (nichts).
