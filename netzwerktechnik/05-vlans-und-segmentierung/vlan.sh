#!/usr/bin/env bash
# Modul 5: Segmentierung mit VLANs. Der Container kennt kein 802.1Q-Gerät und kein VLAN-Filtering der Bridge; deshalb: ein Switch mit je einer Bridge pro VLAN (Access-Ports), 802.1Q-Rahmen von Hand erzeugt und mit tcpdump gelesen, Inter-VLAN-Routing über einen Router mit je einer Schnittstelle pro VLAN, Prüfskript für den VLAN-Plan.
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up nts5 ntha ntb5 ntr5 nthc
for v in 10 20; do ip -n nts5 link add br$v type bridge; ip -n nts5 link set br$v up; done
link ntha h0 nts5 pa; link ntb5 h0 nts5 pb; link nthc h0 nts5 pc; link ntr5 r10 nts5 pr10; link ntr5 r20 nts5 pr20
# VLAN 10: ha und hb, VLAN 20: hc; Router hat je ein Bein in VLAN 10 und 20
for p in pa pb pr10; do ip -n nts5 link set $p master br10; done; for p in pc pr20; do ip -n nts5 link set $p master br20; done
ip -n ntha addr add 10.23.10.11/24 dev h0; ip -n ntb5 addr add 10.23.10.12/24 dev h0; ip -n nthc addr add 10.23.20.11/24 dev h0
ip -n ntr5 addr add 10.23.10.1/24 dev r10; ip -n ntr5 addr add 10.23.20.1/24 dev r20; fwd ntr5
step "1. Broadcast-Domäne: ein ARP-Broadcast erreicht nur die Ports desselben VLANs"
(IN ntb5 tcpdump -i h0 -nn -c1 -l arp > arp_b.txt 2>&1 &); (IN nthc tcpdump -i h0 -nn -l arp > arp_c.txt 2>&1 &); sleep 1
IN ntha ping -c1 -W1 10.23.10.12 >/dev/null; sleep 1
run "grep -c 'who-has' arp_b.txt | sed 's/^/ARP-Anfragen bei hb (VLAN 10): /'"
run "grep -c 'who-has' arp_c.txt | sed 's/^/ARP-Anfragen bei hc (VLAN 20): /'"
echo "hc hört den Broadcast von ha nicht: je VLAN eine eigene Broadcast-Domäne."
step "2. Ohne Router kein Verkehr zwischen den VLANs, mit Router und Standard-Gateway doch"
ip -n ntha route add default via 10.23.10.1; ip -n ntb5 route add default via 10.23.10.1; ip -n nthc route add default via 10.23.20.1
IN ntr5 sysctl -qw net.ipv4.ip_forward=0
run "IN ntha ping -c1 -W1 10.23.20.11 | grep -E 'transmitted'"
IN ntr5 sysctl -qw net.ipv4.ip_forward=1
run "IN ntha ping -c1 -W1 10.23.20.11 | grep -E 'bytes from|transmitted' | head -1"
run "IN ntha traceroute -n -q1 -w1 10.23.20.11 | sed -E 's/ +[0-9.]+ ms//'"
echo "Der Router ist das einzige Bindeglied (TTL sinkt um 1); an ihm lassen sich Regeln zwischen den VLANs durchsetzen."
step "3. Regeln zwischen VLANs: VLAN 20 darf VLAN 10 nur auf Port 443 erreichen (nftables auf dem Router)"
IN ntr5 nft -f - <<'N'
table inet vlanfilter {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "r10" oifname "r20" accept
    iifname "r20" oifname "r10" tcp dport 443 accept
    counter drop
  }
}
N
cat > tcp.py <<'P'
import socket, sys
try:
    socket.create_connection((sys.argv[1], int(sys.argv[2])), 1).close(); print('Port', sys.argv[2], 'offen')
except OSError as e: print('Port', sys.argv[2], 'gesperrt (Zeitüberschreitung)')
P
cat > lauscher.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(5)
while True: s.accept()[0].close()
P
bgstart ntb5 s443 443 python3 lauscher.py 10.23.10.12 443
bgstart ntb5 s80 80 python3 lauscher.py 10.23.10.12 80
run "IN nthc python3 tcp.py 10.23.10.12 443"; run "IN nthc python3 tcp.py 10.23.10.12 80"
run "IN ntha ping -c1 -W1 10.23.20.11 | grep -E 'transmitted'"
run "IN ntr5 nft list chain inet vlanfilter weiter | grep -E 'counter packets' | sed -E 's/ bytes [0-9]+//'"
echo "VLAN 20 erreicht VLAN 10 nur auf 443 (Port 80 wird verworfen, der Zähler steigt), VLAN 10 darf nach VLAN 20; Antworten laufen über ct state established."
step "4. Der 802.1Q-Tag im Mitschnitt: Rahmen von Hand gebaut (Prio 3, VLAN-ID 10), tcpdump liest den Tag"
cat > tag.py <<'P'
import socket, struct, sys
# Aufbau: Ziel-MAC, Quell-MAC, TPID 0x8100, TCI (3 Bit Prio, 1 Bit DEI, 12 Bit VLAN-ID), Ethertype, Daten
def tci(prio, dei, vid): return (prio << 13) | (dei << 12) | vid
def rahmen(tags, ethertype=0x0806):
    f = bytes.fromhex('ffffffffffff') + bytes.fromhex('020000000001')
    for tpid, prio, vid in tags: f += struct.pack('!HH', tpid, tci(prio, 0, vid))
    return f + struct.pack('!H', ethertype) + b'\0' * 46
