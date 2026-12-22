# Cryptography audit

Last checked on 2026-12-03 against the running Phoenix NixOS 26.05 generation,
the active user profile, and the repository. Use this as a baseline for a new
audit. Recheck installed versions, runtime settings, and peer negotiation before
carrying a finding forward. A package default can change after an update, and a
file can retain the algorithm it was created with.

The December 2 [U.S. government statement][government] and
[joint industry statement][industry] prompted this review. Their call to
accelerate post-quantum migration is especially relevant to public-key
establishment and signatures. Keep symmetric payload ciphers, key establishment,
signatures, and password derivation separate. For example, TLS 1.3 with
AES-128-GCM can use either classical or hybrid post-quantum key establishment.
AES-256 is symmetric encryption that NIST guidance continues to support.
AES-256 use alone does not establish that a connection's key establishment or
authentication is quantum-resistant. [NIST PQC guidance][nist]

## AES inventory and recheck points

| Use | Last observed state | Where to verify or change it |
| --- | --- | --- |
| Thunar → Create Archive | **Verified**. The managed default is `.7z`, and the running system provides the `7zz` backend. The archive change was tested through the Thunar dialog on an isolated candidate desktop. A password-protected sample reported `7zAES` (AES-256), filename listing required the password when file-list encryption was enabled, and extraction matched the inputs. The isolated desktop test also covered unencrypted 7z and explicit ZIP. | [NixOS package wiring](../modules/apps/thunar.nix), [Home Manager format default](../home/thunar/default.nix), [packaging fixture](../home/thunar/tests/thunar-packaging.nix). Recreate a disposable sample through the normal GUI after changing the backend. Check the method with `7zz l -slt` and verify both filename visibility and extraction. A password is required for encryption. Legacy Info-ZIP `zip -e` continues to use ZipCrypto. [7z format][7z] |
| KeePassXC | **Verified from the public header of the audited database**. KDBX 4.1, **AES-256-CBC**, **Argon2id**, **256 MiB**, **32 passes**, and **2 lanes**. KDBX 4 authenticates the ciphertext with HMAC-SHA-256. | Per-database state. In KeePassXC open **Database → Database Settings → Security → Encryption Settings → Advanced**, or read only the public KDBX header. Test a new encrypted backup after changing the settings. Existing copies retain their original settings. [KDBX specification][kdbx] · [KeePassXC guide][keepassxc] |
| Disk encryption | **LUKS2 mappings verified. Cipher and keyslots inferred.** The NixOS 26.05 graphical installer selects LUKS2, the partitioning backend requests a 512-bit combined XTS key, and the installed cryptsetup defaults imply **AES-XTS with two 256-bit AES keys** and **Argon2id** for passphrase keyslots. The disk headers were inaccessible to the audit. | Installation-time volume metadata. Use privileged read-only `cryptsetup status` for the active mapping and `cryptsetup luksDump` for the header and keyslots. Record only the cipher and KDF fields. The NixOS initrd opens existing volumes. A change to the volume cipher requires a separate data reencryption operation. [Installer config][installer] · [Partitioning backend][kpmcore] |
| Syncthing | **Live journal verified TLS 1.3 with AES-128-GCM**. Syncthing 2.1.7 uses TLS 1.3 and Go's default key-exchange groups. The installed Go 1.26 build supports hybrid ML-KEM, and the unit had no explicit `GODEBUG` override. The journal did not establish the negotiated group. | [NixOS module](../modules/services/syncthing.nix) owns deployment. The dashboard HTTPS setting controls the local UI. To verify device traffic, inspect the negotiated group on the relevant peer handshake separately from the cipher suite. Changes to group policy depend on Syncthing, Go, and peer support. [Peer TLS source][syncthing] · [Go TLS defaults][go] |
| Firefox, curl, Git over HTTPS, and other TLS clients | **Capability verified for Firefox and curl**. Firefox supports hybrid X25519 + ML-KEM-768. Installed curl uses OpenSSL 3.6, whose default TLS groups include that hybrid. AES-GCM and ChaCha20-Poly1305 are possible payload ciphers. The repository uses an HTTPS remote. Git, Electron apps, and other clients may use a different backend, proxy, or policy. | Check the backend for the actual client, then check the negotiated group, cipher suite, and certificate signature for the relevant endpoint or TLS-terminating proxy. Do not infer the result from a browser or library version alone. [Firefox policy][firefox] · [OpenSSL TLS groups][openssl] |
| OpenSSH / SFTP / SCP | **Installed client capability verified**. OpenSSH 10.6p2 prefers hybrid ML-KEM-768 + X25519 in its built-in defaults, with AES-GCM, AES-CTR, and ChaCha20-Poly1305 among its payload options. No live SSH negotiation was checked. | Use `ssh -G` for effective per-host policy, `ssh -G -F /dev/null` for built-in defaults, and `ssh -v` on an authorized session to check the actual key exchange, cipher, and host signature separately. [OpenSSH PQ guidance][openssh] |

