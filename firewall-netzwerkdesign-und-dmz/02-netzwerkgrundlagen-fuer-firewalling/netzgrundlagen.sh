#!/usr/bin/env bash
# Modul 2: Netzwerkgrundlagen für Firewalling. TCP-Handshake und Flags, UDP und Zustandstabelle, ICMP (Port Unreachable, Path-MTU), Subnetzrechnung, Routing zwischen Zonen mit fehlender Rückroute, Prüfkette für die Fehlersuche.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80
IN fwf nft -f - <<'N'
table inet z {
  chain weiter {
    type filter hook forward priority 0; policy accept;
    ct state new counter
  }
}
N
step "1. TCP: Drei-Wege-Handshake und Verbindungsabbau im Mitschnitt (Flags S, S., ., F, R)"
(IN fwf timeout 5 tcpdump -nn -l -i f_c -c 12 'tcp port 80' > tcp.txt 2>/dev/null &) ; sleep 1
IN fwc python3 tcp.py 10.22.2.10 80 > /dev/null; sleep 1.5
run "sed -E 's/^[0-9:.]+ //; s/, (seq|ack|win|options|length).*//' tcp.txt | head -8"
echo "Flags: S = SYN (Verbindungswunsch), S. = SYN-ACK, . = ACK, P. = Daten, F. = FIN. Die Firewall merkt sich den Zustand je Verbindung (siehe Modul 1)."
step "2. UDP: kein Handshake, die Zustandstabelle rät eine Antwort anhand von Adressen und Ports"
cat > udp.py <<'P'
import socket, sys
if sys.argv[1] == 's':
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind((sys.argv[2], 5300))
    while True:
        d, a = s.recvfrom(100); s.sendto(b'antwort', a)
else:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(1); s.sendto(b'frage', (sys.argv[2], 5300))
    try: print('UDP-Antwort:', s.recvfrom(100)[0].decode())
    except socket.timeout: print('UDP: keine Antwort (verworfen oder niemand lauscht)')
P
(ip netns exec fwd python3 udp.py s 10.22.2.10 > /dev/null 2>&1 & echo $! > udp.pid); sleep 0.5
run "IN fwc python3 udp.py c 10.22.2.10"
run "IN fwf conntrack -L 2>/dev/null | grep 'udp' | grep 5300 | sed -E 's/^udp +[0-9]+ [0-9]+ //; s/ id=[0-9]+//; s/=[0-9]{5}/=N/g'"
echo "UDP hat keine Verbindung; conntrack legt trotzdem einen Eintrag mit Zeitlimit an, damit die Antwort durchgelassen werden kann."
step "3. ICMP: Port Unreachable und Path-MTU-Meldung (Fragmentation needed)"
run "IN fwc python3 -c \"
import socket
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(('10.22.2.10',5999)); s.settimeout(1); s.send(b'x')
try: s.recv(10)
except Exception as e: print('UDP auf geschlossenen Port:', e.strerror)\""
ip -n fwf link set f_o mtu 1400; ip -n fwo link set o0 mtu 1400
run "IN fwc ping -c1 -W2 -M do -s 1400 203.0.113.10 2>&1 | grep -E 'too long|transmitted|mtu' | head -2"
IN fwc nft -f - <<'N'
table inet hostc {
  chain input {
    type filter hook input priority 0; policy accept;
    icmp type destination-unreachable drop
  }
}
N
ip -n fwc route flush cache
run "IN fwc ping -c1 -W2 -M do -s 1400 203.0.113.10 2>&1 | grep -E 'too long|transmitted|mtu' | head -2"
echo "Verwirft eine Firewall auf dem Rückweg (hier die Host-Firewall des Senders) alle ICMP-Fehlermeldungen, erfährt der Sender nie von der zu kleinen MTU: große Übertragungen hängen ohne Fehlermeldung (Black Hole). ICMP-Typen 3 (unreachable) und 11 (time exceeded) gehören deshalb meist erlaubt."
IN fwc nft delete table inet hostc
step "4. IP-Adressierung und Subnetze: Planung der Zonen mit Python (Rechnung)"
python3 - <<'P'
import ipaddress as i
zonen = {'User': '10.22.10.0/24', 'Server': '10.22.20.0/25', 'DMZ': '10.22.30.0/27', 'Management': '10.22.40.0/28', 'Gast': '10.22.50.0/24', 'IoT': '10.22.60.0/26'}
net = {k: i.ip_network(v) for k, v in zonen.items()}
for k, n in net.items(): print('%-11s %-16s Maske %-15s nutzbare Hosts %4d' % (k, n, n.netmask, n.num_addresses - 2))
ok = all(not a.overlaps(b) for x, a in net.items() for y, b in net.items() if x < y)
print('Keine Überschneidungen:', ok)
print('Gehört 10.22.30.40 zur DMZ?', i.ip_address('10.22.30.40') in net['DMZ'], '(DMZ endet bei', net['DMZ'].broadcast_address, ')')
P
step "5. Ports und Dienste: Welche Dienste lauschen, und auf welcher Adresse?"
run "IN fwd ss -ltn | awk 'NR==1 || /:80 /{print \$1, \$4}'"
echo "Wichtig ist die Adresse: 10.22.2.10:80 lauscht nur auf dieser Adresse, 0.0.0.0:80 auf allen. Die Firewall regelt den Weg, der Dienst selbst muss ebenfalls passend gebunden sein."
step "6. Routing zwischen Zonen: ohne Rückroute kommt die Antwort nicht an (häufige Fehlerursache)"
bgstart fwo o80 80 python3 lauscher.py 203.0.113.10 80
run "IN fwc python3 tcp.py 203.0.113.10 80"
ip -n fwo route del 10.22.0.0/16
(IN fwo timeout 4 tcpdump -nn -l -i o0 -c 3 'tcp port 80' > rr.txt 2>/dev/null &); sleep 1
run "IN fwc python3 tcp.py 203.0.113.10 80"
sleep 1; run "sed -E 's/^[0-9:.]+ //; s/, (seq|ack|win|options|length).*//; s/\.[0-9]{5} >/.N >/' rr.txt | sort | uniq -c"
echo "Im Mitschnitt am Ziel kommt das SYN an, aber kein SYN-ACK erreicht den Client: das Ziel kann nicht zurücksenden. Ursache: keine Route zurück ins Netz 10.22.0.0/16."
ip -n fwo route add 10.22.0.0/16 via 203.0.113.1
step "7. Prüfkette für die Fehlersuche (von unten nach oben): Route, Erreichbarkeit, Port, Anwendung"
cat > pruefkette.sh <<'P'
#!/usr/bin/env bash
# pruefkette.sh QUELLE-NS ZIELADRESSE PORT
q=$1; z=$2; p=$3
echo "1 Route:   $(ip -n $q route get $z 2>&1 | head -1 | cut -c1-60)"
if ip netns exec $q ping -c1 -W1 $z >/dev/null 2>&1; then echo "2 Ping:    Antwort"; else echo "2 Ping:    keine Antwort (ICMP gesperrt oder Route/Weg gestört)"; fi
echo "3 Port:    $(ip netns exec $q python3 tcp.py $z $p)"
P
run "bash pruefkette.sh fwc 10.22.2.10 80"
IN fwf nft add rule inet z weiter tcp dport 80 drop
run "bash pruefkette.sh fwc 10.22.2.10 80"
echo "Ping geht, der Port nicht: die Schichten 3 und darunter sind in Ordnung; die Ursache liegt in einer Filterregel für Port 80 oder im Dienst. Gegenprobe: Zähler der Regeln und Mitschnitt auf beiden Seiten der Firewall."
