# Campus Connect

Notices, exam papers (regular + back, date-wise), rent rooms, and
restaurants for Purwanchal Campus — Student and Business accounts,
Google/Facebook/Phone/Email sign-in, admin-verified listings.

## What's built

- Full auth: Google, Facebook, Phone (OTP), Email/Password — all
  writing a shared `users/{uid}` Firestore doc with a role
  (student / business / admin).
- Notices — paginated feed, admin-only posting with optional PDF.
- Exam Papers — Regular / Back tabs, each showing date-wise folders,
  tap into a date to see that day's papers, tap a paper to open its
  PDF. Anyone can upload; papers start unverified.
- Rooms — paginated list with an "Available only" filter, business
  users can list their own room (price, amenities checklist, photos),
  toggle Available/Occupied, detail screen with star ratings + reviews.
- Restaurants — same pattern as Rooms, minus the availability toggle.
- Admin verification queue — approve pending rooms, restaurants, and
  exam papers from one screen.
- Profile — role badge, feedback form, sign out.

## What's NOT built yet (natural next steps)

- Push notifications (new notice posted, listing approved, etc.)
- In-app chat between student and landlord/restaurant
- Search/filter by price range, location, subject
- Editing an existing room/restaurant listing (currently create-only)
- Image compression before upload (currently relies on `imageQuality: 80`
  from image_picker, which is a good start but large photos will
  still be slow on poor campus wifi — worth revisiting once you have
  real usage data)

---

## 1. Install Flutter

If you don't already have it: https://docs.flutter.dev/get-started/install

Verify:
```
flutter doctor
```

## 2. Get dependencies

From this project's root:
```
flutter pub get
```

## 3. Create your Firebase project

1. Go to https://console.firebase.google.com and Add project.
2. Once created, note the project — you'll select it in step 5.

## 4. Enable sign-in methods

In the Firebase console: Authentication -> Sign-in method, enable:
- Google (just toggle on)
- Email/Password (just toggle on)
- Phone (toggle on — note Firebase's free tier has a daily SMS
  quota; fine for development/testing)
- Facebook — this one needs extra setup:
  1. Create an app at https://developers.facebook.com
  2. Add the Facebook Login product
  3. Firebase's Facebook toggle will show you an OAuth redirect URI
     — paste that into your Facebook app's Login settings
  4. Copy your Facebook App ID + App Secret into Firebase's Facebook
     toggle
  5. Add your Facebook App ID to android/app/src/main/res/values/strings.xml
     and ios/Runner/Info.plist (the flutter_facebook_auth package's
     own README has the exact snippet — https://pub.dev/packages/flutter_facebook_auth)

## 5. Connect the Flutter app to your Firebase project

```
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
flutterfire configure
```

Pick your project, select Android + iOS. This overwrites
lib/firebase_options.dart with your real config — that file is a
placeholder right now and the app won't run until this step is done.

For Google Sign-In on Android specifically, you also need to add
your app's SHA-1 fingerprint in the Firebase console (Project
Settings -> Your apps -> Android app -> Add fingerprint). Get it with:
```
cd android && ./gradlew signingReport
```
(look for the debug variant's SHA1 while developing)

## 6. Deploy the security rules

Without this step, Firestore/Storage are either wide open or fully
locked depending on what mode you picked when creating the project —
neither is right for a real app.

```
firebase init firestore storage
# point it at the existing firestore.rules / storage.rules in this repo
firebase deploy --only firestore:rules,storage:rules
```

## 7. Create your first Admin account

There's deliberately no "become admin" button in the app — that
would be a huge security hole. Bootstrap it manually, once:

1. Run the app, sign up as a normal Student or Business account.
2. In the Firebase console: Firestore Database -> users -> (your uid).
3. Edit the role field from "student" to "admin".
4. Restart the app (or pull-to-refresh your profile) — you'll now
   see the Verification Queue link and the "Post Notice" button.

Every admin after that, you can promote the same way from the
console — or once you trust the flow, build a small "manage admins"
screen for it (the Firestore rules already prevent a user from
self-promoting their own role, so this has to go through the console
or a trusted backend either way).

## 8. Run it

```
flutter run
```

---

## Project structure

```
lib/
  models/       - plain Dart data classes (Firestore <-> app)
  services/     - AuthService, FirestoreService, StorageService, UserProvider
  screens/      - one folder per feature (auth, notices, exam_papers,
                   rooms, restaurants, profile, admin)
  widgets/      - shared UI (PaginatedListView, RatingStars, ListSkeleton)
  theme/        - AppTheme - change colors/fonts here, once, for the
                   whole app
firestore.rules - deploy these
storage.rules   - deploy these
```

## Why it should stay smooth

- Every list (Notices, Rooms, Restaurants) is paginated — 15 items
  at a time, more loads in as you scroll near the bottom. Nothing
  ever builds hundreds of widgets in one frame.
- Images go through cached_network_image — downloaded once, cached
  on disk, no re-fetching as you scroll back up a list.
- The bottom nav uses IndexedStack, so switching tabs doesn't
  rebuild or re-fetch a tab you already loaded — it's just hidden,
  not destroyed.
- First-load shows a shimmer skeleton in the exact shape of the real
  content, instead of a blank screen or spinner that pops into a
  different layout once data arrives.

---

## License

Released under the [MIT License](LICENSE).
