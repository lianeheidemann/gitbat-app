# Publishing to the Google Play Store

From zero to a live app. The store's rules were checked in **August 2026** and
change every year: check the [official links](#official-links) before each
submission.

## Status

✅ done · 🟡 partly done · ⬜ to do · ➖ optional

| | Step | Why | Time |
|---|---|---|---|
| ➖ | [1. Set up the computer](#-step-1--set-up-the-computer) | GitHub already builds the app | 1 to 3 hours |
| ➖ | [2. Run the project](#-step-2--run-the-project) | only to build on your computer | minutes |
| ✅ | [3. App identity](#-step-3--app-identity) | name, `applicationId` and icon ready | — |
| ⬜ | [4. Signing key](#-step-4--signing-key) | **next:** the key does not exist yet | 15 min |
| 🟡 | [5. Build the package](#-step-5--build-the-package) | APKs ready; the AAB depends on step 4 | 30 min |
| 🟡 | [6. Create the account](#-step-6--create-the-account) | account created; verification to be confirmed | 1 to 3 days |
| 🟡 | [7. Fill in the forms](#-step-7--fill-in-the-forms) | texts and images ready; screenshots, policy and forms missing | 2 to 4 hours |
| ⬜ | [8. Closed test](#-step-8--closed-test) | depends on steps 5 and 7 | **at least 14 days** |
| ⬜ | [9. Publish](#-step-9--publish) | depends on step 8 | 1 to 7 days |
| ⬜ | [10. After publishing](#-step-10--after-publishing) | starts with the app in the store | ongoing |

**Next: step 4**, creating the key. Without it, the app can't go to the store.

The closed test takes the longest: invite the 12 people now. The only cost is
the developer account, US$ 25, paid once.

When you finish a step, change the icon and the reason here and in its heading,
in this guide and in the
[Portuguese version](../pt-Br/PUBLICAR_NA_PLAY_STORE.md).

## ➖ Step 1 — Set up the computer

> **Optional:** GitHub already builds the app. Only needed to build on your
> computer.

1. Install **Flutter 3.47.0**, the same version as CI:
   <https://docs.flutter.dev/get-started/install>
2. Install **Android Studio**. In the *SDK Manager*, check **Android 16 (API
   36)**, **NDK (Side by side)** and **Android SDK Command-line Tools**.
3. Run `flutter doctor` and fix anything marked ✗. Accept the licenses with
   `flutter doctor --android-licenses`.

## ➖ Step 2 — Run the project

> **Optional:** depends on step 1 and only helps to test changes on your
> computer.

With the phone connected and USB debugging on:

```bash
git clone https://github.com/lianeheidemann/gitbat-app.git
cd gitbat-app/code
flutter pub get
flutter test
flutter run
```

If there is an NDK error, install the version set as `ndkVersion` in
`code/android/app/build.gradle.kts`.

## ✅ Step 3 — App identity

> **Done:** the name, `applicationId` and icon are ready in the project.

| Item | Value | Where it lives |
|---|---|---|
| `applicationId` | `br.com.lianeheidemann.videotogif` | `code/android/app/build.gradle.kts` |
| Visible name | GitBat | `code/android/app/src/main/AndroidManifest.xml` |
| Icon | ready, in every density | `code/android/app/src/main/res/` |

> **Never change the `applicationId`**, even though it has the app's old name.
> Changing it creates another app, which won't update the installed one.

To change the icon, edit and run `code/tool/gerar_icones.py`
([details](STORE_LISTING.md#images)).

## ⬜ Step 4 — Signing key

> **To do:** the key has not been created yet. This is the next step.

- [ ] Key created
- [ ] File and password kept in two places

The key proves that updates come from you. If you already have one, even with
an old name such as `chave-upload-videotogif.jks`, **keep using it**.

> Create the key on your own computer, never in the cloud, CI or a temporary
> machine.

```bash
keytool -genkeypair -v \
  -keystore ~/chave-upload-gitbat.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

`keytool` comes with Java. If you don't have Android Studio, just install the
[JDK](https://adoptium.net). On Windows, run the commands in Git Bash. To check
the key:

```bash
keytool -list -v -keystore ~/chave-upload-gitbat.jks
```

To build on GitHub, go on to [step 5](#-step-5--build-the-package). Only if you
will build on your computer, copy `code/android/key.properties.example`
to `code/android/key.properties` and fill it in:

```properties
storePassword=the-password-you-chose
keyPassword=the-same-password
keyAlias=upload
storeFile=/full/path/to/chave-upload-gitbat.jks
```

> **Never** push the `.jks` or `key.properties` to Git (`.gitignore` already
> blocks both). Keep the `.jks` and the password in two safe places.

With Play App Signing, the default for new apps, Google keeps the final key. If
you lose your upload key, you can ask support to replace it.

## 🟡 Step 5 — Build the package

> **Partly done:** GitHub already builds the APKs. The AAB, which goes to the
> store, depends on step 4.

- [x] APKs built by GitHub
- [x] `targetSdk = 36`, required by the store
- [ ] Signing secrets added on GitHub
- [ ] AAB built with a higher `versionCode` than the last one
- [ ] Release version tested on a phone

The store only accepts **AAB**, not APK. GitHub builds both.

### On GitHub

The `release.yml` workflow tests, builds and publishes a Release. It runs when:

- a `v*` tag is pushed: `git tag v1.3.1 && git push origin v1.3.1`;
- a push to `main` changes `code/pubspec.yaml` or `release.yml` itself;
- you start it in **Actions → Release → Run workflow**.

| Release file | Use |
|---|---|
| `gitbat-<version>-arm64-v8a.apk` | current phones |
| `gitbat-<version>-armeabi-v7a.apk` | older 32-bit devices |
| `gitbat-<version>-universal.apk` | any device, but larger |
| `gitbat-<version>.aab` | Play Console (only with signing set up) |

To set up signing, convert the key to text:

```bash
base64 -w0 ~/chave-upload-gitbat.jks > chave-base64.txt
# on macOS: base64 -i ~/chave-upload-gitbat.jks -o chave-base64.txt
```

In **Settings → Secrets and variables → Actions**, create the secrets below,
then delete `chave-base64.txt`.

| Secret | Content |
|---|---|
| `KEYSTORE_BASE64` | the whole content of `chave-base64.txt` |
| `KEYSTORE_PASSWORD` | file password |
| `KEY_PASSWORD` | key password |
| `KEY_ALIAS` | `upload` |

Then start the workflow again. The Release will now include the AAB.

Without the secrets, no AAB is generated, and each Release is signed with a
different debug key. The APK won't install over the previous one: it has to be
uninstalled first, which deletes the items imported into the app.

> Anyone who can change workflows in the repository can extract the key. Give
> write access to few people, or build the AAB only on your computer.

### On your computer (alternative)

From inside `code/`:

```bash
flutter build appbundle --release
```

The file ends up in `code/build/app/outputs/bundle/release/app-release.aab`.
Before submitting, test the release version on a phone:

```bash
flutter build apk --release
flutter install --release
```

If it crashes while converting and the debug version doesn't, check the FFmpeg
rules in `code/android/app/proguard-rules.pro`.

### Version number

In `code/pubspec.yaml`, `version: 1.3.0+43` means name `1.3.0` and
`versionCode` 43. The store rejects a `versionCode` that isn't higher than the
previous one.

| Where you build | `versionCode` |
|---|---|
| On your computer | the number after `+`; raise it for every submission |
| On GitHub | the workflow run number, which grows by itself |

If you switch between the two, check the last one used in the Play Console.

## 🟡 Step 6 — Create the account

> **Partly done:** the account has been created. Whether Google finished the
> verification still has to be confirmed.

- [x] Account created
- [ ] Identity verification finished

1. Go to <https://play.google.com/console/signup> and choose a **personal
   account**.
2. Pay the US$ 25.
3. Submit your ID and address for verification.

Google may show the developer's contact details on the app's page. Check first
which details become public.

## 🟡 Step 7 — Fill in the forms

> **Partly done:** the project's material is ready. What depends on you is
> missing.

- [x] Listing texts and form answers
- [x] Icon and feature graphic
- [x] Privacy policy template
- [x] FFmpeg license notice in the app ([`LICENSES.md`](LICENSES.md))
- [ ] 2 to 8 screenshots
- [ ] Privacy policy published
- [ ] Forms answered in the Play Console

Under **Create app**, the Console lists the required tasks.

| Task | What to use |
|---|---|
| Texts, images and screenshots | [`STORE_LISTING.md`](STORE_LISTING.md) |
| Data safety, audience, ads, content rating | [ready answers](STORE_LISTING.md#form-answers) |
| Privacy policy | [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md), published at a public URL (GitHub Pages, for example) |

Don't tick "children" as the target audience: it turns on much stricter rules.

The app asks for no sensitive permissions, because it uses Android's file
picker. A built-in gallery would require justifying access to photos and
videos.

## ⬜ Step 8 — Closed test

> **To do:** depends on steps 5 and 7.

- [ ] 12 or more testers enrolled
- [ ] 14 days of testing in a row

Required for personal accounts created after 13 November 2023: **12 testers
enrolled for 14 days in a row**, really using the app.

1. Under **Testing → Closed testing**, create a track and upload the AAB.
2. Add the testers' Google account emails.
3. Send the opt-in link. Each person accepts and installs **from the Play
   Store**.
4. Ask them to use the app often and report what they find.

Invite 15 people or more, to have some slack if anyone drops out.

## ⬜ Step 9 — Publish

> **To do:** depends on the 14 days of step 8.

- [ ] Production access approved
- [ ] Version uploaded and released

1. After the 14 days, tap **Apply for production access**.
2. Say what you learned in the test and what changed. Generic answers are
   rejected.
3. Once approved, go to **Production → Create new release**, upload the AAB,
   review and start the rollout.

## ⬜ Step 10 — After publishing

> **To do:** starts when the app is in the store.

- **Updates:** always use a higher `versionCode`.
- **Crashes:** watch *Android vitals*. Above 1.09% of users, the app loses
  visibility.
- **`targetSdk`:** since 31 August 2026 the store requires API 36, which the
  project already uses. The requirement rises about once a year.
- **Privacy policy:** the URL must stay online.

## Official links

- [Play Console](https://play.google.com/console)
- [Target API requirement](https://support.google.com/googleplay/android-developer/answer/11926878)
- [Closed test with 12 testers](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469)
- [Listing images](https://support.google.com/googleplay/android-developer/answer/9866151)
- [Signing Flutter apps](https://docs.flutter.dev/deployment/android)
