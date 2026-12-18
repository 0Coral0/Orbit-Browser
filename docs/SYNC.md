# Orbit sync: design and status

## What exists today
Orbit on Windows, Android and iPhone can keep **settings, homepage shortcuts and saved pages** in step, and can
**send a page** from one device to another.

* Transport: one file (`orbit-sync.json`) in a **secret Gist in the user's own GitHub account**. Orbit has no server
  and holds no accounts. Nothing is ever exposed on the user's network: devices only make outbound HTTPS requests.
* Encryption: the file is **AES-256-GCM encrypted on the device** before upload. The key comes from a passphrase the
  user chooses (PBKDF2-SHA-256, 250,000 iterations, random per-sync-group salt). GitHub, and anyone who finds the
  Gist URL, only see ciphertext. A wrong passphrase fails authentication and is reported; Orbit cannot recover it.
* Merge rule: the copy with the newest change wins as a whole (settings and saved pages together). The first device to
  connect uploads; every later device adopts the cloud copy.
* Send-to-device: a small inbox inside the same encrypted file. Entries expire after 7 days. Each device only shows
  entries sent by another device.
* Never synced: browsing history, open tabs, cookies, passwords, sync credentials.

## Known limits (be honest about these)
* The GitHub token and the passphrase are stored in Orbit's local state file in plain text. Anyone with access to the
  user's profile on that device can read them. Moving both into the OS credential store (Windows Credential Manager,
  Android Keystore, iOS Keychain) is the next step.
* Classic GitHub tokens with the `gist` scope can read and write all of the user's gists. Use a token made only for Orbit.
* Last-writer-wins can drop an edit made on two devices at nearly the same time. Saved pages and shortcuts should move
  to per-item merging.
* Polling every 20 seconds (and on start) is simple but not instant.
* The desktop UI is served from `127.0.0.1` (random port, Host-checked) because the Web Crypto API needs a secure
  context. No settings are served over it.

## Plan for growing it
1. **Credential storage** in the OS keystore on each platform.
2. **Per-item merge** (CRDT-style records with timestamps and tombstones) for saved pages and shortcuts, so deletes
   and simultaneous edits behave.
3. **Opt-in tab and history sync**, end-to-end encrypted the same way, with per-device retention limits. Never on by default.
4. **Device pairing** with a short-lived code or QR that carries a one-time key, so a new device does not need the
   token or passphrase typed in.
5. **Optional relay** (a tiny stateless service that only stores ciphertext) for people who do not want GitHub in the
   loop. The blob format already contains a version number (`v`) so clients can migrate.
6. **Live "send to device"** using the relay, so a sent page arrives immediately instead of on the next poll.
