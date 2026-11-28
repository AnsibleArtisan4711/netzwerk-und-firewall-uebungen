#!/usr/bin/env bash
# Modul 4: Routing, Gateways und Pfadsteuerung. Echte Linux-Router in Namensräumen: statische und Standardrouten, längster Präfix, Ersatzroute, OSPF und BGP mit FRR (zebra, ospfd, bgpd), Routingtabellen lesen, Fehlersuche.
. "$(dirname "$0")/../lab.sh"
lab_up
vt() { ip netns exec $1 vtysh --vty_socket $W/$1 "${@:2}" 2>&1; }; export W; export -f vt
frr() { # frr NS KONFIG-TEXT DAEMON...: Daemons im Namensraum starten
  local ns=$1 cfg=$2; shift 2; mkdir -p $W/$ns; chmod 777 $W/$ns
  printf 'hostname %s\nlog file %s/frr.log\n%s\n' "$ns" "$W/$ns" "$cfg" > $W/$ns/frr.conf
  for d in zebra "$@"; do ip netns exec $ns /usr/lib/frr/$d -d -f $W/$ns/frr.conf -i $W/$ns/$d.pid -z $W/$ns/zserv.api --vty_socket $W/$ns -u frr -g frr >/dev/null 2>&1; done
}
step "1. Statische Routen: Kette R1 - R2 - R3 mit je einem LAN an R1 (192.168.1.0/24) und R3 (192.168.3.0/24)"
ns_up ntr1 ntr2 ntr3
link ntr1 e12 ntr2 e21; link ntr2 e23 ntr3 e32; fwd ntr1 ntr2 ntr3
ip -n ntr1 addr add 10.0.12.1/30 dev e12; ip -n ntr2 addr add 10.0.12.2/30 dev e21; ip -n ntr2 addr add 10.0.23.1/30 dev e23; ip -n ntr3 addr add 10.0.23.2/30 dev e32
ip -n ntr1 addr add 192.168.1.1/24 dev lo; ip -n ntr3 addr add 192.168.3.1/24 dev lo
P() { IN ntr1 ping -c1 -W1 -I 192.168.1.1 192.168.3.1 2>&1 | grep -E 'Unreachable|unreachable|bytes from|transmitted' | head -1; }; export -f P
echo "--- keine Route:"; run "P"
ip -n ntr1 route add 192.168.3.0/24 via 10.0.12.2
echo "--- nur R1 kennt den Weg (R2 weiß nichts):"; run "P"
ip -n ntr2 route add 192.168.3.0/24 via 10.0.23.2
echo "--- Hinweg komplett, Rückweg fehlt (Anfrage kommt an, Antwort verloren):"; run "P"
ip -n ntr3 route add 192.168.1.0/24 via 10.0.23.1; ip -n ntr2 route add 192.168.1.0/24 via 10.0.12.1; ip -n ntr1 route add 10.0.23.0/30 via 10.0.12.2; ip -n ntr3 route add 10.0.12.0/30 via 10.0.23.1
echo "--- Hin- und Rückweg:"; run "P"
run "IN ntr1 traceroute -n -q1 -w1 -s 192.168.1.1 192.168.3.1 | sed -E 's/ +[0-9.]+ ms//'"
step "2. Längster Präfix gewinnt, Standardroute als letzte Wahl"
ip -n ntr1 route add default via 10.0.12.2
run "ip -n ntr1 route get 192.168.3.1 | head -1"
run "ip -n ntr1 route get 8.8.8.8 | head -1"
ip -n ntr1 route add prohibit 192.168.3.128/25
run "ip -n ntr1 route get 192.168.3.200 2>&1 | head -1"
echo "Permission denied = die prohibit-Route der /25 greift (spezifischer als die /24 und sperrt diese Adressen)."
run "ip -n ntr1 route get 192.168.3.1 | head -1"
echo "Die /25 (prohibit) gilt nur für 192.168.3.128 bis .255; für .1 greift weiter die /24. Eine spezifischere Route übersteuert die allgemeinere."
ip -n ntr1 route del prohibit 192.168.3.128/25
step "3. Ersatzroute (Floating Static): zweiter Weg mit höherer Metrik, Umschalten bei Ausfall"
link ntr1 e13 ntr3 e31; ip -n ntr1 addr add 10.0.13.1/30 dev e13; ip -n ntr3 addr add 10.0.13.2/30 dev e31
ip -n ntr1 route add 192.168.3.0/24 via 10.0.13.2 metric 200; ip -n ntr3 route add 192.168.1.0/24 via 10.0.13.1 metric 200
run "ip -n ntr1 route show 192.168.3.0/24"
sysctl_q() { IN ntr1 sysctl -qw net.ipv4.conf.all.ignore_routes_with_linkdown=1; }; sysctl_q
echo "--- Hauptweg ausgefallen (Schnittstelle e12 down):"; ip -n ntr1 link set e12 down
run "ip -n ntr1 route get 192.168.3.1 | head -1"; run "P"
echo "R1 hat umgeschaltet, R3 nicht: R3 sieht seinen Link zu R2 noch als intakt und antwortet weiter über R2. Eine statische Ersatzroute erkennt nur lokale Ausfälle."
echo "--- R3 manuell umschalten (in der Praxis: IP-SLA/Tracking, BFD oder ein Routingprotokoll):"
ip -n ntr3 route del 192.168.1.0/24 via 10.0.23.1; run "P"
ip -n ntr3 route add 192.168.1.0/24 via 10.0.23.1; ip -n ntr1 link set e12 up; sleep 1
run "ip -n ntr1 route show 192.168.3.0/24"
echo "Beim Abschalten von e12 hat der Kern alle Routen über diese Schnittstelle gelöscht; nach dem Einschalten kommen statische Routen nicht von selbst zurück. Das ist ein Grund für dynamisches Routing."
ip -n ntr1 route add 192.168.3.0/24 via 10.0.12.2; ip -n ntr1 route add 10.0.23.0/30 via 10.0.12.2
run "ip -n ntr1 route get 192.168.3.1 | head -1"
step "4. OSPF mit FRR: Dreieck R1-R2-R3, Nachbarn, Routen, Kosten, Umschalten nach Ausfall"
for n in ntr1 ntr2 ntr3; do ip -n $n route flush proto static 2>/dev/null; ip -n $n route del default 2>/dev/null; done
for n in ntr1 ntr2 ntr3; do ip -n $n route | grep -E '^(192\.168|10\.0\.(12|23|13)\.0)' | grep via | while read r; do ip -n $n route del $r; done; done
ip -n ntr2 addr add 192.168.2.1/24 dev lo
oi() { printf ' network %s area 0\n' "$@"; }
ptp() { for i in "$@"; do printf 'interface %s\n ip ospf network point-to-point\n' $i; done; }
frr ntr1 "$(ptp e12 e13)
router ospf
 ospf router-id 1.1.1.1
