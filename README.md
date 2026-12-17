# Digital Signature Tool — HTTPS with OpenSSL CA Chain

A browser-based tool for creating and verifying digital signatures. All cryptographic operations run entirely in the browser — private keys never leave your machine.

The app runs over HTTPS using a proper 3-tier PKI: Root CA → Intermediate CA → Server certificate, all generated locally with OpenSSL. Importing the Root CA into your OS trust store gives a genuine green padlock with no browser warnings.

## Quick start

**You need:** [Node.js](https://nodejs.org/) 22 LTS or newer (`node --version` to check) and, on Windows, [Git for Windows](https://git-scm.com/) (it provides the `bash` and `openssl` used to create the HTTPS certificates). macOS and Linux already have both.

Run all commands in a terminal (PowerShell on Windows) in the project folder.

### First time

```bash
git clone https://github.com/xpr-nfrw-ra/digital-signature-tool.git
cd digital-signature-tool
npm run setup
```

`npm run setup` installs the dependencies and creates `.env`, the database (`dev.db`) and the HTTPS certificates (`certs/`). See [What setup creates](#what-setup-creates).

Then trust the certificate once, so the browser shows no warning. On Windows, in PowerShell:

```powershell
Import-Certificate -FilePath .\certs\rootCA.crt -CertStoreLocation Cert:\CurrentUser\Root
```

Click **Yes** when Windows asks, then restart the browser. Firefox needs its own import: see [Trust the certificate](#trust-the-certificate).

Now start the app as described next.

### Start the app (first time and every time after)

```bash
npm run dev
```

Open **https://localhost:3443**, register an account (or continue as a guest) and you're in. To stop the app, press **Ctrl+C**.

After a `git pull`, just start the app again: new database changes are applied automatically when it starts. If the pull changed `package.json`, run `npm install` first.

### Open the database admin page

```bash
npm run db
```

This opens Prisma Studio at **http://localhost:5555**, where you can browse and edit every table. It runs on its own, so if the app is already running, use a second terminal. Stop it with **Ctrl+C**. For a different port: `npm run db -- --port 5556`.

### Run the tests

```bash
npm test
```

No running app or certificates needed. See [Running tests](#running-tests).

## Features

- **File Signing** — sign any file with an RSA or ECDSA private key (client-side; logged to your audit history when signed in). The algorithm is taken from the key itself. The `.sig` file is a self-describing JSON envelope `{ v, alg, hash, sig }`, so verifiers don't need to match the signer's settings.
- **Signature Verification** — verify a file against a public key, either uploaded or looked up server-side (choosing one replaces the other, so the key used is always the one shown). RSA or ECDSA is detected from the public key; the hash is auto-filled (and locked) from the `.sig` envelope, and for legacy raw-base64 signatures the user picks it for that single verification without touching their saved settings.
- **Key Generation** — generate RSA (2048 / 3072 / 4096 bits) or ECDSA (P-256 / P-384 / P-521) key pairs; the new private key is selected for signing straight away, and the public half is auto-registered for logged-in users
- **Standard formats** — generated keys are PKCS#8 (private) and SPKI (public) PEM. For signing, PKCS#8, PKCS#1 (`RSA PRIVATE KEY`) and SEC1 (`EC PRIVATE KEY`) private keys are accepted; for verifying, SPKI and PKCS#1 (`RSA PUBLIC KEY`). RSA signatures are PKCS#1 v1.5 and ECDSA signatures are DER, so both verify with OpenSSL, e.g. `openssl dgst -sha256 -verify pub.pem -signature sig.bin file` after base64-decoding the `sig` field. All cryptography uses the browser's built-in Web Crypto API (no third-party crypto library), which also hashes large files natively.
- **Accepted public keys** — the server registers only keys the app can use: RSA of at least 2048 bits with public exponent 65537, or ECDSA on P-256, P-384 or P-521.
- **Public Key Directory** — a user can register multiple public keys; verifiers look them up by exact username (returns all of that user's keys) or by fingerprint (returns the single matching key).
- **Signing History** — Settings → "Signing History" lists the files you signed while logged in (name, time, key, hash algorithm), 20 at a time with "Load more".
- **Who signed this file?** — on the verify page, picking a file looks it up in the signing log under all three hash algorithms and lists every recorded signer (deleted accounts shown as such). After a valid verification, the signer whose key you just verified with is highlighted. Logged-in users only.
- **Preferred Public Key** — Settings → "My Public Keys" lists all of a user's registered keys with a radio-button picker for the preferred one. Stored in `user_settings.default_public_key_id`; it is a personal bookmark only — it does not hide or restrict which of your keys others can find.
- **User Accounts & Settings** — session-based auth (sessions persisted across restarts); per-user crypto preferences saved server-side
- **Guest Mode** — use signing/verification without an account

## Running the app

### All commands

| Command | What it does |
|---|---|
| `npm run dev` | Starts the app. Restarts it automatically whenever you save a file in `server/` — use this while developing. Changes in `public/` need only a browser refresh. |
| `npm start` | Starts the app without auto-restart. |
| `npm test` | Runs the automated tests (no server or certificates needed). See [Running tests](#running-tests). |
| `npm run db` | Opens Prisma Studio at <http://localhost:5555> to browse or edit the database. Stop it with Ctrl+C. |
| `npm run setup` | Runs setup again — needed only if you deleted `.env` or `certs/`. Safe to re-run; finished steps are skipped. |

Before starting, `npm run dev` and `npm start` check that setup was done (and tell you if not) and apply any new database migrations.

**Debugging in VS Code:** open *Run and Debug* (Ctrl+Shift+D), pick **Start server (debug)** and press F5. Breakpoints in `server/` then work. **Run tests (debug)** does the same for the test suite.

### Trust the certificate

The app uses its own certificate authority, created by setup in `certs/`. Until your computer trusts it, the browser shows a "connection is not private" warning. Do this once:

**Windows** — in PowerShell, from the project folder (Chrome and Edge use this automatically):

```powershell
Import-Certificate -FilePath .\certs\rootCA.crt -CertStoreLocation Cert:\CurrentUser\Root
```

Click **Yes** when Windows asks to confirm. (Or by hand: `Win + R` → `certmgr.msc` → *Trusted Root Certification Authorities* → right-click *Certificates* → *All Tasks* → *Import* → choose `certs\rootCA.crt` → Next → Finish → Yes.)

**Firefox** keeps its own list: Settings → *Privacy & Security* → *View Certificates* → *Authorities* → *Import* → choose `certs/rootCA.crt` → tick *Trust this CA to identify websites*.

Restart the browser afterwards. If you ever delete `certs/` and run setup again, a new authority is created and you need to import the new `rootCA.crt`.

> Keep `certs/rootCA.key` private: while the authority is trusted, anyone with that file could create certificates your computer accepts for the names the server certificate covers (`localhost`, `keyseal.local`, `127.0.0.1` and any [`SERVER_HOSTS`](#run-on-a-lan-server-for-employees)) and subdomains of those names. The CAs carry a name constraint, so certificates they sign for any other website are rejected. The key never leaves your machine (`certs/` is gitignored). Remove the authority again in `certmgr.msc` when you stop working on the project.
>
> Certificates made before 2026-11-20 have no name constraint. If your `certs/rootCA.crt` is older, remove the old authority in `certmgr.msc`, delete `certs/`, run `npm run setup` and import the new `rootCA.crt`.

### Open it as keyseal.local (optional)

`https://localhost:3443` always works. To use the name **https://keyseal.local:3443** instead, tell your computer that the name means this machine. Open Notepad as administrator (Start → type *Notepad* → right-click → *Run as administrator*), open `C:\Windows\System32\drivers\etc\hosts` (choose *All files* in the open dialog) and add this line at the end:

```
127.0.0.1 keyseal.local
```

Save, then restart the browser. On macOS and Linux the file is `/etc/hosts` (edit it with `sudo`). The same works with Docker, because the container's port is published on this machine.

Certificates made before 2026-12-17 cover the old name `signtool.local`, not `keyseal.local`. If yours are older, remove the old authority in `certmgr.msc`, delete `certs/`, run `npm run setup` and import the new `rootCA.crt`. If the hosts file still has a `signtool.local` line, you can delete it.

### Troubleshooting

| You see | Do this |
|---|---|
| *The app is not set up yet: …* | Run `npm run setup`. |
| Browser warning: *Your connection is not private* | [Trust the certificate](#trust-the-certificate), then restart the browser. |
| The same warning only when opening the app by another computer's name or IP | That name isn't in the certificate: see [Run on a LAN server](#run-on-a-lan-server-for-employees). |
| `EADDRINUSE` … `3443` | The app is already running in another window. Use that one, or close it first. |
| Setup stops with *"bash" was not found* | Install [Git for Windows](https://git-scm.com/), open a new terminal, run setup again. |
| *Node.js … is too old* | Install Node.js 22 LTS or newer. |
| You want an empty database | `npx prisma migrate reset` — **deletes all data**, then recreates the tables. |

### What setup creates

All of these stay on your machine and are gitignored.

| Item | Purpose |
|---|---|
| `node_modules/` | Installed dependencies (`npm install`, which also builds the Prisma client). |
| `.env` | Settings, copied from `.env.example`: `DATABASE_URL` (default `file:./dev.db`), `SERVER_HOSTS` (extra names for the certificate, empty by default; see [Run on a LAN server](#run-on-a-lan-server-for-employees)) and a random `SESSION_SECRET` that signs session cookies. The server refuses to start without a secret of at least 32 characters. To make one by hand: `node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"` |
| `dev.db` | The SQLite database, created and kept up to date by `npx prisma migrate deploy`. |
| `certs/` | The certificate chain made by `scripts/gen-ca-chain.sh` (see below). |

| Certificate file | Description |
|------|-------------|
| `rootCA.key` / `rootCA.crt` | Root CA — self-signed, 10-year validity, name-constrained to the server certificate's names |
| `intermediate.key` / `intermediate.crt` | Intermediate CA — signed by Root, 5 years |
| `server.key` / `server.crt` | Server certificate for `localhost`, `keyseal.local`, `127.0.0.1` and any `SERVER_HOSTS` — signed by Intermediate, 1 year |
| `chain.crt` | Intermediate + Root bundle sent during the TLS handshake |

## Run with Docker

The npm commands above are the main way to run the project. Docker is an alternative that needs no Node.js, Git Bash or `npm run setup`, only [Docker](https://www.docker.com/).

```bash
docker build -t keyseal:1.2 .
docker run -d --name keyseal -p 3443:3443 -v keyseal-data:/app/data keyseal:1.2
```

Open **https://localhost:3443**. Stop with `docker stop keyseal`, start again with `docker start keyseal`.

**From Docker Desktop instead:** *Images* → `keyseal:1.2` → **Run** → open **Optional settings** and fill in:

| Field | Value |
|---|---|
| Container name | `keyseal` |
| Host port | `3443` |
| Volumes: Host path | `keyseal-data` (a volume name; a folder such as `C:\keyseal-data` also works) |
| Volumes: Container path | `/app/data` |
| Environment variables | Leave empty when using the app on this computer only. For other computers on the network: Variable `SERVER_HOSTS`, Value e.g. `keyseal.office.lan,192.168.1.50` (see [Run on a LAN server](#run-on-a-lan-server-for-employees)) |

Left empty, the host port becomes a random one and each container gets its own unnamed volume, so every new container starts with a new CA and an empty database. `SESSION_SECRET` doesn't need to be set: one is created in the volume on first start.

The run dialog has no restart setting, so a container started from it stays stopped after a crash or reboot until you start it again. For a server, use the `docker run` command with `--restart unless-stopped` from [Run on a LAN server](#run-on-a-lan-server-for-employees).

Docker Desktop's port link opens `http://`. The server answers plain HTTP on its port with a redirect to `https://`, so the link works; only the address bar's scheme changes.

On first start, [docker-entrypoint.sh](docker-entrypoint.sh) does what `npm run setup` does: it creates a random `SESSION_SECRET`, the certificate chain and the database, all inside the `keyseal-data` volume. Nothing secret is built into the image (see [.dockerignore](.dockerignore)): your local `.env`, `certs/` and `dev.db` are not used, and every volume has its own CA and data. To pass your own secret instead, add `-e SESSION_SECRET=...` to `docker run`.

To trust the container's certificate, copy its Root CA out and import it as in [Trust the certificate](#trust-the-certificate):

```powershell
docker cp keyseal:/app/certs/rootCA.crt .
Import-Certificate -FilePath .\rootCA.crt -CertStoreLocation Cert:\CurrentUser\Root
```

| Task | Command |
|---|---|
| See the logs | `docker logs keyseal` |
| Rebuild after code changes | `docker rm -f keyseal`, then the build and run commands above (data stays in the volume; migrations apply on start) |
| Start over with an empty database and a new CA | `docker rm -f keyseal && docker volume rm keyseal-data` — **deletes all data** |
| Export the image to a file | `docker save keyseal:1.2 \| gzip > keyseal-1.2.tar.gz` (Git Bash) |
| Load an exported image | `docker load -i keyseal-1.2.tar.gz` |

## Run on a LAN server for employees

To run the app on one machine in the office network and let colleagues open it from their own computers, Docker is the recommended way: the container restarts by itself after a crash or reboot, updates are a matter of swapping the image, and all data is in one volume that is easy to back up.

### 1. Give the server a fixed address

Employees reach the app as `https://<name or IP>:3443`, so that name or IP must not change. Give the server a fixed IP (or a DHCP reservation on the router), and ideally a DNS name on your office DNS server, e.g. `keyseal.office.lan`.

### 2. Put that name and IP into the certificate

By default the certificate covers only `localhost`, `keyseal.local` and `127.0.0.1`. Opened as `https://192.168.1.50:3443`, every browser would warn, even with the Root CA trusted. `SERVER_HOSTS` lists the extra names and IPv4 addresses, comma-separated. It is read when the certificates are **created**, so set it before the first start.

**Docker:**

```bash
docker build -t keyseal:1.2 .
docker run -d --name keyseal --restart unless-stopped -p 3443:3443 -e SERVER_HOSTS=keyseal.office.lan,192.168.1.50 -v keyseal-data:/app/data keyseal:1.2
```

`--restart unless-stopped` starts the app again after a crash or a reboot of the server. On a Windows server, Docker Desktop itself runs only while a user is signed in (turn on *Start Docker Desktop when you sign in*); a Linux server with Docker Engine has no such limit.

**npm:** add the line to `.env` before running `npm run setup`:

```ini
SERVER_HOSTS=keyseal.office.lan,192.168.1.50
```

Note that `npm start` runs only as long as its terminal window stays open, so on a server it needs something that keeps it running (e.g. a systemd service on Linux).

On start, the server prints the names the certificate covers, and warns if `SERVER_HOSTS` lists a name the certificate in use does not cover.

### 3. Changing the host names

The certificates are only created when they don't exist yet, so after changing `SERVER_HOSTS` you need new ones. This also creates a **new Root CA**, which every employee's computer has to trust again (and the old one can be removed).

| | Steps |
|---|---|
| npm | Stop the app, change `SERVER_HOSTS` in `.env`, delete the `certs` folder, run `npm run setup`, start the app. |
| Docker | `docker exec keyseal rm -rf /app/data/certs`, then `docker rm -f keyseal` and the `docker run` command above with the new `-e SERVER_HOSTS=...`. The database stays in the volume. |

### 4. Trust the Root CA on the employees' computers

Get `rootCA.crt` (npm: `certs\rootCA.crt`; Docker: `docker cp keyseal:/app/certs/rootCA.crt .`) and make every computer trust it:

- **Windows domain:** in Group Policy Management, edit a policy linked to the employees' computers: *Computer Configuration* → *Policies* → *Windows Settings* → *Security Settings* → *Public Key Policies* → right-click *Trusted Root Certification Authorities* → *Import* → `rootCA.crt`. Computers pick it up at their next policy refresh (`gpupdate /force` to speed it up).
- **Without a domain:** on each computer, in an administrator PowerShell (applies to all users of that computer):

  ```powershell
  Import-Certificate -FilePath .\rootCA.crt -CertStoreLocation Cert:\LocalMachine\Root
  ```

  Or for just the current user, the command from [Trust the certificate](#trust-the-certificate).
- **Firefox** may need its own import as described in [Trust the certificate](#trust-the-certificate), unless it is set to use the Windows certificate store.

Hand out only `rootCA.crt`. The `.key` files stay on the server: whoever has `rootCA.key` or `intermediate.key` can make certificates that these computers trust for the names in the certificate. The name constraint stops them from being used for any other website.

### 5. Open the port on the server's firewall

On a Windows server, in an administrator PowerShell, allow port 3443 from the local network only:

```powershell
New-NetFirewallRule -DisplayName "Digital Signature Tool" -Direction Inbound -Protocol TCP -LocalPort 3443 -RemoteAddress LocalSubnet -Action Allow
```

Don't forward the port on the router: the app is meant for the internal network only (see [Security Notes](#security-notes)).

### 6. Back up the data

Everything is in one place: the `keyseal-data` volume (Docker), or `dev.db`, `.env` and `certs/` (npm). Stop the app while copying, so the SQLite file is consistent. With Docker:

```bash
docker stop keyseal
docker run --rm -v keyseal-data:/data -v "$(pwd):/backup" alpine tar czf /backup/keyseal-data.tar.gz -C /data .
docker start keyseal
```

The backup contains the session secret and the CA keys, so store it somewhere only administrators can read.

### Things to plan for

- **The server certificate expires after one year.** Making a new one currently also makes a new Root CA (steps under [Changing the host names](#3-changing-the-host-names)), so everyone has to trust the new one. Put a reminder in the calendar.
- **Login rate limits are per IP address.** If many employees share one IP (e.g. behind a terminal server or proxy), their failed logins count together.

## Running tests

```bash
npm test
```

Uses Node's built-in test runner with [Supertest](https://github.com/ladjs/supertest); no server or certificates needed. `scripts/prepare-test-db.js` builds a freshly migrated template database in `test/.tmp/` (gitignored), and each test file works on its own temporary copy, so your `dev.db` is never touched. Tests cover registration/login/logout, session rotation and expiry, rate limits, the `requireAuth` gate, ownership checks, key lookup, settings, the signature log, validators, and the database's on-delete rules.

`test/helpers.js` is the place to start when writing new tests: `registeredClient()` gives you a logged-in user, `registerKey()` a real RSA public key on the server.

## Project Structure

```text
digital-signature-tool/
├── public/                  # Client-side files (HTML, CSS, JS)
│   ├── index.html
│   ├── css/
│   └── js/                  # auth.js, main.js, crypto.js, signing.js, verification.js
├── prisma/
│   ├── schema.prisma        # Database schema (users, sessions, signature_log, public_keys, user_settings)
│   └── migrations/          # SQL migration history
├── scripts/
│   ├── setup.js             # npm run setup — first-time setup
│   ├── preflight.js         # Runs before npm start / dev: checks setup, applies migrations
│   ├── studio.js            # npm run db — opens Prisma Studio on port 5555
│   ├── gen-ca-chain.sh      # OpenSSL PKI generation script
│   └── prepare-test-db.js   # Builds the migrated template DB for tests
├── server/                  # Node.js/Express backend
│   ├── server.js            # Entry point: loads .env, starts HTTPS (port 3443)
│   ├── app.js               # Express app: middleware + routes (used by server.js and tests)
│   ├── auth.js              # /api/auth/*  (register, login, logout, me)
│   ├── settings.js          # /api/settings  (per-user crypto preferences)
│   ├── keys.js              # /api/keys/*   (register/list/look up/delete public keys)
│   ├── signatures.js        # /api/signatures/*  (audit log)
│   ├── userStore.js         # Prisma/SQLite user storage + shared client export
│   ├── sessionStore.js      # Custom express-session Store backed by Prisma
│   ├── middleware.js        # requireAuth + rate limiters
│   ├── validators.js        # Centralized input/length validation
│   └── certHosts.js         # Host names the certificate covers (redirects, SERVER_HOSTS check)
├── test/                    # API and database tests (npm test)
├── dev.db                   # SQLite database — gitignored (created by migrate deploy)
├── certs/                   # Generated certificates — gitignored
├── .env.example             # Template for .env (DATABASE_URL, SESSION_SECRET, SERVER_HOSTS)
├── .vscode/launch.json      # VS Code debug configurations (F5)
├── Dockerfile               # Container image (see "Run with Docker")
├── docker-entrypoint.sh     # Container start-up: secret, certs, migrations, then the server
├── .dockerignore            # Keeps .env, certs/, dev.db and node_modules out of the image
├── ROADMAP.md               # Remaining work, open decisions, decision log
└── package.json
```

## API at a glance

All endpoints under `/api`. Sessions are cookie-based; `requireAuth` guards everything except `auth/login`, `auth/register`, `auth/logout`, and the public `auth/me` check.

| Route | Purpose |
|---|---|
| `POST /auth/register`, `POST /auth/login`, `POST /auth/logout`, `GET /auth/me` | Account lifecycle |
| `PUT /auth/username`, `PUT /auth/password` | Change username / password from the Settings → Account card (both require current-password re-confirmation) |
| `DELETE /auth/account` | Delete your account (body `{ currentPassword }`). Soft delete — see "Deleting an account" below |
| `GET /settings`, `PUT /settings` | Per-user crypto preferences |
| `POST /keys`, `GET /keys/mine`, `DELETE /keys/:id` | Manage your own public keys |
| `GET /keys/by-username/:u`, `GET /keys/by-fingerprint/:fp` | Targeted lookup for verification |
| `POST /signatures` | Log a signing event (the key must be yours) |
| `GET /signatures/mine?limit=&cursor=` | Your signing history, newest first. Returns `{ entries, nextCursor }`; pass `nextCursor` back as `cursor` for the next page (`limit` 1–100, default 50; `nextCursor` is `null` on the last page) |
| `GET /signatures/by-hash/:hash?limit=&cursor=` | Everyone who signed the document with this SHA-256/384/512 hash: username, key fingerprint, time (no document names). Same paging as above |

## Database

SQLite via Prisma ORM. [prisma/schema.prisma](prisma/schema.prisma) is the source of truth; every router uses the shared Prisma client exported from `server/userStore.js`. Five tables, all hanging off `users`:

| Table | Holds | Notes |
|---|---|---|
| `users` | `username` (unique), `password_hash` (bcrypt, 10 rounds), `created_at`, `deleted_at` (null unless deleted) | No role column — every user is equal. Usernames are also unique regardless of case (checked in `server/auth.js`), so `Alice` can't be registered next to `alice`; the spelling is kept as typed. |
| `sessions` | express-session rows: `id` (= `connect.sid`), `user_id`, `session_data` (JSON), `expires_at` (indexed), `created_at` | A row appears only on login/register (`saveUninitialized: false`). 2-hour sliding idle timeout: every authenticated request moves `expires_at` and re-sends the cookie (`rolling: true`). Expired rows are purged at startup and lazily on read. Deleted on logout; a password change deletes all of the user's other sessions. No IP/user-agent stored. |
| `public_keys` | `fingerprint` (unique, SHA-256 of DER SPKI), `public_key_pem`, `label`, `user_id` | A user may have many keys; all are returned by username lookup. |
| `signature_log` | `user_id` (indexed), `public_key_id`, `document_name`, `document_hash` (indexed), `signed_at` | Evidence of a signing event. The signing itself happens in the browser. |
| `user_settings` | `hash_algorithm`, `signature_algorithm`, `key_size`, `default_public_key_id` | 1-to-1 with `users`; defaults inserted on registration. `key_size` is 2048/3072/4096; for ECDSA these mean P-256/P-384/P-521. The default key is only a bookmark — it doesn't restrict lookups. |

**What happens on delete** (declared in the schema, enforced by SQLite):

| Foreign key | On parent delete | Why |
|---|---|---|
| `sessions.user_id` → `users` | CASCADE | Orphaned sessions are a security smell. |
| `user_settings.user_id` → `users` | CASCADE | Settings are meaningless without the user. |
| `user_settings.default_public_key_id` → `public_keys` | SET NULL | Just a bookmark. |
| `signature_log.user_id` → `users` | RESTRICT | The audit trail must outlive an account. |
| `signature_log.public_key_id` → `public_keys` | RESTRICT | A key that signed something can't be silently removed. |
| `public_keys.user_id` → `users` | RESTRICT | Keys may be referenced by the audit log. |

**Deleting an account** is a soft delete, because the RESTRICT rules above (rightly) stop a user row with keys or history from disappearing. In one transaction, `DELETE /api/auth/account`:

- sets `deleted_at`, renames the user to `deleted:<id>` (`:` is not a legal username character, so it can't collide, and the original name is free to register again) and replaces the password hash with a value no password can match;
- deletes the user's settings and **every** session, so other devices are logged out too;
- keeps `public_keys` and `signature_log` rows, so past signatures remain verifiable.

In public lookups (`/keys/by-fingerprint`, `/signatures/by-hash`) a deleted owner appears as `username: null, accountDeleted: true` — the placeholder name is never shown, and a new user who takes the old name inherits nothing. `/keys/by-username` treats a deleted account like an unknown username (empty list), including when queried by its placeholder name. A deleted user's key can't be registered by anyone else.

**Field rules.** SQLite enforces only types, `NOT NULL`, `UNIQUE` and foreign keys — it ignores `VARCHAR(n)` and has no regex. Length and format rules (username 3–32 chars of `[a-zA-Z0-9_.-]`, new passwords 8 characters to 72 bytes — bcrypt ignores everything after the first 72 bytes; passwords being checked at login or re-confirmation only need to be non-empty (up to 128 characters), so accounts created under the old 6-character minimum or 128-character maximum still work — document hash exactly 64/96/128 hex chars, fingerprint 64 hex, PEM shape, label 1–64 chars, …) live in the `LIMITS` object in [server/validators.js](server/validators.js), which every write route calls before touching the database.

**Changing the schema.** Edit `prisma/schema.prisma`, run `npx prisma migrate dev --name <description>`, then `npx prisma generate` (Prisma 7 no longer regenerates the client during `migrate dev`; `npm test` does it for you), and commit the generated folder under `prisma/migrations/`. Inspect data with `npx prisma studio` or `sqlite3 dev.db`. Application code must go through Prisma (or the parameterized `prisma.$queryRaw`), never hand-built SQL.

## Access control

- **Authentication:** username + password → `bcrypt.compare` → `req.session.regenerate()` (new session ID, prevents fixation) → `req.session.user = { id, username }`. Password change logs out all other sessions and rotates this one's ID. `GET /auth/me` reads the user from the database, so a rename on one device shows on the others.
- **Gate:** `requireAuth` in [server/middleware.js](server/middleware.js) returns 401 for every route except register, login, logout and `me` (which returns its own 401 when there's no session).
- **Ownership:** handlers that touch a row check `row.userId === req.session.user.id` (deleting a key, logging a signature with a key, setting the default key); "mine" routes query by the session user's id.
- **Public lookups:** `/keys/by-username/:u` and `/keys/by-fingerprint/:fp` deliberately return other users' public keys (they're not secret; verification needs them), and `/signatures/by-hash/:hash` returns who signed a given document. Exact match only — there is no list-all endpoint, so you must already know the username, fingerprint or file.
- **Admin access** to the data is out-of-band: whoever can open `dev.db` (sqlite3 / Prisma Studio) has full access.

## Verifying TLS from the command line

```bash
openssl s_client -connect localhost:3443 -CAfile certs/rootCA.crt
```

Look for `Verify return code: 0 (ok)` to confirm the chain validates correctly.

## Security Notes

- Private keys are generated and used entirely in the browser; they are never sent to the server.
- A strict Content Security Policy (helmet, in `server/app.js`) allows scripts, styles and fonts only from the app's own origin — no inline scripts, event-handler attributes or `style=""` attributes, no framing — so injected markup can't run code next to your private keys. Keep new UI code free of inline scripts/styles; `test/security-headers.test.js` checks both the header and the page.
- Passwords are hashed with bcrypt before storage.
- Password-checking endpoints are rate limited: login and register per IP, username/password change per user (only wrong-password attempts count). Limited requests get `429` with a `Retry-After` header.
- Sessions are persisted in SQLite via a Prisma-backed `express-session` store and survive server restarts. Cookies are HTTP-only, secure (HTTPS-only) and `SameSite=Strict`.
- API errors are short JSON messages (`{ error }`); malformed or oversized request bodies and unknown `/api` routes never return a stack trace or HTML.
- User data is stored in a local SQLite database (`dev.db`). The server stores only public keys, signing-event records, user credentials (bcrypt hashes), session blobs, and user settings — never private keys.
- Public-key lookup is targeted: callers must supply an exact username or full fingerprint. There is no browse/list-all endpoint, which limits passive enumeration.
- Input length caps for usernames, labels, hashes, etc. are enforced at the API boundary in `server/validators.js` (SQLite does not enforce VARCHAR length itself).
- The generated Root CA is for local development or an internal network (see [Run on a LAN server](#run-on-a-lan-server-for-employees)) — do not use it for anything reachable from the internet; that needs a certificate from a public CA.

**Known gaps** (tracked in [ROADMAP.md](ROADMAP.md)):

- Anyone holding a session cookie is that user — there is no device binding and no "log out other sessions" button (changing the password does log them all out).
- Rate-limit counters are in memory and per IP; an attacker spread over many IPs can still guess one account's password slowly.
