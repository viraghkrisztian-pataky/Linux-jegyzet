#!/usr/bin/env bash
# DHCP DORA tester for Kea DHCPv4. Sends five (by default) simulated clients.
# Compatible with Wireshark/TShark DHCP field naming (lease time: ip_address_lease_time).
# Requires: iproute2, socat, tcpdump, tshark, xxd, coreutils, gawk
set -Eeuo pipefail

VERSION="2.1"
IFACE=""
COUNT=5
TIMEOUT=5
RELEASE_AFTER=0
BROADCAST_FLAG=1

usage() {
  cat <<USAGE
DHCP DORA tester v${VERSION} (Kea DHCPv4)

Usage: sudo $0 [-i INTERFACE] [-c CLIENTS] [-t TIMEOUT] [--release-after] [--no-broadcast-flag]

  -i, --interface NAME       Network interface (e.g. ens36)
  -c, --count N              Number of simulated clients (1-254, default: 5)
  -t, --timeout SEC          Wait time for each DHCP response (1-60, default: 5)
      --release-after        Send DHCP RELEASE after successful ACK
      --no-broadcast-flag    Clear the BOOTP broadcast flag
  -h, --help                 Show this help

Run this only on a network you own or are authorized to test.
USAGE
}

while (($#)); do
  case "$1" in
    -i|--interface) [[ $# -ge 2 ]] || { echo "Missing interface name" >&2; exit 2; }; IFACE="$2"; shift 2 ;;
    -c|--count) [[ $# -ge 2 ]] || { echo "Missing client count" >&2; exit 2; }; COUNT="$2"; shift 2 ;;
    -t|--timeout) [[ $# -ge 2 ]] || { echo "Missing timeout" >&2; exit 2; }; TIMEOUT="$2"; shift 2 ;;
    --release-after) RELEASE_AFTER=1; shift ;;
    --no-broadcast-flag) BROADCAST_FLAG=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ "$COUNT" =~ ^[0-9]+$ ]] && (( COUNT >= 1 && COUNT <= 254 )) || { echo "Client count must be 1..254" >&2; exit 2; }
[[ "$TIMEOUT" =~ ^[0-9]+$ ]] && (( TIMEOUT >= 1 && TIMEOUT <= 60 )) || { echo "Timeout must be 1..60 seconds" >&2; exit 2; }
(( EUID == 0 )) || { echo "Run as root: sudo $0" >&2; exit 1; }

for cmd in ip socat tcpdump tshark xxd awk od timeout; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing dependency: $cmd" >&2; exit 1; }
done

if [[ -z "$IFACE" ]]; then
  echo "Available IPv4 interfaces:"
  ip -o -4 addr show | awk '{print "  " $2 "  " $4}'
  read -r -p "Interface to test: " IFACE
fi
ip link show dev "$IFACE" >/dev/null 2>&1 || { echo "Interface not found: $IFACE" >&2; exit 1; }
IFACE_IP="$(ip -o -4 addr show dev "$IFACE" scope global | awk 'NR==1 {split($4,a,"/"); print a[1]}')"
[[ -n "$IFACE_IP" ]] || { echo "No global IPv4 address found on $IFACE" >&2; exit 1; }

WORKDIR="$(mktemp -d /tmp/dhcp-dora.XXXXXX)"
TCPDUMP_PID=""
cleanup() {
  if [[ -n "$TCPDUMP_PID" ]] && kill -0 "$TCPDUMP_PID" 2>/dev/null; then
    kill -INT "$TCPDUMP_PID" 2>/dev/null || true
    wait "$TCPDUMP_PID" 2>/dev/null || true
  fi
  rm -rf "$WORKDIR"
}
trap cleanup EXIT INT TERM

# Validate the field names against the installed tshark version before testing.
FIELDS="$(tshark -G fields 2>/dev/null)"
PROTO=""
for candidate in dhcp bootp; do
  if grep -Fq $'\t'"${candidate}.id"$'\t' <<<"$FIELDS" && \
     grep -Fq $'\t'"${candidate}.option.dhcp"$'\t' <<<"$FIELDS" && \
     grep -Fq $'\t'"${candidate}.ip.your"$'\t' <<<"$FIELDS"; then
    PROTO="$candidate"
    break
  fi
done
[[ -n "$PROTO" ]] || { echo "Cannot find compatible DHCP/BOOTP fields in tshark" >&2; exit 1; }
for suffix in option.dhcp_server_id option.subnet_mask option.router option.domain_name_server option.ip_address_lease_time; do
  grep -Fq $'\t'"${PROTO}.${suffix}"$'\t' <<<"$FIELDS" || { echo "This tshark version does not expose required field: ${PROTO}.${suffix}" >&2; exit 1; }
done

ip_hex() {
  local a b c d
  IFS=. read -r a b c d <<<"$1"
  printf '%02x%02x%02x%02x' "$a" "$b" "$c" "$d"
}

# Build a BOOTP/DHCPv4 packet. Arguments: xid mac msgtype [requested-ip] [server-id] [ciaddr]
build_packet() {
  local xid="$1" mac="$2" msg="$3" req_ip="${4:-}" server_id="${5:-}" ciaddr="${6:-00000000}"
  local machex flags chaddr options
  machex="${mac//:/}"
  if (( BROADCAST_FLAG )); then flags="8000"; else flags="0000"; fi
  chaddr="${machex}00000000000000000000"
  options="3501$(printf '%02x' "$msg")37050103060f33"
  if [[ -n "$req_ip" ]]; then options+="3204$(ip_hex "$req_ip")"; fi
  if [[ -n "$server_id" ]]; then options+="3604$(ip_hex "$server_id")"; fi
  options+="ff"
  # BOOTP fixed header: 236 bytes, followed by magic cookie and options.
  local fixed="01010600${xid}0000${flags}${ciaddr}000000000000000000000000${chaddr}"
  fixed+="$(printf '%0128s' '' | tr ' ' '0')"  # sname: 64 bytes
  fixed+="$(printf '%0256s' '' | tr ' ' '0')"  # file: 128 bytes
  printf '%s' "${fixed}63825363${options}"
}

send_packet() {
  local hex="$1" destination="${2:-255.255.255.255}"
  printf '%s' "$hex" | xxd -r -p | timeout 2 socat -u - "UDP4-DATAGRAM:${destination}:67,sourceport=68,broadcast,bind=${IFACE_IP}" 2>/dev/null
}

# Query the capture for a given XID and DHCP message type; return pipe-separated fields.
get_reply() {
  local pcap="$1" xid="$2" msg="$3"
  tshark -r "$pcap" -Y "${PROTO}.id == 0x${xid} && ${PROTO}.option.dhcp == ${msg}" \
    -T fields -E separator='|' -E occurrence=a -E aggregator=, \
    -e "${PROTO}.ip.your" -e "${PROTO}.option.dhcp_server_id" -e "${PROTO}.option.subnet_mask" \
    -e "${PROTO}.option.router" -e "${PROTO}.option.domain_name_server" -e "${PROTO}.option.ip_address_lease_time" 2>/dev/null | head -n 1
}

printf '\nDHCP DORA TESZT - Kea DHCPv4 (v%s)\n' "$VERSION"
printf 'Interfész: %s (%s)\nSzimulált kliensek: %s\nTimeout: %ss\n' "$IFACE" "$IFACE_IP" "$COUNT" "$TIMEOUT"
printf 'A folyamat minden kliensnél: DISCOVER -> OFFER -> REQUEST -> ACK/NAK\n\n'

SUCCESS=0
RESULTS="$WORKDIR/results.tsv"
: > "$RESULTS"

stop_capture() {
  if [[ -n "$TCPDUMP_PID" ]] && kill -0 "$TCPDUMP_PID" 2>/dev/null; then
    kill -INT "$TCPDUMP_PID" 2>/dev/null || true
    wait "$TCPDUMP_PID" 2>/dev/null || true
  fi
  TCPDUMP_PID=""
}

for ((i=1; i<=COUNT; i++)); do
  MAC="02:00:00:$(printf '%02x' $(((i >> 16) & 255))):$(printf '%02x' $(((i >> 8) & 255))):$(printf '%02x' $((i & 255)))"
  XID="$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')"
  PCAP="$WORKDIR/client${i}.pcap"
  CAPLOG="$WORKDIR/tcpdump${i}.log"
  OFFER_IP="-"; SERVER_IP="-"; ASSIGNED_IP="-"
  MASK="-"; ROUTER="-"; DNS="-"; LEASE="-"
  D_STATUS="HIBA"; O_STATUS="-"; R_STATUS="-"; A_STATUS="-"; RESULT="SIKERTELEN"

  printf '\n============================================================\n'
  printf 'KLIENS %d/%d | MAC: %s | XID: %s\n' "$i" "$COUNT" "$MAC" "$XID"
  printf '============================================================\n'

  tcpdump -U -n -i "$IFACE" -w "$PCAP" 'udp src port 67 and dst port 68' >/dev/null 2>"$CAPLOG" &
  TCPDUMP_PID=$!
  sleep 0.4

  # D - DHCPDISCOVER
  DISCOVER="$(build_packet "$XID" "$MAC" 1)"
  if send_packet "$DISCOVER"; then
    D_STATUS="OK"
    printf '[D] DHCPDISCOVER elküldve  -> broadcast 255.255.255.255:67\n'
  else
    printf '[D] HIBA: a DHCPDISCOVER küldése nem sikerült.\n'
    stop_capture
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "Client$i" "$MAC" "$OFFER_IP" "$ASSIGNED_IP" "$SERVER_IP" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$D_STATUS" "$O_STATUS" "$R_STATUS/$A_STATUS" >> "$RESULTS"
    continue
  fi

  # O - DHCPOFFER
  OFFER=""
  for ((w=0; w<TIMEOUT*5; w++)); do
    OFFER="$(get_reply "$PCAP" "$XID" 2 || true)"
    [[ -n "$OFFER" ]] && break
    sleep 0.2
  done
  if [[ -z "$OFFER" ]]; then
    printf '[O] TIMEOUT: nem érkezett DHCPOFFER %ss alatt.\n' "$TIMEOUT"
    stop_capture
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "Client$i" "$MAC" "$OFFER_IP" "$ASSIGNED_IP" "$SERVER_IP" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$D_STATUS" "TIMEOUT" "$R_STATUS/$A_STATUS" >> "$RESULTS"
    continue
  fi
  IFS='|' read -r OFFER_IP SERVER_ID _OFFER_MASK _OFFER_ROUTER _OFFER_DNS _OFFER_LEASE <<< "$OFFER"
  OFFER_IP="${OFFER_IP%%,*}"; SERVER_IP="${SERVER_ID%%,*}"
  if [[ -z "$OFFER_IP" || -z "$SERVER_IP" ]]; then
    printf '[O] HIBA: hibás DHCPOFFER (hiányzó kiosztott cím vagy szerverazonosító).\n'
    stop_capture
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "Client$i" "$MAC" "${OFFER_IP:--}" "$ASSIGNED_IP" "${SERVER_IP:--}" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$D_STATUS" "HIBÁS" "$R_STATUS/$A_STATUS" >> "$RESULTS"
    continue
  fi
  O_STATUS="OK"
  printf '[O] DHCPOFFER fogadva       -> felajánlott IP: %s | DHCP-szerver: %s\n' "$OFFER_IP" "$SERVER_IP"

  # R - DHCPREQUEST
  REQUEST="$(build_packet "$XID" "$MAC" 3 "$OFFER_IP" "$SERVER_IP")"
  if send_packet "$REQUEST"; then
    R_STATUS="OK"
    printf '[R] DHCPREQUEST elküldve   -> kért IP: %s | kiválasztott szerver: %s\n' "$OFFER_IP" "$SERVER_IP"
  else
    printf '[R] HIBA: a DHCPREQUEST küldése nem sikerült.\n'
    stop_capture
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "Client$i" "$MAC" "$OFFER_IP" "$ASSIGNED_IP" "$SERVER_IP" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$D_STATUS" "$O_STATUS" "SEND HIBA/-" >> "$RESULTS"
    continue
  fi

  # A - DHCPACK or DHCPNAK
  ACK=""; NAK=""
  for ((w=0; w<TIMEOUT*5; w++)); do
    ACK="$(get_reply "$PCAP" "$XID" 5 || true)"
    NAK="$(get_reply "$PCAP" "$XID" 6 || true)"
    [[ -n "$ACK" || -n "$NAK" ]] && break
    sleep 0.2
  done

  if [[ -n "$ACK" ]]; then
    # get_reply field order: yiaddr | server-id | mask | router | DNS | lease
    IFS='|' read -r ACK_IP ACK_SERVER ACK_MASK ACK_ROUTER ACK_DNS ACK_LEASE <<< "$ACK"
    ASSIGNED_IP="${ACK_IP%%,*}"; [[ -n "$ASSIGNED_IP" ]] || ASSIGNED_IP="$OFFER_IP"
    ACK_SERVER="${ACK_SERVER%%,*}"; [[ -n "$ACK_SERVER" ]] && SERVER_IP="$ACK_SERVER"
    MASK="${ACK_MASK%%,*}"; [[ -n "$MASK" ]] || MASK="-"
    ROUTER="${ACK_ROUTER%%,*}"; [[ -n "$ROUTER" ]] || ROUTER="-"
    DNS="${ACK_DNS//,/ , }"; [[ -n "$DNS" ]] || DNS="-"
    LEASE="${ACK_LEASE%%,*}"; [[ -n "$LEASE" ]] || LEASE="-"
    A_STATUS="ACK"; RESULT="SIKERES"; ((SUCCESS+=1))
    printf '[A] DHCPACK fogadva        -> kiosztott IP: %s\n' "$ASSIGNED_IP"
    printf '    Maszk: %s | Gateway: %s | DNS: %s | Lease: %s másodperc\n' "$MASK" "$ROUTER" "$DNS" "$LEASE"
    if (( RELEASE_AFTER )); then
      RELEASE="$(build_packet "$XID" "$MAC" 7 '' "$SERVER_IP" "$(ip_hex "$ASSIGNED_IP")")"
      if send_packet "$RELEASE" "$SERVER_IP"; then
        printf '[-] DHCPRELEASE elküldve   -> a tesztlease felszabadítását kértük.\n'
      else
        printf '[-] FIGYELEM: DHCPRELEASE küldése sikertelen.\n'
      fi
    fi
  elif [[ -n "$NAK" ]]; then
    A_STATUS="NAK"; RESULT="ELUTASÍTVA"
    printf '[A] DHCPNAK fogadva        -> a szerver elutasította a kérést.\n'
  else
    A_STATUS="TIMEOUT"; RESULT="NINCS ACK"
    printf '[A] TIMEOUT: nem érkezett DHCPACK vagy DHCPNAK %ss alatt.\n' "$TIMEOUT"
  fi

  stop_capture
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "Client$i" "$MAC" "$OFFER_IP" "$ASSIGNED_IP" "$SERVER_IP" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$D_STATUS" "$O_STATUS" "$R_STATUS/$A_STATUS" >> "$RESULTS"
  (( i < COUNT )) && sleep 0.3
done

printf '\n\n====================== ÖSSZESÍTŐ TÁBLÁZAT ======================\n'
printf '%-8s %-17s %-15s %-15s %-15s %-15s %-18s %-30s %-10s %-8s %-8s %-12s\n' \
  'Kliens' 'MAC-cím' 'OFFER IP' 'ACK IP' 'DHCP-szerver' 'Maszk' 'Gateway' 'DNS' 'Lease' 'DISCOVER' 'OFFER' 'REQUEST/ACK'
printf '%s\n' '---------------------------------------------------------------------------------------------------------------------------------------------------------------'
while IFS=$'\t' read -r C MAC OIP AIP SIP MASK ROUTER DNS LEASE DS OS RS; do
  printf '%-8s %-17s %-15s %-15s %-15s %-15s %-18s %-30s %-10s %-8s %-8s %-12s\n' \
    "$C" "$MAC" "$OIP" "$AIP" "$SIP" "$MASK" "$ROUTER" "$DNS" "$LEASE" "$DS" "$OS" "$RS"
done < "$RESULTS"
printf '\nEredmény: %d/%d sikeres DHCP DORA folyamat.\n' "$SUCCESS" "$COUNT"
if (( SUCCESS == COUNT )); then exit 0; else exit 1; fi
