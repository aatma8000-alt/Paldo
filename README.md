# PALDO Android MVP

PALDO is a starter Flutter + Firebase social app. It includes:
- Email/password registration and login
- Google sign-in
- Phone OTP sign-in
- Public text/image posts, feed, likes and comments
- 24-hour story records (image/text)
- Daily challenge screen (challenge content read from Firestore config)
- Basic profile and navigation

## Important scope note
This is an MVP starter, not a production-complete social network. Chat, video/reels playback, anonymous confessions, battle voting, follow graph, push notifications, moderation dashboard, reporting/blocking, account deletion workflow and robust privacy controls are not implemented yet. Add these before a public launch. Do not publish with permissive rules or without moderation and legal/privacy review.

## Requirements
- Flutter stable SDK and Android Studio / Android SDK
- A Firebase project
- Android app registered in Firebase
- Google sign-in SHA-1/SHA-256 fingerprints configured in Firebase
- Phone sign-in enabled in Firebase Authentication

## Setup
1. Install Flutter and Android Studio; run `flutter doctor`.
2. From this folder run:
   ```bash
   flutter create . --platforms=android
   flutter pub get
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
3. `flutterfire configure` creates `lib/firebase_options.dart`. To use generated options explicitly, change `main()` in `lib/main.dart` to:
   ```dart
   await Firebase.initializeApp(
     options: DefaultFirebaseOptions.currentPlatform,
   );
   ```
   and uncomment `import 'firebase_options.dart';`.
   Alternatively, ensure native Firebase config files are installed and use `Firebase.initializeApp()` as currently written.
4. In Firebase Console -> Authentication -> Sign-in method, enable Email/Password, Google and Phone.
5. For Google sign-in, add your Android SHA-1 and SHA-256 in Firebase project settings, download updated `google-services.json`, and follow FlutterFire setup.
6. Create Firestore database and Storage bucket. Publish `firestore.rules` and `storage.rules` after reviewing them.
7. Run:
   ```bash
   flutter run
   ```
8. For a release APK:
   ```bash
   flutter build apk --release
   ```
   APK path: `build/app/outputs/flutter-apk/app-release.apk`

## Firestore data
- `users/{uid}`: profile
- `posts/{postId}`: uid, name, text, mediaUrl, likes, likeCount, commentCount, createdAt
- `posts/{postId}/comments/{commentId}`
- `stories/{storyId}`: uid, name, text, mediaUrl, createdAt, expiresAt
- `config/dailyChallenge`: title, description (create this document manually)

## Known next steps
1. Add video upload/playback with strict file-size/duration limits.
2. Add chat using `chats/{chatId}/messages/{messageId}` with participant-only rules.
3. Add report/block, admin moderation queue and content filters.
4. Add account deletion, privacy policy, terms, consent and data safety disclosures.
5. Add server-side story expiry cleanup (Cloud Functions or scheduled backend).
6. Add tests, crash reporting, rate limiting and abuse prevention.
