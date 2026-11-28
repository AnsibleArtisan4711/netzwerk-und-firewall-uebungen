#!/usr/bin/env bash
# Modul 9: Monitoring und Fehlersuche. Echt: snmpd mit snmpget/snmpwalk (Schnittstellenzähler, Rate), rsyslog-Empfang mit Schweregrad-Filter, conntrack-Verbindungsliste, tshark-Statistik. Schwellwerte und Alarmierung als Python-Rechnung mit erfundenen Beispieldaten.
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up ntmon ntdev; link ntmon m0 ntdev d0
ip -n ntmon addr add 10.23.90.1/24 dev m0; ip -n ntdev addr add 10.23.90.2/24 dev d0
step "1. SNMP: Gerät abfragen (Agent snmpd auf dem Gerät, Abfrage von der Überwachungsstation)"
cat > snmpd.conf <<C
agentaddress udp:10.23.90.2:161
rocommunity uebung-lesen 10.23.90.1
sysLocation Labor Rack 1
sysContact admin@lab.example
sysName geraet-d
C
bgstart ntdev snmpd 161 snmpd -f -Lf $W/snmpd.log -C -c $W/snmpd.conf -p $W/snmpd.pid
S="-v2c -c uebung-lesen -t1 -r0 10.23.90.2"
run "for o in 1.3.6.1.2.1.1.5.0 1.3.6.1.2.1.1.6.0; do IN ntmon snmpget $S -Oqv \$o; done"
run "IN ntmon snmpget -v2c -c falsch -t1 -r0 10.23.90.2 1.3.6.1.2.1.1.5.0 2>&1 | head -1"
echo "Falsche Community: keine Antwort (Zeitüberschreitung). Die Community ist bei SNMP v1/v2c ein Klartext-Kennwort; v3 bietet Benutzer, Authentisierung und Verschlüsselung."
run "IN ntmon snmpwalk $S -Oqn 1.3.6.1.2.1.2.2.1.2 | sed -E 's/^\\.//'"
step "2. Schnittstellenzähler lesen und eine Rate berechnen (ifInOctets, zwei Messungen)"
IFIDX=$(IN ntmon snmpwalk $S -Oqn 1.3.6.1.2.1.2.2.1.2 | awk '/"d0"/{n=split($1,a,"."); print a[n]}'); echo "Schnittstelle d0 hat einen eigenen Index (der Agent vergibt ihn; hier nicht 1 oder 2): $( [ -n "$IFIDX" ] && echo gefunden || echo FEHLT )"
cat > rate.py <<'P'
import subprocess, sys, time
ns, ziel, idx = sys.argv[1:4]
def z():
    o = subprocess.run(['ip', 'netns', 'exec', ns, 'snmpget', '-v2c', '-c', 'uebung-lesen', '-t1', '-r0', '-Oqv', ziel, '1.3.6.1.2.1.2.2.1.10.' + idx], capture_output=True, text=True).stdout
    return int(o.split()[0]), time.time()