$(oi 10.0.12.0/30 10.0.13.0/30 192.168.1.0/24)
 passive-interface lo" ospfd
frr ntr2 "$(ptp e21 e23)
router ospf
 ospf router-id 2.2.2.2
$(oi 10.0.12.0/30 10.0.23.0/30 192.168.2.0/24)
 passive-interface lo" ospfd
frr ntr3 "$(ptp e32 e31)
router ospf
 ospf router-id 3.3.3.3
$(oi 10.0.23.0/30 10.0.13.0/30 192.168.3.0/24)
 passive-interface lo" ospfd
for i in $(seq 40); do [ "$(vt ntr1 -c 'show ip ospf neighbor' | grep -c Full)" = 2 ] && break; sleep 1; done
for i in $(seq 40); do vt ntr1 -c 'show ip route 192.168.3.1/32' | grep -q ' via ' && vt ntr3 -c 'show ip route 192.168.1.1/32' | grep -q ' via ' && break; sleep 1; done
run "vt ntr1 -c 'show ip ospf neighbor' | awk 'NR>2{print \$1,\$3,\$6}' | sed '1i Nachbar Zustand Adresse' | column -t"
run "vt ntr1 -c 'show ip route ospf' | grep -E '^O' | sed -E 's/, weight [0-9]+//; s/, [0-9:]+\$//'"
run "P"
run "vt ntr1 -c 'show ip route 192.168.3.1/32' | grep -E ' via ' | sed -E 's/, weight [0-9]+//; s/, [0-9:]+\$//'"
echo "--- Kosten ändern: Verbindung R1-R3 auf Kosten 100 setzen, der Weg über R2 (Kosten 20) wird besser"
vt ntr1 -c 'configure terminal' -c 'interface e13' -c 'ip ospf cost 100' >/dev/null; vt ntr3 -c 'configure terminal' -c 'interface e31' -c 'ip ospf cost 100' >/dev/null; sleep 9
run "vt ntr1 -c 'show ip route 192.168.3.1/32' | grep -E ' via ' | sed -E 's/, weight [0-9]+//; s/, [0-9:]+\$//'"
vt ntr1 -c 'configure terminal' -c 'interface e13' -c 'no ip ospf cost' >/dev/null; vt ntr3 -c 'configure terminal' -c 'interface e31' -c 'no ip ospf cost' >/dev/null; sleep 9
echo "--- Ausfall der Verbindung R1-R3 (Standardkosten, direkter Weg ist der beste): Umschalten über R2"
(IN ntr1 ping -i 0.2 -c 60 -I 192.168.1.1 192.168.3.1 > pingdown.txt 2>&1 &); sleep 2; ip -n ntr1 link set e13 down; sleep 12
run "grep -E 'transmitted' pingdown.txt | sed 's/, time.*//'"
echo "Verlorene Pakete x 0,2 s ergibt die obere Schranke der Unterbrechung. Hier wurde die Schnittstelle abgeschaltet, FRR erkennt das sofort über den Link-Status; bei einem Ausfall in der Mitte der Strecke dauert es bis zum Ablauf des Dead-Intervals (Standard 40 s)."
run "vt ntr1 -c 'show ip route 192.168.3.1/32' | grep -E ' via ' | sed -E 's/, weight [0-9]+//; s/, [0-9:]+\$//'"
ip -n ntr1 link set e13 up
for n in ntr1 ntr2 ntr3; do kill $(cat $W/$n/ospfd.pid) 2>/dev/null; done; sleep 1
step "5. BGP mit FRR: zwei autonome Systeme (AS 65001 und AS 65002) tauschen Netze aus"
ns_up ntb1 ntb2
link ntb1 bb1 ntb2 bb2; ip -n ntb1 addr add 203.0.113.1/30 dev bb1; ip -n ntb2 addr add 203.0.113.2/30 dev bb2
ip -n ntb1 addr add 198.51.100.1/24 dev lo; ip -n ntb2 addr add 192.0.2.1/24 dev lo; fwd ntb1 ntb2
frr ntb1 "router bgp 65001
 bgp router-id 1.1.1.1
 no bgp ebgp-requires-policy
 neighbor 203.0.113.2 remote-as 65002
 neighbor 203.0.113.2 timers connect 5
 address-family ipv4 unicast
  network 198.51.100.0/24
 exit-address-family" bgpd
