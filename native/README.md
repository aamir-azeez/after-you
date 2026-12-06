# Android services

This Godot Android v2 plugin connects After You to the official RevenueCat Android SDK and Android Keystore. It contains no account credentials or secret API keys.

## Pinned toolchain

| Component | Version |
| --- | --- |
| Godot Android library and editor | 4.7.2 stable |
| RevenueCat Android | 10.15.1 |
| Play Games Services v2 | 22.1.0 |
| Android Gradle Plugin | 8.9.2 |
| Gradle | 8.11.1 |
| Kotlin | 2.1.20 |
| Java | 17 |
| Android compile/target SDK | 36 |
| Android minimum SDK | 24 |

Gradle's distribution checksum is pinned in `gradle/wrapper/gradle-wrapper.properties`. Its wrapper JAR SHA-256 is `2db75c40782f5e8ba1fc278a5574bab070adccb2d21ca5a6e5ed840888448046`.

## Build and install

Set `JAVA_HOME` to JDK 17 and `ANDROID_HOME` to an SDK containing platform 36 and build tools 36.1.0 or newer. From this directory on Windows:

```powershell
.\gradlew.bat :plugin:packagePlugin :plugin:testDebugUnitTest --no-daemon
```

On macOS/Linux use `sh ./gradlew` with the same arguments. The package task copies the plugin and both AAR variants into `game/addons/after_you_android`. Enable its `plugin.cfg` in the Godot project, install the matching Android build template, and enable **Use Gradle Build** on the Android export preset. Keep the main Activity launch mode `standard` or `singleTop` so external store verification does not cancel a purchase.

Run `scripts/build-android.ps1 -Configuration Debug` for `After You - Debug.apk`. The default `tester_only` configuration has an empty RevenueCat key and uses existing server-issued tester codes for paid access. It does not configure the purchase SDK. Release APK/AAB builds require an explicit private Google Play configuration. The script has optional toolchain paths and a private output directory parameter. It creates signing material outside the repository, encrypts signing passwords with Windows DPAPI, reapplies the required Activity/network settings, and verifies the exported APK's signature. Back up the keystore and its password securely; a DPAPI password file requires its original Windows user profile and is not a portable password backup by itself.

The downloaded Godot 4.7.2 Android template additionally requires NDK 29.0.14206865. Install the template's matching dependencies rather than assuming that the standalone plugin's SDK requirements cover the complete game. See [Google Play bundle](PLAY_BUILD.md) for the explicit production configuration, existing signing key and AAB validation path. Release never generates a signing key automatically.

Do not commit built AARs. The export addon also declares the pinned RevenueCat Maven dependency so Gradle packages the SDK and its dependencies in the APK; a plugin AAR alone does not embed those dependencies.

## GDScript API

Add `PurchaseService` and `DeviceSecretStore` nodes to the scene tree before calling them. Each method returns a random request ID. Connect `completed` and `failed` before starting a request; success is asynchronous. Store price labels come from `get_offerings` results, never a hardcoded currency string.

```gdscript
var purchases := PurchaseService.new()
add_child(purchases)
purchases.completed.connect(_on_purchase_result)
purchases.failed.connect(_on_purchase_error)
purchases.configure_store(public_sdk_key, anonymous_player_id, "google_play")
```

The native singleton is `AfterYouAndroid`. Its purchase methods are `configure(public_key, player_id, mode, request_id)`, `get_offerings(request_id)`, `get_customer_info(request_id)`, `purchase_package(offering_id, package_id, request_id)` and `restore_purchases(request_id)`.

Native signals:

- `request_result(request_id, operation, payload_json)`
- `request_error(request_id, operation, code, safe_message, cancelled)`
- `customer_info_updated(payload_json)`

`get_offerings` returns schema version 1, the explicit mode, the current offering ID, and an array of offerings. Each package includes its identifiers, title, description and store-formatted price.

Customer results return schema version 1, mode, the app-configured player ID, request time and entitlement entries with `active`, `product_id`, `store`, `sandbox`, expiration and RevenueCat's verification result. No receipt, purchase token or RevenueCat original customer identifier is emitted to GDScript. SDK verification is reported without converting `NOT_REQUESTED` into a verified receipt. The client entitlement is for local presentation; premium room hosting still requires the backend entitlement check. [Play configuration](PLAY_BUILD.md) documents the separate product/entitlement and authenticated reviewer admission.

