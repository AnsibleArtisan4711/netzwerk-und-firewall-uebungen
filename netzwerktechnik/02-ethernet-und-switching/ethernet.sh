#!/usr/bin/env bash
# Modul 2: Ethernet, Switching und Layer-2-Betrieb. Eine Linux-Bridge als Switch mit drei Hosts: MAC-Lernen und Weiterleitung (bridge fdb), Frame-Aufbau, Broadcast/Multicast, Geschwindigkeit/Duplex (ethtool), MTU-Abweichung, Layer-2-Fehlersuche.
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up nta ntb ntc nts
ip -n nts link add br0 type bridge ageing_time 30000; ip -n nts link set br0 up
for h in a b c; do link nt$h e0 nts p$h; ip -n nts link set p$h master br0; done
ip -n nta addr add 10.23.2.11/24 dev e0; ip -n ntb addr add 10.23.2.12/24 dev e0; ip -n ntc addr add 10.23.2.13/24 dev e0
mac() { ip -n $1 -br link show e0 | awk '{print $3}'; }
step "1. MAC-Lernen: die Bridge lernt Quelladressen und weiß danach, hinter welchem Port ein Host sitzt"
echo "A=$(mac nta)  B=$(mac ntb)  C=$(mac ntc)" | tee macs.txt
run "IN nts bridge fdb show br br0 | grep -v permanent | grep -E '$(mac nta)|$(mac ntb)|$(mac ntc)' | wc -l | sed 's/^/gelernte Einträge vor dem ersten Verkehr: /'"
IN nta ping -c1 -W1 10.23.2.12 >/dev/null
IN ntc ping -c1 -W1 10.23.2.12 >/dev/null
run "IN nts bridge fdb show br br0 | grep -v -E 'permanent|self' | awk '{print \$1, \$3, \$NF}' | sort | sed 's/^/  /'"
echo "Die Zuordnung MAC -> Port (pa, pb, pc) entsteht aus den Quelladressen der Frames, nicht aus Konfiguration."
step "2. Weiterleiten oder Fluten: bekannte Unicast-Ziele gehen nur an einen Port, unbekannte an alle"
(IN ntc tcpdump -i e0 -nn -l -c 3 icmp > c_unicast.txt 2>&1 &) ; sleep 1
IN nta ping -c2 -W1 10.23.2.12 >/dev/null; sleep 1
run "grep -c 'ICMP echo' c_unicast.txt | sed 's/^/ICMP-Pakete A->B, bei C gesehen (bekanntes Ziel, kein Fluten): /'"
ip -n nts link set br0 type bridge ageing_time 0 2>/dev/null; ip -n nts link set br0 type bridge ageing_time 1; sleep 3
(IN ntc tcpdump -i e0 -nn -l -c 3 -Q in icmp > c_flut.txt 2>&1 &) ; sleep 1
IN nta ping -c1 -W1 10.23.2.12 >/dev/null; sleep 1
run "grep -c 'ICMP echo request' c_flut.txt | sed 's/^/Echo-Anfragen A->B, bei C gesehen nach Ablauf der Tabelle (Fluten, wenn B unbekannt): /'"
ip -n nts link set br0 type bridge ageing_time 30000
step "3. Der Ethernet-Frame: Aufbau im Mitschnitt (Ziel-MAC, Quell-MAC, Typ, Länge)"
(IN ntb tcpdump -i e0 -nn -e -XX -c 1 -l icmp > frame.txt 2>&1 &) ; sleep 1; IN nta ping -c1 -W1 10.23.2.12 >/dev/null; sleep 1
run "grep -A2 'ethertype' frame.txt | cut -c1-110"
python3 - <<'P'
import re
t = open('frame.txt').read()
hexs = ''.join(re.findall(r'0x[0-9a-f]{4}:\s+((?:[0-9a-f]{4} ?)+)', t)).replace(' ', '')
b = bytes.fromhex(hexs[:28]); print('Ziel-MAC', b[0:6].hex(':'), '| Quell-MAC', b[6:12].hex(':'), '| Typ', b[12:14].hex(), '(0800 = IPv4)')
P
step "4. Broadcast und Multicast: ARP-Anfrage geht an ff:ff:ff:ff:ff:ff, alle Hosts der Broadcast-Domäne sehen sie"
IN ntc ip neigh flush all 2>/dev/null; IN nta ip neigh flush all
(IN ntc tcpdump -i e0 -nn -e -l -c 1 arp > arp_c.txt 2>&1 &) ; sleep 1; IN nta ping -c1 -W1 10.23.2.12 >/dev/null; sleep 1
run "cut -c1-170 arp_c.txt | grep -E 'ARP|arp' | head -2"
run "IN nta ip -s link show e0 | awk '/RX:/{getline; print \"RX Pakete \"\$2\", multicast \"\$NF}'"
echo "Multicast-MACs beginnen bei IPv4 mit 01:00:5e (Fachwissen, RFC 1112); IPv6 mit 33:33."
step "5. Duplex, Geschwindigkeit, MTU: Werte der Schnittstelle und eine MTU-Abweichung"
run "IN nta ethtool e0 2>&1 | grep -E 'Speed|Duplex|Link detected'"
echo "Virtuelle Ethernet-Paare melden feste Werte; auf echter Hardware zeigen Speed/Duplex die ausgehandelten Werte (Auto-Negotiation)."
ip -n nta link set e0 mtu 9000; ip -n nts link set pa mtu 9000
run "IN nta ping -c1 -W1 -M do -s 4000 10.23.2.12 | tail -2"
echo "Der Host A hat MTU 9000, die Switch-Seite pa auch, aber B und der Port pb stehen auf 1500: Pakete über 1500 Byte werden verworfen, kleine kommen durch."
run "IN nta ping -c1 -W1 -M do -s 1400 10.23.2.12 | grep -E 'bytes from|packet loss'"
ip -n nta link set e0 mtu 1500; ip -n nts link set pa mtu 1500
step "6. Layer-2-Fehlersuche: doppelte IP-Adresse und Schleife erkennen"
ip -n ntc addr add 10.23.2.12/24 dev e0
IN nta ip neigh flush all; IN nta ping -c1 -W1 10.23.2.12 >/dev/null; IN nta ping -c1 -W1 10.23.2.12 >/dev/null
run "IN nta ip neigh show 10.23.2.12 | awk '{print \$1, \$3, \$4, \$5}'"
got=$(IN nta ip neigh show 10.23.2.12 | awk '{print $5}'); echo "Soll: MAC von B ($(mac ntb)); gelernt: $got -> $([ "$got" = "$(mac ntb)" ] && echo "B hat zuletzt geantwortet" || echo "C hat zuletzt geantwortet")."
echo "Bei zwei Antworten auf dieselbe ARP-Anfrage steht im Eintrag nur eine der beiden MACs; welche, hängt vom Zeitpunkt der Antworten ab und kann wechseln. Erkennen: wechselnde ARP-Einträge, 'arping -D' (nicht installiert)."
ip -n ntc addr del 10.23.2.12/24 dev e0
run "IN nts bridge -s fdb show br br0 | grep -E '$(mac ntb)' | head -1 | awk '{print \$1, \$3, \$NF}'"
echo "Läuft ein Frame in einer Schleife, springt dieselbe MAC zwischen Ports (Flapping) und die Broadcast-Zähler steigen sprunghaft; das Gegenmittel ist STP (Modul 10)."
