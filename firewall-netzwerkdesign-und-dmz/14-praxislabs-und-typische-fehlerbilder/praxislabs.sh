#!/usr/bin/env bash
# Modul 14: Praxislabs und typische Fehlerbilder. Sieben eingebaute Fehler an der Firewall (Regelreihenfolge, DNAT ohne Filterregel, Dienst falsch gebunden, fehlende Rückroute, Log-Regel zu spät, Zertifikat einer fremden CA, falsche VRRP-Kennung) mit Symptom, Diagnose und Behebung, dazu ein Diagnose-Skript als Runbook.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80
ip -n fwo route del 10.22.0.0/16
IN fwf nft -f - <<'N'
table inet lab {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_c" oifname "f_d" tcp dport { 80, 443 } counter accept comment "R010 user-web"
    iifname "f_c" oifname "f_o" counter accept comment "R020 user-aussen"
    counter drop comment "R999 standardverbot"
  }
  chain proto { type filter hook forward priority -10; policy accept; }
}
table ip nat {
  chain vor { type nat hook prerouting priority -100; }
  chain nach { type nat hook postrouting priority 100; oifname "f_o" masquerade; }
}
N
cat > diagnose.sh <<'P'
#!/usr/bin/env bash
# diagnose.sh QUELL-NAMENSRAUM ZIELADRESSE PORT : Runbook von unten nach oben mit Hinweis auf die wahrscheinliche Schicht
q=$1; z=$2; p=$3
r=$(ip -n $q route get $z 2>&1 | head -1)
case $r in *unreachable*|*RTNETLINK*) echo "1 Route    FEHLER: keine Route zu $z -> Routing/Gateway der Quelle prüfen"; exit 1;; *) echo "1 Route    ok ($(echo $r | cut -d' ' -f1-4))";; esac
if ip netns exec $q ping -c1 -W1 $z > /dev/null 2>&1; then echo "2 Ping     ok"; else echo "2 Ping     keine Antwort -> ICMP gesperrt oder Weg gestört (Rückroute? Firewall?)"; fi
t=$(ip netns exec $q python3 tcp.py $z $p)
case $t in offen*) echo "3 Port     ok ($t)";; zu*) echo "3 Port     RST -> Ziel erreichbar, aber kein Dienst auf dem Port (ss -ltn am Ziel; Dienst an die richtige Adresse gebunden?)";; gefiltert*) echo "3 Port     keine Antwort -> Firewall verwirft oder Rückweg fehlt (Zähler und Mitschnitt vergleichen)";; esac
P
export W
step "1. Lab Regeltest: Fehler 1, eine Sperrregel steht vor der Freigabe"
IN fwf nft insert rule inet lab weiter iifname '"f_c"' tcp dport 443 counter drop comment '"R005 gesperrt-test"'
run "bash diagnose.sh fwc 10.22.2.10 443"
run "IN fwf nft list chain inet lab weiter | grep -E 'R005|R010' | sed -E 's/^\\s+//; s/counter packets ([0-9]+) bytes [0-9]+/Treffer \\1/'"
echo "Diagnose: Die Sperrregel R005 steht über der Freigabe R010 und hat die Treffer; R010 nicht. Behebung: die Regel an die richtige Stelle setzen oder entfernen."
IN fwf nft -a list chain inet lab weiter | grep R005 | sed -E 's/.*# handle //' | while read h; do IN fwf nft delete rule inet lab weiter handle $h; done
run "bash diagnose.sh fwc 10.22.2.10 443 | tail -1"
step "2. Lab NAT/Port Forwarding: Fehler 2, DNAT ohne passende Filterregel"
IN fwf nft add rule ip nat vor iifname '"f_o"' tcp dport 8443 dnat to 10.22.2.10:443
run "IN fwo python3 tcp.py 203.0.113.1 8443"
run "IN fwf nft list chain ip nat vor | grep -c dnat | sed 's/^/NAT-Regeln: /'"
run "IN fwf nft list chain inet lab weiter | grep -E 'R999' | sed -E 's/^\\s+//; s/counter packets ([0-9]+) bytes [0-9]+/Treffer \\1/'"
echo "Diagnose: Die NAT-Regel ist da, das Paket erreicht aber R999 (Standardverbot): der Filter prüft nach der Übersetzung das Ziel 10.22.2.10:443 aus der Zone 'außen', und dafür gibt es keine Freigabe. Behebung: eine Regel für das übersetzte Ziel."
IN fwf nft insert rule inet lab weiter iifname '"f_o"' oifname '"f_d"' tcp dport 443 counter accept comment '"R030 aussen-web"'
run "IN fwo python3 tcp.py 203.0.113.1 8443"
step "3. Lab DMZ-Webserver: Fehler 3, der Dienst ist nur an localhost gebunden"
IN fwd bash -c "kill \$(cat $W/w80.pid)" ; sleep 0.5
bgstart fwd w80l 80 python3 lauscher.py 127.0.0.1 80
run "bash diagnose.sh fwc 10.22.2.10 80"
run "IN fwd ss -ltn | grep ':80 ' | awk '{print \$4}'"
echo "Diagnose: Der Port antwortet mit RST (zu): die Firewall hat durchgelassen, der Dienst hört nur auf 127.0.0.1:80. Behebung im Dienst (Bindeadresse), nicht in der Firewall."
IN fwd bash -c "kill \$(cat $W/w80l.pid)"; sleep 0.5; bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80
run "bash diagnose.sh fwc 10.22.2.10 80 | tail -1"
step "4. Lab Netzdesign: Fehler 4, die Rückroute im Server fehlt"
ip -n fwd route del default
run "bash diagnose.sh fwc 10.22.2.10 443"
(IN fwd timeout 3 tcpdump -nn -l -i d0 -c 2 'tcp port 443' > rr.txt 2>/dev/null &); sleep 1; IN fwc python3 tcp.py 10.22.2.10 443 >/dev/null; sleep 1.5
run "sed -E 's/^[0-9:.]+ //; s/, (seq|ack|win|options|length).*//; s/\\.[0-9]{5} >/.N >/' rr.txt | sort -u"
echo "Diagnose: Das SYN kommt am Server an (Mitschnitt auf d0), die Antwort geht aber nicht zurück: der Server kennt keinen Weg ins Clientnetz. Behebung: Standardroute oder Route 10.22.1.0/24 über 10.22.2.1."
ip -n fwd route add default via 10.22.2.1
run "bash diagnose.sh fwc 10.22.2.10 443 | tail -1"
step "5. Lab Logging-Analyse: Fehler 5, die Log-Regel steht hinter dem Verwerfen"
IN fwf nft insert rule inet lab weiter tcp dport 3306 counter drop comment '"R900 sql-sperre"'
IN fwf nft flush chain inet lab proto
IN fwf nft insert rule inet lab weiter tcp dport 3306 log group 7 prefix '"SQL "' 
(IN fwf timeout 4 tcpdump -nn -l -i nflog:7 -c 1 > nf1.txt 2>/dev/null &); sleep 1; IN fwc python3 tcp.py 10.22.2.10 3306 > /dev/null; sleep 2
run "wc -l < nf1.txt | sed 's/^/Protokollzeilen bei Log-Regel an erster Stelle: /'"
run "IN fwf nft list chain inet lab weiter | grep -E '3306' | sed -E 's/^\\s+//; s/counter packets ([0-9]+) bytes [0-9]+/Treffer \\1/'"
echo "Diagnose: Die Log-Regel (log group 7) steht oben und zeichnet auf; die Sperrregel hat die Treffer. Stünde die Log-Regel hinter der Sperrregel, bliebe das Protokoll leer, weil das verworfene Paket sie nie erreicht (Regelreihenfolge, Modul 11)."
step "6. Lab VPN-Zugriff: Fehler 6, der Client trägt ein Zertifikat einer fremden Zertifizierungsstelle"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -subj /CN=Lab-CA -days 30 2>/dev/null
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout fremd.key -out fremd.crt -subj /CN=fremd -days 30 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout s.key -out s.csr -subj /CN=server 2>/dev/null
printf 'keyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n' > s.ext
openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out s.crt -days 30 -extfile s.ext 2>/dev/null; chmod 600 *.key
ip netns exec fwf openvpn --cd $W --mode server --server 10.99.0.0 255.255.255.0 --topology subnet --dev tun0 --proto udp --port 1194 --tls-server --dh none --ca ca.crt --cert s.crt --key s.key --remote-cert-tls client --verb 3 --log ovs.log --writepid os.pid --daemon
for i in $(seq 10); do grep -q 'Initialization Sequence Completed' ovs.log && break; sleep 1; done
ip netns exec fwo openvpn --cd $W --client --dev tun1 --proto udp --remote 203.0.113.1 1194 --nobind --ca ca.crt --cert fremd.crt --key fremd.key --remote-cert-tls server --verb 3 --connect-retry-max 1 --server-poll-timeout 4 --log ovc.log --writepid oc.pid --daemon
sleep 9
run "grep -ciE 'Initialization Sequence Completed' ovc.log | sed 's/^/Erfolgreiche Verbindungen: /'"
run "grep -iE 'verify|certificate|TLS Error' ovs.log | sed -E 's/^[0-9-]+ [0-9:]+ //; s/\\[AF_INET\\][0-9.:]+//; s/[0-9.]+:[0-9]+ //' | sort -u | head -3 | cut -c1-120"
echo "Diagnose: Der Server lehnt das Zertifikat ab, weil es nicht von der eigenen CA stammt. Der Port ist erreichbar (die Meldung kommt vom Server selbst), also liegt der Fehler beim Vertrauen und nicht in der Firewall. Behebung: Zertifikat der richtigen CA ausstellen."
for f in os.pid oc.pid; do kill $(cat $f) 2>/dev/null; done
step "7. Lab Failover-Test: Fehler 7, beide Firewalls haben verschiedene VRRP-Kennungen und halten beide die virtuelle Adresse"
ns_up fwx1 fwx2 fwxs; ip -n fwxs link add br0 type bridge; ip -n fwxs link set br0 up
link fwx1 e0 fwxs q1; link fwx2 e0 fwxs q2; ip -n fwxs link set q1 master br0; ip -n fwxs link set q2 master br0
ip -n fwx1 addr add 10.22.70.2/24 dev e0; ip -n fwx2 addr add 10.22.70.3/24 dev e0
for r in 1 2; do
  prio=$([ $r = 1 ] && echo 150 || echo 100); vrid=$([ $r = 1 ] && echo 51 || echo 52)
  printf 'global_defs { router_id X%s\n  vrrp_skip_check_adv_addr }\nvrrp_instance LAN {\n  state BACKUP\n  interface e0\n  virtual_router_id %s\n  priority %s\n  advert_int 1\n  virtual_ipaddress { 10.22.70.1/24 }\n}\n' $r $vrid $prio > kx$r.conf
  ip netns exec fwx$r keepalived -n -f $W/kx$r.conf -p $W/kx$r.pid -r $W/vx$r.pid > $W/kx$r.log 2>&1 &
  echo $! > $W/kxstart$r.pid
done
sleep 7
run "for r in 1 2; do echo \"Firewall \$r hält die virtuelle Adresse: \$(ip -n fwx\$r -4 addr show e0 | grep -c '10.22.70.1/')\"; done"
echo "Diagnose: Beide Firewalls halten die Adresse, weil sie verschiedene Kennungen (51 und 52) benutzen und einander nicht als Partner erkennen. Behebung: dieselbe virtual_router_id und dieselben Authentifizierungsangaben auf beiden Seiten; danach genau ein Master."
step "8. Praxis-Troubleshooting: das Runbook (diagnose.sh) gegen mehrere Verbindungen"
run "bash diagnose.sh fwc 203.0.113.10 80 | tail -2"
run "bash diagnose.sh fwc 10.22.2.10 22 | tail -1"
run "bash diagnose.sh fwc 192.0.2.99 80 | head -2"
echo "Die Reihenfolge Route, Ping, Port grenzt die Schicht ein, bevor man Regeln anfasst. Jede Meldung nennt den nächsten Prüfschritt. Das Runbook ersetzt keine Erfahrung, hilft aber dem Dienst am Wochenende, systematisch vorzugehen."
