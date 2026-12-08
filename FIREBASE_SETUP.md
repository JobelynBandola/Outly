# Outly: Firebase setup

Do these once. The app builds and runs without them, but the Profile tab will
say "Firebase is not set up yet" until step 3 is done.

## 1. Add packages
From the project root (the folder with pubspec.yaml):

    flutter pub add firebase_core firebase_auth cloud_firestore geolocator

## 2. Create the Firebase project
1. console.firebase.google.com -> Add project.
2. Build -> Authentication -> Get started -> enable **Email/Password**.
3. Build -> Firestore Database -> Create database (production mode).

## 3. Connect the app
    dart pub global activate flutterfire_cli
    flutterfire configure

Choose your project and the Android platform. This overwrites
`lib/firebase_options.dart` and creates `android/app/google-services.json`.
The Gradle plugin for google-services is already added to
`android/settings.gradle.kts` and `android/app/build.gradle.kts`.

## 4. Publish the security rules
    firebase deploy --only firestore:rules

(or paste `firestore.rules` into Firestore -> Rules in the console).
Without these rules nobody can read or write anything.

## 5. Run
    flutter run

Location permissions are already in AndroidManifest.xml.

## How it works
- Galas stay on the phone as before. "Group chat & location" on a gala's page
  copies it to Firestore (`galas/{id}`) so people you invite can see it.
- Roles: Owner, Can edit (plan + chat + location), Chat & location, View only.
- Invites are by email. The person signs up with that email, verifies it, and
  accepts on their Profile tab. Rules require a verified email so nobody can
  claim an invite for an address they do not own.
- Chat: `galas/{id}/messages`. Location: `galas/{id}/locations/{uid}`.
- Location sharing is off by default, per gala, and only runs while the group
  page is open. Closing the page deletes your shared position.
- Edits by an editor on a gala you own are copied into your local copy.

## Known limits
- Live location is foreground only (no background tracking).
- Profile pictures are a letter on a colour; photos would need Firebase Storage.
- The plan image is not synced; each device draws its own.
- Deleting a gala you own on this phone also deletes its group.
