# AI Video Creator Pro — Android Starter

This is a Flutter source starter, not a ready-to-install APK.

## What this first build does
- Lets the user select a video from Android storage.
- Plays the selected video.
- Reads basic metadata: duration, frame size, and file size.
- Shows a basic analysis report and a clear status.

## What it does NOT do yet
- No AI scene understanding or language detection.
- No AI script or voice generation.
- No new video generation or export.
- It does not bypass copyright or YouTube monetization systems.

## Build requirements
A computer with Flutter SDK and Android SDK is required to build an APK:
1. Install Flutter and Android Studio.
2. Run `flutter create ai_video_creator_pro`.
3. Replace `pubspec.yaml` and `lib/main.dart` with these files.
4. Run `flutter pub get`.
5. Run `flutter build apk --release`.
6. APK output: `build/app/outputs/flutter-apk/app-release.apk`

The user can then install the APK on an Android phone.
