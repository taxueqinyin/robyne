# Releasing

For maintainers, and for anyone who forks this and wants to publish their
own builds.

## Cutting a release

```bash
git tag v1.0.0 && git push origin v1.0.0
```

The release workflow builds Windows and Android and publishes both to
GitHub Releases, and also publishes a macOS build — but see the macOS
section below: that one is untested and unsigned.

## macOS

`macos/` exists and CI compiles it on every push, but no one has actually
run Robyne on a Mac. A green build proves the platform folders and
dependencies line up — not that playback, the tray, or plugins work.

The release workflow nevertheless publishes a `robyne-macos-unsigned-*.zip`.
It is there so someone with a Mac can try it without building from source,
and the release notes say plainly that it is untested and unsigned.

### What users hit when they open it

The bundle carries neither a signature nor a notarization ticket, so macOS
refuses to launch it. Two distinct failures, in the order users hit them:

1. **"Apple could not verify…"** — System Settings → Privacy & Security →
   Security, then **Open Anyway**. On macOS 13 Ventura and later this is the
   working route. Right-click → Open still exists on older versions but is
   no longer dependable, so do not document it as the primary path.
2. **"…is damaged and can't be opened. You should move it to the Trash."** —
   this is the quarantine attribute, not damaged contents, and it offers no
   Open Anyway button. The user has to clear it by hand:

   ```bash
   xattr -cr /Applications/robyne.app
   ```

   This is the one that makes an unsigned build feel broken, and it is the
   strongest argument for notarization: notarized bundles never reach it.

It is packaged with `ditto`, not `zip`: a `.app` bundle relies on symlinks
in its `Frameworks/Versions` layout, and a plain zip dereferences them into
duplicated files, after which the bundle cannot load its embedded Flutter
framework.

Turning it into a supported platform takes two things:

1. Someone with a Mac actually using it and reporting what works.
2. An Apple Developer Program membership (paid, yearly) for a Developer
   ID certificate and notarization. Without it every user has to work
   through the two steps above, including a Terminal command — which is
   not something to hand to users.

The Release entitlements already allow network access and user-selected
file read/write, which the plugins and the local library import need.

## Windows installer

The release publishes two Windows artifacts: `robyne-windows-x64-*.zip` (the
release folder, run it in place) and `Robyne-Setup-*.exe`, which installs the
same folder for anyone who would rather double-click than manage a directory.

```powershell
./tool/build_windows_installer.ps1                     # flutter build + ISCC
./tool/build_windows_installer.ps1 -SkipFlutterBuild   # reuse the last release build
```

It needs Inno Setup 6 (`winget install --id JRSoftware.InnoSetup -e`); the
script finds it under Program Files, `%LOCALAPPDATA%\Programs` or `PATH`, or
accepts `-IsccPath`. Inno Setup is a build tool, so it is not vendored, and
`windows\installer\robyne.iss` is the installer's source. The version comes
from pubspec.yaml — there is nothing else to bump.

### What the installer does

- **Per-user, no UAC.** `PrivilegesRequired=lowest` installs into
  `%LOCALAPPDATA%\Programs\Robyne`. Nothing about a music player needs
  administrator rights, and the app already keeps its state in
  `%APPDATA%\com.robyne\robyne`.
- **Start Menu, not a folder.** One `Robyne` shortcut directly in Programs,
  plus `卸载 Robyne`. The desktop shortcut is an opt-in task, unchecked by
  default.
- **An honest uninstaller.** It removes what it installed and registers itself
  in Settings → Apps. It does **not** touch `%APPDATA%\com.robyne\robyne`,
  where the library, playlists, plugins, themes, downloads and audio cache
  live. Deleting a user's library on uninstall is not a default worth having.
- **Upgrades replace, never stack.** The `AppId` in `robyne.iss`
  (`{D7775A51-3E29-4700-9E20-5660D4B7BC35}`) is what Windows uses to recognise
  the next release as the same product. **Never change it once a build has
  shipped** — a new id installs a second copy beside the first, with its own
  uninstall entry, racing the old one for the same data.
