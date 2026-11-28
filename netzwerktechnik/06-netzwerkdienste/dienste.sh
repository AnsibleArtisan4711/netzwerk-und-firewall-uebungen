#!/usr/bin/env bash
# Modul 6: Netzwerkdienste (DHCP, DNS, NTP). Alles echte Linux-Dienste in Namensräumen: dnsmasq als DHCP- und DNS-Server mit Relay, dhclient als Client, dig für Abfragen (A, CNAME, MX, SRV, PTR), chronyd als Zeitquelle und Client im Abfragemodus.
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up ntsv ntrt ntcl
link ntsv sv0 ntrt rt1; link ntcl e0 ntrt rt2
ip -n ntsv addr add 10.23.60.2/24 dev sv0; ip -n ntsv route add default via 10.23.60.1
ip -n ntrt addr add 10.23.60.1/24 dev rt1; ip -n ntrt addr add 10.23.61.1/24 dev rt2; fwd ntrt
ip -n ntcl link set e0 address 02:00:00:00:00:61
cat > dnsmasq.conf <<C
port=53
listen-address=10.23.60.2
bind-interfaces
no-resolv
no-hosts
domain=lab.example
local=/lab.example/
dhcp-range=10.23.61.100,10.23.61.150,255.255.255.0,120s
dhcp-option=3,10.23.61.1
dhcp-option=6,10.23.60.2
dhcp-option=15,lab.example
dhcp-option=42,10.23.60.2
dhcp-leasefile=$W/leases
dhcp-host=02:00:00:00:00:99,10.23.61.50
host-record=www.lab.example,10.23.60.80
host-record=dc1.lab.example,10.23.60.10
host-record=mail.lab.example,10.23.60.25
host-record=ns1.lab.example,10.23.60.2
cname=web.lab.example,www.lab.example
mx-host=lab.example,mail.lab.example,10
srv-host=_ldap._tcp.lab.example,dc1.lab.example,389,0,100
srv-host=_kerberos._tcp.lab.example,dc1.lab.example,88,0,100
txt-record=lab.example,"v=spf1 mx -all"
log-dhcp
C
cat > dhs.sh <<'C'
#!/bin/sh
case "$reason" in
 BOUND|REBOOT) echo "dhclient: BOUND -> Adresse $new_ip_address/$new_subnet_mask, Router $new_routers, DNS $new_domain_name_servers, NTP $new_ntp_servers, Domäne $new_domain_name, Lease ${new_dhcp_lease_time} s";;
 *) echo "dhclient: $reason";;
