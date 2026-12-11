# Manage GPG keys for Git, pass, and SSH

Start with `gpg-key-init`. It creates an identity and encrypted recovery files. Separate subkeys handle Git signatures, `pass` encryption, and SSH authentication.

## Safety and verification scope

- `Read`: inspect configuration, public metadata, or existing state without an intended persistent change.
- `Local`: create files, use secret keys, import certificates, or change local configuration.
- `Remote`: contact another system or publish public identity information.
- `Destructive`: remove secret material, revoke a key, or change access. Preserve recovery material first.
- `Manual`: act outside the scripts, for example, copy an archive to offline storage.

Tested with disposable keys: creation, signing, encryption, SSH public-key export, and UID management. Keyserver lookup received isolated HTTPS tests and public-key lookup checks.

**Draft** procedures need rehearsal before production use. Backup recovery, primary removal, remote SSH access, WKD publication, and keyserver upload received source review only.

Use a full primary fingerprint. Several wrappers select the first match without asking. The shared fingerprint helper searches secret-key records, so public-only WKD imports cannot satisfy those wrappers.

## Prerequisites and key roles

Reference environment checked on 2026-12-09: GnuPG 2.4.9, OpenSSH 10.6p2, age 1.4.0. These are observed versions, not minimum requirements. The scripts do not enforce versions.

```bash
# Read: inspect installed tools before changing keys.
gpg --version
ssh -V
age --version
command -v gpg-key-init gpgconf gpg-connect-agent tar findmnt shred
command -v gpg-wks-client xxd basenc
```

Dependencies:

- All workflows: Bash, GnuPG, and ordinary GNU shell utilities.
- Backups: `age`, `tar`, `findmnt`, and `shred`.
- WKD import: `xxd` and `basenc`.
- Keyserver fingerprint search: `curl`.
- SSH installation: an existing working remote login.
- Optional key completion: `fzf`.

The configured `/usr/bin/pinentry-qt` needs a graphical session. The shell sets `GPG_TTY` in terminal sessions. This variable does not switch Qt pinentry to terminal mode.

`gpg-key-create` creates:

- Primary key: Ed25519, certification (`C`). Certifies the identity and subkeys.
- Signing subkey: Ed25519, signing (`S`). Signs Git commits and other data.
- Encryption subkey: Curve25519, named `cv25519` by GnuPG, encryption (`E`). Encrypts `pass` entries and messages.
- Authentication subkey: Ed25519, authentication (`A`). Provides SSH authentication through `gpg-agent`.

All parts get the requested duration. Key creation does not configure Git, initialize `pass`, enable SSH identities, or publish certificates.

```mermaid
flowchart TD
  C[Create identity] --> B[Encrypted key archive]
  C --> R[Encrypted revocation certificate]
  B --> V[Inspect and rehearse recovery]
  V --> D{Primary key needed daily?}
  D -->|No, recovery copy secured| O[Remove local primary secret]
  D -->|Yes| K[Keep primary secret locally]
  O --> S[Daily secret subkeys]
  K --> S
  S --> G[Git signing]
  S --> P[pass decryption]
  S --> A[SSH agent registration]
  A --> H[Remote SSH authorization]
  C --> U[Public certificate]
  U --> W[WKD web artifact]
  U --> Q[Public sharing or keyserver]
```

Primary removal is optional and destructive. Successful archive import does not replace a recovery test of the required private-key operations.

## Create an identity and recovery files

Run the combined command:

```bash
# Local: creates keys, an encrypted key archive, and a revocation backup.
gpg-key-init
```

It performs these steps. The commands below repeat the same workflow manually.

1. Read your name, email, and key duration. An empty duration uses `5y`.
2. Create the primary key and its signing, encryption, and authentication subkeys:

    ```bash
    gpg-key-create -n "$NAME" -e "$EMAIL" -d "$DURATION"
    ```

3. Export the public key, full secret key, and secret subkeys into an age-encrypted archive:

    ```bash
    gpg-key-backup "$EMAIL"
    ```

4. Create a separate age-encrypted revocation certificate:

    ```bash
    gpg-key-backup-revoke-cert "$EMAIL"
    ```


## Manage names and email addresses

