# Setup Guide — WaterFlow Business

## 1. Prerequisites
- Flutter SDK >= 3.22 (Dart >= 3.4)
- Android Studio / JDK 17
- Firebase CLI (`npm install -g firebase-tools`) & FlutterFire CLI (`dart pub global activate flutterfire_cli`)

## 2. Firebase Project Setup
1. Create a new Firebase project in the Firebase Console.
2. Enable **Authentication → Phone** (add test phone numbers for development).
3. Create a **Realtime Database** (recommended region: `asia-southeast1`).
4. Enable **Cloud Messaging (FCM)** and **Storage**.
5. Download `google-services.json` from Project Settings and place it at:
   `android/app/google-services.json`
6. Uncomment `id("com.google.gms.google-services")` in `android/app/build.gradle.kts`.
7. Generate `lib/firebase_options.dart`:
   ```bash
   flutterfire configure
   ```
   (Or copy `lib/firebase_options.dart.example` to `lib/firebase_options.dart` and fill in your values.)
8. Deploy Realtime Database security rules:
   ```bash
   cd firebase
   firebase deploy --only database
   ```

## 3. Google Maps API Key
Replace `YOUR_GOOGLE_MAPS_API_KEY` in `android/app/src/main/AndroidManifest.xml` with your restricted Maps SDK for Android key.

## 4. Hindi / Devanagari PDF Font (Optional)
Drop `NotoSansDevanagari-Regular.ttf` into `assets/fonts/` to render Devanagari customer names/addresses inside PDF bills. Without it, PDF generation cleanly uses the built-in Helvetica font.

## 5. Custom Order Alarm Sound (Optional)
Add your own alarm audio file at `android/app/src/main/res/raw/order_alarm.wav` and update the channel sound in `NotificationService` if desired.

## 6. Switching Between Demo Mode & Firebase Mode
On the Login screen (and in Settings), toggle **Local Demo Mode**:
- **ON (default)**: Uses `DemoWaterRepository` with realistic pre-seeded Indian water business data (zero Firebase setup required).
- **OFF**: Connects to `FirebaseWaterRepository` using your configured Firebase RTDB project.

## 7. Build & Test Commands
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build appbundle --release
```
