// certHosts.js - Which host names the HTTPS certificate covers, and whether SERVER_HOSTS
// asks for names it doesn't (i.e. certs/ was made before SERVER_HOSTS was changed).
const { X509Certificate } = require('crypto');

// DNS names and IP addresses from the certificate's subjectAltName, lower-cased.
function certHostnames(certPem) {
    const san = new X509Certificate(certPem).subjectAltName || '';
    return san
        .split(', ')
        .map(entry => entry.match(/^(?:DNS|IP Address):(.+)$/))
        .filter(Boolean)
        .map(match => match[1].toLowerCase());
}

// The comma-separated SERVER_HOSTS value as a list (same normalising as gen-ca-chain.sh).
function parseServerHosts(value) {
    return (value || '')
        .split(',')
        .map(host => host.replace(/\s+/g, '').toLowerCase())
        .filter(Boolean);
}

// SERVER_HOSTS entries the certificate does not cover.
function missingHosts(serverHosts, certHosts) {
    const covered = new Set(certHosts);
    return parseServerHosts(serverHosts).filter(host => !covered.has(host));
}

module.exports = { certHostnames, parseServerHosts, missingHosts };
