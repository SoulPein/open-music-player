# Open Music Player

Open-source Android music player for locally stored audio. It does not stream, download, censor, or bundle music.

## Features

- Scan audio files stored on the device
- Search by title or artist
- Background playback and media notifications
- Shuffle and repeat modes
- Track artwork
- Material 3 interface

## Build

Requires Flutter 3.24 or newer and Android SDK 35.

```bash
flutter pub get
flutter create --platforms=android .
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Privacy

The app reads only the tracks the user grants access to. It makes no network requests and collects no analytics.
