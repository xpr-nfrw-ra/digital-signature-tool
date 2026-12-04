#!/usr/bin/env bash
# gen-ca-chain.sh — Build a 3-tier PKI: Root CA → Intermediate CA → Server cert
# Output goes to ../certs/ relative to this script.

set -euo pipefail

# Git Bash on Windows rewrites arguments that look like Unix paths, which turns
# -subj "/C=US/..." into "C:/Program Files/Git/C=US/...". Turn that off; other
# platforms ignore these variables.
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CERTS_DIR="$SCRIPT_DIR/../certs"
ENV_FILE="$SCRIPT_DIR/../.env"

mkdir -p "$CERTS_DIR"

# Work inside certs/ and give openssl plain file names only. On Windows, PATH may find
# a native openssl.exe (e.g. Git's mingw64 build) that can't read Git Bash paths like
# /c/Users/..., and path conversion is off (see above). Relative names work for every
# openssl build on every platform.
cd "$CERTS_DIR"

# Abort if chain already exists
if [ -f server.crt ] && [ -f server.key ]; then
    echo "Certificate chain already exists in certs/. Delete certs/ to regenerate."
    exit 0
fi

# Names the server certificate covers. localhost, signtool.local and 127.0.0.1 are always
# included. SERVER_HOSTS adds more: a comma-separated list of DNS names and IPv4
# addresses, e.g. the name and IP employees use to reach the app on a LAN server.
# Taken from the environment (Docker: docker run -e SERVER_HOSTS=...), else from .env.
if [ -z "${SERVER_HOSTS:-}" ] && [ -f "$ENV_FILE" ]; then
    SERVER_HOSTS="$(sed -n 's/^[[:space:]]*SERVER_HOSTS[[:space:]]*=//p' "$ENV_FILE" | tail -n 1 | tr -d "\"'\r")"
fi

DNS_NAMES=(localhost signtool.local)
IP_ADDRESSES=(127.0.0.1)

is_ipv4() {
    [[ $1 =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    local octet
    for octet in "${BASH_REMATCH[@]:1}"; do
        [ $((10#$octet)) -le 255 ] || return 1
    done
}

# Letters, digits and hyphens in dot-separated labels of up to 63 characters, at least one
# letter (so a mistyped IP such as 10.0.1 is not taken for a name). No wildcards.
is_dns_name() {
    [ ${#1} -le 253 ] || return 1
    [[ $1 =~ [a-z] ]] || return 1
    [[ $1 =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*$ ]]
}

contains() {
    local wanted="$1" item
    shift
    for item in "$@"; do [ "$item" = "$wanted" ] && return 0; done
    return 1
}

IFS=',' read -r -a EXTRA_HOSTS <<< "${SERVER_HOSTS:-}"
for raw in "${EXTRA_HOSTS[@]}"; do
    host="$(printf '%s' "$raw" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
    [ -n "$host" ] || continue
    if is_ipv4 "$host"; then
        contains "$host" "${IP_ADDRESSES[@]}" || IP_ADDRESSES+=("$host")
    elif is_dns_name "$host"; then
        contains "$host" "${DNS_NAMES[@]}" || DNS_NAMES+=("$host")
    else
        echo "SERVER_HOSTS: \"$raw\" is not a host name or IPv4 address." >&2
        echo "Use a comma-separated list such as: signtool.office.lan,192.168.1.50" >&2
        exit 1
    fi
done

echo "Server certificate will cover: ${DNS_NAMES[*]} ${IP_ADDRESSES[*]}"

# Both CAs may only vouch for these names (and subdomains of the DNS names). Without
# this, a trusted Root CA could sign certificates for any website, so anyone who got
# hold of rootCA.key or intermediate.key could impersonate e.g. a bank on this machine.
# Built from the same lists as the server certificate's SANs, so they always match.
NAME_CONSTRAINTS="critical"
ALT_NAMES=""
for i in "${!DNS_NAMES[@]}"; do
    NAME_CONSTRAINTS+=", permitted;DNS:${DNS_NAMES[$i]}"
    ALT_NAMES+="DNS.$((i + 1)) = ${DNS_NAMES[$i]}"$'\n'
done
for i in "${!IP_ADDRESSES[@]}"; do
    NAME_CONSTRAINTS+=", permitted;IP:${IP_ADDRESSES[$i]}/255.255.255.255"
    ALT_NAMES+="IP.$((i + 1)) = ${IP_ADDRESSES[$i]}"$'\n'
done

echo "=== 1/4  Root CA ==="
openssl genrsa -out rootCA.key 4096
openssl req -x509 -new -nodes \
    -key rootCA.key \
    -sha256 -days 3650 \
    -subj "/C=US/ST=Dev/O=Digital Signature Tool/CN=Root CA" \
    -addext "nameConstraints = $NAME_CONSTRAINTS" \
    -out rootCA.crt

echo "=== 2/4  Intermediate CA ==="
openssl genrsa -out intermediate.key 4096
openssl req -new \
    -key intermediate.key \
    -subj "/C=US/ST=Dev/O=Digital Signature Tool/CN=Intermediate CA" \
    -out intermediate.csr

# Intermediate CA extensions: allow it to sign certificates
cat > intermediate_ext.cnf <<INTEOF
[v3_intermediate_ca]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:true, pathlen:0
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
nameConstraints = $NAME_CONSTRAINTS
INTEOF

openssl x509 -req \
    -in intermediate.csr \
    -CA rootCA.crt \
    -CAkey rootCA.key \
    -CAcreateserial \
    -sha256 -days 1825 \
    -extfile intermediate_ext.cnf \
    -extensions v3_intermediate_ca \
    -out intermediate.crt

echo "=== 3/4  Server certificate ==="
openssl genrsa -out server.key 2048
openssl req -new \
    -key server.key \
    -subj "/C=US/ST=Dev/O=Digital Signature Tool/CN=localhost" \
    -out server.csr

# Server cert extensions: SANs from the host lists above
cat > server_ext.cnf <<SRVEOF
[server_cert]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
basicConstraints = CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = @alt_names

[alt_names]
$ALT_NAMES
SRVEOF

openssl x509 -req \
    -in server.csr \
    -CA intermediate.crt \
    -CAkey intermediate.key \
    -CAcreateserial \
    -sha256 -days 365 \
    -extfile server_ext.cnf \
    -extensions server_cert \
    -out server.crt

echo "=== 4/4  Building chain bundle ==="
# chain.crt = intermediate + root (sent to clients during TLS handshake)
cat intermediate.crt rootCA.crt > chain.crt

# Clean up CSRs and temp config files
rm -f ./*.csr ./*.cnf ./*.srl

echo ""
echo "Done! Files in certs/:"
ls -1
echo ""
echo "Next: trust certs/rootCA.crt once - see \"Trust the certificate\" in README.md."
