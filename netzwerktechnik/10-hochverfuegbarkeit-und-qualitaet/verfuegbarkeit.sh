#!/usr/bin/env bash
# Modul 10: Hochverfügbarkeit, Redundanz und Qualität. Echt: Spanning Tree auf Linux-Bridges (Dreieck, Wurzelwahl, Umschalten), VRRP mit keepalived (virtuelle Adresse, Ausfall des Master), Bandbreitenbegrenzung mit tc tbf, Verfügbarkeitsrechnung. LACP/Bonding sind im Container nicht verfügbar und werden als Hash-Modell in Python gezeigt (nicht ausgeführt).
. "$(dirname "$0")/../lab.sh"
lab_up
step "1. Spanning Tree: ein Dreieck aus drei Switches würde ohne STP eine Schleife bilden"
ns_up nta ntb ntc ntha nthb
for n in nta ntb ntc; do ip -n $n link add br0 type bridge stp_state 1 forward_delay 400 max_age 600 hello_time 100; done
ip -n nta link set br0 type bridge priority 4096; ip -n ntb link set br0 type bridge priority 8192; ip -n ntc link set br0 type bridge priority 32768
link nta ab ntb ba; link ntb bc ntc cb; link ntc ca nta ac
link ntha h0 nta ha; link nthb h0 ntc hc
for pair in "nta ab" "nta ac" "nta ha" "ntb ba" "ntb bc" "ntc cb" "ntc ca" "ntc hc"; do set -- $pair; ip -n $1 link set $2 master br0; done
for n in nta ntb ntc; do ip -n $n link set br0 up; done
ip -n ntha addr add 10.23.100.11/24 dev h0; ip -n nthb addr add 10.23.100.12/24 dev h0
sleep 12
rid() { echo "eigene ID $(ip -n $1 -d link show br0 | grep -oE 'bridge_id [^ ]+' | cut -d' ' -f2), Wurzel $(ip netns exec $1 cat /sys/class/net/br0/bridge/root_id)"; }; export -f rid
run "for n in nta ntb ntc; do echo -n \"\$n: \"; rid \$n; done"
echo "Die Brücke mit der niedrigsten ID (Priorität zuerst, dann MAC) wird Wurzel: nta (Priorität 4096)."
run "for n in nta ntb ntc; do ip netns exec \$n bridge link show | awk -v n=\$n '{split(\$2,a,\"@\"); print n, a[1], \$(NF-4)\" \"\$(NF-3)}' | sed 's/ priority//'; done | sed -E 's/ state//'"
run "IN ntha ping -c2 -W2 10.23.100.12 | grep transmitted"
echo "Genau ein Port im Dreieck ist gesperrt (blocking): so entsteht ein Baum ohne Schleife."
step "2. Ausfall der Verbindung zur Wurzel: Umschaltzeit messen"
(IN ntha ping -i 0.2 -c 100 -W1 10.23.100.12 > pingstp.txt 2>&1 &); sleep 2; ip -n nta link set ac down; sleep 22
run "grep -E 'transmitted' pingstp.txt | sed -E 's/, time.*//'"
run "grep -c 'bytes from' pingstp.txt | sed 's/^/Antworten: /'"
echo "Während des Umschaltens (Port wechselt von blocking über listening und learning nach forwarding) gehen Pakete verloren: verlorene Pakete x 0,2 s ergibt die Dauer, hier in der Größenordnung von 2 x forward_delay (2 x 4 s). Mit den Standardwerten (15 s) wären es bis zu 30 s und mehr (mit max_age bis etwa 50 s). Rapid STP (RSTP) schaltet deutlich schneller."
ip -n nta link set ac up
step "3. Warum STP nötig ist: ohne STP vervielfacht eine Schleife einen einzigen Broadcast (eigenes Dreieck ohne STP, nur kurz)"
ns_up ntl1 ntl2 ntl3 ntlh
for n in ntl1 ntl2 ntl3; do ip -n $n link add br0 type bridge stp_state 0; done
link ntl1 x12 ntl2 x21; link ntl2 x23 ntl3 x32; link ntl3 x31 ntl1 x13; link ntlh xh0 ntl1 x1h
for pair in "ntl1 x12" "ntl1 x13" "ntl1 x1h" "ntl2 x21" "ntl2 x23" "ntl3 x32" "ntl3 x31"; do set -- $pair; ip -n $1 link set $2 master br0; done
for n in ntl1 ntl2 ntl3; do ip -n $n link set br0 up; done
ip -n ntlh addr add 10.23.103.11/24 dev xh0
(IN ntl2 timeout 2 tcpdump -i x21 -nn -c 3000 -w loop.pcap >/dev/null 2>&1 &); sleep 0.5
IN ntlh ping -c1 -W1 10.23.103.250 >/dev/null 2>&1
sleep 2.5
for n in ntl1 ntl2 ntl3; do ip -n $n link set br0 down; done
run "tcpdump -nn -r loop.pcap 2>/dev/null | wc -l | awk '{print (\$1 >= 3000) ? \"Rahmen auf einem Port innerhalb von 2 s: Obergrenze des Mitschnitts (3000) erreicht, der Verkehr wäre weiter gewachsen\" : \"Rahmen im Mitschnitt: \" \$1}'"
echo "Schon die wenigen Broadcast- und Multicast-Rahmen, die beim Hochfahren der Bridges und des Hosts entstehen (im Mitschnitt sind IGMP-Meldungen sichtbar), kreisen im Dreieck und vervielfachen sich bei jedem Umlauf. Der Mitschnitt ist auf 3000 Rahmen begrenzt; danach wurde das Dreieck abgeschaltet. Mit STP (Abschnitt 1) bleibt ein Port gesperrt und die Schleife entsteht nicht."
step "4. VRRP mit keepalived: zwei Router teilen sich die virtuelle Adresse 10.23.101.1"
ns_up ntr1 ntr2 ntcl ntsw
ip -n ntsw link add br0 type bridge; ip -n ntsw link set br0 up
link ntr1 e0 ntsw p1; link ntr2 e0 ntsw p2; link ntcl e0 ntsw p3
for p in p1 p2 p3; do ip -n ntsw link set $p master br0; done
ip -n ntr1 addr add 10.23.101.2/24 dev e0; ip -n ntr2 addr add 10.23.101.3/24 dev e0; ip -n ntcl addr add 10.23.101.50/24 dev e0
for r in 1 2; do
  prio=$([ $r = 1 ] && echo 150 || echo 100)
  cat > ka$r.conf <<C
