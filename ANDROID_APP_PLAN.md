# Jamiatus Salehat — Native Android App

## Product decisions
- Release target: installable APK (not Play Store release in this phase).
- UI: native Android using Kotlin and Jetpack Compose; no WebView wrapper.
- Backend: existing Supabase project remains the source of truth.
- Existing website remains untouched.
- Community media upload cap remains 100 MiB.

## Architecture
- Android UI: Jetpack Compose + Navigation Compose.
- Backend: stable supabase-kt 3.9.0 modules for Auth, PostgREST, Storage and Realtime.
- Ktor Android engine; use the existing Supabase publishable key only.
- Security: enforce the existing database RLS and storage policies; never embed a service-role/secret key.
- Session persistence: Supabase Auth SDK; do not store passwords manually.
- Media: Android photo picker and native video/image handling; enforce 100 MiB before upload and rely on Storage limits server-side.

## Existing backend contract verified
- Profiles: id, full_name, username, bio, avatar_url, approval_status.
- Posts and stories: user_id, body, media_url, media_type; stories also have expires_at.
- Messages: sender_id, receiver_id, body, created_at.
- Existing interactions include post likes/comments, story likes/replies, follows, message reads/deliveries/reactions, blocks, reports and admin moderation.
- Storage bucket: community-media. The current web client checks 100 MiB before upload; keep the same cap in the app.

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
This branch contains the native Compose foundation, project theme, Supabase SDK client, and APK CI workflow. The visible screens are still scaffolding; end-user features are not yet connected. Do not call this production-ready until integration and device testing pass.

## Build
GitHub Actions builds a debug APK on pushes to this branch. A release APK requires a signing key supplied securely through GitHub Actions secrets; never commit signing material.
