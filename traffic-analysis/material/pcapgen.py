#!/usr/bin/env python3
# pcapgen.py: erzeugt kleine Übungs-Mitschnitte (pcap) mit erfundenen Adressen, nur mit der Standardbibliothek.
# Aufruf: python3 pcapgen.py <szenario> <ausgabe.pcap>
# Szenarien: basis, retrans, lowwin, scan, beacon, exfil, dns, ping
import struct, sys, random, hashlib

MAC_A, MAC_B = bytes.fromhex('020000000001'), bytes.fromhex('020000000002')

def ip2b(a): return bytes(int(x) for x in a.split('.'))
def csum(b):
    if len(b) % 2: b += b'\0'
    s = sum(struct.unpack('!%dH' % (len(b) // 2), b))
    while s >> 16: s = (s & 0xffff) + (s >> 16)
    return ~s & 0xffff
def ipv4(src, dst, proto, payload, ident=1, ttl=64):
    h = struct.pack('!BBHHHBBH4s4s', 0x45, 0, 20 + len(payload), ident, 0x4000, ttl, proto, 0, ip2b(src), ip2b(dst))
    h = h[:10] + struct.pack('!H', csum(h)) + h[12:]
    return h + payload
def pseudo(src, dst, proto, seg): return ip2b(src) + ip2b(dst) + struct.pack('!BBH', 0, proto, len(seg))
def tcp(src, dst, sp, dp, seq, ack, flags, data=b'', win=65535, ident=1, opts=b''):
    off = (20 + len(opts)) // 4
    seg = struct.pack('!HHIIBBHHH', sp, dp, seq, ack, off << 4, flags, win, 0, 0) + opts + data
    c = csum(pseudo(src, dst, 6, seg) + seg)
    seg = seg[:16] + struct.pack('!H', c) + seg[18:]
    return ipv4(src, dst, 6, seg, ident)
def udp(src, dst, sp, dp, data, ident=1):
    seg = struct.pack('!HHHH', sp, dp, 8 + len(data), 0) + data
    c = csum(pseudo(src, dst, 17, seg) + seg) or 0xffff
    seg = seg[:6] + struct.pack('!H', c) + seg[8:]
    return ipv4(src, dst, 17, seg, ident)
def icmp(src, dst, typ, ident, seq, ttl=64):
    m = struct.pack('!BBHHH', typ, 0, 0, ident, seq) + b'abcdefgh'
    m = m[:2] + struct.pack('!H', csum(m)) + m[4:]
    return ipv4(src, dst, 1, m, seq, ttl)
def dns(txid, name, resp_ip=None):
    q = b''.join(bytes([len(p)]) + p.encode() for p in name.split('.')) + b'\0' + struct.pack('!HH', 1, 1)
    if resp_ip is None:
        return struct.pack('!HHHHHH', txid, 0x0100, 1, 0, 0, 0) + q
    a = struct.pack('!HHHLH', 0xc00c, 1, 1, 300, 4) + ip2b(resp_ip)
    return struct.pack('!HHHHHH', txid, 0x8180, 1, 1, 0, 0) + q + a
def frame(ippkt, rev=False):
    s, d = (MAC_B, MAC_A) if rev else (MAC_A, MAC_B)
    return d + s + b'\x08\x00' + ippkt
def schreiben(pfad, pakete):
    with open(pfad, 'wb') as f:
        f.write(struct.pack('<IHHiIII', 0xa1b2c3d4, 2, 4, 0, 0, 65535, 1))
        for t, p in sorted(pakete, key=lambda x: x[0]):
            sec, usec = int(t), int(round((t - int(t)) * 1e6))
            f.write(struct.pack('<IIII', 1797580800 + sec, usec, len(p), len(p)) + p)

C, S = '192.168.10.23', '192.168.10.80'
SYN, ACK, PSH, FIN, RST = 0x02, 0x10, 0x08, 0x01, 0x04
MSSOPT = b'\x02\x04\x05\xb4'

def handshake(c, s, cp, sp, t, rtt, seqc=1000, seqs=5000):
    return [(t, frame(tcp(c, s, cp, sp, seqc, 0, SYN, opts=MSSOPT))),
            (t + rtt, frame(tcp(s, c, sp, cp, seqs, seqc + 1, SYN | ACK, opts=MSSOPT), True)),
            (t + rtt + 0.0001, frame(tcp(c, s, cp, sp, seqc + 1, seqs + 1, ACK)))]

def sz_basis():
    p = []
    p.append((0.000, frame(udp(C, '192.168.10.53', 53012, 53, dns(0x1234, 'www.example.com')))))
    p.append((0.012, frame(udp('192.168.10.53', C, 53, 53012, dns(0x1234, 'www.example.com', S)), True)))
    t = 0.100
    p += handshake(C, S, 40000, 80, t, 0.020)
    get = b'GET / HTTP/1.1\r\nHost: www.example.com\r\n\r\n'
    p.append((0.1211, frame(tcp(C, S, 40000, 80, 1001, 5001, PSH | ACK, get))))
    p.append((0.1411, frame(tcp(S, C, 80, 40000, 5001, 1001 + len(get), ACK), True)))
    body = b'HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello'
    p.append((0.1711, frame(tcp(S, C, 80, 40000, 5001, 1001 + len(get), PSH | ACK, body), True)))
    p.append((0.1911, frame(tcp(C, S, 40000, 80, 1001 + len(get), 5001 + len(body), ACK))))
    p.append((0.1912, frame(tcp(C, S, 40000, 80, 1001 + len(get), 5001 + len(body), FIN | ACK))))
    p.append((0.2112, frame(tcp(S, C, 80, 40000, 5001 + len(body), 1002 + len(get), FIN | ACK), True)))
    p.append((0.2113, frame(tcp(C, S, 40000, 80, 1002 + len(get), 5002 + len(body), ACK))))
    p.append((0.300, frame(icmp(C, '192.168.10.1', 8, 7, 1))))
    p.append((0.302, frame(icmp('192.168.10.1', C, 0, 7, 1, 255), True)))
    return p

def sz_retrans():
    p = handshake(C, S, 40001, 8080, 0.0, 0.010)
    seq, t = 5001, 0.011
    segs = []
    for i in range(6):
        segs.append((seq, b'x' * 1000)); seq += 1000
    # Mitschnitt am Sender (Server): Segment 3 geht verloren (Empfänger sendet 3 doppelte ACKs)
    for i, (sq, d) in enumerate(segs):
        p.append((t + i * 0.001, frame(tcp(S, C, 8080, 40001, sq, 1001, ACK if i < 5 else PSH | ACK, d), True)))
    p.append((t + 0.0105, frame(tcp(C, S, 40001, 8080, 1001, segs[2][0], ACK))))  # ACK bis Segment 3 (erwartet 3)
    for k in range(3):
        p.append((t + 0.0110 + k * 0.0003, frame(tcp(C, S, 40001, 8080, 1001, segs[2][0], ACK))))  # doppelte ACKs
    p.append((t + 0.0125, frame(tcp(S, C, 8080, 40001, segs[2][0], 1001, ACK, segs[2][1], ident=99), True)))  # schnelle Neuübertragung
    p.append((t + 0.0230, frame(tcp(C, S, 40001, 8080, 1001, segs[5][0] + 1000, ACK))))
    return p

def sz_lowwin():
    p = handshake(C, S, 40002, 8080, 0.0, 0.010)
    p.append((0.011, frame(tcp(S, C, 8080, 40002, 5001, 1001, ACK, b'y' * 1000), True)))
    p.append((0.0111, frame(tcp(S, C, 8080, 40002, 6001, 1001, ACK, b'y' * 1000), True)))
    p.append((0.0215, frame(tcp(C, S, 40002, 8080, 1001, 7001, ACK, win=0))))
    p.append((0.2215, frame(tcp(S, C, 8080, 40002, 7001, 1001, ACK, b'', ident=5), True)))      # Zero-Window-Probe
    p.append((0.2315, frame(tcp(C, S, 40002, 8080, 1001, 7001, ACK, win=0))))
    p.append((1.5, frame(tcp(C, S, 40002, 8080, 1001, 7001, ACK, win=65535))))                  # Fensteraktualisierung
    p.append((1.5101, frame(tcp(S, C, 8080, 40002, 7001, 1001, ACK, b'y' * 1000), True)))
    p.append((1.5205, frame(tcp(C, S, 40002, 8080, 1001, 8001, ACK))))
    return p

def sz_scan():
    p = []; a, v = '192.168.10.99', '192.168.10.5'
    offen = {22, 80}; filtered = {25, 135}
    t = 0.0
    for i, port in enumerate(range(1, 41)):
        t += 0.005
        p.append((t, frame(tcp(a, v, 50000 + i, port, 1000 + i, 0, SYN, opts=MSSOPT, ident=i + 1))))
        if port in filtered: continue
        if port in offen: p.append((t + 0.0002, frame(tcp(v, a, port, 50000 + i, 7000, 1001 + i, SYN | ACK, opts=MSSOPT), True)))
        else: p.append((t + 0.0002, frame(tcp(v, a, port, 50000 + i, 0, 1001 + i, RST | ACK), True)))
    for h in range(10, 40):
        t += 0.004
        p.append((t, frame(tcp(a, '192.168.10.%d' % h, 51000 + h, 445, 1, 0, SYN, opts=MSSOPT, ident=h))))
    return p

def sz_beacon():
    random.seed(7); p = []; c, x = '192.168.10.23', '198.51.100.7'
    for i in range(30):
        t = i * 60 + random.uniform(-0.8, 0.8) + 1
        p += handshake(c, x, 45000 + i, 443, t, 0.030, 1000, 9000)
        p.append((t + 0.04, frame(tcp(c, x, 45000 + i, 443, 1001, 9001, PSH | ACK, b'k' * 120))))
        p.append((t + 0.07, frame(tcp(x, c, 443, 45000 + i, 9001, 1121, PSH | ACK, b'r' * 60), True)))
        p.append((t + 0.071, frame(tcp(c, x, 45000 + i, 443, 1121, 9061, FIN | ACK))))
    return p

def sz_exfil():
    p = []; c, x = '192.168.10.5', '198.51.100.7'
    p += handshake(c, x, 46000, 443, 0.0, 0.030)
    seq = 1001
    for i in range(1500):
        p.append((0.05 + i * 0.004, frame(tcp(c, x, 46000, 443, seq, 9001, ACK, b'd' * 1400))))
        seq += 1400
        if i % 20 == 19: p.append((0.05 + i * 0.004 + 0.001, frame(tcp(x, c, 443, 46000, 9001, seq, ACK), True)))
    # normaler kleiner Verkehr zum Vergleich
    p += handshake('192.168.10.23', '192.168.10.80', 47000, 80, 1.0, 0.02)
    p.append((1.05, frame(tcp('192.168.10.23', '192.168.10.80', 47000, 80, 1001, 5001, PSH | ACK, b'g' * 100))))
    p.append((1.08, frame(tcp('192.168.10.80', '192.168.10.23', 80, 47000, 5001, 1101, PSH | ACK, b'h' * 1400), True)))
    return p

def sz_dns():
    random.seed(11); p = []; t = 0.0; r = '192.168.10.53'
    for i, n in enumerate(['www.example.com', 'mail.example.com', 'intranet.example.com', 'www.example.com', 'wiki.example.com']):
        t += 1.0
        p.append((t, frame(udp(C, r, 53100 + i, 53, dns(100 + i, n)))))
        p.append((t + 0.01, frame(udp(r, C, 53, 53100 + i, dns(100 + i, n, '192.168.10.80')), True)))
    for i in range(12):
        t += 0.5
        label = hashlib.sha256(str(i).encode()).hexdigest()[:48]
        n = '%s.%s.tunnel.example.net' % (label[:30], label[30:])
        p.append((t, frame(udp(C, r, 53200 + i, 53, dns(200 + i, n)))))
    return p

def sz_ping():
    random.seed(3); p = []
    for i in range(20):
        t = i * 1.0; rtt = 0.002 + (0.040 if i in (7, 13) else random.uniform(0, 0.001))
        p.append((t, frame(icmp(C, '192.168.10.1', 8, 9, i + 1))))
        p.append((t + rtt, frame(icmp('192.168.10.1', C, 0, 9, i + 1, 255), True)))
    return p

SZ = dict(basis=sz_basis, retrans=sz_retrans, lowwin=sz_lowwin, scan=sz_scan, beacon=sz_beacon, exfil=sz_exfil, dns=sz_dns, ping=sz_ping)
if __name__ == '__main__':
    if len(sys.argv) != 3 or sys.argv[1] not in SZ:
        sys.exit('Aufruf: pcapgen.py <%s> <datei.pcap>' % '|'.join(SZ))
    pk = SZ[sys.argv[1]](); schreiben(sys.argv[2], pk); print(sys.argv[2], len(pk), 'Pakete')