global_defs { router_id R$r
  vrrp_skip_check_adv_addr }
vrrp_instance LAN {
  state BACKUP
  interface e0
  virtual_router_id 51
  priority $prio
  advert_int 1
  virtual_ipaddress { 10.23.101.1/24 }
}
C
  ip netns exec ntr$r keepalived -n -f $W/ka$r.conf -p $W/ka$r.pid -r $W/vrrp$r.pid >$W/ka$r.log 2>&1 &
  echo $! > $W/kastart$r.pid
done
sleep 6
run "for r in 1 2; do ip -n ntr\$r -4 addr show e0 | grep -c 10.23.101.1/ | sed \"s/^/Router \$r hat die virtuelle Adresse (1 = ja): /\"; done"
run "IN ntcl ping -c1 -W1 10.23.101.1 | grep transmitted"
echo "--- Ausfall des Master (die Schnittstelle von Router 1 geht aus):"
(IN ntcl ping -i 0.2 -c 40 -W1 10.23.101.1 > pingvrrp.txt 2>&1 &); sleep 2; ip -n ntr1 link set e0 down; sleep 9
run "grep -E 'transmitted' pingvrrp.txt | sed -E 's/, time.*//'"
run "ip -n ntr2 -4 addr show e0 | grep -c 10.23.101.1/ | sed 's/^/Router 2 hat die virtuelle Adresse (1 = ja): /'"
echo "Der Backup-Router übernimmt nach drei ausgebliebenen Advertisements (hier etwa 3 s plus Skew). Verlorene Pakete x 0,2 s ergibt die Obergrenze der Unterbrechung."
step "5. Bandbreitenbegrenzung (QoS-Baustein Traffic Shaping) mit tc tbf"
ns_up ntq1 ntq2; link ntq1 q0 ntq2 q1; ip -n ntq1 addr add 10.23.102.1/24 dev q0; ip -n ntq2 addr add 10.23.102.2/24 dev q1
cat > durchsatz.py <<'P'
import socket, sys, time
# Der Empfänger misst die Rate selbst: von der ersten bis zur letzten Datenübertragung (Sender schickt 4 MB)
if sys.argv[1] == 'server':
    s = socket.socket(); s.setsockopt(1, 2, 1); s.bind(('10.23.102.2', 5001)); s.listen(1); c, _ = s.accept()
    n = 0; t0 = None
    while True:
        d = c.recv(65536)
        if not d: break
        if t0 is None: t0 = time.time()
        n += len(d)
    print('%.1f' % (n * 8 / (time.time() - t0) / 1e6))
