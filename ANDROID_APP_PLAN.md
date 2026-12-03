# Jamiatus Salehat — Native Android App

## Product decisions
- Release target: installable APK (not Play Store release in this phase).
- UI: native Android using Kotlin and Jetpack Compose; no WebView wrapper.
- Backend: existing Supabase project remains the source of truth.
- Existing website remains untouched.
- Community media upload cap remains 100 MiB.

## Architecture
- Android UI: Jetpack Compose + Navigation Compose.
- Backend: Supabase Auth, PostgREST, Storage and Realtime using the existing project's publishable key only.
- Security: enforce the existing database RLS and storage policies; never embed a service-role/secret key.
- Session persistence: Android secure storage; do not store passwords.
- Media: Android photo picker and native video/image handling; enforce 100 MiB before upload and rely on Storage limits server-side.

## Feature implementation order
1. Auth and approval/pending states.
2. Native home feed, profiles, follows and post interactions.
3. Stories and media upload.
4. Private messaging and realtime updates.
5. Reels/video playback.
6. Notifications, privacy/security, blocks/reports.
7. Admin dashboard and moderation actions.
8. Regression testing, signed APK build and installation test.

## Current status
This branch contains only the native application foundation and APK CI workflow. Screens are scaffolding, not connected to Supabase yet. Feature completion must be verified before calling the APK production-ready.

## Build
GitHub Actions builds a debug APK on pushes to this branch. A release APK requires a signing key supplied securely through GitHub Actions secrets; do not commit signing material.