Use the `gpg-key-uid-*` commands to change the user IDs (UIDs) attached to an existing key. A UID is the full identity string, such as `Example User (work) <user@example.org>`.

List the existing UIDs before editing:

```bash
# Read: inspect the full identity strings on this key.
gpg-key-info "$FPR"
```

- Replace the example UIDs below with your actual values.
- Quote the complete UID. Existing UIDs must match exactly, including case, spaces, and comments.
- Completion selects the key argument. Enter the UID text yourself.
- Adding, selecting a primary UID, and revoking require the [primary secret key online](#keep-the-primary-secret-offline).
- Keep a [recovery copy](#back-up-and-recover-an-identity) before editing.
- Changing a GPG UID does not change Git's `user.email` or existing commit history.

### Add a UID

```bash
# Local: certifies an additional name and email with the existing primary key.
gpg-key-uid-add "$FPR" "Example User <new@example.org>"
```

- Accepted forms: `Name <email>` and `Name (comment) <email>`.
- The script rejects malformed structure and control characters. It does not verify mailbox ownership or deliverability.
- The fingerprint and subkeys stay the same.
- To undo an unpublished addition, [remove that UID locally](#remove-an-unpublished-uid).

### Select the primary UID

```bash
# Local: changes the preferred UID on the certificate.
gpg-key-uid-primary "$FPR" "Example User <new@example.org>"
```

- Select an existing, non-revoked UID.
- GnuPG can return `General error` if that UID is already primary. Inspect the listing before retrying.
- To undo the choice, select the previous UID.
- This preference affects future [SSH email labels](#email-comments), not comments already installed on a server.

### Remove an unpublished UID

```bash
# Destructive, local: asks for confirmation before deleting this UID.
gpg-key-uid-remove "$FPR" "Example User <unused@example.org>"
```

- Removal affects only the local certificate. It can operate on a public-only key.
- The script refuses to remove the last remaining or last valid UID.
- Preserve a trusted public certificate containing the UID before removal. Re-import that certificate with `gpg --import` to restore the removed UID.
- Removing a published UID does not retract existing copies. [Revoke it](#revoke-a-published-uid) instead.

### Revoke a published UID

```bash
# Destructive, local: asks for confirmation before marking this UID revoked.
gpg-key-uid-revoke "$FPR" "Example User <old@example.org>"
```

- The revoked UID remains in the certificate. GnuPG protects the last valid UID.
- Publish the updated certificate through every distribution channel.
- There is no reliable rollback across recipients who already received the revocation.

### Check and distribute changes

1. Run `gpg --list-keys "$FPR"` and inspect UID order and revocation labels.
2. Create a fresh [key archive](#create-and-inspect-recovery-files) after changes that must survive recovery.
3. [Share the updated certificate](#share-a-public-certificate) and regenerate any [WKD artifact](#export-your-certificate-for-a-controlled-domain).

The add and primary commands run `gpg --check-trustdb` to refresh calculated UID validity. To refresh a stale `[unknown]` label separately, run that command manually. It uses existing ownertrust assignments and does not grant ultimate trust.

Sources: `scripts/bin/sh/gpg-key-uid-add`, `scripts/bin/sh/gpg-key-uid-primary`, `scripts/bin/sh/gpg-key-uid-remove`, `scripts/bin/sh/gpg-key-uid-revoke`; [GnuPG key management](https://www.gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html).


## Back up and recover an identity

Only open trusted archives. These scripts extract tar contents before checking key identities. They do not sandbox untrusted input.

### Create and inspect recovery files

1. With the primary secret online, create a key archive:

    ```bash
    # Local: exports private material and encrypts the archive with age.
    gpg-key-backup "$FPR"
    ```

2. Create the separate revocation backup:

    ```bash
    # Local: creates a certificate; it does not revoke or publish the key.
    gpg-key-backup-revoke-cert "$FPR"
    ```

3. Select the printed archive and inspect it:

    ```bash
    # Local: decrypts files and tests imports in a temporary GnuPG home.
    gpg-key-backup-verify "$BACKUP_FILE"
    ```

    Verification imports into a temporary GnuPG home, not your active keyring. It can prompt for a GPG secret-key passphrase as well as the age archive passphrase. Successful import does not prove signing or decryption works.

4. Manually copy both backups to protected recovery storage. Keep an independent recovery copy before removing the primary.

### Key archive

- Path: `${GNUPGHOME:-$HOME/.gnupg}/backups/keys/YYYYMMDD-FPR-backup.tar.age`.
- Format: uncompressed tar encrypted with age.
- `FPR-public.gpg`: binary public certificate, identity, and subkey bindings.
- `FPR-full.gpg`: primary secret and secret subkeys for full recovery.
- `FPR-subkeys.gpg`: secret subkeys with a primary-secret stub for daily use.
- Filename fields: `FPR` is the fingerprint. `YYYYMMDD` is the date.
- Excluded: ownertrust, agent configuration, SSH registration, password-store data, and the separate revocation certificate.

### Revocation backup

- Path: `${GNUPGHOME:-$HOME/.gnupg}/backups/revs/FPR-revocation.asc.age`
- Format: one armored certificate encrypted directly with age. No tar.
- Consumer: `gpg-key-revoke`.
- Incompatible with tar-based verify, restore, and primary-restoration commands.
- If the output exists, the backup command returns without checking or refreshing it.


### Restore on another machine

1. Run `gpg-key-backup-restore "$BACKUP_FILE"` against the intended GnuPG home.
2. Check each filename and fingerprint before answering its import prompt.
3. For daily use, import the public and subkeys exports. Skip `FPR-full.gpg` if the primary must stay offline.
4. Check the secret-key listing. Test signing and decryption with non-sensitive data.
5. Restore the configuration and data for Git, `pass`, and SSH separately.

## Keep the primary secret offline

**Draft: destructive and source-reviewed. Not rehearsed.** Verify an independent recovery copy first. Any existing directory is accepted, even one on the workstation.

**Argument order: key first, destination or archive second.** Both primary on/off usage messages print the reverse order.

1. Remove the local primary secret:

    ```bash
    # Destructive: creates a backup, deletes local secrets, and imports subkeys.
    gpg-key-master-off "$FPR" "$OFFLINE_DIR"
    ```

2. Inspect the result:

    ```bash
    # Read: offline returns 0; online returns 1.
    gpg-key-master-status "$FPR"
    gpg --list-secret-keys --with-subkey-fingerprint "$FPR"
    ```

3. Check the printed archive location. Manually secure and disconnect the recovery storage.

The removal command:

1. Creates and decrypts a fresh full archive.
2. Deletes all local secret material for this identity without another confirmation.
3. Imports the secret subkeys.
4. Moves the whole archive to `OFFLINE_DIR/FPR-master.tar.age`, including the full secret key.

To restore the primary temporarily for certification or renewal:

```bash
# Local: imports the matching full secret-key export from the encrypted tar.
gpg-key-master-on "$FPR" "$BACKUP_FILE"
```

## Use the subkeys with Git and pass

**Draft: source-reviewed. Consumer configuration was not tested end to end.** The key scripts do not apply these settings.

### Git signing

Run inside the repository whose signing settings you want to change:

```bash
# Local: run inside the repository whose signing settings you want to change.
git config --local gpg.format openpgp
git config --local user.signingkey "$FPR"
git config --local commit.gpgsign true
```

- Use the primary fingerprint without a trailing `!`. GnuPG can then select the signing subkey.
- Forcing the certification-only primary cannot produce a Git signature.
- Local settings override broader defaults. Record existing values first and restore them to undo the change.
- Verify a signed commit with `git log -1 --show-signature`.
- A Git hosting account may also need the public OpenPGP certificate. An SSH public key cannot replace it.

Source: [Git's signing guide](https://git-scm.com/book/en/v2/Git-Tools-Signing-Your-Work).

### Password-store encryption

**Local, Draft:** `pass init "$FPR"` selects the encryption recipient.

- For an existing store, back up the store and retain its decryption keys first. Initialization can re-encrypt entries.
- Check `.gpg-id` files in subdirectories. They can select other recipients.
- Back up both the keys and the password-store data.
- Retain old encryption private keys while files, Git history, or backups still need them.
- Re-encrypting current entries does not change copies already stored elsewhere.

Source: [pass manual](https://git.zx2c4.com/password-store/about/).

## Enable SSH access with the authentication subkey

**Draft: local registration and remote login were not tested end to end.** The local `gpg-agent` uses the authentication subkey. The server receives only its SSH public key.

```mermaid
sequenceDiagram
  participant Owner
  participant GPG as Local GnuPG
  participant Agent as gpg-agent
  participant SSH as SSH client
  participant Server as Remote account
  Owner->>GPG: Export authentication public key
  GPG-->>Owner: SSH public-key line
  Owner->>Agent: Enable authentication keygrip
  Owner->>Server: Install public key using existing access
  SSH->>Agent: Request an authentication signature
  Agent-->>Owner: Request key unlock if needed
  Agent-->>SSH: Authentication signature
  SSH->>Server: Prove possession of authorized key
  alt Server accepts key and account policy
    Server-->>SSH: Login accepted
  else Key or policy does not permit login
    Server-->>SSH: Authentication rejected
  end
```

### Register the key locally

1. Inspect the identity and keygrips:

    ```bash
    # Read: this lists GPG key metadata, not agent-advertised SSH identities.
    gpg-key-ssh-list "$FPR"
    ```

2. Register the authentication keygrip:

    ```bash
    # Local: may edit sshcontrol and stop gpg-agent.
    gpg-key-ssh-export "$FPR"
    ```

3. List keys through the agent selected by the [X11 session configuration](#x11-session):

    ```bash
    # Local: ensure the agent is running after registration, then list keys.
    gpgconf --launch gpg-agent
    ssh-add -L
    ```

4. Confirm that `ssh-add -L` advertises the expected public key.

For a clean `.pub` file, use `gpg --export-ssh-key "$FPR" > "$HOME/.ssh/gpg-auth.pub"`. Preserve any existing file first. The wrapper also prints explanatory text, so its full output is unsuitable as a public-key file. This direct GnuPG export does not add the [email comment](#email-comments).

There is no `gpg-key-ssh-import`. On another machine, restore your secret subkeys and register the agent there. WKD imports only public material and cannot enable private-key authentication.

Source: [GnuPG export selection rules](https://www.gnupg.org/documentation/manuals/gnupg/Operational-GPG-Commands.html).

### Email comments

`gpg-key-ssh-export` and `gpg-key-ssh-copy-id` append an email comment to the public-key line. For an Ed25519 key:

```text
ssh-ed25519 <base64-public-key> first@example.org
```

The wrappers use the first available email in GnuPG's UID listing. [Primary UID selection](#select-the-primary-uid) changes that ordering for future exports.

### Authorize the key on a server

1. Keep a working session or another recovery login available.
2. Install the public key:

    ```bash
    # Remote: appends the public key after confirmation, using existing SSH access.
    gpg-key-ssh-copy-id "$FPR" "$SSH_TARGET"
    ```

3. Test a separate login with the intended agent identity before closing the original access path.

`gpg-key-ssh-copy-id` installs the email-labeled line in the remote account's `~/.ssh/authorized_keys`. Duplicate detection compares the key type and key data, ignoring comments. If the key exists, its comment and access restrictions remain unchanged.

To remove access, delete only the intended authorization line on the server. Local `sshcontrol` changes do not remove the server's copy. Ordinary OpenSSH authorization does not automatically track GPG expiry or revocation.

## Import and publish public keys with WKD

Web Key Directory (WKD) serves public OpenPGP certificates through an email domain's HTTPS service. It supplies neither private keys nor SSH authorizations.

### Import another person's public certificate

1. Look up the recipient's email:

    ```bash
    # Remote and local: contacts WKD and can import or update a public certificate.
    gpg-key-wkd-import "$RECIPIENT_EMAIL"
    ```

2. Inspect the full fingerprint:

    ```bash
    # Read: works for a public-only certificate.
    gpg --fingerprint "$RECIPIENT_EMAIL"
    ```

3. Confirm the fingerprint through a separately authenticated channel.

The script prints a calculated direct-method URL. GnuPG chooses the actual lookup method. That printed URL proves neither which endpoint was used nor successful retrieval. The script does not check an expected fingerprint or assign ownertrust.

### Export your certificate for a controlled domain

1. Create the local artifact:

    ```bash
    # Local: exports a binary public certificate into the GnuPG exports directory.
    gpg-key-wkd-export "$FPR"
    ```

2. Inspect the printed file with `gpg --show-keys --with-fingerprint`.
3. If it contains unrelated UIDs, prepare a mailbox-filtered artifact with the official installation workflow below.
4. Manually publish the prepared artifact and policy file on your HTTPS domain.
5. Test `gpg-wks-client --check --verbose` followed by your email, or force external lookup from a disposable keyring.

Local output:

- File: `${GNUPGHOME:-$HOME/.gnupg}/exports/HASH`.
- Contents: binary public-key data.
- Permissions: file `644`, containing directory `700`.
- Publish only the intended artifact. Never expose the GnuPG directory.

### Direct WKD hosting

- Public key: `https://DOMAIN/.well-known/openpgpkey/hu/HASH`.
- Policy: `https://DOMAIN/.well-known/openpgpkey/policy`.
- The wrapper prints this layout.

### Advanced WKD hosting

- Public key: `https://openpgpkey.DOMAIN/.well-known/openpgpkey/DOMAIN/hu/HASH`.
- Policy: `https://openpgpkey.DOMAIN/.well-known/openpgpkey/DOMAIN/policy`.
- Clients try this method first.

Hosting requirements:

- These URLs are patterns, not literal commands.
- Use a trusted HTTPS certificate and the correct publicly reachable layout.
- An empty policy file can suffice for static hosting. Disable directory listing.
- Direct fallback happens only when `openpgpkey.DOMAIN` has no address. A non-responding server does not trigger it.
- With wildcard DNS and direct hosting, exclude that subdomain from wildcard address resolution.
- The wrapper uploads nothing. It creates no policy file, DNS configuration, or web layout.
- Verify external retrieval and the returned fingerprint. A lookup that reuses a local key does not prove publication.
- Deleting a local export does not remove deployed copies or client caches.

Sources: [GnuPG WKD hosting guide](https://wiki.gnupg.org/WKDHosting), [WKD discovery](https://datatracker.ietf.org/doc/html/draft-koch-openpgp-webkey-service-22#section-3.1).

## Share, renew, revoke, or delete an identity

Review names, email addresses, and certifications before public distribution. Copies cannot be reliably recalled.

### Share a public certificate

- `gpg-key-share "$FPR"` prints an armored certificate with a human-readable preamble.
- For an import-ready file, use `gpg --armor --export "$FPR"` with an explicit output path. Redirection can overwrite files.
- **Remote:** `gpg-key-send "$FPR"` confirms before uploading to GnuPG's configured/default keyserver.
- Its optional server accepts `hkp://` or `hkps://`. Prefer encrypted `hkps://`. The error message's `http://` does not match validation.
- A public-only key cannot use the send wrapper because its helper searches secret keys.
- Service rules control acceptance, email verification, and retention. Upload success does not prove retrieval by another client.

### Find a certificate on keyservers

```bash
# Remote: downloads public data and checks fingerprints without importing keys.
gpg-key-search "$FPR"
```

- Defaults: `keys.openpgp.org`, `keyserver.ubuntu.com`, and `keys.mailvelope.com`.
- Supply a full fingerprint with 40 or 64 hexadecimal digits, not a key ID or email.
- Spaces, lowercase digits, and a leading `0x` are accepted.
- The script checks exact fingerprints in returned certificates, including subkeys.
- Each server sees the requested fingerprint. The script does not import or refresh keys in your active keyring.
- A match does not confirm that your latest UID changes were published.

To replace the default server list:

```bash
# Remote: query only this server. Additional URLs can follow it.
gpg-key-search "$FPR" hkps://keyserver.ubuntu.com
```

- Accepted URL schemes: `https://` and `hkps://`.
- Credentials, query strings, and fragments are rejected.
- Request limits: 3 seconds to connect, 8 seconds total, and a 10 MiB response.
- A `not found` result is distinct from a timeout, server failure, or invalid response.

Exit status:

- `0`: at least one exact match, even if another lookup failed.
- `1`: all lookups completed without finding the key.
- `2`: invalid input, or at least one lookup failed and no match was found.

Source: `scripts/bin/sh/gpg-key-search`.


### Renew or change the identity

**Local:** the primary secret must be online.

1. Open `gpg-key-edit "$FPR"`.
2. For expiry changes, select the primary or subkeys and use `expire`.
3. Use `save` to retain the changes.
4. Create a fresh backup.
5. Redistribute the updated public certificate through your publication channels.

Review GnuPG's [key management reference](https://www.gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html) before changing selection or capabilities.

`gpg-key-refresh` runs `gpg --refresh-keys` for the local public keyring. It does not renew keys or republish WKD artifacts.

### Revoke a compromised identity

**Destructive:** revocation is irreversible for recipients who receive it.

1. Set `REV_FILE` to the separate revocation backup, not the key archive.
2. Run `gpg-key-revoke "$FPR" "$REV_FILE"`.
3. Check the issuer fingerprint before confirming import.
4. Publish the updated public certificate through every distribution channel.
5. Remove corresponding SSH authorizations separately.

The script decrypts the age-encrypted armored certificate and checks its issuer fingerprint. Import changes only the local certificate.

### Delete local keys

**Destructive:** retain decryption keys while historical `pass` entries or other ciphertext need them.

- `gpg-key-delete "$FPR"` asks GnuPG to delete the secret key first, then the public certificate.
- This deletes local keys. It does not revoke them or remove remote access.
- A suitable backup can restore private material. A downloaded public certificate cannot recover a lost private key.

## Quantum threats and the default algorithms

Ed25519 and Curve25519 are conventional elliptic-curve algorithms. A sufficiently capable quantum computer could recover their private keys from their public keys. RSA and NIST P-384 face the same quantum threat. Switching among these algorithms adds no post-quantum protection.

On 2026-12-09, [OpenSSH's quantum-security guidance](https://www.openssh.org/pq.html) stated that computers capable of these attacks had not been built. This does not prove that an individual key is uncompromised. Theft, malware, and weak recovery protection remain separate risks.

### Consequences for these workflows

- Ed25519 certification primary: an attacker could forge certifications or subkey bindings. Plan migration before such attacks become practical.
- Ed25519 Git signing subkey: an attacker could forge signatures. Preserve authenticated verification policy and plan supported signature migration.
- Curve25519 encryption subkey: an attacker could recover collected encrypted data. Prioritize data that must stay confidential, including vault copies and backups.
- Ed25519 SSH authentication subkey: an attacker could impersonate you. Migrate authentication when compatible support is available.
- SSH key exchange: a vulnerable exchange could expose recorded sessions. Negotiate a supported hybrid post-quantum exchange on every SSH hop.

For encryption, an attacker can collect ciphertext now and decrypt it later. Re-encrypting current vault files cannot protect older collected copies. Future signature forgery does not itself decrypt past SSH traffic.

These backups use age passphrase mode. Their outer encryption does not use the exported Ed25519 or Curve25519 public key. Protect the archive passphrase independently. The GPG algorithm name alone does not establish archive security.

### Check SSH key exchange separately

Authentication and key exchange have separate roles. OpenSSH supports hybrid `mlkem768x25519-sha256` and `sntrup761x25519-sha512` exchanges. Both endpoints need a common choice. Check each SSH hop, including the bastion.

```bash
# Read: inspect preferences without connecting; this does not prove negotiation.
ssh -G "$SSH_TARGET" | awk '$1 == "kexalgorithms" || $1 == "warnweakcrypto"'
```

**Remote:** use a fresh `ssh -vv` connection and inspect `kex: algorithm:`. Disable multiplexing if it would reuse a session. Preferences can fall back to conventional algorithms when the server lacks hybrid support.

### Plan compatible post-quantum adoption

- [NIST's standards](https://www.nist.gov/news-events/news/2024/08/nist-releases-first-3-finalized-post-quantum-encryption-standards): ML-KEM handles key establishment. ML-DSA and SLH-DSA handle signatures. ML-KEM cannot replace a signing key.
- [GnuPG 2.5.24 announcement](https://lists.gnupg.org/pipermail/gnupg-announce/2026q3/000516.html): newer GnuPG supports hybrid Kyber/ML-KEM encryption beyond the observed 2.4 installation. The announcement marks 2.4 as end-of-life. Use a maintained release.
- Compatibility depends on the OpenPGP format and all clients involved.
- A binary upgrade does not convert existing keys or old ciphertext.

Recommended approach:

1. Keep Ed25519 and Curve25519 where your Git, vault, and SSH clients support them.
2. Choose another conventional algorithm only for a demonstrated compatibility requirement.
3. Before adopting new encryption subkeys, test every vault client and recovery path.
4. Remember that an independent conventional recipient leaves a conventional decryption path available.

## Persistent state and configuration

### Workflow commands

- Where: [`scripts/bin/sh/`](https://github.com/ppalazon/dotfiles/tree/HEAD/scripts/bin/sh), available as `~/bin/sh/`.
- What: commands and shared helpers.
- Why: wrappers call sibling commands through `PATH`.
- Breaks if: helpers are missing from `PATH` or another executable shadows them.

### GnuPG agent

- Where: [`base/.gnupg/gpg-agent.conf`](https://github.com/ppalazon/dotfiles/blob/HEAD/base/.gnupg/gpg-agent.conf), stowed as `~/.gnupg/gpg-agent.conf`.
- What: SSH support, Qt pinentry, default caches of `21600` seconds and maximum caches of `43200` seconds for GPG and SSH.
- Why: enables agent SSH operations and defines unlock caching. The duration choices are undocumented.
- Breaks if: the agent loads another home/config, or pinentry cannot run.

### Bash session

- Where: [`base/.bashrc`](https://github.com/ppalazon/dotfiles/blob/HEAD/base/.bashrc), stowed as `~/.bashrc`.
- What: terminal `GPG_TTY`, executable paths, and completion loading.
- Why: gives terminal-aware tools a prompt target and exposes commands.
- Breaks if: the session does not source this setup. SSH socket selection remains separate.

### X11 session

- Where: [`x11/.xprofile`](https://github.com/ppalazon/dotfiles/blob/HEAD/x11/.xprofile#L15-L16), stowed as `~/.xprofile`.
- What: unsets `SSH_AGENT_PID` and exports `SSH_AUTH_SOCK=${XDG_RUNTIME_DIR}/gnupg/S.gpg-agent.ssh`.
- Why: selects the GnuPG SSH agent socket for applications in the X11 session.
- Breaks if: the session does not load `~/.xprofile`, or the configured runtime socket is unavailable.

### Key completion

- Where: [`scripts/.bash_completions.d/gpg-key-completion.bash`](https://github.com/ppalazon/dotfiles/blob/HEAD/scripts/.bash_completions.d/gpg-key-completion.bash), available under `~/.bash_completions.d/`.
- What: key selection through GnuPG and `fzf`.
- Why: returns full fingerprints from a UID selection.
- Breaks if: dependencies are missing. Several wrappers offer only secret-key completion.

### GnuPG home

- Where: `${GNUPGHOME:-$HOME/.gnupg}`.
- What: selected keyring and agent data.
- Why: GnuPG uses the active home. Wrappers derive artifact paths from it.
- Breaks if: a command uses the wrong home. A custom home does not inherit the stowed agent configuration.

### Recovery files and exports

- Where: `backups/keys/`, `backups/revs/`, and `exports/` under that home.
- What: encrypted recovery files and public web artifacts.
- Why: separates private recovery material from public exports.
- Breaks if: local copies are mistaken for offline backups or completed publication.

### SSH key registration

- Where: `sshcontrol` under that home.
- What: registered authentication keygrips.
- Why: the SSH export wrapper enables identities here.
- Breaks if: the wrong agent/socket is selected, or an obsolete entry stays enabled.

### Git identity

- Where: [`editors/.config/git/config`](https://github.com/ppalazon/dotfiles/blob/HEAD/editors/.config/git/config), stowed as `~/.config/git/config`.
- What: Git identity selection and other Git settings.
- Why: repository-local signing settings can select the intended GPG identity.
- Breaks if: a repository selects another signing format, email, or key.

The [GnuPG agent reference](https://www.gnupg.org/documentation/manuals/gnupg/Agent-Configuration.html) deprecates `sshcontrol` in favor of key attributes. These wrappers still use it. After upgrades, check advertisement instead of assuming registration works.

