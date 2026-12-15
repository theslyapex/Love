# Love

A private, Android-only messaging app for two authorized people.

## Stack
- Flutter / Dart
- Supabase Auth, Postgres, Realtime and private Storage
- Client-side end-to-end encryption (implementation pending)
- Android Keystore-backed local key protection (implementation pending)

## Supabase project
Project ref: `jzupczhktrsyafwvqkfq`

The application must use only the Supabase publishable/anon key. Never put the service-role key in the mobile app or repository.

## Run
Provide the project URL and publishable key at build time:

```bash
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://jzupczhktrsyafwvqkfq.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Do not commit credentials, recovery codes, encryption keys, or production secrets.

## Security status
The Supabase database foundation and the initial `pair-recovery` Edge Function were prepared separately. The Edge Function currently supports authorization/status only; it does not yet perform recovery. This Flutter repository is being initialized and must not be treated as release-ready.

Recovery design decisions:
- Argon2id for recovery-secret key derivation, after selecting and validating a maintained Dart/native implementation.
- XChaCha20-Poly1305 for authenticated encryption of the recovery key bundle.
- Android Keystore for local device-bound protection.
- Recovery codes are never stored or transmitted in plaintext.
- Two distinct 11-digit recovery codes, one per account. Because numeric codes have limited entropy, online throttling and careful KDF parameters are mandatory; the final design must also assess offline-guessing risk before release.

## Platform scope
Android only. Device identifiers and device names must not be exposed in the user interface.
