#!/usr/bin/env bash
# DHCP DORA tester - Bash port of DHCP_DORA.ps1
# Uses socat for UDP send, tcpdump for capture, tshark for DHCP option decoding.
# The generated client MAC is placed in BOOTP chaddr. Ethernet source MAC remains
# the selected adapter's actual MAC, matching the original PowerShell UDP approach.

set -Eeuo pipefail

VERSION="1.0"
COUNT=5
TIMEOUT_SEC=5
NO_BROADCAST_FLAG=0
RELEASE_AFTER=0
IFACE=""
IFINDEX=""
TMPDIR_DHCP=""
declare -a RESULTS=()

usage() {
    cat <<'EOF'
DHCP DORA Tester - Bash

Használat:
  sudo ./dhcp_dora.sh [-i interfész | -I index] [-c darab] [-t timeout]
                      [--no-broadcast-flag] [--release-after]

Kapcsolók:
  -i, --interface NAME       Hálózati interfész neve
  -I, --interface-index N    Hálózati interfész indexe
  -c, --count N              Generált DHCP-kliensek száma (1-254, alap: 5)
  -t, --timeout SEC          OFFER/ACK várakozási idő (1-60, alap: 5)
      --no-broadcast-flag    BOOTP broadcast flag kikapcsolása
      --release-after        DHCPRELEASE küldése sikeres ACK után
  -h, --help                 Súgó

Példák:
  sudo ./dhcp_dora.sh
  sudo ./dhcp_dora.sh -i ens36 -c 10
  sudo ./dhcp_dora.sh -I 2 -c 5 --release-after
EOF
}

die() { echo "HIBA: $*" >&2; exit 1; }