if __name__ == '__main__':
    ifn = sys.argv[1]; tags = [(int(t.split(':')[0], 16), int(t.split(':')[1]), int(t.split(':')[2])) for t in sys.argv[2:]]
    s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW); s.bind((ifn, 0)); print('gesendet:', s.send(rahmen(tags)), 'Byte')
P
ip -n ntb5 link add t1 type veth peer name t2; ip -n ntb5 link set t1 up; ip -n ntb5 link set t2 up
(IN ntb5 tcpdump -i t2 -nn -e -c1 -l > tag.txt 2>&1 &); sleep 1; IN ntb5 python3 tag.py t1 8100:3:10; sleep 1
run "grep -E 'vlan' tag.txt | sed -E 's/^[0-9:.]+ //' | cut -c1-120"
python3 - <<'P'
import struct
tci = (3 << 13) | (0 << 12) | 10
print('TCI = Prio 3 << 13 | DEI 0 | VLAN-ID 10 = 0x%04x' % tci)
print('Tag = 4 Byte (TPID 0x8100 + TCI): der Tag verlängert den Rahmen; bei MTU 1500 wird aus 1518 Byte (mit FCS) 1522 Byte. Trunk-Ports und Geräte dazwischen müssen das zulassen')
print('Gültige VLAN-IDs 1-4094 (0 und 4095 reserviert): 2^12 = %d Werte, nutzbar %d' % (2**12, 4094))
P
step "5. Doppeltes Tag (Q-in-Q) und VLAN-Hopping: wie ein zweiter Tag im Mitschnitt aussieht"
(IN ntb5 tcpdump -i t2 -nn -e -c1 -l > tag2.txt 2>&1 &); sleep 1; IN ntb5 python3 tag.py t1 88a8:0:100 8100:0:10; sleep 1
run "grep -E 'vlan' tag2.txt | sed -E 's/^[0-9:.]+ //' | cut -c1-150"
echo "Provider-Tag (0x88a8, VLAN 100) außen, Kunden-Tag (0x8100, VLAN 10) innen: so transportieren Provider Kunden-VLANs. Beim Double-Tagging-Angriff schickt ein Angreifer im Native VLAN zwei Tags; der erste Switch entfernt den äußeren (Native), der zweite leitet nach dem inneren weiter. Dieser Angriff wurde hier nicht nachgestellt (kein Trunk-Switch im Container); Gegenmaßnahme: Native VLAN ungenutzt lassen und Access-Ports nie im Native VLAN betreiben."
step "6. VLAN-Plan prüfen: Skript findet doppelte IDs, überlappende Subnetze, falsche Gateways und ungültige IDs"
cat > vlanplan.csv <<'C'
vlan_id,name,subnet,gateway,zweck
1,default,10.23.1.0/24,10.23.1.1,Standard (nicht verwenden)
10,Verwaltung,10.23.10.0/24,10.23.10.1,Administration
20,Server,10.23.20.0/24,10.23.20.1,Server
20,Gaeste,10.23.30.0/24,10.23.30.1,Gaeste
40,Drucker,10.23.20.0/24,10.23.40.1,Drucker
4095,Test,10.23.50.0/24,10.23.50.1,Test
C
cat > vlanplan_pruefen.py <<'P'
#!/usr/bin/env python3
# Prüft einen VLAN-Plan (CSV): ID im Bereich 1-4094, eindeutige IDs, Subnetze ohne Überschneidung, Gateway im eigenen Subnetz, VLAN 1 nicht genutzt.
import csv, ipaddress, sys
fehler = []; ids = {}; netze = []
for z in csv.DictReader(open(sys.argv[1])):
    v = int(z['vlan_id']); n = ipaddress.ip_network(z['subnet']); g = ipaddress.ip_address(z['gateway'])
    if not 1 <= v <= 4094: fehler.append('VLAN %d: ID außerhalb 1-4094' % v)
    if v == 1 and 'nicht' not in z['zweck']: fehler.append('VLAN 1 wird als Nutzdaten-VLAN verwendet')
    if v in ids: fehler.append('VLAN-ID %d doppelt (%s und %s)' % (v, ids[v], z['name']))
    ids[v] = z['name']
    if g not in n: fehler.append('VLAN %d: Gateway %s liegt nicht in %s' % (v, g, n))
    for (v2, n2) in netze:
        if n.overlaps(n2): fehler.append('Subnetz %s (VLAN %d) überschneidet sich mit %s (VLAN %d)' % (n, v, n2, v2))
    netze.append((v, n))
print('\n'.join(fehler) if fehler else 'Plan ohne Befund'); sys.exit(1 if fehler else 0)
P
run "python3 vlanplan_pruefen.py vlanplan.csv; echo Rückgabewert \$?"
