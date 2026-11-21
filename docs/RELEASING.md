# Releasing

Pushing a version tag publishes a signed, notarized `Quipu-<version>.dmg` as a GitHub release:

```sh
git tag v1.1.0
git push origin v1.1.0
```

The [Release workflow](../.github/workflows/release.yml) reads the version from the tag (`v1.1` or `v1.1.0`), uses the workflow run number as the build number, and runs [`scripts/release-dmg.sh`](../scripts/release-dmg.sh). Pushes to `main` and pull requests never run it and never receive the signing secrets.

## One-time setup

The release signs manually with a Developer ID certificate so that CI runners are never registered as development devices. It needs an exportable certificate, a Developer ID provisioning profile (the app has the iCloud entitlement), and an App Store Connect API key for notarization.

1. **Developer ID certificate.** Only the Account Holder can create it, and App Store Connect API keys cannot. Signed in as the Account Holder at developer.apple.com, open **Certificates → +**, choose **Developer ID Application** (G2 Sub-CA), upload a certificate signing request whose private key is in your keychain, and download the `.cer`. Double-click it to pair it with the key. If Xcode's **Manage Certificates** reports that only the Account Holder can do this even when you are, use the portal.
2. **Developer ID provisioning profile.** In **Profiles → +**, choose **Developer ID**, select the App ID `com.morph.Quipu` and the certificate from step 1, and download the `.provisionprofile`. Recreate it when the certificate is renewed.
3. **App Store Connect API key.** In App Store Connect, open **Users and Access → Integrations → Team Keys** and create a key (the **Developer** role is enough for notarization). Download the `.p8` once and note the Key ID and the Issuer ID.
4. **Repository secrets** (**Settings → Secrets and variables → Actions**):

   | Secret | Value |
   | --- | --- |
   | `DEVELOPER_ID_P12_BASE64` | Base64 of the certificate and private key exported as `.p12` |
   | `DEVELOPER_ID_P12_PASSWORD` | Password of that `.p12` |
   | `DEVELOPER_ID_PROFILE_BASE64` | Base64 of the Developer ID `.provisionprofile` |
   | `ASC_KEY_P8` | Contents of `AuthKey_<KEY_ID>.p8` |
   | `ASC_KEY_ID` | Key ID |
   | `ASC_ISSUER_ID` | Issuer ID |

   With the GitHub CLI, for example `base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_P12_BASE64` or `gh secret set ASC_KEY_P8 < AuthKey_XXXXXXXXXX.p8`. Keep the `.p12` and `.p8` only in a password manager afterwards. Never commit them.

## Building a release locally

With the certificate in your login keychain, the profile installed, and either the API key variables or a `notarytool` profile named `notary` (`xcrun notarytool store-credentials notary --apple-id <email> --team-id KLX4R56FY4`):

```sh
QUIPU_PROFILE="<profile name or UUID>" scripts/release-dmg.sh 1.1.0
```

The DMG is written to `build/release/`, which Git ignores.

## Cost and availability

The repository is private, so GitHub bills macOS runner minutes at a higher rate than Linux. A release takes roughly 10–15 minutes. The `xcode-27` image is a preview; if it is unavailable the release fails without publishing anything, and the tag can be re-run from the Actions tab.