## Other cryptographic boundaries

| Use | Recheck point |
| --- | --- |
| Linux PAM and hardware tokens | The installed password-change policy uses yescrypt. Existing hashes and enrolled credential algorithms were not inspected. Review [security policy](../modules/security/default.nix) and [YubiKey PAM](YUBIKEY_PAM.md) when changing authentication. FIDO signatures and password hashing are separate. |
| Nix binary-cache trust | Standard Nix cache signatures use Ed25519. Review trusted cache keys and cache signature support independently of HTTPS. Git object identifiers are hashes, separately from transport and commit signatures. [Nix signing reference][nix-sign] · [Git hash transition][git-hash] |
| Wi-Fi, Bluetooth, and printing | Link ciphers depend on the active association, paired device, or printer queue. Check negotiated Wi-Fi/BlueZ connection details and the actual printer URI when relevant. An IPPS queue requires TLS to the printer, independently of local CUPS settings. [CUPS device URIs][cups] |
| Local apps and vendor services | Local documents without app-level encryption rely on disk protection. For sync, extensions, cloud services, and bundled runtimes, identify the actual data path and vendor protocol before recording an algorithm. |

If credible guidance changes for AES, start with the rows above. Test that a new
archive or vault can be recovered before retiring its predecessor. Existing
archives and backups keep their old encryption, and disk volume ciphers do not
change when Nix updates an initrd. For network traffic, assess payload and
key-exchange changes separately and verify both ends.

[government]: https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/
[industry]: https://openai.com/index/joint-statement-post-quantum-cryptography/
[nist]: https://csrc.nist.gov/projects/post-quantum-cryptography/faqs
[7z]: https://www.7-zip.org/7z.html
[kdbx]: https://keepass.info/help/kb/kdbx.html
[keepassxc]: https://keepassxc.org/docs/KeePassXC_UserGuide
[installer]: https://github.com/NixOS/nixpkgs/blob/nixos-26.05/pkgs/by-name/ca/calamares-nixos-extensions/src/config/modules/partition.conf
[kpmcore]: https://github.com/KDE/kpmcore/blob/master/src/fs/luks2.cpp#L34-L51
[syncthing]: https://github.com/syncthing/syncthing/blob/v2.1.7/lib/syncthing/syncthing.go#L240-L256
[go]: https://pkg.go.dev/crypto/tls#Config
[firefox]: https://firefox-admin-docs.mozilla.org/reference/policies/postquantumkeyagreementenabled/
[openssl]: https://docs.openssl.org/3.6/man3/SSL_CTX_set1_curves/
[openssh]: https://www.openssh.org/pq.html
[nix-sign]: https://nix.dev/manual/nix/2.27/command-ref/new-cli/nix3-key-generate-secret.html
[git-hash]: https://git-scm.com/docs/hash-function-transition
[cups]: https://openprinting.github.io/cups/doc/admin.html
