#!/usr/bin/env bash
# Modul 3: IP-Adressierung, Subnetting und IPv6. Rechnungen mit Python (ipaddress), Adressplan mit VLSM, IPAM-Prüfung (Überschneidungen, Dubletten), Default Gateway im Namensraum, IPv6 nur gerechnet (Kernel ohne IPv6).
. "$(dirname "$0")/../lab.sh"
lab_up
step "1. IPv4 und CIDR: Netz, Broadcast, Hosts, Maske"
python3 - <<'P'
import ipaddress as ip
for c in ['192.168.10.77/24', '10.20.30.40/22', '172.16.5.9/27', '203.0.113.130/25']:
    n = ip.ip_interface(c).network; i = ip.ip_interface(c)
    print('%-18s Netz %-18s Maske %-15s Broadcast %-15s Hosts %5d  erste/letzte %s / %s' % (c, n, n.netmask, n.broadcast_address, n.num_addresses - 2, n[1], n[-2]))
P
echo "Hosts = 2^(32 - Präfix) - 2 (Netz- und Broadcast-Adresse sind nicht vergeben; /31 und /32 sind Sonderfälle)."
step "2. Subnetting: ein /24 in vier gleiche Teile, dann VLSM nach Bedarf"
python3 - <<'P'
import ipaddress as ip, math
print('Gleiche Teile:', [str(s) for s in ip.ip_network('10.23.0.0/24').subnets(prefixlen_diff=2)])
bedarf = [('Server', 100), ('Büro', 50), ('WLAN', 25), ('Management', 10), ('Transfer A-B', 2)]
frei = ip.ip_network('10.23.8.0/24'); pos = int(frei.network_address)
print('VLSM aus 10.23.8.0/24 (große Bereiche zuerst):')
for name, h in sorted(bedarf, key=lambda x: -x[1]):
    bits = math.ceil(math.log2(h + 2)); pf = 32 - bits; n = ip.ip_network((pos, pf)); pos += n.num_addresses
    print('  %-13s braucht %3d Hosts -> /%d %-16s (%d nutzbar)' % (name, h, pf, n, n.num_addresses - 2))
print('Rest ab', ip.ip_address(pos), 'bis', frei.broadcast_address)
P
step "3. Default Gateway: ohne Gateway nur das eigene Netz, mit falschem Gateway keine Antwort"
ns_up ntc ntr nts
link ntc c0 ntr r0; link ntr r1 nts s0; fwd ntr
ip -n ntc addr add 10.23.3.10/24 dev c0; ip -n ntr addr add 10.23.3.1/24 dev r0; ip -n ntr addr add 10.23.4.1/24 dev r1; ip -n nts addr add 10.23.4.20/24 dev s0
ip -n nts route add 10.23.3.0/24 via 10.23.4.1
run "IN ntc ping -c1 -W1 10.23.4.20 2>&1 | tail -2 | head -1"
ip -n ntc route add default via 10.23.3.250
run "IN ntc ping -c1 -W1 10.23.4.20 2>&1 | grep -E 'Unreachable|loss' | head -1"
ip -n ntc route del default; ip -n ntc route add default via 10.23.3.1
run "IN ntc ping -c1 -W1 10.23.4.20 | grep -E 'bytes from|loss' | head -1"
run "IN ntc ip route get 10.23.4.20"
step "4. Private und öffentliche Adressen (RFC 1918, Dokumentationsbereiche)"
python3 - <<'P'
import ipaddress as ip
for a in ['10.1.2.3', '172.16.0.1', '172.32.0.1', '192.168.1.1', '100.64.0.1', '169.254.1.1', '203.0.113.5', '8.8.8.8', '127.0.0.1']:
    x = ip.ip_address(a); print('%-14s privat=%-5s global=%-5s link-local=%-5s loopback=%s' % (a, x.is_private, x.is_global, x.is_link_local, x.is_loopback))
P
echo "Hinweis: Python stuft 100.64.0.0/10 (Carrier-grade NAT) als weder privat noch global ein und 203.0.113.0/24 (Dokumentation) als nicht global; 172.32.0.1 liegt außerhalb von 172.16.0.0/12 und ist öffentlich. Die Einstufung gehört zur Python-Bibliothek, nicht zu einer Norm."
step "5. IPv6: Notation, Präfixe, Planung (nur gerechnet, der Kernel des Containers hat kein IPv6)"
python3 - <<'P'
import ipaddress as ip
a = ip.ip_interface('2001:db8:10:1::25/64')
print('Adresse', a.ip.exploded, '| kurz', a.ip, '| Netz', a.network, '| Hosts im /64:', 2**64)
site = ip.ip_network('2001:db8:10::/48')
print('Ein /48 enthält', 2**16, '/64-Netze; die ersten vier:', [str(s) for s, _ in zip(site.subnets(new_prefix=64), range(4))])
for p, w in [('fe80::1', 'Link-Local'), ('fd12:3456:789a::1', 'Unique Local (privat)'), ('2001:db8::1', 'Dokumentation'), ('ff02::1', 'Multicast alle Hosts')]:
    x = ip.ip_address(p); print('%-20s %-24s link-local=%s private=%s multicast=%s' % (p, w, x.is_link_local, x.is_private, x.is_multicast))
mac = '52:54:00:12:34:56'; b = bytearray.fromhex(mac.replace(':', '')); b[0] ^= 2
eui = bytes(b[:3]) + b'\xff\xfe' + bytes(b[3:]); print('EUI-64 aus', mac, '->', ':'.join('%02x%02x' % (eui[i], eui[i+1]) for i in range(0, 8, 2)))
P
run "ip -6 addr show dev lo 2>&1 | head -2; [ -e /proc/sys/net/ipv6/conf/all/disable_ipv6 ] && echo IPv6-im-Kernel-vorhanden || echo Kernel-ohne-IPv6"
step "6. IPAM-Bezug: Adressplan als Tabelle prüfen (Überschneidung, Dubletten, Gateway im Netz)"
cat > ipam.csv <<'C'
netz;vlan;zweck;gateway
10.23.10.0/24;10;Server;10.23.10.1
10.23.20.0/24;20;Büro;10.23.20.1
10.23.20.128/25;21;WLAN;10.23.20.129
10.23.30.0/25;30;Management;10.23.30.254
10.23.40.0/24;20;Gäste;10.23.50.1
C
cat > ipam_pruefen.py <<'P'
"""Prüft einen IPAM-Auszug (CSV, Semikolon): Überschneidungen, doppelte VLAN-IDs, Gateway außerhalb des Netzes."""
import csv, ipaddress as ip, sys
rows = list(csv.DictReader(open(sys.argv[1], encoding='utf-8'), delimiter=';')); fehler = 0
for i, a in enumerate(rows):
    na = ip.ip_network(a['netz'])
    if ip.ip_address(a['gateway']) not in na: print('FEHLER Gateway %s liegt nicht in %s (%s)' % (a['gateway'], na, a['zweck'])); fehler += 1
    for b in rows[i + 1:]:
        nb = ip.ip_network(b['netz'])
        if na.overlaps(nb): print('FEHLER Überschneidung %s (%s) und %s (%s)' % (na, a['zweck'], nb, b['zweck'])); fehler += 1
        if a['vlan'] == b['vlan']: print('FEHLER VLAN %s doppelt: %s und %s' % (a['vlan'], a['zweck'], b['zweck'])); fehler += 1
print('Ergebnis: %d Fehler in %d Zeilen' % (fehler, len(rows))); sys.exit(1 if fehler else 0)
P
run "python3 ipam_pruefen.py ipam.csv; echo Exit-Status \$?"
