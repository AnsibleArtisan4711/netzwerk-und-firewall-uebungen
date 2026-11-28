#!/usr/bin/env bash
# Gemeinsame Hilfen der Übungsreihe Netzwerktechnik. Nur im Testlabor als root ausführen (virtuelle Maschine, nicht auf einem Produktivsystem).
# Alle Dateien liegen unter /tmp/nt23; Namensräume (Präfix nt), Hintergrunddienste und Dateien werden am Ende wieder entfernt.
# Hinweis: Das sind Linux-Werkzeuge in Netzwerk-Namensräumen. Es laufen keine Switches, Router oder Access Points eines Herstellers.
W=/tmp/nt23
step() { echo; echo "## $*"; }
cmd() { echo "\$ $*"; "$@" 2>&1; return $?; }             # einzelner Befehl, Ausgabe samt Fehlermeldung
run() { echo "\$ $1"; bash -c "$1" 2>&1; return $?; }       # Zeile mit Pipe oder Umleitung als Text
ns_up() { for n in "$@"; do ip netns add "$n" 2>/dev/null; ip -n "$n" link set lo up; done; }
# Verbindung zweier Namensräume: link NS1 IF1 NS2 IF2
link() { ip link add "$2" type veth peer name "$4"; ip link set "$2" netns "$1"; ip link set "$4" netns "$3"; ip -n "$1" link set "$2" up; ip -n "$3" link set "$4" up; }
fwd() { for n in "$@"; do ip netns exec "$n" sysctl -qw net.ipv4.ip_forward=1; done; }   # Router: Weiterleiten an
IN() { local n=$1; shift; ip netns exec "$n" "$@"; }
export -f IN
lab_down() {
  for f in "$W"/*.pid "$W"/*/*.pid; do [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; done      # Hintergrunddienste mit PID-Datei
  for n in $(ip netns list 2>/dev/null | awk '{print $1}' | grep '^nt'); do ip netns pids "$n" 2>/dev/null | xargs -r kill 2>/dev/null; sleep 0.1; ip netns del "$n" 2>/dev/null; done
  for l in $(ip -br link 2>/dev/null | awk '{print $1}' | grep '^nt'); do ip link del "${l%@*}" 2>/dev/null; done
  for p in /proc/[0-9]*; do c=$(readlink "$p/cwd" 2>/dev/null); case $c in "$W"|"$W"/*|"$W (deleted)"|"$W"/*" (deleted)") [ "${p#/proc/}" != "$$" ] && kill "${p#/proc/}" 2>/dev/null;; esac; done
  rm -rf "$W"
}
lab_up() { lab_down >/dev/null 2>&1; mkdir -p "$W"; chmod 777 "$W"; cd "$W" || exit 1; export NO_PROXY="*" no_proxy="*"; unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy; }
trap 'lab_down >/dev/null 2>&1' EXIT
# Dienst im Hintergrund starten und auf den Port warten: bgstart NAMENSRAUM NAME PORT BEFEHL...   (PID in $W/NAME.pid)
bgstart() { local ns=$1 n=$2 p=$3; shift 3; (ip netns exec "$ns" "$@" >"$W/$n.log" 2>&1 & echo $! > "$W/$n.pid"); for i in $(seq 1 40); do ip netns exec "$ns" ss -ltnu 2>/dev/null | grep -q ":$p " && return 0; sleep 0.25; done; echo "Dienst $n kam nicht hoch (siehe $W/$n.log)"; return 1; }