while (($#)); do
    case "$1" in
        -i|--interface) (($# >= 2)) || die "Hiányzó interfésznév."; IFACE="$2"; shift 2 ;;
        -I|--interface-index) (($# >= 2)) || die "Hiányzó interfészindex."; IFINDEX="$2"; shift 2 ;;
        -c|--count) (($# >= 2)) || die "Hiányzó kliensszám."; COUNT="$2"; shift 2 ;;
        -t|--timeout) (($# >= 2)) || die "Hiányzó timeout."; TIMEOUT_SEC="$2"; shift 2 ;;
        --no-broadcast-flag) NO_BROADCAST_FLAG=1; shift ;;
        --release-after) RELEASE_AFTER=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "Ismeretlen paraméter: $1" ;;
    esac
done

[[ "$COUNT" =~ ^[0-9]+$ ]] && ((COUNT >= 1 && COUNT <= 254)) || die "A kliensszám 1 és 254 között lehet."
[[ "$TIMEOUT_SEC" =~ ^[0-9]+$ ]] && ((TIMEOUT_SEC >= 1 && TIMEOUT_SEC <= 60)) || die "A timeout 1 és 60 másodperc között lehet."
(( EUID == 0 )) || die "Futtasd rootként: sudo $0"

for cmd in ip socat tcpdump tshark xxd od awk; do
    command -v "$cmd" >/dev/null 2>&1 || die "Hiányzó parancs: $cmd"
done

TMPDIR_DHCP="$(mktemp -d -t dhcp-dora.XXXXXX)"
cleanup() { [[ -n "${TMPDIR_DHCP:-}" && -d "$TMPDIR_DHCP" ]] && rm -rf "$TMPDIR_DHCP"; }
trap cleanup EXIT INT TERM

list_interfaces() {
    echo
    echo "Elérhető hálózati interfészek:"
    local n=0 name state mac ipaddr idx
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        ((n+=1))
        state="$(cat "/sys/class/net/$name/operstate" 2>/dev/null || echo unknown)"
        mac="$(cat "/sys/class/net/$name/address" 2>/dev/null || echo -)"
        ipaddr="$(ip -o -4 addr show dev "$name" 2>/dev/null | awk 'NR==1 {sub(/\/.*/, "", $4); print $4}')"
        idx="$(cat "/sys/class/net/$name/ifindex" 2>/dev/null || echo 0)"
        printf '  %d. %-14s Index: %-4s IPv4: %-16s MAC: %-17s Állapot: %s\n' \
            "$n" "$name" "$idx" "${ipaddr:--}" "$mac" "$state"
    done < <(ls /sys/class/net)
}

if [[ -n "$IFINDEX" ]]; then
    IFACE="$(ip -o link show | awk -F': ' -v idx="$IFINDEX" '$1 == idx {sub(/@.*/, "", $2); print $2}')"
    [[ -n "$IFACE" ]] || die "Nem található ilyen interfészindex: $IFINDEX"
elif [[ -z "$IFACE" ]]; then
    list_interfaces
    read -r -p "Válaszd ki az interfészt (sorszám): " choice
    [[ "$choice" =~ ^[0-9]+$ ]] || die "Érvénytelen választás."
    IFACE="$(ls /sys/class/net | sed -n "${choice}p")"
    [[ -n "$IFACE" ]] || die "Érvénytelen interfészválasztás."
fi

[[ -d "/sys/class/net/$IFACE" ]] || die "Nem létezik ilyen interfész: $IFACE"
LOCAL_IP="$(ip -o -4 addr show dev "$IFACE" scope global | awk 'NR==1 {sub(/\/.*/, "", $4); print $4}')"
[[ -n "$LOCAL_IP" ]] || die "A kiválasztott interfészen nincs globális IPv4-cím."
IFINDEX_REAL="$(cat "/sys/class/net/$IFACE/ifindex")"
IFACE_MAC="$(cat "/sys/class/net/$IFACE/address")"
BROADCAST_FLAG=$((1 - NO_BROADCAST_FLAG))

echo "================================================================"
echo "DHCP DORA teszt indítása ($COUNT generált MAC-címmel)"
echo "  Interfész     : $IFACE (Index: $IFINDEX_REAL)"
echo "  Helyi IP      : $LOCAL_IP"
echo "  Adapter MAC   : $IFACE_MAC"
echo "  BroadcastFlag : $([[ $BROADCAST_FLAG -eq 1 ]] && echo ON || echo OFF)"
echo "  Release utána : $([[ $RELEASE_AFTER -eq 1 ]] && echo IGEN || echo NEM)"
echo "================================================================"

random_hex() {
    local bytes="$1"
    od -An -N "$bytes" -tx1 /dev/urandom | tr -d ' \n'
}

build_packet_hex() {
    local msg="$1" mac="$2" xid="$3" ciaddr="${4:-00000000}" requested="${5:-}" server="${6:-}"
    local flags="0000" chaddr sname file opts
    [[ "$BROADCAST_FLAG" -eq 1 && "$msg" -ne 7 ]] && flags="8000"
    chaddr="${mac}00000000000000000000" # 6-byte chaddr + 10-byte padding
    printf -v sname '%0128d' 0       # 64 bytes
    printf -v file '%0256d' 0        # 128 bytes
    opts="3501$(printf '%02x' "$msg")"
    if [[ -n "$requested" ]]; then opts+="3204$(printf '%s' "$requested" | awk -F. '{printf "%02x%02x%02x%02x",$1,$2,$3,$4}')"; fi
    if [[ -n "$server" ]]; then opts+="3604$(printf '%s' "$server" | awk -F. '{printf "%02x%02x%02x%02x",$1,$2,$3,$4}')"; fi
    if [[ "$msg" -eq 1 || "$msg" -eq 3 ]]; then opts+="37050103060f33"; fi
    opts+="ff"
    # BOOTP fixed header = 236 bytes, then DHCP magic cookie and options.
    printf '%s' "01010600${xid}0000${flags}${ciaddr}000000000000000000000000${chaddr}${sname}${file}63825363${opts}"
}

send_packet() {
    local hex="$1" destination="$2"
    printf '%s' "$hex" | xxd -r -p | socat - "UDP4-DATAGRAM:${destination}:67,so-broadcast,bind=${LOCAL_IP}:68"
}

capture_reply() {
    local outfile="$1"
    # Capture the first DHCP server reply to the client port. Capture starts before send.
    timeout "$TIMEOUT_SEC" tcpdump -i "$IFACE" -nn -s0 -U -c 1 -w "$outfile" \
        'udp src port 67 and udp dst port 68' >/dev/null 2>&1 || true
}

decode_reply() {
    local pcap="$1"
    [[ -s "$pcap" ]] || return 1
    tshark -r "$pcap" -Y 'bootp' -T fields \
        -E separator='|' -E occurrence=a -E aggregator=',' \
        -e bootp.option.dhcp \
        -e bootp.yiaddr \
        -e bootp.option.dhcp_server_id \
        -e bootp.option.subnet_mask \
        -e bootp.option.router \
        -e bootp.option.domain_name_server \
        -e bootp.option.ip_lease_time 2>/dev/null | head -n 1
}

declare -a ROWS=()
for ((n=1; n<=COUNT; n++)); do
    MAC_HEX="$(random_hex 6)"
    # Locally administered unicast MAC: set bit 1 and clear multicast bit.
    first=$((16#${MAC_HEX:0:2}))
    first=$(((first & 254) | 2))
    printf -v first_hex '%02x' "$first"
    MAC_HEX="${first_hex}${MAC_HEX:2}"
    MAC_FMT="$(echo "$MAC_HEX" | sed 's/../&:/g; s/:$//' | tr '[:lower:]' '[:upper:]')"
    XID="$(random_hex 4)"
    XID_UP="$(echo "$XID" | tr '[:lower:]' '[:upper:]')"

    echo
    echo "[$n/$COUNT] Kliens MAC: $MAC_FMT (XID: 0x$XID_UP)"
    discover_pcap="$TMPDIR_DHCP/discover_${n}.pcap"
    (capture_reply "$discover_pcap") &
    capture_pid=$!
    sleep 0.35
    DISCOVER_HEX="$(build_packet_hex 1 "$MAC_HEX" "$XID")"
    send_packet "$DISCOVER_HEX" "255.255.255.255"
    wait "$capture_pid" || true

    OFFER_LINE="$(decode_reply "$discover_pcap" "$XID" || true)"
    IFS='|' read -r OFFER_TYPE OFFER_IP OFFER_SERVER OFFER_MASK OFFER_ROUTER OFFER_DNS OFFER_LEASE <<< "$OFFER_LINE"
    if [[ "$OFFER_TYPE" != "2" || -z "$OFFER_IP" || "$OFFER_IP" == "0.0.0.0" ]]; then
        echo "  [O] OFFER: TIMEOUT (nem érkezett ajánlat)"
        ROWS+=("$n|$MAC_FMT|TIMEOUT (Offer)|-|-|-|-|-|-")
        continue
    fi
    [[ -n "$OFFER_SERVER" ]] || OFFER_SERVER="255.255.255.255"
    echo "  [O] OFFER fogadva -> Felajánlott IP: $OFFER_IP | Szerver: $OFFER_SERVER"

    ack_pcap="$TMPDIR_DHCP/ack_${n}.pcap"
    (capture_reply "$ack_pcap") &
    capture_pid=$!
    sleep 0.35
    REQUEST_HEX="$(build_packet_hex 3 "$MAC_HEX" "$XID" "00000000" "$OFFER_IP" "$OFFER_SERVER")"
    send_packet "$REQUEST_HEX" "255.255.255.255"
    wait "$capture_pid" || true

    ACK_LINE="$(decode_reply "$ack_pcap" "$XID" || true)"
    IFS='|' read -r ACK_TYPE ACK_IP ACK_SERVER ACK_MASK ACK_ROUTER ACK_DNS ACK_LEASE <<< "$ACK_LINE"
    if [[ -z "$ACK_TYPE" ]]; then
        echo "  [A] ACK: TIMEOUT (nem érkezett visszaigazolás)"
        ROWS+=("$n|$MAC_FMT|TIMEOUT (Ack)|$OFFER_IP|$OFFER_SERVER|-|-|-|-")
        continue
    fi
    [[ -n "$ACK_IP" ]] || ACK_IP="$OFFER_IP"
    [[ -n "$ACK_SERVER" ]] || ACK_SERVER="$OFFER_SERVER"

    if [[ "$ACK_TYPE" == "5" ]]; then
        STATUS="DORA OK (ACK)"
        echo "  [A] DHCPACK fogadva -> Sikeres címkiosztás: $ACK_IP (Lease: ${ACK_LEASE:-ismeretlen} mp)"
    elif [[ "$ACK_TYPE" == "6" ]]; then
        STATUS="FAILED (DHCPNAK)"
        echo "  [A] DHCPNAK fogadva -> A szerver elutasította a kérést!"
    else
        STATUS="FAILED (Type $ACK_TYPE)"
        echo "  [A] Nem várt DHCP válasz: $ACK_TYPE"
    fi

    if [[ "$RELEASE_AFTER" -eq 1 && "$ACK_TYPE" == "5" ]]; then
        RELEASE_HEX="$(build_packet_hex 7 "$MAC_HEX" "$XID" "$(printf '%s' "$ACK_IP" | awk -F. '{printf "%02x%02x%02x%02x",$1,$2,$3,$4}')" "" "$ACK_SERVER")"
        send_packet "$RELEASE_HEX" "$ACK_SERVER"
        STATUS+=" + Released"
        echo "  [-] DHCPRELEASE elküldve."
    fi
    ROWS+=("$n|$MAC_FMT|$STATUS|$ACK_IP|$ACK_SERVER|${ACK_MASK:--}|${ACK_ROUTER:--}|${ACK_DNS:--}|${ACK_LEASE:--}")
    (( n < COUNT )) && sleep 0.3
done

echo
echo "Összesített DORA eredmények:"
printf '%-4s | %-17s | %-20s | %-15s | %-15s | %-15s | %-15s | %-25s | %s\n' \
    "#" "ClientMAC" "DORA_Status" "AssignedIP" "ServerIP" "SubnetMask" "Gateway" "DNS" "LeaseTimeSec"
printf '%s\n' "-----+-------------------+----------------------+-----------------+-----------------+-----------------+-----------------+---------------------------+-------------"
ok=0
for row in "${ROWS[@]}"; do
    IFS='|' read -r c mac status ip server mask router dns lease <<< "$row"
    printf '%-4s | %-17s | %-20s | %-15s | %-15s | %-15s | %-15s | %-25s | %s\n' \
        "$c" "$mac" "$status" "$ip" "$server" "$mask" "$router" "$dns" "$lease"
    [[ "$status" == DORA\ OK* ]] && ((ok+=1))
done
echo
echo "Eredmény: $ok/${#ROWS[@]} sikeres DORA folyamat."
echo "Megjegyzés: a program az eredeti PowerShell-változathoz hasonlóan a BOOTP CHADDR mezőben változtatja a kliens-MAC-et."