a, ta = z(); time.sleep(3); b, tb = z()
print('Differenz größer 0:', b > a, '- Rate wird aus Differenz und Zeit berechnet; Zähler haben 32 Bit (Überlauf nach 2^32 Byte), bei hohen Raten besser 64-Bit-Zähler ifHCInOctets')
P
cat > last.py <<'P'
import socket, time
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); t = time.time()
while time.time() - t < 4: s.sendto(b'x' * 1000, ('10.23.90.2', 9)); time.sleep(0.005)
P
(IN ntmon python3 last.py &); sleep 0.5
export IFIDX; run 'python3 rate.py ntmon 10.23.90.2 $IFIDX'
echo "Die Zahlenwerte schwanken von Lauf zu Lauf und werden deshalb nicht ausgegeben; geprüft wird, dass der Zähler wächst."
python3 rate.py ntmon 10.23.90.2 $IFIDX >/dev/null 2>&1; wait
step "3. Syslog: Meldungen sammeln und nach Schweregrad filtern (rsyslog als Empfänger)"
cat > rsyslog.conf <<C
module(load="imudp")
input(type="imudp" address="10.23.90.1" port="514")
template(name="Zeile" type="string" string="%syslogseverity-text% %hostname% %msg%\n")
if \$syslogseverity <= 3 then action(type="omfile" file="$W/kritisch.log" template="Zeile")
action(type="omfile" file="$W/alles.log" template="Zeile")
C
bgstart ntmon rsyslog 514 rsyslogd -n -f $W/rsyslog.conf
sleep 1
for lv in info warning err crit; do IN ntdev logger -d -n 10.23.90.1 -P 514 -t uebung -p local0.$lv "Schnittstelle test $lv"; done
sleep 1
run "cat alles.log | sed -E 's/ [a-z0-9-]+ uebung: / /' "
run "cat kritisch.log | sed -E 's/ [a-z0-9-]+ uebung: / /' "
echo "Schweregrade (RFC 5424): 0 emerg, 1 alert, 2 crit, 3 err, 4 warning, 5 notice, 6 info, 7 debug. Der Filter <= 3 liefert nur err und schlimmer."
step "4. Verbindungen sichtbar machen: conntrack (zustandsbehaftete Filterung kennt jeden Fluss)"
ns_up ntgw ntc1 nts1; link ntc1 c0 ntgw g1; link nts1 s0 ntgw g2
ip -n ntc1 addr add 10.23.91.10/24 dev c0; ip -n ntgw addr add 10.23.91.1/24 dev g1; ip -n ntgw addr add 10.23.92.1/24 dev g2; ip -n nts1 addr add 10.23.92.10/24 dev s0
ip -n ntc1 route add default via 10.23.91.1; ip -n nts1 route add default via 10.23.92.1; fwd ntgw
IN ntgw nft add table inet f; IN ntgw nft 'add chain inet f c { type filter hook forward priority 0 ; policy accept ; }'; IN ntgw nft add rule inet f c ct state new counter
cat > lauscher.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(5)
while True: s.accept()[0].close()
P
bgstart nts1 l8080 8080 python3 lauscher.py 10.23.92.10 8080
for i in 1 2 3; do IN ntc1 python3 -c "import socket;socket.create_connection(('10.23.92.10',8080),1).close()"; done
run "IN ntgw conntrack -L 2>/dev/null | grep 'dport=8080' | sed -E 's/^tcp +6 [0-9]+ ([A-Z_]+) src=([0-9.]+) dst=([0-9.]+) sport=[0-9]+ dport=([0-9]+).*/\\1 \\2 -> \\3:\\4/' | head -3"
run "IN ntgw nft list chain inet f c | grep -oE 'counter packets [0-9]+' | sed 's/^/neue Verbindungen (ct state new): /'"
echo "Drei Verbindungen von demselben Client erzeugen drei Einträge (verschiedene Quellports); die Zahl der Einträge ist eine Messgröße für die Belastung einer Firewall."
step "5. Protokollstatistik aus einem Mitschnitt (tshark): was wird übertragen"
(IN ntgw timeout 6 tcpdump -i g2 -nn -w mix.pcap >/dev/null 2>&1 &); sleep 1
IN ntc1 ping -c3 -W1 10.23.92.10 >/dev/null; IN ntc1 python3 -c "import socket;socket.create_connection(('10.23.92.10',8080),1).close()"; IN ntc1 python3 -c "
import socket;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.sendto(b'x',('10.23.92.10',53))"; sleep 6
run "tshark -r mix.pcap -q -z io,phs 2>/dev/null | grep -E '^ *(eth|ip|icmp|tcp|udp)' | sed -E 's/ +/ /g; s/ bytes:[0-9]+//'"
run "tshark -r mix.pcap -Y 'tcp.flags.syn==1 && tcp.flags.ack==0' -T fields -e ip.src -e ip.dst -e tcp.dstport 2>/dev/null"
step "6. Schwellwerte und Alarm ohne Alarmflut (Rechnung mit erfundenen Messwerten)"
python3 - <<'P'
# Beispielreihe: Auslastung einer Leitung in Prozent im Minutentakt (erfunden)
werte = [31, 33, 35, 92, 34, 36, 91, 93, 95, 97, 96, 40, 38]
SCHWELLE, ANZAHL = 90, 3
run = 0; alarm = []
for t, w in enumerate(werte):
    run = run + 1 if w > SCHWELLE else 0
    if run == ANZAHL: alarm.append(t)
print('Rohwerte über %d%%: %d Minuten (darunter eine einzelne Spitze bei Minute 3)' % (SCHWELLE, sum(1 for w in werte if w > SCHWELLE)))
print('Alarm erst bei %d aufeinanderfolgenden Überschreitungen: %d Alarm(e), ausgelöst bei Minute %s' % (ANZAHL, len(alarm), alarm))
print('Eine einzelne Spitze (Minute 3) löst keinen Alarm aus; die anhaltende Überlast ab Minute 6 schon. Das verringert Fehlalarme (Alarmmüdigkeit).')
P
step "7. Flapping erkennen: eine Schnittstelle, die ständig auf- und abgeht"
python3 - <<'P'
ereignisse = ['up', 'down', 'up', 'down', 'up', 'down', 'up']   # erfundene Folge innerhalb von 10 Minuten
wechsel = sum(1 for a, b in zip(ereignisse, ereignisse[1:]) if a != b)
print('Statuswechsel in 10 Minuten:', wechsel, '-> Flapping' if wechsel >= 4 else '-> normal')
print('Ursachen (Fachwissen): defektes Kabel/Transceiver, Duplex-Fehlanpassung, Spanning-Tree-Umschaltung, instabile Gegenstelle. Meldungen gebündelt statt je Wechsel auslösen.')
P