The wrapper never grants an entitlement on cancellation, network error or native-plugin absence. A failed network refresh leaves the last SDK result visible; the UI must not mistake it for a newly verified purchase. Restoring purchases is an explicit player action and requires the correct player identity. Use the game's recovery flow to restore the same player identity.

## Store configuration

| Build | Mode | Public key | Entitlement | Product |
| --- | --- | --- | --- | --- |
| Debug APK | `test_store` | `test_` | `full_journey` | `full_journey_lifetime` |
| Debug APK / Release APK / Release AAB | `google_play` | `goog_` | `full_journey_play` | `after_you_full_journey` |

RevenueCat Test Store · Test checkout; no real money is charged.

Solo play is unlocked through test purchases. To host premium islands for a friend, redeem your tester access code in Settings.

Secret `sk_` keys and mismatched keys are rejected. A process cannot switch store or identity after configuration; save a recovered identity securely and restart the app before reconfiguring it.

Use the Google Play product and entitlement in [PLAY_BUILD.md](PLAY_BUILD.md). Fetch offerings and purchase a package returned by the SDK.

## Device credentials

`DeviceSecretStore` exposes `put_secret(name, value)`, `get_secret(name)` and `remove_secret(name)`. Native methods add `secure_` to the operation and receive the request ID last. Storage has separate `secure_result(request_id, operation, payload_json)` and `secure_error(request_id, operation, safe_code)` signals; do not send their payloads to telemetry or logs.

`copy_recovery(player_id, recovery_code)` uses the same request signals with operation `copy_recovery`. It accepts only the server's 22-character identity and 43-character recovery code, both base64url, and copies a three-line recovery note on the Activity UI thread. The device token is never included. Android's sensitive-content flag is set before the clipboard write to suppress the system preview where supported. This flag does not encrypt the clipboard or prevent pasting into another app. The success payload is only `{"copied":true}`; invalid values and failed writes report bounded errors without echoing secrets. Invalid input preserves existing clipboard content.

The native plugin and GDScript wrapper must ship together. Godot's Android JNI singleton dispatches Java methods through `callv`; `Object.has_method` does not inspect that Java method map and must not gate native calls. Unanswered secure operations expire after nine seconds with `native_request_timeout`, before the application's ten-second wait. Expired requests discard late callbacks; a timeout does not prove that a storage write or clipboard copy never happened.

Names permit lowercase letters, digits, `_`, `-` and `.`, starting with a letter, up to 64 characters. Values are bounded to 16 KiB. AES-256-GCM encrypts each value with a fresh nonce and authenticates the credential name. The key is non-exportable in Android Keystore; ciphertext uses atomic writes in `noBackupFilesDir`, outside Android cloud backup. Uninstalling or losing the device key requires the player's recovery code. Errors never fall back to plaintext. Desktop tests intentionally report Keystore unavailable.

## Verification

### Optional photo bridge

The separately callable photo bridge contains no room, turn, account, purchase or network controller. A saved turn remains saved whether a photo is kept, skipped, cancelled or unavailable. No camera activity starts during plugin initialization. The game must offer this only as an optional action after saving a contribution; do not place it in the turn transaction or wait for it before completing gameplay.

Call the native singleton through Godot's `callv`, after connecting:

- `photo_result(request_id, operation, payload_json)`
- `photo_error(request_id, operation, safe_code)`

Methods are `photo_capture(request_id)`, `photo_cancel(capture_request_id, request_id)`, `photo_read(photo_id, request_id)`, `photo_discard(photo_id, request_id)`, `photo_recovered(request_id)`, `photo_forget_recovered(photo_id, request_id)` and the explicit account-deletion operation `photo_clear(request_id)`. IDs for native requests must be unique, 1–128 characters, as with the other plugin methods. Capture has its own user-paced lifetime; the credential wrapper's nine-second timeout is not appropriate. Cancel completes an active capture with `status:skipped`, and separately returns whether a matching flow was cancelled.

After confirmed server account deletion, `OptionalPhotoCapture.clear_photos()` invalidates local selections/reads, cancels any active capture, and requests removal of all files from the fixed raw-cache, legacy-kept-cache and durable-original directories, including orphan selections absent from a journal. It accepts only `photo_result(request_id, "clear", {"cleared":true})`. Native work drains the photo worker queue, blocks new photo operations during cleanup, and checks that all photo roots are empty before acknowledging. Failed file removal or URI revocation returns `photo_cleanup_unavailable` and preserves retry capability; a 15-second wrapper timeout does not claim that cleanup succeeded or did not happen. The caller must retain its deletion-cleanup obligation until a fresh request receives the exact acknowledgement. Credentials, simulation saves and the camera-result counter are outside these roots. Symlinks cannot redirect deletion outside them. Ordinary sign-out, scene invalidation, capture cancellation and startup do **not** invoke this full-cache operation.

