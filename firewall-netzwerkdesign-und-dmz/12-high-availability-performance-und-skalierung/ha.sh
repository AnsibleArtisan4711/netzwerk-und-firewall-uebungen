#!/usr/bin/env bash
# Modul 12: High Availability, Performance und Skalierung. Zwei Firewalls mit VRRP (keepalived, Synchronisationsgruppe), Ausfall im laufenden Betrieb, Verlust des Verbindungszustands, Split Brain, Active/Active mit asymmetrischen Pfaden, Durchsatzmessung, Sitzungsgrenze, Kapazitätsrechnung, Ausfall einer Internetanbindung. conntrackd ist nicht installiert: Zustandsabgleich nicht ausgeführt.
. "$(dirname "$0")/../lab.sh"
lab_up; tools
ns_up fwf1 fwf2 fwsa fwsb fwc fwd
for n in fwsa fwsb; do ip -n $n link add br0 type bridge; ip -n $n link set br0 up; done
link fwf1 e0 fwsa a1; link fwf2 e0 fwsa a2; link fwc e0 fwsa a3
link fwf1 e1 fwsb b1; link fwf2 e1 fwsb b2; link fwd e0 fwsb b3
for p in a1 a2 a3; do ip -n fwsa link set $p master br0; done; for p in b1 b2 b3; do ip -n fwsb link set $p master br0; done
ip -n fwf1 addr add 10.22.1.2/24 dev e0; ip -n fwf2 addr add 10.22.1.3/24 dev e0; ip -n fwc addr add 10.22.1.10/24 dev e0
ip -n fwf1 addr add 10.22.2.2/24 dev e1; ip -n fwf2 addr add 10.22.2.3/24 dev e1; ip -n fwd addr add 10.22.2.10/24 dev e0
ip -n fwc route add default via 10.22.1.1; ip -n fwd route add 10.22.1.0/24 via 10.22.2.1
for n in fwf1 fwf2; do ip netns exec $n sysctl -qw net.ipv4.ip_forward=1; ip netns exec $n nft -f - <<'N'
table inet fw {
  chain input { type filter hook input priority 0; policy accept; }
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    ct state invalid drop
    iifname "e0" oifname "e1" tcp dport { 9000, 9001 } accept
    iifname "e0" oifname "e1" icmp type echo-request accept
  }
}
N
done
for r in 1 2; do
  prio=$([ $r = 1 ] && echo 150 || echo 100)
  cat > ka$r.conf <<C
global_defs { router_id F$r
  vrrp_skip_check_adv_addr }
vrrp_sync_group HA { group { LAN
  SRV } }
vrrp_instance LAN {
  state BACKUP
  interface e0
  virtual_router_id 51
  priority $prio
  advert_int 1
  virtual_ipaddress { 10.22.1.1/24 }
}
vrrp_instance SRV {
  state BACKUP
  interface e1
  virtual_router_id 52
  priority $prio
  advert_int 1
  virtual_ipaddress { 10.22.2.1/24 }
}
C
  ip netns exec fwf$r keepalived -n -l -f $W/ka$r.conf -p $W/ka$r.pid -r $W/vrrp$r.pid >$W/ka$r.log 2>&1 &
  echo $! > $W/kastart$r.pid
done
sleep 7
bgstart fwd s9000 9000 python3 lauscher.py 10.22.2.10 9000
vip() { for r in 1 2; do echo "Firewall $r: LAN-Adresse $(ip -n fwf$r -4 addr show e0 | grep -c '10.22.1.1/') SRV-Adresse $(ip -n fwf$r -4 addr show e1 | grep -c '10.22.2.1/') (1 = hält die virtuelle Adresse)"; done; }
export -f vip
step "1. Active/Passive: beide Firewalls teilen sich zwei virtuelle Adressen, die Synchronisationsgruppe hält sie zusammen"
run "vip"
run "IN fwc python3 tcp.py 10.22.2.10 9000"
echo "Die Clients kennen nur 10.22.1.1 (Standardgateway), der Server nur 10.22.2.1. Firewall 1 (Priorität 150) ist Master. Die Gruppe sorgt dafür, dass beide Adressen immer zusammen wechseln: sonst käme die Anfrage über die eine Firewall und die Antwort über die andere (Modul 5, Schritt 7)."
step "2. Ausfall im laufenden Betrieb: eine bestehende Verbindung sendet jede 0,2 s einen Wert; der Master fällt aus"
cat > strom.py <<'P'
import socket, sys, time
# empfaenger: zaehlt ankommende Werte; sender: sendet alle 0,2 s eine Zeile ueber EINE bestehende Verbindung
if sys.argv[1] == 'e':
    s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[2], 9001)); s.listen(1); c, a = s.accept(); n = 0; letzte = time.time(); luecke = 0
    while True:
        d = c.recv(100)
        if not d: break
        jetzt = time.time(); luecke = max(luecke, jetzt - letzte); letzte = jetzt; n += d.count(b'\n')
        open('empfang.txt', 'w').write('%d %.1f\n' % (n, luecke))
