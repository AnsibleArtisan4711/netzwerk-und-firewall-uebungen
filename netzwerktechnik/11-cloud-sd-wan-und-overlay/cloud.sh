#!/usr/bin/env bash
# Modul 11: Cloud, SD-WAN und Overlay-Netze. Echt: VXLAN-Overlay über ein geroutetes Underlay (Kapselung im Mitschnitt, MTU), NAT-Gateway und Portfreigabe (nftables) wie bei einem virtuellen Netz mit privatem Subnetz. Modelle in Python mit erfundenen Daten: Routentabelle und Sicherheitsgruppen eines virtuellen Netzes, SD-WAN-Pfadwahl, Kosten. Kein Cloud-Konto, keine echte Cloud-Plattform: nicht ausgeführt.
. "$(dirname "$0")/../lab.sh"
lab_up
step "1. Overlay: zwei Standorte im selben Layer-2-Netz, obwohl dazwischen ein Router liegt (VXLAN, VNI 100)"
ns_up ntsa ntsb ntu ntha nthb
link ntsa u0 ntu u1; link ntsb u0 ntu u2
ip -n ntsa addr add 192.0.2.1/30 dev u0; ip -n ntu addr add 192.0.2.2/30 dev u1; ip -n ntsb addr add 198.51.100.1/30 dev u0; ip -n ntu addr add 198.51.100.2/30 dev u2
ip -n ntsa route add default via 192.0.2.2; ip -n ntsb route add default via 198.51.100.2; fwd ntu
for s in a b; do
  r=$([ $s = a ] && echo 198.51.100.1 || echo 192.0.2.1); l=$([ $s = a ] && echo 192.0.2.1 || echo 198.51.100.1)
  ip -n nts$s link add vx100 type vxlan id 100 local $l remote $r dstport 4789 dev u0
  ip -n nts$s link add br0 type bridge; ip -n nts$s link set vx100 master br0; ip -n nts$s link set vx100 up; ip -n nts$s link set br0 up
done
link ntha h0 ntsa ha; link nthb h0 ntsb hb; ip -n ntsa link set ha master br0; ip -n ntsb link set hb master br0
ip -n ntha addr add 10.23.110.11/24 dev h0; ip -n nthb addr add 10.23.110.12/24 dev h0
run "IN ntha ping -c2 -W2 10.23.110.12 | grep transmitted"
(IN ntu tcpdump -i u1 -nn -c 2 -l -e > vx.txt 2>&1 &); sleep 1; IN ntha ping -c1 -W2 10.23.110.12 >/dev/null; sleep 1
run "grep -E '4789' vx.txt | head -1 | sed -E 's/^[0-9:.]+ //; s/length [0-9]+: //' | cut -c1-200"
run "IN ntu ip route | sed 's/ proto kernel scope link//' | head -2"
echo "Der Router dazwischen sieht nur UDP-Pakete zwischen 192.0.2.1 und 198.51.100.1 (Port 4789); die Adressen der Hosts (10.23.110.x) stecken im Inneren. Beide Hosts liegen im selben /24, obwohl zwei Router-Hops dazwischen liegen."
step "2. Kapselungsaufschlag und MTU: das Overlay hat weniger nutzbare Größe"
run "ip -n ntsa -d link show vx100 | grep -oE 'mtu [0-9]+' | head -1 | sed 's/^/MTU des VXLAN-Geräts: /'"
python3 - <<'P'
print('VXLAN-Kapselung über IPv4: äußeres IP 20 + UDP 8 + VXLAN 8 + inneres Ethernet 14 = 50 Byte zusätzlich')
print('Bei 1500 Byte Underlay-MTU bleiben 1500 - 50 = %d Byte für das innere IP-Paket' % (1500 - 50))
P
run "IN ntha ping -c1 -W2 -M do -s 1400 10.23.110.12 | grep -E 'transmitted'"
run "IN ntha ping -c1 -W2 -M do -s 1472 10.23.110.12 2>&1 | grep -E 'transmitted|too long|Message too long' | head -1"
echo "Ein Paket von 1472 Byte Nutzdaten (1500 Byte IP-Paket) passt nicht durch den Tunnel; ohne DF-Bit würde es fragmentiert, mit DF-Bit wird es verworfen. Eine Bridge erzeugt dabei keine ICMP-Fehlermeldung, deshalb bleibt die Rückmeldung hier aus (ein Router würde „Fragmentation needed“ senden). Gegenmaßnahmen (Fachwissen): MTU im Overlay senken, Underlay auf Jumbo-Frames, MSS-Clamping."
step "3. NAT-Gateway: Geräte im privaten Subnetz erreichen das Internet, von außen sind sie nicht erreichbar"
ns_up ntpriv ntgw ntint
link ntpriv p0 ntgw g0; link ntgw g1 ntint i0
ip -n ntpriv addr add 10.23.111.10/24 dev p0; ip -n ntgw addr add 10.23.111.1/24 dev g0; ip -n ntpriv route add default via 10.23.111.1
ip -n ntgw addr add 203.0.113.1/24 dev g1; ip -n ntint addr add 203.0.113.100/24 dev i0; fwd ntgw
cat > lauscher.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(5)
while True:
    c, a = s.accept(); c.sendall(('Verbindung von ' + a[0] + '\n').encode()); c.close()
