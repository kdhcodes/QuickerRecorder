# Releasing QuickerRecorder

How a release is built, signed, published and installed, and how to set it up. This
replaces the release parts of the old `FORK-PLAN.md` (deleted; it's in git history).

## Status (2026-12-11)

- **Written, never run:**
  - `.github/workflows/test.yml`, `.github/workflows/release.yml`;
  - the cask in `Casks/`;
  - the Sparkle setup.
  - Nothing runs until `main` is pushed.
- **Verified locally:**
  - the app builds in Debug and Release with Sparkle 2.10.1 embedded;
  - re-signing Sparkle's helpers and then the app, in the workflow's order, passes `codesign --verify --deep --strict` (tried with an ad-hoc identity, not the Developer ID);
  - `generate_appcast`, with the workflow's flags and a throwaway key whose public half was in the app, wrote a signed `appcast.xml`, and `sign_update --verify` accepted the signature;
  - `brew style` passes on the cask.
- **Assumed, not yet tested:**
  - signing with the Developer ID on a GitHub runner;
  - notarization being accepted with Sparkle's helpers re-signed;
  - the cask bump pushing to `main` with the workflow's token (fails if `main` is protected);
  - Sparkle offering and installing an update end to end.

  The first manual run and the first two tags will show.

## How it works

- **Tests:** `test.yml` runs on every push to `main`, on pull requests, and as the first job of `release.yml`. It has two jobs:
  - `swift test` in `Packages/QuickerRecorderCore`;
  - an unsigned Release build of the app.
- **A tag like `v2.0.0`** runs `release.yml`:
  1. the tests;
  2. a Release build with version `2.0.0` (from the tag) and the workflow run number as the build number (`CFBundleVersion`, which Sparkle compares; it only goes up);
  3. signing with the Developer ID certificate from a temporary keychain, then re-signing Sparkle's helpers, the framework and the app (Sparkle ships ad-hoc signed);
  4. notarizing and stapling (required for tags);
  5. zipping it as `QuickerRecorder-2.0.0.zip`;
  6. `generate_appcast` from Sparkle 2.10.1's tools (checksum pinned in the workflow) writes `appcast.xml`, signed with the Sparkle private key passed in on stdin;
  7. a GitHub release with the zip and `appcast.xml`, plus generated notes;
  8. bumping `version` and `sha256` in `Casks/quickerrecorder.rb` and pushing that to `main` as github-actions[bot]. **Pull before your next push.**
- **A manual run** (Actions › Release › Run workflow) does the build, signing and (if the notary secrets are set) notarizing, and uploads the zip as a workflow artifact. Nothing is published. Use it to test signing changes.
- **Updates:**
  - The app's `SUFeedURL` is `https://github.com/kdhcodes/QuickerRecorder/releases/latest/download/appcast.xml`, which GitHub serves from the newest release.
  - Sparkle checks daily and shows its update window, and verifies each download against `SUPublicEDKey` in `Info.plist`.
  - Debug builds don't start the updater.

## One-time setup (Kevin only; no keys go through anyone else)

All of these go in GitHub › Settings › Secrets and variables › Actions, or use `gh secret set` from the repo folder.

1. **Sparkle key.** The key pair is in your login keychain (generated 2026-12-11), and its public key is in `Info.plist`. Export the private key into a secret:
   ```
   ~/Downloads/Sparkle-2.10.1/bin/generate_keys -x sparkle_private_key
   gh secret set SPARKLE_ED_PRIVATE_KEY < sparkle_private_key
   rm sparkle_private_key
   ```
   Keep the keychain item. Losing the private key means existing installs can't verify future updates (they'd need a manual reinstall).
2. **Developer ID certificate.**
   - In Keychain Access, export "Developer ID Application: … (7323Q56UFD)" with its private key as `cert.p12`, and give it a password.
   - Then:
     ```
     base64 -i cert.p12 | gh secret set MACOS_CERTIFICATE_P12
     gh secret set MACOS_CERTIFICATE_PASSWORD   # prompts for it
     rm cert.p12
     ```
3. **Notarization key.**
   - In App Store Connect, go to Users and Access › Integrations › App Store Connect API › Team Keys, generate a key with the Developer role, and download `AuthKey_<KEYID>.p8` (it can only be downloaded once).
   - Then:
     ```
     gh secret set NOTARY_KEY_P8 < AuthKey_<KEYID>.p8
     gh secret set NOTARY_KEY_ID --body <KEYID>
     gh secret set NOTARY_ISSUER_ID --body <issuer ID shown on that page>
     ```

## Cutting a release

1. Push `main`, and check that the Tests workflow passes.
2. First time, and after any signing change: run Release by hand and check that it signs and notarizes.
3. Tag and push the tag:
   ```
   git tag v2.0.0 && git push origin v2.0.0
   ```
4. Once it's done, run `git pull`, which brings the cask bump.

Versions are plain `X.Y.Z` (`CFBundleShortVersionString`), and the workflow rejects other tags. The project's own `MARKETING_VERSION` (2.0.0) only shows in local builds; releases take the tag's.

## Installing

```
brew tap kdhcodes/quickerrecorder https://github.com/kdhcodes/QuickerRecorder
brew install --cask quickerrecorder
```

In nix-darwin's `homebrew` module (`~/repos/personal/workstation-config`), add a tap with `clone_target = "https://github.com/kdhcodes/QuickerRecorder"` (and `trusted = true`, like your other taps), and add `"kdhcodes/quickerrecorder/quickerrecorder"` to `casks`.

Then remove the old nix package that installs upstream's 1.6.9 into `/Applications/Nix Apps`:
- `configs/.config/nix-darwin/pkgs/quickrecorder/default.nix`;
- its entry in `darwin.nix`.

Both copies would otherwise be installed.

The cask has `auto_updates true`, so `brew upgrade` (and `onActivation.upgrade`) leaves the app alone, and Sparkle updates it in place.

## Troubleshooting

- **Notarization rejected:** the workflow prints `notarytool log`. Usually some nested code isn't signed with the Developer ID, the hardened runtime and a timestamp. Check the "Re-sign Sparkle's helpers" step covers everything in `Contents/Frameworks`.
- **"appcast.xml isn't signed":** `generate_appcast` skips signing when the private key doesn't match `SUPublicEDKey`. Check the secret is the key from your keychain.
- **The Xcode check fails:** the runner's newest stable Xcode is older than 26. Pin a newer `runs-on` image in both workflows (they use `macos-26-intel`, GitHub's Intel macOS 26 runners, because the Apple Silicon pool, `macos-26`, often had no runner free; releases are universal either way).
- **The cask bump fails to push:** `main` is protected, or has a commit the workflow didn't fetch. Bump the cask by hand (`version` and `sha256` from the release notes).