else:
    s = socket.create_connection((sys.argv[2], 9001), 3); t0 = time.time()
    while time.time() - t0 < 22:
        s.sendall(b'wert\n'); time.sleep(0.2)
P
bgstart fwd e9001 9001 python3 strom.py e 10.22.2.10
(IN fwc python3 strom.py s 10.22.2.10 > sender.txt 2>&1 &); sleep 3
ip -n fwf1 link set e0 down; ip -n fwf1 link set e1 down
sleep 7; run "vip"
sleep 2; read n l < empfang.txt
echo "Empfangene Werte bis jetzt: $n, größte Lücke zwischen zwei Werten: $l s"
echo "Alle gesendeten Werte kommen an (TCP wiederholt verlorene Segmente); die Verbindung blieb offen. Mit den Standardeinstellungen von conntrack (nf_conntrack_tcp_loose = 1) nimmt die zweite Firewall eine laufende Verbindung 'mitten im Strom' an: sie sieht Daten ohne vorheriges SYN und führt sie als bestehend. Die Lücke setzt sich aus der Umschaltzeit (drei Advertisements plus Skew) und den wachsenden Wiederholungsabständen von TCP zusammen und ist deshalb länger als die reine Umschaltzeit."
step "3. Verbindungszustand verloren: strenge Prüfung (nf_conntrack_tcp_loose = 0) ohne Abgleich der Sitzungstabelle"
sleep 12
ip -n fwf1 link set e0 up; ip -n fwf1 link set e1 up; sleep 7
for r in 1 2; do ip netns exec fwf$r sysctl -qw net.netfilter.nf_conntrack_tcp_loose=0; done
echo "--- Firewall 1 ist nach dem Wiederanlauf wieder Master (höhere Priorität); neue Verbindung, jetzt mit strenger Prüfung:"
run "vip"
bgstart fwd e9001b 9001 python3 strom.py e 10.22.2.10
(IN fwc python3 strom.py s 10.22.2.10 > sender2.txt 2>&1 &); sleep 3
read n1 l1 < empfang.txt
ip -n fwf1 link set e0 down; ip -n fwf1 link set e1 down; sleep 10
read n2 l2 < empfang.txt
echo "Werte vor dem Ausfall: $n1; 10 s nach dem Ausfall: $n2"
ip -n fwf1 link set e0 up; ip -n fwf1 link set e1 up; sleep 14
read n3 l3 < empfang.txt
echo "Nach der Rückkehr der ersten Firewall: $n3 Werte (die Verbindung läuft über die Firewall weiter, die ihren Zustand noch kennt)"
echo "Während die zweite Firewall den Zustand der Verbindung nicht kennt, werden die Daten als ungültig verworfen: kein Zuwachs bei den empfangenen Werten. Ohne synchronisierte Sitzungstabelle reißen bestehende Verbindungen ab oder hängen, bis sie neu aufgebaut werden. Der saubere Weg ist ein Abgleich der Zustände (z. B. mit conntrackd): er ist in diesem Labor nicht installiert und wurde nicht ausgeführt."
for r in 1 2; do ip netns exec fwf$r sysctl -qw net.netfilter.nf_conntrack_tcp_loose=1; done
step "4. Split Brain: die Firewalls hören einander nicht mehr (VRRP-Verkehr gesperrt), beide halten die virtuelle Adresse"
for r in 1 2; do ip netns exec fwf$r nft add rule inet fw input ip protocol 112 drop; done
ip netns exec fwf1 nft add chain inet fw ausgang '{ type filter hook output priority 0; policy accept; }'; ip netns exec fwf2 nft add chain inet fw ausgang '{ type filter hook output priority 0; policy accept; }'
for r in 1 2; do ip netns exec fwf$r nft add rule inet fw ausgang ip protocol 112 drop; done
sleep 8; run "vip"
for r in 1 2; do ip netns exec fwf$r nft flush chain inet fw input; ip netns exec fwf$r nft flush chain inet fw ausgang; done
sleep 6; run "vip"
echo "Beide Knoten übernehmen, wenn sie einander nicht mehr hören: zwei Geräte mit derselben Adresse, der Verkehr verteilt sich zufällig. Gegenmittel: mehrere unabhängige Verbindungen zwischen den Knoten (Heartbeat), Überwachung der Schnittstellen, ein Dritter als Schiedsrichter. Nach dem Wiederherstellen der Verbindung bleibt nur ein Master."
step "5. Active/Active mit Lastverteilung beim Client: asymmetrische Pfade brechen zustandsorientierte Regeln"
ip -n fwc route del default; ip -n fwc route add default scope global nexthop via 10.22.1.2 nexthop via 10.22.1.3
ip netns exec fwc sysctl -qw net.ipv4.fib_multipath_hash_policy=1
ip -n fwd route replace 10.22.1.0/24 via 10.22.2.1
ip -n fwf1 route add 10.22.1.0/24 dev e0 2>/dev/null; true
ok=0; fail=0; for i in $(seq 1 20); do r=$(IN fwc python3 tcp.py 10.22.2.10 9000); case $r in offen*) ok=$((ok+1));; *) fail=$((fail+1));; esac; done
echo "20 neue Verbindungen: $ok gelungen, $fail gescheitert"
echo "Der Client verteilt Verbindungen per Hash auf beide Firewalls; der Server antwortet aber über die virtuelle Adresse (nur der Master). Verbindungen, die über die andere Firewall hinein gingen, sehen dort keine Antwort, also werden sie dort verworfen. Active/Active braucht deshalb symmetrische Pfade oder einen Abgleich der Sitzungstabellen."
ip -n fwc route del default; ip -n fwc route add default via 10.22.1.1
step "6. Durchsatz und Regelanzahl: gleiche Übertragung mit wenigen und mit vielen Regeln (Messung im Container, kein Maßstab für echte Geräte)"
cat > durchsatz.py <<'P'
import socket, sys, time, threading
n = 100 * 1024 * 1024
if sys.argv[1] == 'e':
    s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[2], 9000)); s.listen(1); c, a = s.accept(); c.sendall(b'x'); t = 0
    while t < n: t += len(c.recv(1 << 20))
    c.sendall(b'e')
