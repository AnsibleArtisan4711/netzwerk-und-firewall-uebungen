#!/usr/bin/env bash
# Modul 5: NAT, Port Forwarding und Publishing. Masquerade und PAT, Destination NAT (Port Forwarding), 1-zu-1-NAT, Hairpin NAT, asymmetrisches Routing hinter einer zustandsorientierten Firewall, Spuren in conntrack und im Mitschnitt.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwo o80 80 python3 lauscher.py 203.0.113.10 80
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443
# Die Außenseite kennt das private Netz nicht (keine Rückroute), sonst wäre NAT nicht nötig
ip -n fwo route del 10.22.0.0/16
IN fwf nft -f - <<'N'
table ip nat {
  chain vor { type nat hook prerouting priority -100; }
  chain nach { type nat hook postrouting priority 100; }
}
table inet filt {
  chain weiter { type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_c" oifname "f_o" accept
    iifname "f_o" oifname "f_d" tcp dport 443 accept
  }
}
N
step "1. Ohne NAT: die Antwort aus dem Internet findet den Weg in das private Netz nicht"
run "IN fwc python3 tcp.py 203.0.113.10 80"
echo "Das SYN kommt an; der Server kennt 10.22.1.10 nicht und antwortet an sein Standardgateway (hier: nirgends hin)."
step "2. Source NAT (Masquerade): der Server sieht nur die Adresse der Firewall"
IN fwf nft add rule ip nat nach oifname '"f_o"' masquerade
run "IN fwc python3 tcp.py 203.0.113.10 80"
run "IN fwf conntrack -L 2>/dev/null | grep 'dport=80 ' | sed -E 's/ (id|mark|use)=[0-9]+//g; s/=[0-9]{5}/=N/g; s/^tcp +[0-9]+ [0-9]+ //'"
echo "Zeile lesen: Hinrichtung src=10.22.1.10 dst=203.0.113.10; Rückrichtung dst=203.0.113.1 (die übersetzte Adresse). Die Tabelle merkt sich beides, so kann sie die Antwort zurückübersetzen."
step "3. PAT: mehrere Clients teilen sich eine Außenadresse, die Quellports unterscheiden sie"
ns_up fwc2; link fwc2 c1 fwf f_c2; ip -n fwc2 addr add 10.22.3.10/24 dev c1; ip -n fwf addr add 10.22.3.1/24 dev f_c2; ip -n fwc2 route add default via 10.22.3.1
IN fwf nft add rule inet filt weiter iifname '"f_c2"' oifname '"f_o"' accept
cat > halten.py <<'P'
import socket, sys, time
s = socket.create_connection((sys.argv[1], int(sys.argv[2])), 2); time.sleep(4)
P
halter; bgstart fwo o81 81 python3 halter.py 203.0.113.10 81
(IN fwc python3 halten.py 203.0.113.10 81 &) ; (IN fwc2 python3 halten.py 203.0.113.10 81 &); sleep 1.5
run "IN fwf conntrack -L 2>/dev/null | grep 'dport=81 ' | grep ESTABLISHED | sed -E 's/^tcp +[0-9]+ [0-9]+ //; s/ (id|mark|use)=[0-9]+//g; s/src=203.0.113.10 //'"
echo "Beide Clients erscheinen draußen mit 203.0.113.1; wer wer ist, entscheiden die Quellports in der Zustandstabelle. Bei Port-Erschöpfung (viele Verbindungen zu einem Ziel) gehen neue Verbindungen verloren."
sleep 3
step "4. Destination NAT (Port Forwarding): 203.0.113.1:8443 wird zu 10.22.2.10:443"
IN fwf nft add rule ip nat vor iifname '"f_o"' tcp dport 8443 dnat to 10.22.2.10:443
run "IN fwo python3 tcp.py 203.0.113.1 8443"
run "IN fwo python3 tcp.py 203.0.113.1 443"
echo "Die Weiterleitung braucht zwei Dinge: die NAT-Regel und eine Filterregel für das übersetzte Ziel (Filter sieht die Adresse nach DNAT: 10.22.2.10:443). Fehlt die Filterregel, hängt die Verbindung; der Port 443 an der Außenadresse ist nicht weitergeleitet."
step "5. 1-zu-1-NAT: eine eigene öffentliche Adresse für den DMZ-Server, in beide Richtungen"
ip -n fwf addr add 203.0.113.50/24 dev f_o
IN fwf nft add rule ip nat vor iifname '"f_o"' ip daddr 203.0.113.50 dnat to 10.22.2.10
IN fwf nft insert rule ip nat nach ip saddr 10.22.2.10 oifname '"f_o"' snat to 203.0.113.50
IN fwf nft add rule inet filt weiter iifname '"f_d"' oifname '"f_o"' ip saddr 10.22.2.10 tcp dport 80 accept
IN fwf nft insert rule inet filt weiter iifname '"f_o"' oifname '"f_d"' ip daddr 10.22.2.10 accept
run "IN fwo python3 tcp.py 203.0.113.50 443"
run "IN fwd python3 tcp.py 203.0.113.10 80"
run "IN fwf conntrack -L 2>/dev/null | grep -E '10.22.2.10 .*dport=80 ' | grep -o 'src=10.22.2.10 dst=203.0.113.10\\|dst=203.0.113.50' | sort -u"
echo "Von außen ist der Server unter 203.0.113.50 erreichbar; geht er selbst nach außen, erscheint er ebenfalls mit 203.0.113.50 (nicht mit der Adresse der Firewall)."
step "6. Hairpin NAT: ein Client im selben Netz wie der Server nutzt die öffentliche Adresse"
ns_up fwh fwk fwsw
link fwk k0 fwsw s_k; link fwh h0 fwsw s_h; link fwf f_s fwsw s_f
ip -n fwsw link add bs type bridge; for p in s_k s_h s_f; do ip -n fwsw link set $p master bs; done; ip -n fwsw link set bs up
ip -n fwk addr add 10.22.6.10/24 dev k0; ip -n fwh addr add 10.22.6.20/24 dev h0; ip -n fwf addr add 10.22.6.1/24 dev f_s
ip -n fwk route add default via 10.22.6.1; ip -n fwh route add default via 10.22.6.1
bgstart fwh h8443 8443 python3 lauscher.py 10.22.6.20 8443
IN fwf nft add rule ip nat vor iifname '"f_s"' ip daddr 203.0.113.1 tcp dport 8443 dnat to 10.22.6.20:8443
IN fwf nft insert rule inet filt weiter iifname '"f_s"' oifname '"f_s"' accept
echo "--- ohne Hairpin-Regel: der Server antwortet direkt an den Client (Quelle stimmt nicht mit der Anfrage überein):"
run "IN fwk python3 tcp.py 203.0.113.1 8443"
IN fwf nft add rule ip nat nach iifname '"f_s"' oifname '"f_s"' ip daddr 10.22.6.20 masquerade
echo "--- mit Masquerade für diese Richtung: die Antwort läuft über die Firewall zurück"
run "IN fwk python3 tcp.py 203.0.113.1 8443"
echo "Der Server sieht jetzt die Firewall (10.22.6.1) als Quelle, nicht den echten Client. Ohne die Übersetzung der Quelladresse kennt der Client die Antwort nicht (sie kommt von 10.22.6.20 statt von 203.0.113.1). Split DNS (Modul 9) vermeidet das Problem, indem intern der interne Name auf die interne Adresse zeigt."
step "7. Asymmetrisches Routing: die Antwort nimmt einen anderen Weg als die Anfrage"
ns_up fwg; link fwg g0 fwc g_c; link fwg g1 fwd g_d
ip -n fwg addr add 10.22.4.1/24 dev g0; ip -n fwc addr add 10.22.4.10/24 dev g_c; ip -n fwg addr add 10.22.5.1/24 dev g1; ip -n fwd addr add 10.22.5.10/24 dev g_d
fwd fwg 2>/dev/null; ip netns exec fwg sysctl -qw net.ipv4.ip_forward=1
ip -n fwd route add 10.22.1.0/24 via 10.22.5.1; ip -n fwg route add 10.22.1.0/24 via 10.22.4.10; ip -n fwg route add 10.22.2.0/24 via 10.22.5.10
for n in fwc fwd; do ip netns exec $n sysctl -qw net.ipv4.conf.all.rp_filter=0 net.ipv4.conf.default.rp_filter=0; done
for i in $(ip -n fwc -br link | awk '{print $1}' | grep -v lo | cut -d@ -f1); do ip netns exec fwc sysctl -qw net.ipv4.conf.$i.rp_filter=0; done
for i in $(ip -n fwd -br link | awk '{print $1}' | grep -v lo | cut -d@ -f1); do ip netns exec fwd sysctl -qw net.ipv4.conf.$i.rp_filter=0; done
IN fwf nft add table ip nat2
IN fwf nft insert rule inet filt weiter iifname '"f_c"' oifname '"f_d"' tcp dport 443 accept
IN fwf nft insert rule inet filt weiter ct state invalid drop
ip -n fwd route replace 10.22.1.10/32 via 10.22.5.1
ip -n fwc route replace 10.22.2.10/32 via 10.22.1.1
echo "Der Rückweg des Servers führt jetzt über den zweiten Router (fwg), der Hinweg über die Firewall:"
run "IN fwd ip route get 10.22.1.10 | head -1 | cut -c1-60"
run "IN fwc python3 tcp.py 10.22.2.10 443"
run "IN fwf conntrack -L 2>/dev/null | grep -E 'dport=443 ' | grep -oE 'SYN_SENT|SYN_RECV|ESTABLISHED' | sort -u | sed 's/^/Zustand an der Firewall: /'"
echo "Die Firewall sieht nur das SYN und danach das ACK des Clients, nie das SYN-ACK: der Eintrag bleibt im Zustand SYN_SENT, das ACK passt dazu nicht und fällt in die Regel für ungültige Pakete (ct state invalid). Der Client meldet 'gefiltert', obwohl keine Regel falsch ist: die Ursache steckt im Routing."
ip -n fwd route replace 10.22.1.10/32 via 10.22.2.1
run "IN fwc python3 tcp.py 10.22.2.10 443"
echo "Mit der Rückroute über dieselbe Firewall (symmetrisch) klappt dieselbe Verbindung. Zustandsorientierte Firewalls brauchen beide Richtungen; sonst Pfade angleichen oder Zustandsprüfung nur für diese Strecke abschalten (nicht empfohlen)."
step "8. Routen und Default Route im Sicherheitsdesign (Übersicht)"
run "IN fwf ip route | sed -E 's/ proto kernel scope link//' | sort | head -8"
echo "Die Firewall hat nur direkt verbundene Netze; in größeren Netzen gehört genau eine Default Route nach außen und je Zone eine statische Route nach innen dazu. Jede unnötige Route erweitert, was eine Regel erlauben könnte."