else:
    s = socket.create_connection(('10.23.102.2', 5001)); s.sendall(b'x' * 4_000_000); s.close()
P
messen() { rm -f out.txt; (IN ntq2 python3 durchsatz.py server > out.txt &); sleep 1; IN ntq1 python3 durchsatz.py client; for i in $(seq 20); do [ -s out.txt ] && break; sleep 1; done; echo "$(cat out.txt) Mbit/s"; }; export -f messen
run "messen | awk '{print (\$1 > 100) ? \"ohne Begrenzung: deutlich über 100 Mbit/s\" : \"ohne Begrenzung: \" \$0}'"
IN ntq1 tc qdisc add dev q0 root tbf rate 10mbit burst 32kbit latency 400ms
run "IN ntq1 tc qdisc show dev q0 | sed -E 's/ limit [0-9]+b//'"
run "messen | awk '{v=\$1; print (v>=8 && v<=11) ? \"mit tbf 10 Mbit/s: gemessen im erwarteten Bereich 8-11 Mbit/s\" : \"mit tbf: ausserhalb des Erwartungsbereichs: \" \$0}'"
echo "tbf (Token Bucket Filter) begrenzt die Senderate; Priorisierung mehrerer Klassen (z. B. Sprache vor Daten) wäre mit prio oder htb möglich und wurde hier nicht ausgeführt."
step "6. Link-Bündelung (LACP): Verteilung nach Hash, ein Fluss bleibt auf einer Leitung (Modell, Bonding im Container nicht verfügbar)"
python3 - <<'P'
import hashlib, collections
def link(src, dst, sport, dport, n=2):
    h = hashlib.sha256(('%s|%s|%d|%d' % (src, dst, sport, dport)).encode()).digest()[0]
    return h % n
anz = collections.Counter(link('10.0.0.1', '10.0.1.1', 40000 + i, 443) for i in range(1000))
print('1000 verschiedene Flüsse auf 2 Leitungen verteilt:', dict(sorted(anz.items())))
print('Derselbe Fluss landet immer auf derselben Leitung:', len(set(link('10.0.0.1', '10.0.1.1', 40000, 443) for _ in range(100))) == 1)
print('Folge: ein einzelner Fluss nutzt nie mehr als eine Leitung; 2 x 1 Gbit/s ergeben für EINEN Download weiter 1 Gbit/s.')
P
step "7. Verfügbarkeit berechnen: Reihen- und Parallelschaltung (Rechenbeispiel)"
python3 - <<'P'
def minuten(a): return (1 - a) * 365 * 24 * 60
a = 0.999
print('Einzelnes Gerät %.1f %% -> Ausfall pro Jahr: %.0f Minuten' % (a*100, minuten(a)))
print('Zwei Geräte in Reihe (beide nötig): %.4f %% -> %.0f Minuten' % (a*a*100, minuten(a*a)))
par = 1 - (1 - a)**2
print('Zwei Geräte parallel (eines genügt): %.4f %% -> %.1f Minuten' % (par*100, minuten(par)))
print('Annahme: unabhängige Ausfälle; gemeinsame Ursachen (Strom, Software-Fehler, Konfiguration) werden damit unterschätzt. Die Werte sind eine Beispielrechnung.')
mtbf, mttr = 8760, 4
print('Aus MTBF %d h und MTTR %d h: Verfügbarkeit = MTBF/(MTBF+MTTR) = %.4f %%' % (mtbf, mttr, mtbf/(mtbf+mttr)*100))
P
