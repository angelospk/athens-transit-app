# Wear OS release artifacts

The release workflow creates signed phone and Wear OS files for every `v*` tag.

For Wear OS it creates:

- `staseis-wear-<tag>.aab`: upload this file to Google Play.
- `staseis-wear-<tag>.apk`: install this file on a physical watch for a sideload smoke test.
- `SHA256SUMS.txt`: verify the downloaded files before use.

It also creates `staseis-<tag>.aab` for the phone app. Google Play expects an AAB for a normal
store upload. The APK files are for device tests and direct installation.

The files are published as assets on the GitHub Release for the tag. The existing phone APKs
and iOS artifact use the same release. A GitHub Actions artifact is not used as the handoff
channel because it has a short retention period.

## Release

1. Make sure `pubspec.yaml` contains the intended version, for example `1.1.0+10`.
2. Push an annotated tag from the release commit:

   ```sh
   git tag -a v1.1.0+10 -m "Staseis 1.1.0+10"
   git push origin v1.1.0+10
   ```

3. GitHub Actions runs tests, signs the phone and Wear artifacts, checks the certificate,
   and attaches the files to the GitHub Release.

The tag pattern is protected in GitHub. Do not run this workflow from a pull request or a fork.

## Download

With read access to the repository:

```sh
gh release download v1.1.0+10 --pattern 'staseis-wear-*' --pattern SHA256SUMS.txt
sha256sum -c SHA256SUMS.txt --ignore-missing
```

The AAB is for Play Console. Select the phone AAB for the phone listing and the Wear AAB for the
Wear listing. The APK is for a physical device test:

```sh
adb install -r staseis-wear-v1.1.0+10.apk
```

An APK signed with the upload key can be different from the APK delivered by Google Play when
Play App Signing is enabled. Do not use the sideload APK as an update test for the Play-installed
APK unless the signing certificates match.

## Signing access

The workflow reads `ANDROID_KEYSTORE_B64` and `ANDROID_KEYSTORE_PASSWORD` from the protected
`release` environment. The keystore is written only under `$RUNNER_TEMP` and is deleted with the
runner. Keep the keystore backup offline. Give developers read access to the repository or to a
release-distribution repository; never give them the signing secrets just to download artifacts.

Before the first release, an administrator must create the `release` environment in repository
Settings, add those two secrets, and keep the existing `CERT_SHA256` value aligned with the upload
certificate. Protect `v*` tags. A maintainer can then download release assets without access to the
secrets.