else:
    s = socket.create_connection((sys.argv[2], 9000), 5); s.recv(1); t0 = time.time(); b = b'x' * (1 << 20)
    for i in range(100): s.sendall(b)
    s.recv(1); print('%.0f Mbit/s' % (n * 8 / (time.time() - t0) / 1e6))
P
messen() { ip netns exec fwd bash -c "kill \$(cat $W/s9000.pid) 2>/dev/null"; sleep 0.5; (IN fwd python3 durchsatz.py e 10.22.2.10 &) ; sleep 1; IN fwc python3 durchsatz.py s 10.22.2.10; }
ip -n fwf1 link set e0 up; sleep 1
ip -n fwf2 link set e0 down; ip -n fwf2 link set e1 down; sleep 6
ip -n fwc neigh flush all; ip -n fwd neigh flush all
echo "[Diagnose] $(vip | tr '\n' ' ')" >&2; IN fwc python3 tcp.py 10.22.2.10 9000 >&2
A=$(messen)
echo "ohne zusätzliche Regeln: gemessen im erwarteten Bereich (Größenordnung hundert bis tausend Mbit/s, abhängig vom Rechner): $( [ "${A% *}" -gt 50 ] 2>/dev/null && echo ja || echo "Wert $A" )"
python3 - > viele.nft <<'P'
print('add chain inet fw viele')
for i in range(1, 801): print('add rule inet fw viele ip saddr 172.16.%d.%d tcp dport %d drop' % (i // 250, i % 250 + 1, 20000 + i))
P
ip netns exec fwf1 nft -f viele.nft; ip netns exec fwf1 nft insert rule inet fw weiter jump viele
bgstart fwd s9000 9000 python3 lauscher.py 10.22.2.10 9000
B=$(messen)
echo "mit 800 zusätzlichen Regeln vor den erlaubten Paketen (Zustandsregel zuerst, daher wirkt sie nur auf neue Verbindungen): $B (ohne: $A)"
echo "Die Zahlen unterscheiden sich von Lauf zu Lauf stark und sagen nichts über echte Firewalls. Die Aussage ist qualitativ: Regeln, die für den Dauerverkehr nicht durchlaufen werden (ct state established zuerst), kosten wenig; jedes Paket durch lange Regelketten kostet Rechenzeit. Echte Planung mit Herstellerangaben und eigenen Messungen."
step "7. Sitzungsgrenze: begrenzte Verbindungen pro Quelle (ct count) schützen vor Erschöpfung der Sitzungstabelle"
ip netns exec fwf1 nft flush chain inet fw viele
ip netns exec fwf1 nft insert rule inet fw weiter ip saddr 10.22.1.10 tcp dport 9000 ct count over 20 counter drop
cat > viele.py <<'P'
import socket, time
k = []; ok = 0; fehl = 0
for i in range(40):
    try: k.append(socket.create_connection(('10.22.2.10', 9000), 0.5)); ok += 1
    except OSError: fehl += 1
print('Verbindungen offen gehalten: %d, abgewiesen: %d' % (ok, fehl))
P
IN fwd bash -c "kill $(cat $W/s9000.pid) 2>/dev/null"; sleep 0.5; halter; bgstart fwd s9000h 9000 python3 halter.py 10.22.2.10 9000
run "IN fwc python3 viele.py"
echo "Die ersten 20 Verbindungen von einer Quelle werden angenommen, weitere verworfen (Regel mit ct count). Ohne solche Grenzen kann eine Quelle (Fehler oder Angriff) die Sitzungstabelle füllen und alle anderen verdrängen. Die Grenze ist ein Beispielwert."
step "8. Kapazitätsplanung: Sitzungen, Speicher und Reserve (Rechenbeispiel, Annahmen sind erfunden)"
python3 - <<'P'
nutzer = 2500; verb_je_nutzer = 40; eintrag = 320; reserve = 0.4
sitzungen = nutzer * verb_je_nutzer
print('Gleichzeitige Sitzungen: %d Nutzer x %d = %d' % (nutzer, verb_je_nutzer, sitzungen))
print('Speicher der Sitzungstabelle: %d x %d Byte = %.0f MB (angenommene Eintragsgröße)' % (sitzungen, eintrag, sitzungen * eintrag / 1e6))
print('Mit %d %% Reserve zu planen: %d Sitzungen' % (reserve * 100, sitzungen * (1 + reserve)))
dt = 800; print('Durchsatz: %d Mbit/s Spitze; bei Active/Passive zählt nur ein Gerät, bei Ausfall muss ein Gerät die volle Last tragen' % dt)
print('Die Eintragsgröße und die Nutzungszahlen sind Annahmen; die Herstellerangaben (maximale Sitzungen, Durchsatz mit aktivierten Funktionen) sind maßgeblich und hier nicht geprüft.')
P
step "9. Redundante Internetanbindung: zwei Zugänge, die Route des ausgefallenen Zugangs verschwindet"
ns_up fwu fwi1 fwi2
link fwu u1 fwi1 i1; link fwu u2 fwi2 i2
ip -n fwu addr add 192.0.2.2/30 dev u1; ip -n fwi1 addr add 192.0.2.1/30 dev i1; ip -n fwu addr add 198.51.100.2/30 dev u2; ip -n fwi2 addr add 198.51.100.1/30 dev i2
ip -n fwu route add default via 192.0.2.1 metric 100; ip -n fwu route add default via 198.51.100.1 metric 200
ip -n fwi1 addr add 8.8.8.8/32 dev lo; ip -n fwi2 addr add 8.8.8.8/32 dev lo; ip -n fwi1 route add 192.0.2.2/32 dev i1 2>/dev/null; ip -n fwi2 route add 198.51.100.2/32 dev i2 2>/dev/null
run "IN fwu ip route get 8.8.8.8 | head -1 | cut -c1-80"
ip -n fwu link set u1 down; sleep 1
run "IN fwu ip route get 8.8.8.8 | head -1 | cut -c1-80"
echo "Beim Ausfall des ersten Zugangs (Schnittstelle ohne Verbindung) verschwindet die Route mit der besseren Metrik und die zweite übernimmt. Das erkennt nur den Ausfall der Verbindung bis zum Nachbarn, nicht eine Störung beim Anbieter dahinter: dafür braucht man eine Erreichbarkeitsprüfung (Ping an ein externes Ziel, BFD oder Routingprotokoll). Bei NAT muss die Quelladresse zum Zugang passen."
step "10. Failover-Test und HA-Fehlersuche: Prüfliste"
echo "Vor dem Test: Änderungsfenster, Rückfallplan. Testfälle: Ausfall des Masters (Strom, Schnittstelle, Prozess), Ausfall eines Links, Wiederkehr (Preemption), Ausfall des Heartbeats. Messen: Umschaltzeit, Verbindungsverlust, Konfigurationsstand beider Knoten (gleich?), Protokolle und Zeit (synchron?)."
run "cat ka1.log ka2.log | grep -o 'Entering [A-Z]* STATE' | sort | uniq -c | sed -E 's/^ +//'"
echo "Die Zählung zeigt, wie oft die Knoten während der Übung Master oder Backup wurden. Jede Zeile ist ein Zustandswechsel; unerwartet viele Wechsel (Flapping) sind ein Zeichen für instabile Verbindungen zwischen den Knoten."
