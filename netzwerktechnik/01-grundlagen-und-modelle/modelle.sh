#!/usr/bin/env bash
# Modul 1: Grundlagen, Netzwerkmodelle und Zielbild. Drei Namensräume (Client, Switch als Bridge, Server): Schichten im Mitschnitt, Kapselung, Client-Server gegen Peer-to-Peer, Dienste mit ss, Fehlersuche entlang der Schichten.
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up ntc nts ntb
ip -n nts link add br0 type bridge; ip -n nts link set br0 up
link ntc c0 nts p1; link ntb b0 nts p2
ip -n nts link set p1 master br0; ip -n nts link set p2 master br0
ip -n ntc addr add 10.23.1.10/24 dev c0; ip -n ntb addr add 10.23.1.20/24 dev b0
step "1. Die Schichten im Mitschnitt: Ethernet, IP, TCP und Anwendung eines HTTP-Aufrufs"
cat > srv.py <<'P'
import http.server, socketserver
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s): s.send_response(200); s.send_header('Content-Length', '5'); s.end_headers(); s.wfile.write(b'hallo')
    def log_message(s, *a): pass
socketserver.TCPServer.allow_reuse_address = True
socketserver.TCPServer(('10.23.1.20', 8080), H).serve_forever()
P
bgstart ntb srv 8080 python3 srv.py
(IN ntb tcpdump -i b0 -nn -e -c 8 -l tcp port 8080 > cap.txt 2>&1 &) ; sleep 1
IN ntc curl -s -o /dev/null http://10.23.1.20:8080/ ; sleep 1
run "sed -E 's/^[0-9:.]+ //' cap.txt | grep -E '^[0-9a-f]{2}:' | head -4 | cut -c1-150"
echo "Zuordnung: Zeile = Schicht 2 (MAC-Adressen, Ethertype 0x0800 = IPv4), dann Schicht 3 (IP-Adressen, Länge), dann Schicht 4 (Ports, TCP-Flags). Der HTTP-Text selbst ist Schicht 7."
step "2. Kapselung: Nutzdaten wachsen mit jedem Kopf (Ethernet 14, IPv4 20, TCP 20 Byte ohne Optionen)"
python3 - <<'P'
nutz = 5
tcp = nutz + 20; ip = tcp + 20; eth = ip + 14
print('Nutzdaten %d Byte -> TCP-Segment %d -> IP-Paket %d -> Ethernet-Frame %d (ohne Präambel und Prüfsumme)' % (nutz, tcp, ip, eth))
print('Mindestgröße Ethernet-Frame ohne FCS: 60 Byte (Auffüllung bei kleinen Paketen)')
P
run "IN ntc ping -c1 -W1 -s 8 10.23.1.20 | grep -E 'bytes from'"
(IN ntb tcpdump -i b0 -nn -c 2 -l icmp -w icmp.pcap >/dev/null 2>&1 &); sleep 1; IN ntc ping -c1 -W1 -s 8 10.23.1.20 >/dev/null; sleep 1
run "tshark -r icmp.pcap -T fields -e frame.len -e eth.type -e ip.len -e icmp.type 2>/dev/null | head -2"
echo "ICMP-Echo mit 8 Byte Nutzdaten: ICMP-Kopf 8 + 8 = 16, IP-Paket 36, Frame 50. Die Auffüllung auf 60 Byte geschieht erst beim Senden; der Mitschnitt zeigt 50."
step "3. Client-Server und Peer-to-Peer: dieselben Rechner in beiden Rollen"
bgstart ntc peer 9000 python3 -c "import socket;s=socket.socket();s.setsockopt(1,2,1);s.bind(('10.23.1.10',9000));s.listen(1);c,a=s.accept();print('Peer C hat Verbindung von',a[0]);c.sendall(b'von C')"
run "IN ntb python3 -c \"import socket;s=socket.create_connection(('10.23.1.10',9000),2);print('B liest:',s.recv(10))\""
echo "Rolle ist keine Eigenschaft des Rechners, sondern der Verbindung: zuerst war B der Server (HTTP), jetzt ist C der Server."
step "4. Dienste im Überblick: wer lauscht auf welchem Port"
run "IN ntb ss -tlnp | awk 'NR==1||/8080/{print \$1,\$4,\$6}'"
echo "Bekannte Ports (Fachwissen, IANA): 22 SSH, 53 DNS, 67/68 DHCP, 80 HTTP, 123 NTP, 443 HTTPS, 161 SNMP."
step "5. Fehlersuche entlang der Schichten: drei eingebaute Fehler"
cat > schichten.sh <<'S'
#!/usr/bin/env bash
# Prüft von unten nach oben: Verbindung, Adresse, Erreichbarkeit, Port, Anwendung. Argument: Namensraum des Clients, Ziel-IP, Port
ns=$1; ziel=$2; port=$3
ip netns exec $ns ip -br link show | awk 'NR==2{print}' | grep -q 'UP' && echo "[1 Bitübertragung/Sicherung] Schnittstelle UP: ok" || { echo "[1] Schnittstelle DOWN -> Kabel, Port, Administrationsstatus prüfen"; exit 1; }
ip netns exec $ns ip -4 -br addr | awk 'NR==2' | grep -q '10.23' && echo "[2 Adressierung] Adresse vorhanden: ok" || { echo "[2] keine IPv4-Adresse -> DHCP oder statische Konfiguration prüfen"; exit 1; }
ip netns exec $ns ping -c1 -W1 $ziel >/dev/null 2>&1 && echo "[3 Netzwerk] Ping zum Ziel: ok" || { echo "[3] Ziel nicht erreichbar -> Gateway, Routen, Firewall prüfen"; exit 1; }
ip netns exec $ns python3 -c "import socket,sys;socket.create_connection(('$ziel',$port),2)" 2>/dev/null && echo "[4 Transport] Port $port offen: ok" || { echo "[4] Port $port geschlossen oder gefiltert -> Dienst und Firewall prüfen"; exit 1; }
ip netns exec $ns curl -s -m 2 http://$ziel:$port/ | grep -q hallo && echo "[7 Anwendung] Antwort erwartet: ok" || echo "[7] Anwendung antwortet falsch"
S
chmod +x schichten.sh
echo "-- gesund"; ./schichten.sh ntc 10.23.1.20 8080
echo "-- Fehler A: Dienst gestoppt"; kill $(cat srv.pid); sleep 0.5; ./schichten.sh ntc 10.23.1.20 8080
echo "-- Fehler B: falsche Adresse am Server"; ip -n ntb addr del 10.23.1.20/24 dev b0; ip -n ntb addr add 10.23.1.99/24 dev b0; ./schichten.sh ntc 10.23.1.20 8080
echo "-- Fehler C: Schnittstelle des Clients down"; ip -n ntc link set c0 down; ./schichten.sh ntc 10.23.1.20 8080