esac
C
chmod +x dhs.sh; : > leases; chmod 666 leases
bgstart ntsv dns 53 dnsmasq -k -C $W/dnsmasq.conf --pid-file=$W/dns.pid --log-facility=$W/dnsmasq.log
dh() { ip netns exec ntcl timeout $1 dhclient -1 -v -lf $W/c.lease -pf $W/c.pid -sf $W/dhs.sh e0 2>&1; [ -f $W/c.pid ] && kill $(cat $W/c.pid) 2>/dev/null; rm -f $W/c.pid; }; export W; export -f dh
step "1. DHCP ohne Relay: Broadcasts überqueren den Router nicht"
run "dh 6 | grep -E 'DHCPDISCOVER|DHCPOFFER|No DHCPOFFERS' | sed -E 's/ interval [0-9]+//; s/ on e0.*//' | sort -u | head -3"
echo "Der Client sendet nur Discover und bekommt kein Offer: der Router leitet Broadcasts nicht weiter."
rm -f c.lease
step "2. Relay auf dem Router, dann der vollständige Ablauf Discover - Offer - Request - Ack im Mitschnitt"
bgstart ntrt relay 67 dnsmasq -k --conf-file=/dev/null --port=0 --dhcp-relay=10.23.61.1,10.23.60.2 --pid-file=$W/relay.pid --log-facility=$W/relay.log
(ip netns exec ntsv timeout 12 tcpdump -Z root -U -n -i sv0 -w d.pcap "udp port 67 or udp port 68" >/dev/null 2>&1 &); sleep 1
run "dh 8 | grep -E 'DHCPOFFER|DHCPACK|dhclient:' | sed -E 's/ interval [0-9]+//; s/ from 10.*//' | sort -u"
sleep 3
run "tshark -r d.pcap -T fields -e ip.src -e ip.dst -e bootp.option.dhcp -e bootp.ip.relay 2>/dev/null | awk -F'\\t' '!seen[\$0]++ {print \$1 \" -> \" \$2 \"  Typ \" \$3 \"  giaddr \" \$4}'"
echo "Typ 1 = Discover, 2 = Offer, 3 = Request, 5 = Ack. Auf der Serverseite ist die Quelle der Relay (giaddr 10.23.61.1), nicht der Client; so wählt der Server den passenden Bereich."
run "awk '{print \$2, \$3}' $W/leases"
step "3. Reservierung: die MAC 02:00:00:00:00:99 bekommt immer 10.23.61.50"
rm -f c.lease; ip -n ntcl link set e0 down; ip -n ntcl link set e0 address 02:00:00:00:00:99; ip -n ntcl link set e0 up; ip -n ntcl addr flush dev e0
run "dh 8 | grep -E 'dhclient:' | sed -E 's/, Lease.*//'"
step "4. DNS-Abfragen gegen 10.23.60.2: A, CNAME, MX, SRV, TXT, nicht vorhanden"
D() { IN ntcl dig +short +time=2 +tries=1 @10.23.60.2 "$@"; }; export -f D
ip -n ntcl addr add 10.23.61.77/24 dev e0; ip -n ntcl route add default via 10.23.61.1 2>/dev/null
for q in "www.lab.example A" "web.lab.example CNAME" "lab.example MX" "_ldap._tcp.lab.example SRV" "_kerberos._tcp.lab.example SRV" "lab.example TXT"; do run "D $q"; done
run "IN ntcl dig +time=2 +tries=1 @10.23.60.2 gibtesnicht.lab.example A | grep -E 'status:' | sed -E 's/.*(status: [A-Z]+).*/\\1/'"
echo "SRV-Einträge (Dienst, Priorität, Gewicht, Port, Ziel) lassen Clients Domänencontroller finden; das ist die DNS-Voraussetzung für Active Directory (_ldap._tcp, _kerberos._tcp)."
step "5. Rückwärtsauflösung (PTR) und Antwortzeit"
run "IN ntcl dig +short +time=2 +tries=1 @10.23.60.2 -x 10.23.60.80"
run "IN ntcl dig +time=2 +tries=1 @10.23.60.2 www.lab.example A | grep 'Query time' | sed -E 's/[0-9]+ msec/N msec/'"
echo "Ein PTR-Eintrag entsteht bei host-record automatisch; die genaue Zeit ist nicht stabil (hier als N ersetzt)."
step "6. NTP: chronyd als Zeitquelle (Stratum 8, ohne Außenverbindung) und Client im Abfragemodus"
cat > chrony.conf <<C
local stratum 8
allow 10.23.0.0/16
port 123
bindaddress 10.23.60.2
pidfile $W/chrony.pid
cmdport 0
driftfile $W/chrony.drift
C
bgstart ntsv chronyd 123 chronyd -d -f $W/chrony.conf
cat > sntp.py <<'P'
import socket, struct, time
# Einfache NTP-Abfrage (Modus 3, Version 4); liest Stratum, Referenzkennung und berechnet den Versatz zur lokalen Uhr
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(2); s.bind(('10.23.61.77', 0))
t0 = time.time(); s.sendto(b'\x23' + b'\0' * 47, ('10.23.60.2', 123)); d, a = s.recvfrom(48); t3 = time.time()
stratum = d[1]; sek = struct.unpack('!I', d[40:44])[0] - 2208988800
print('Antwort von', a[0], '- Stratum', stratum, '- Versatz zur lokalen Uhr unter 1 s:', abs(sek - t3) < 1)
P
run "IN ntcl python3 sntp.py"
IN ntcl chronyd -Q -f /dev/null 'server 10.23.60.2 iburst' >/dev/null 2>&1; echo "chronyd -Q gegen den Server: Rückgabewert $? (0 = Antwort erhalten, Uhr bleibt unverändert)"
echo "Die Schicht (stratum) zählt die Entfernung zur Referenzuhr: jeder Hop +1; Stratum 16 gilt als nicht synchron. Dieser Server hat keine echte Referenzuhr (local stratum 8) und taugt nur für das Labor."
step "7. Abhängigkeiten: was fällt aus, wenn der DNS-Server stoppt"
kill $(cat dns.pid) 2>/dev/null; sleep 1
run "IN ntcl dig +short +time=1 +tries=1 @10.23.60.2 www.lab.example A; echo Rückgabewert \$?"
run "IN ntcl ping -c1 -W1 10.23.60.2 | grep -E 'transmitted'"
echo "Ohne DNS bleibt das Netz erreichbar, aber Namen lösen nicht auf: DNS ist die erste Abhängigkeit für nahezu jeden Dienst (AD, Mail, Web, Zertifikate)."
