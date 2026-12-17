#!/bin/bash
# Default-deny outbound firewall: only configured DNS resolvers, loopback, the host network
# and allowlisted destinations may be reached. Idempotent; run as root via sudo on every start.
set -euo pipefail
IFS=$'\n\t'

DOMAINS_FILE=/etc/firewall-allowed-domains.txt
applied=0
host_net=""

fail_closed() {
    local rc=$?
    if [[ "$applied" -ne 1 ]]; then
        if [[ -n "$host_net" ]]; then
            echo "ERROR: firewall setup aborted; applying default-deny rules (loopback and host network kept)." >&2
        else
            echo "ERROR: firewall setup aborted; applying default-deny rules (loopback kept)." >&2
        fi
        iptables -F 2>/dev/null || true
        iptables -X 2>/dev/null || true
        iptables -A INPUT  -i lo -j ACCEPT 2>/dev/null || true
        iptables -A OUTPUT -o lo -j ACCEPT 2>/dev/null || true
        iptables -A INPUT  -m state --state ESTABLISHED,RELATED -j ACCEPT 2>/dev/null || true
        iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT 2>/dev/null || true
        if [[ -n "$host_net" ]]; then
            iptables -A INPUT  -s "$host_net" -j ACCEPT 2>/dev/null || true
            iptables -A OUTPUT -d "$host_net" -j ACCEPT 2>/dev/null || true
        fi
        iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited 2>/dev/null || true
        iptables -P INPUT DROP 2>/dev/null || true
        iptables -P FORWARD DROP 2>/dev/null || true
        iptables -P OUTPUT DROP 2>/dev/null || true

        ip6tables -F 2>/dev/null || true
        ip6tables -X 2>/dev/null || true
        ip6tables -A INPUT  -i lo -j ACCEPT 2>/dev/null || true
        ip6tables -A OUTPUT -o lo -j ACCEPT 2>/dev/null || true
        ip6tables -P INPUT DROP 2>/dev/null || true
        ip6tables -P FORWARD DROP 2>/dev/null || true
        ip6tables -P OUTPUT DROP 2>/dev/null || true
    fi
    exit "$rc"
}
trap fail_closed EXIT

# Host network (VS Code server, port forwarding) = the default gateway's /24.
host_ip=$(ip route | awk '/default/ {print $3; exit}')
[[ -n "$host_ip" ]] || { echo "ERROR: no default gateway" >&2; exit 1; }
host_net=$(echo "$host_ip" | sed 's/\.[0-9]*$/.0\/24/')

# Collect IPv4 DNS resolvers from /etc/resolv.conf (restricts DNS to configured servers).
mapfile -t nameservers < <(awk '/^nameserver[[:space:]]+/ {print $2}' /etc/resolv.conf \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' || true)
[[ "${#nameservers[@]}" -gt 0 ]] || { echo "ERROR: no IPv4 nameservers in /etc/resolv.conf" >&2; exit 1; }

# Open policies while setting up (we need the network to fetch GitHub ranges and resolve names).
# If anything fails below, fail_closed restores default-deny rules before exiting.
iptables -P INPUT ACCEPT; iptables -P FORWARD ACCEPT; iptables -P OUTPUT ACCEPT
iptables -F; iptables -X
ipset destroy allowed-domains 2>/dev/null || true
ipset create allowed-domains hash:net

# GitHub publishes its address ranges (web, api, git).
gh_ranges=$(curl -fsS --max-time 15 https://api.github.com/meta)
echo "$gh_ranges" | jq -e '.web and .api and .git' >/dev/null
for cidr in $(echo "$gh_ranges" | jq -r '(.web + .api + .git)[]' | grep -v ':'); do
    ipset add -exist allowed-domains "$cidr"
done

# Resolve every allowlisted hostname.
while IFS= read -r domain || [[ -n "$domain" ]]; do
    [[ -z "$domain" || "$domain" == \#* ]] && continue
    ips=$(dig +short A "$domain" | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' || true)
    if [[ -z "$ips" ]]; then
        echo "WARNING: could not resolve $domain, skipping" >&2
        continue
    fi
    for ip in $ips; do ipset add -exist allowed-domains "$ip"; done
done < "$DOMAINS_FILE"

iptables -A INPUT  -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A INPUT  -m state --state ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
for ns in "${nameservers[@]}"; do
    iptables -A OUTPUT -d "$ns" -p udp --dport 53 -j ACCEPT
    iptables -A INPUT  -s "$ns" -p udp --sport 53 -j ACCEPT
    iptables -A OUTPUT -d "$ns" -p tcp --dport 53 -j ACCEPT
done
iptables -A INPUT  -s "$host_net" -j ACCEPT
iptables -A OUTPUT -d "$host_net" -j ACCEPT
iptables -A OUTPUT -m set --match-set allowed-domains dst -j ACCEPT
iptables -A OUTPUT -j REJECT --reject-with icmp-admin-prohibited

iptables -P INPUT DROP; iptables -P FORWARD DROP; iptables -P OUTPUT DROP

# Block IPv6 entirely so it cannot bypass the IPv4 allowlist.
ip6tables -F; ip6tables -X
ip6tables -A INPUT -i lo -j ACCEPT; ip6tables -A OUTPUT -o lo -j ACCEPT
ip6tables -P INPUT DROP; ip6tables -P FORWARD DROP; ip6tables -P OUTPUT DROP

# Verify: an arbitrary site must be blocked, GitHub must work.
if curl -fsS --max-time 5 https://example.com >/dev/null 2>&1; then
    echo "ERROR: firewall verification failed, example.com is reachable" >&2; exit 1
fi
curl -fsS --max-time 10 https://api.github.com/zen >/dev/null \
    || { echo "ERROR: firewall verification failed, api.github.com unreachable" >&2; exit 1; }

applied=1
echo "Firewall active: outbound limited to allowlist."
