// Pure unit tests for server/certHosts.js — no database or real certificates involved.
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const { certHostnames, parseServerHosts, missingHosts } = require('../server/certHosts');

// Self-signed test certificate with SANs DNS:localhost, DNS:Signtool.Office.LAN,
// IP:127.0.0.1, IP:192.168.1.50 (mixed case on purpose).
const FIXTURE_CERT = `-----BEGIN CERTIFICATE-----
MIIBrzCCAVSgAwIBAgIUNeEE7Q7/Lyczx2mnrSw12fYu88YwCgYIKoZIzj0EAwIw
DzENMAsGA1UEAwwEdGVzdDAgFw0yNjEyMDQxODQzMDZaGA8yMTI2MTExMDE4NDMw
NlowDzENMAsGA1UEAwwEdGVzdDBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABNEn
eApno1qrUIOuYXlVGPwppkrhTH46Q8S25AGqVbcdNoFYrY+pVetp1/fc47vCCw37
nbZn+NG4P1DafvHtjU+jgYswgYgwHQYDVR0OBBYEFKjgBlt59/RY8dFJTr6OSCU3
5GnPMB8GA1UdIwQYMBaAFKjgBlt59/RY8dFJTr6OSCU35GnPMA8GA1UdEwEB/wQF
MAMBAf8wNQYDVR0RBC4wLIIJbG9jYWxob3N0ghNTaWdudG9vbC5PZmZpY2UuTEFO
hwR/AAABhwTAqAEyMAoGCCqGSM49BAMCA0kAMEYCIQCvZxoM0xJXCo2VDLj8F2g4
vgcVLLjDGuzaBSD5Y/AUaQIhAL9B4Gd0wLWkZkoRh22EIvQ6gWPQOIj/ocKnUsKM
0Djw
-----END CERTIFICATE-----
`;

describe('certHostnames', () => {
    it('lists DNS names and IP addresses from the certificate, lower-cased', () => {
        assert.deepEqual(certHostnames(FIXTURE_CERT), [
            'localhost', 'signtool.office.lan', '127.0.0.1', '192.168.1.50'
        ]);
    });
});

describe('parseServerHosts', () => {
    it('splits on commas, trims, lower-cases and drops empty entries', () => {
        assert.deepEqual(parseServerHosts(' Signtool.Office.LAN , 192.168.1.50,,'), [
            'signtool.office.lan', '192.168.1.50'
        ]);
    });

    it('returns an empty list when SERVER_HOSTS is unset or blank', () => {
        assert.deepEqual(parseServerHosts(undefined), []);
        assert.deepEqual(parseServerHosts(''), []);
    });
});

describe('missingHosts', () => {
    const covered = certHostnames(FIXTURE_CERT);

    it('is empty when the certificate covers every SERVER_HOSTS entry', () => {
        assert.deepEqual(missingHosts('SIGNTOOL.office.lan, 192.168.1.50', covered), []);
        assert.deepEqual(missingHosts(undefined, covered), []);
    });

    it('lists entries the certificate does not cover', () => {
        assert.deepEqual(missingHosts('signtool.office.lan,10.0.0.7,app.corp', covered), [
            '10.0.0.7', 'app.corp'
        ]);
    });
});