Clear stops after 1,024 visited entries per root or 16 directory levels and reports incomplete cleanup for retry. Android 26+ uses streaming enumeration; Android 24–25 retains the platform's bulk `File.listFiles` enumeration, so its deletion count is bounded but the enumeration allocation is not. Durable originals have no automatic age or count eviction; incomplete account cleanup remains retryable.

The game's own photo card asks first, so capture opens the system camera straight away. There is no native dialog. A cancel in the camera with no photo written returns `status:skipped`. Any other result with no photo is an error, and a photo the camera wrote is kept whatever result code the camera returns. There is one capture flow at a time. The system camera determines available lenses; the player can select the selfie lens. There is no portable forced-front-camera guarantee. Android delegates the capture without this app requesting broad storage/gallery access or a CAMERA runtime permission. The camera application may have its own storage/cloud behavior; this bridge controls only After You's temporary output file.

A photo the camera wrote becomes an accepted local cache image. Result `operation:capture` has `status:kept`, an opaque `photo_id`, `mime:image/jpeg`, dimensions, byte count, SHA-256, `metadata_removed:true` and `uploaded:false`. Skipping returns only `status:skipped, uploaded:false`. Photos and paths are never returned in this initial result. The explicit read method returns this metadata plus bounded `jpeg_base64`; **never log that payload or send it to analytics or an AI service**. The game shows the preview and uploads only after an explicit Send with turn. The native plugin does not upload photos.

The raw file is in an app-private cache subdirectory shared only through a non-exported FileProvider and a temporary URI grant to the camera. The grant is revoked on return/cancellation; raw output is deleted after decoding. On host creation, a capture recorded as pending is recovered first (see below). Then, and again before a new flow, only known UUID-named orphan captures in that exact directory are revoked and removed. This cleanup opens no camera. Decode bounds limit raw files to 32 MiB and supported image dimensions, with downsampling before pixel allocation.

New captures apply EXIF orientation, take a centered square crop, and encode fresh opaque sRGB pixels at no more than **160 × 160 px**, without upscaling small inputs. The encoder aims for **10 KiB or less** and enforces a **24 KiB maximum**; these are limits, not a claim about measured typical file sizes. The game's photo card displays the exact cropped JPEG before Send with turn. A strict JPEG framing check excludes EXIF/XMP/IPTC/comment segments and trailing bytes. Historical rectangular photos up to 960 px per edge and 160 KiB remain readable; the smaller capture policy does not change library or service read limits.

Kept originals use `noBackupFilesDir/after-you-photo-kept`, outside cache eviction and Android cloud backup. JPEG filenames are SHA-256 hashes; existing opaque capture IDs remain atomic metadata aliases. Writes synchronize and verify the exact bytes. Startup migrates every still-present legacy cache original, including older files, before removing its verified old copy. Already-erased cache files cannot be recovered. There is no age or photo-count expiry. Ordinary `photo_discard` retires the caller's selection while retaining original pixels; only explicit `photo_clear` erases the native photo library. The Godot `TurnPhotoLibrary` stores per-owner, per-turn durable copies and provenance for offline replay and explicit temporary transfers. Uploading a local-only original to a private account transfer is distinct from sharing it with a partner; the native plugin performs neither operation.

Android may destroy the Activity, or the whole process, while the camera is in front. Destruction never closes the camera and keeps the raw output and its grant. Before the camera opens, a small non-backup record (`after-you-photo-pending-capture`) holds the request ID, camera code and raw file name. It names no room, turn or account. When the Activity starts again, or the late camera result arrives, a non-empty raw file under 30 minutes old is sanitized and kept, then marked as recovered (`after-you-photo-recovered`) before the raw file is removed. An empty file waits for the late result; anything else is cleaned. `photo_recovered` reads the mark without removing it, and the game calls `photo_forget_recovered` only after a turn journal holds that photo. Every live capture is marked the same way until the game adopts it, so a crash between keeping and adopting never drops the photo. `photo_clear` removes both records. Camera result codes are reserved atomically in a four-byte, non-backup counter before launching the camera. New controller instances never reuse an earlier code, so an old result cannot complete a fresh request. The reserved range supports 16,128 camera launches, including retakes; corruption or exhaustion returns a bounded camera error instead of resetting or wrapping the counter. Do not clear this counter to work around an active result.