frr ntb2 "router bgp 65002
 bgp router-id 2.2.2.2
 no bgp ebgp-requires-policy
 neighbor 203.0.113.1 remote-as 65001
 neighbor 203.0.113.1 timers connect 5
 address-family ipv4 unicast
  network 192.0.2.0/24
 exit-address-family" bgpd
for i in $(seq 60); do vt ntb1 -c 'show ip bgp' | grep -q 192.0.2.0 && break; sleep 1; done
run "vt ntb1 -c 'show bgp summary' | grep -E 'Neighbor|203.0.113.2' | awk '{print \$1,\$3,\$9,\$10}' | column -t"
run "vt ntb1 -c 'show ip bgp' | grep -E '^\*|Network' | awk '{print \$1,\$2,\$3,\$NF}' | column -t"
run "IN ntb1 ping -c1 -W1 -I 198.51.100.1 192.0.2.1 | grep -E 'bytes from|transmitted' | head -1"
echo "--- AS-Pfad: das Präfix des Nachbarn trägt dessen AS-Nummer"
run "vt ntb1 -c 'show ip bgp 192.0.2.0/24' | grep -E '^ +65|^  [0-9]' | head -2"
echo "--- Netz zurückziehen: AS 65002 nimmt 192.0.2.0/24 aus der Ankündigung"
vt ntb2 -c 'configure terminal' -c 'router bgp 65002' -c 'address-family ipv4 unicast' -c 'no network 192.0.2.0/24' >/dev/null; sleep 3
run "vt ntb1 -c 'show ip bgp' | grep -c 192.0.2.0 | sed 's/^/Einträge für 192.0.2.0\/24 bei AS 65001: /'"
kill $(cat $W/ntb1/bgpd.pid $W/ntb2/bgpd.pid) 2>/dev/null
step "6. Routingtabellen lesen: Gleichwertige Wege (ECMP), Schnittstelle, Quelladresse"
ns_up nte; link nte e0 ntr2 f0; link nte e1 ntr3 f1; ip -n nte addr add 10.9.1.1/30 dev e0; ip -n nte addr add 10.9.2.1/30 dev e1
ip -n nte route add 192.168.0.0/16 nexthop via 10.9.1.2 dev e0 nexthop via 10.9.2.2 dev e1
run "ip -n nte route show 192.168.0.0/16"
IN nte sysctl -qw net.ipv4.fib_multipath_hash_policy=1
run "for p in 1001 1002 1003 1004 1005 1006; do ip -n nte route get 192.168.5.5 ipproto tcp sport \$p dport 80 | head -1 | awk -v p=\$p '{print \"Quellport\", p, \"->\", \$3, \$5}'; done"
echo "Zwei gleichwertige Next-Hops: der Verkehr wird je Fluss verteilt (Hash über Adressen und Ports), nicht je Paket. Verschiedene Quellports landen auf verschiedenen Wegen, derselbe Fluss bleibt auf einem Weg."