- **A running Robyne is closed first.** Its close button only hides the
  window to the tray, so Restart Manager's polite request is ignored and an
  upgrade would abort on the locked `robyne.exe`. `[Code] PrepareToInstall`
  asks the user (or, when silent, just does it) and ends the process before
  Setup copies files. `CloseApplications=yes` stays on as the fallback for
  anything else holding the folder open.
- **No licence page.** MIT is a notice, not an agreement, so `LICENSE.txt` is
  installed next to the exe instead of asking the user to accept something.

### Localisation

`windows\installer\ChineseSimplified.isl` is a deliberately partial
translation: the strings a normal install and uninstall put on screen. Inno
Setup fills everything else from `Default.isl` (English), which is why ISCC
prints one warning per fallback message — `/Q` in the build script keeps those
out of the log while errors still surface. Add a line there when a page shows
English.

### It is unsigned, and users will notice

Neither the installer nor `robyne.exe` carries an Authenticode signature, so
the first user to run it sees SmartScreen's "Windows protected your PC" and
has to click *More info → Run anyway*. Nothing in the build can fix that: only
a code-signing certificate can, and a certificate costs money and an identity
check (an OV/EV certificate, or Azure Trusted Signing as a subscription).

When one is available, sign **both** the app exe and the installer with
`signtool` — exe before ISCC, installer after — and timestamp the signatures,
because an untimestamped signature stops being valid when the certificate
expires.

## Android signing

Android signing is self-signed. Nothing needs to be applied for, nobody
validates who you are, and it costs nothing — you generate a key and use
it.

```bash
keytool -genkeypair -v -keystore robyne.jks -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 -alias robyne
```

### Why the key matters more than any other file here

**Lose it and you can never ship an update again.** Android only allows
an APK to replace an installed one when both carry the same signature.
With the key gone, every existing user has to uninstall before they can
install the next version, and their local data goes with it.

It is also a credential: anyone holding it can publish an APK that phones
accept as a legitimate update to your app.

Keep at least two copies, and make sure one survives losing this disk — a
password manager that holds file attachments (1Password, Bitwarden,
KeePass) covers both the lost-machine and the forgotten-password case at
once. Never commit it; `.gitignore` excludes `*.jks`.

### The release key's fingerprint

Recorded so a future release can be checked against it without trusting
that CI did the right thing:

```
DN:        CN=Robyne, OU=Open Source, O=taxueqinyin, C=CN
SHA-256:   d1b79b9aa4566570539bce931e49f510e9cc40eabf35ea01a6b62ef4dfec0bf6
```

Check any APK against it with:

```bash
apksigner verify --print-certs app-release.apk
```

### Two ways the build silently signed with the wrong key

Both happened, and neither shows up anywhere except on a user's phone.

1. **The keystore was written to the wrong directory.** The workflow
   decoded it to `android/keystore.jks`, but `build.gradle.kts` resolves
   `file("keystore.jks")` against the Gradle *project* directory, which
   is `android/app/`. The keystore was never found, so the build fell
   through to the debug key — a freshly generated one on every runner, so
   each release differed from the last and no version could upgrade
   another.
2. **`signingConfigs` was declared after the `buildTypes` block that reads
   it**, so `getByName()` threw once a keystore was actually present.
   Fixing only the path would have turned a bad signature into a build
   failure.

The release workflow now asserts on the certificate the APK carries and
fails if it is `CN=Android Debug`. Keep that gate: this failure mode is
invisible to every other check, because the APK builds, installs, and
passes the workflow.

### Wiring it into CI

The workflow reads the key from repository secrets, never from a file in
the tree:

```powershell
$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes('robyne.jks'))
gh secret set ANDROID_KEYSTORE_BASE64     -b $b64
gh secret set ANDROID_KEYSTORE_PASSWORD   < robyne-keystore-password.txt
gh secret set ANDROID_KEY_ALIAS           -b 'robyne'
gh secret set ANDROID_KEY_PASSWORD        < robyne-keystore-password.txt
gh variable set SIGN_ANDROID -b 'true'
```

Without these, `build.gradle.kts` falls back to the debug key and the
build warns loudly. That APK installs and works, but it is not a
distributable release: Play rejects it, and it cannot upgrade an existing
install.

`SIGN_ANDROID` is a variable rather than a secret because it is a switch,
not a credential. It exists so a fork can build a release before it has a
keystore at all.
