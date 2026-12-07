// PLACEHOLDER. Run `flutterfire configure` in the project root and let it
// overwrite this file with the real values for your Firebase project.
//
// Until then the app starts normally but cloud features (profile, groups,
// chat, location sharing) show a "Firebase is not set up" message.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static const _placeholder = 'REPLACE_ME';

  static bool get isConfigured => android.apiKey != _placeholder;

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: "AIzaSyCK08cFlnFpgPwTcQ_JHGpKq4BPfzom-kI",
    appId: "1:752983805555:android:33be1d1033a68c255ce406",
    messagingSenderId: "752983805555",
    projectId: "outly-b6542",
  );

  static FirebaseOptions get currentPlatform => android;
}
