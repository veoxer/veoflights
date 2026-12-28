# VeoFlights for Android and iOS

A Flutter app that uses the VeoFlights server: month and exact-date search, price alerts, notifications, accounts, and the server settings for administrators. It is available in English, French, and Arabic.

The app identifier is `com.veoxer.veoflights` on both platforms. To use another one, change it everywhere before you create anything in Firebase or App Store Connect.

## Run It

Use Flutter 3.50.4, the version pinned in both GitHub workflows. Run `flutter upgrade` if `flutter --version` shows an older one.

```bash
flutter pub get
flutter run --dart-define-from-file=config.json
```

Copy `config.example.json` to `config.json` first. It is ignored by git. `API_BASE_URL` is the address of your server. Without the Firebase values the app works, but without notifications.

Checks:

```bash
flutter analyze
flutter test
```

## Firebase

1. In your Firebase project, add an Android app and an iOS app, both with the identifier `com.veoxer.veoflights`.
2. Download `google-services.json` and `GoogleService-Info.plist`. Do not add them to the project. Copy these values into `config.json`:

| `config.json` | `google-services.json` | `GoogleService-Info.plist` |
| --- | --- | --- |
| `FIREBASE_PROJECT_ID` | `project_info.project_id` | `PROJECT_ID` |
| `FIREBASE_SENDER_ID` | `project_info.project_number` | `GCM_SENDER_ID` |
| `FIREBASE_ANDROID_APP_ID` | `client.client_info.mobilesdk_app_id` | |
| `FIREBASE_ANDROID_API_KEY` | `client.api_key.current_key` | |
| `FIREBASE_IOS_APP_ID` | | `GOOGLE_APP_ID` |
| `FIREBASE_IOS_API_KEY` | | `API_KEY` |

3. For iOS, open **Certificates, Identifiers & Profiles > Keys** on the Apple Developer site and create a key with **Apple Push Notifications service (APNs)**. Upload it in **Firebase > Project settings > Cloud Messaging**.
4. Give the server its service account key. See **Mobile Notifications** in `FlightScanner/README.md`.

## iOS with TestFlight

The **iOS TestFlight** workflow in GitHub Actions builds the app on a Mac and uploads it, so you do not need one.

Once, on Apple's sites:

1. Register the App ID `com.veoxer.veoflights` with **Push Notifications** turned on.
2. Register at least one iPhone under **Devices**. Apple refuses automatic signing for a team that has none.
3. In App Store Connect, create the app with that identifier.
4. In App Store Connect, open **Users and Access > Integrations > App Store Connect API** and create a team key with the **Admin** role. Cloud signing needs that role. Download the `.p8` file.

Then add these in GitHub, under **Settings > Secrets and variables > Actions**:

| Secret | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Your 10-character team ID |
| `APP_STORE_KEY_ID` | The key ID |
| `APP_STORE_ISSUER_ID` | The issuer ID shown above the keys |
| `APP_STORE_KEY_P8` | The whole content of the `.p8` file |
| `MOBILE_CONFIG_JSON` | The whole content of your `config.json` |

The workflow uses Xcode 27, which Apple requires for uploads from April 2027. Apps built with it must use the scene lifecycle, so keep `UIApplicationSceneManifest` in `ios/Runner/Info.plist` and `ios/Runner/SceneDelegate.swift`: without them the app closes at launch. Plugins come through Swift Package Manager, so there is no Podfile.

The workflow also runs by itself on the 3rd of each month, because TestFlight builds expire after 90 days. To build at another time, run it from the **Actions** tab. When Apple has processed the build, add yourself as an internal tester in TestFlight.

## Android

The **Android** workflow checks the code and builds an APK that you can download from the run and install. It uses the `MOBILE_CONFIG_JSON` secret when it is set.

Without an upload key, each build is signed with a temporary debug key. A new APK then does not install over an older one: uninstall the app first. To get updates that install normally, or to publish on Google Play, create a key once and keep it safe:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

For local builds, put the file in `android/` and copy `android/key.properties.example` to `android/key.properties`. For GitHub, add the secrets `ANDROID_KEYSTORE_BASE64` (the file encoded in base64) and `ANDROID_KEYSTORE_PASSWORD`.
