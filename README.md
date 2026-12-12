# Beat The Scroll

A focus-first study app: run verified focus sessions, earn points, badges and streaks, and find libraries, study centres and cafés near you.

## Features
- Firebase Auth (register, login, logout, password reset)
- Focus timer (25/45/60/custom), pause/resume, daily goal, saved to Firestore
- Rewards: points, 8 badges, streaks, levels, daily challenge, leaderboard
- Nearby places (OpenStreetMap Overpass by default, Geoapify optional) with Haversine distance, search, category and radius filters, list and map views
- Favourites and reviews stored in Firestore (persist across sign-ins)
- Handles denied/disabled location, offline, API failures, empty results, malformed reviews

## Anti-cheat
- Monotonic stopwatch (device clock changes have no effect)
- Leaving the app pauses the timer and counts a distraction
- Server timestamps and Firestore rules: a session can only complete once, only after its planned duration, and only on the device holding the session lock
- Interrupted sessions restore after an app restart

## Architecture
`lib/core` (theme, config, utils) · `lib/data` (models, repositories, services) · `lib/domain` (reward rules) · `lib/state` (ChangeNotifiers) · `lib/ui` (screens, widgets)

## Run
```
flutter pub get
flutter run
```
Optional Geoapify key: copy `env.example.json` to `env.json`, then `flutter run --dart-define-from-file=env.json`.

Firebase: enable Email/Password sign-in, then `firebase deploy --only firestore`.