P
bgstart ntint web 80 python3 lauscher.py 203.0.113.100 80
echo "--- ohne NAT: der Server im Internet kennt das private Netz nicht, die Antwort findet den Rückweg nicht"
run "IN ntpriv python3 -c \"import socket;print(socket.create_connection(('203.0.113.100',80),2).recv(100).decode().strip())\" 2>&1 | tail -1"
echo "--- mit NAT (Masquerade) und Portfreigabe (DNAT):"
IN ntgw nft -f - <<'N'
table ip nat {
  chain post {
    type nat hook postrouting priority 100;
    oifname "g1" masquerade
  }
  chain pre {
    type nat hook prerouting priority -100;
    iifname "g1" tcp dport 8443 dnat to 10.23.111.10:443
  }
}
N
run "IN ntpriv python3 -c \"import socket;print(socket.create_connection(('203.0.113.100',80),2).recv(100).decode().strip())\" 2>&1 | tail -1"
echo "Mit Masquerade sieht der Server die Adresse des Gateways (203.0.113.1), nicht die private Adresse."
bgstart ntpriv web443 443 python3 lauscher.py 10.23.111.10 443
run "IN ntint python3 -c \"import socket;print(socket.create_connection(('203.0.113.1',8443),2).recv(100).decode().strip())\" 2>&1 | tail -1"
echo "Portfreigabe (DNAT): Verbindungen von außen auf 203.0.113.1:8443 landen bei 10.23.111.10:443; der Dienst im privaten Subnetz hat keine eigene öffentliche Adresse. Ohne diese Regel ist er von außen nicht erreichbar."
run "IN ntgw conntrack -L 2>/dev/null | grep -c 'dport=80 ' | sed 's/^/NAT-Einträge für Port 80 im Gateway: /'"
step "4. Modell eines virtuellen Netzes: Routentabelle und Sicherheitsregeln prüfen (erfundene Daten, nicht in einer Cloud ausgeführt)"
python3 - <<'P'
import ipaddress
routen = [('10.50.0.0/16', 'lokal'), ('10.60.0.0/16', 'Peering zu Netz B'), ('0.0.0.0/0', 'NAT-Gateway')]
def ziel(ip):
    ip = ipaddress.ip_address(ip)
    passend = [(ipaddress.ip_network(n).prefixlen, t) for n, t in routen if ip in ipaddress.ip_network(n)]
    return max(passend)[1]
for ip in ('10.50.3.4', '10.60.1.9', '8.8.8.8'): print('%-10s -> %s' % (ip, ziel(ip)))
regeln = [(100, 'ein', 'tcp', 443, '0.0.0.0/0'), (200, 'ein', 'tcp', 22, '10.50.9.0/24')]
def erlaubt(richtung, proto, port, quelle):
    for prio, r, p, po, q in sorted(regeln):
        if r == richtung and p == proto and po == port and ipaddress.ip_address(quelle) in ipaddress.ip_network(q): return 'erlaubt (Regel %d)' % prio
    return 'verweigert (implizit)'
print('SSH von 10.50.9.7:', erlaubt('ein', 'tcp', 22, '10.50.9.7'))
print('SSH aus dem Internet (203.0.113.9):', erlaubt('ein', 'tcp', 22, '203.0.113.9'))
print('HTTPS aus dem Internet:', erlaubt('ein', 'tcp', 443, '203.0.113.9'))
a, b = ipaddress.ip_network('10.50.0.0/16'), ipaddress.ip_network('10.50.128.0/17')
print('Adressräume 10.50.0.0/16 und 10.50.128.0/17 überschneiden sich:', a.overlaps(b), '- Peering oder VPN zwischen überlappenden Netzen funktioniert nicht')
print('Begriffe sind plattformabhängig; die Rechnung zeigt nur das Prinzip (längster Präfix, Standardverbot).')
P
step "5. SD-WAN-Pfadwahl nach Messwerten (Modell mit erfundenen Messwerten)"
python3 - <<'P'
pfade = {'MPLS': dict(verlust=0.0, rtt=28, jitter=2), 'Internet-A': dict(verlust=0.4, rtt=22, jitter=6), 'LTE': dict(verlust=1.8, rtt=48, jitter=19)}
anwendungen = {'Sprache': dict(verlust=1.0, rtt=150, jitter=30), 'Datensicherung': dict(verlust=5.0, rtt=500, jitter=200)}
kosten = {'MPLS': 3, 'Internet-A': 1, 'LTE': 2}   # relative Kosten, je kleiner desto günstiger
for app, sla in anwendungen.items():
    taugt = [p for p, m in pfade.items() if all(m[k] <= sla[k] for k in sla)]
    wahl = min(taugt, key=lambda p: (kosten[p], pfade[p]['rtt'])) if taugt else 'kein Pfad erfüllt die Anforderung'
    print('%-15s geeignete Pfade: %-28s Wahl (günstigster): %s' % (app, ', '.join(taugt), wahl))
print('Fällt "Internet-A" aus, bleibt für Sprache MPLS; die Pfadwahl folgt Messwerten und Richtlinien, nicht der Routingmetrik allein.')
P
step "6. Kostenrechnung: Datenausgang kostet in der Cloud (erfundene Preise, kein Angebot)"
python3 - <<'P'
preis_gb = 0.08; frei_gb = 100
for gb in (80, 500, 5000):
    print('Ausgehende Daten %5d GB/Monat: Kosten %.2f (Preis je GB %.2f, %d GB frei)' % (gb, max(0, gb - frei_gb) * preis_gb, preis_gb, frei_gb))
print('Preise und Freimengen sind frei erfunden; für echte Planung die aktuelle Preisliste des Anbieters verwenden.')
P