Capture and upload require the service's photo-sharing capability. The standalone camera harness and lifecycle fault controls exist only in the Android test APK; they are not game screens.

References: [Android camera intents](https://developer.android.com/media/camera/camera-intents), [temporary URI grants with FileProvider](https://developer.android.com/reference/androidx/core/content/FileProvider), [activity result lifecycle](https://developer.android.com/training/basics/intents/result), [EXIF orientation](https://developer.android.com/reference/android/media/ExifInterface).

```powershell
.\gradlew.bat :plugin:testDebugUnitTest
.\gradlew.bat :plugin:connectedDebugAndroidTest
```

The first command checks store-mode/key validation, storage bounds and recovery-note formatting/validation. The second needs an authorized Android device/emulator and checks Keystore round trips, ciphertext at rest, deletion, credential-name tampering and sensitive clipboard metadata. Clipboard tests use only synthetic data with an injected writer; they never read or change the real device clipboard. Run Godot wrapper checks from the repository root with `godot --headless --path game --script ../native/tests/test_wrappers.gd`.

Real purchase verification is separate: use Google Play license testing, inspect offerings, complete a purchase, verify `full_journey_play`, cancel a purchase, refresh after entitlement removal, restore, and verify the RevenueCat dashboard events. A build, unit test or mocked UI does not establish these outcomes.

References: [Godot v2 plugins](https://docs.godotengine.org/en/stable/tutorials/platform/android/android_plugin.html), [RevenueCat Android](https://www.revenuecat.com/docs/getting-started/installation/android), [Android sensitive clipboard content](https://developer.android.com/develop/ui/views/touch-and-input/copy-paste#sensitive-content).


## Turn notifications

The notification source bridge uses Firebase Messaging 25.1.3 with explicit opt-in and Android notification permission. It is unavailable in an APK without complete Firebase Android public resources. It accepts generic typed friend-turn hints, with no names, photos or credentials in notification text. The service can receive background data messages without Godot running; foreground delivery signals an authoritative refresh. Native handling never joins a room or advances gameplay.

See [NOTIFICATIONS.md](NOTIFICATIONS.md) for the eight request APIs, server acknowledgement/binding generation, deferred tap routing and test boundaries. JVM and isolated Android tests cover local policy, request lifecycle and durable notification state; end-to-end Firebase delivery requires a configured device test. Use the explicit private `-FirebaseConfigPath` build option described there; configuration is absent by default. Normal process absence differs from Android force-stop, which requires reopening the app before delivery resumes. Existing camera data, account vaults and simulation stores are unchanged.


## Play Games

The plugin wraps Google's `play-services-games-v2` for sign-in, a one-time server auth code and one Saved Games slot. The Play Games project id is public and comes from the build: `scripts/build-android.ps1 -PlayGamesAppId <digits>`, which Gradle receives as `-PafterYouPlayGamesAppId`. Without it the generated `game_services_project_id` is empty and every games call reports `unavailable`. The SDK starts on the game's first games call, a few seconds after launch. The app manifest removes `PlayGamesInitProvider`, so nothing runs at process start, and the build checks the exported APK for this.

Methods take the request id last and answer once through `games_result(request_id, operation, payload_json)` or `games_error(request_id, operation, code)`: `games_available()` (synchronous), `games_status`, `games_sign_in`, `games_player_name`, `games_credential(web_client_id)`, `games_snapshot_open(name)`, `games_snapshot_resolve(handle, data_base64)`, `games_snapshot_commit(handle, data_base64, description)` and `games_snapshot_discard(handle)`, and `games_snapshot_delete(name)` for account deletion (every saved game with that name leaves the account, also when none exists). Codes are `unavailable`, `signed_out`, `cancelled`, `offline`, `timeout`, `busy`, `not_configured` and `failed`; Google's own text never reaches the game. The Play Games player id stays native, and the game receives only a SHA-256 player key. The gamer name (the Play Games display name, or the Game Center alias on iOS) is read only when the player picks the option to use it as their display name. `games_player_name` then answers `{"name": "..."}` without starting sign-in or showing UI, and nothing else from the profile is passed to the game. The server auth code goes straight to the After You server, which exchanges it with Google. Snapshots open with manual conflict resolution, and the game merges the copies itself (`game/services/platform_games/`). `PlayGamesPolicyTest` covers the configuration, codes, key, handle and name-length rules. Sign-in, the auth code exchange and Saved Games need a device signed in to a tester account on a build linked in Play Console.
