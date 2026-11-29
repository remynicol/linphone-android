# Persistent APK signing

The first reference APK was signed with an ephemeral runner debug key. Its private key was not retained. The next signed APK requires a one-time uninstall/reinstall; back up recordings and settings before uninstalling. The package ID remains `org.linphone.debug`.

## Provision once on Windows

1. Install GitHub CLI if needed: `winget install --id GitHub.cli -e`, then reopen Windows PowerShell.
2. Download and inspect [setup-android-signing.ps1](setup-android-signing.ps1).
3. Run it in Windows PowerShell: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup-android-signing.ps1`.
4. Authenticate to GitHub if prompted and enter a strong PFX password. Keep the password in your password manager and make a secure backup of `%USERPROFILE%\Linphone-signing\linphone-signing.p12`.

The script creates a single RSA 3072-bit signing certificate, valid for 30 years, and uploads the password-protected PKCS#12 and its password directly to repository Actions secrets `ANDROID_SIGNING_KEY_B64` and `ANDROID_SIGNING_PASSWORD`. It registers the public SHA-256 certificate fingerprint as repository variable `ANDROID_SIGNING_CERT_SHA256`. It refuses to generate a replacement when credentials already exist in GitHub and refuses to replace a different registered fingerprint.

## CI contract

The workflow fails early if signing credentials are missing. It builds the debug variant with the same application ID, re-signs the APK using Android apksigner, verifies the signature and checks that the sole signing certificate matches the expected SHA-256. Only the verified APK is uploaded. The temporary PFX is removed and never included in the repository, build cache, log or artifact.

Never paste the password or private key into chat, issues, commits or logs. Do not rotate or delete the key unless deliberately accepting another uninstall/reinstall. Only run signing-enabled workflows on trusted code. The key setup script and signing workflow have not yet been executed end-to-end.
