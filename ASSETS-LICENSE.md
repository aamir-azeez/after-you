# After You assets

Copyright (c) 2026 Aamir Abdul Azeez (https://aamirazeez.com). All rights reserved.

The first-party creative assets of After You are not covered by the AGPL-3.0 code license in LICENSE. No use of them is permitted without written permission from the copyright holder. That includes copying, changing, sharing or publishing them, and using them in another project, commercial or not. To ask for permission, write to hackathon-shipaton@aamirazeez.com.

Versions published before this change keep the MIT license they were published with, as COPYRIGHT explains.

## What this covers

- The After You name and logo, the app icon and the splash art: game/assets/icon.svg, game/assets/splash_icon.svg, game/assets/boot_splash.png and the logo, icon, banner and thumbnail files in docs/branding.
- Art and images: game/assets/chapter_thumbnails, game/assets/stage_pictures, game/assets/ui/records (the record sleeves), game/assets/paid_levels, game/assets/talk (the pictures of who is talking), game/assets/ui/seed.svg, scripts/chapter_templates/placeholder-thumbnail.png, docs/screenshots (except docs/screenshots/photo-memory-android.png, whose shared photo has not been traced) and the rest of docs/branding, apart from the third-party marks named below.
- Icons drawn for After You: the SVG files directly in game/assets/ui and those in game/assets/ui/settings and game/assets/ui/whats_new, except the files named under Third-party files.
- Sound: every file in game/assets/audio except the music in game/assets/audio/music, which is named under Third-party files.
- Level and chapter content and design: game/content/chapters, game/content/dressing, game/content/story, game/content/cosmetics, game/content/campaigns, game/content/compatibility, game/content/water_locks and the chapter definition files (.json) in backend/src/v2.
- Player-facing text: game/presentation/player_copy.gd, game/content/changelog.json, game/content/changelog_archive.json, game/content/anonymous_names.json, game/content/fishing_catches.json and backend/src/public-policy.ts.
- 3D models and textures: the models in game/assets/characters, the small props in game/assets/models/story_bits.glb and any model or texture file added later. The rest of the characters and scenery is built in code under game/presentation, and that code is under LICENSE.

The files and folders listed above are excluded from the AGPL-3.0 code license as a whole, even where they are written as source code.

## Third-party files

These keep their own licenses or terms and are not covered by this notice:

- The fonts in game/assets/fonts with their OFL files: Fredoka, Nunito, and the date pen font made from Nanum Pen Script.
- The Phosphor icons in game/assets/ui/social and game/assets/ui/room, with their LICENSE.txt. Some room icons are changed for After You: door-exit (from sign-out), eye-off (from eye-slash), flag and phone (from device-mobile).
- Icons adapted from Feather (MIT, Copyright (c) 2013-present Cole Bemis) and Lucide (ISC, Copyright (c) 2026 Lucide Icons and Contributors), with both licenses in game/assets/licenses/feather-lucide-icons.txt: game/assets/ui/settings/camera.svg and monitor.svg, and game/assets/ui/whats_new/bell.svg, link.svg, people.svg, picture.svg, spark.svg, star.svg, sun.svg and tap.svg.
- The third-party notices in game/assets/licenses and everything they cover, including the Godot Engine, the Android and LLVM runtime parts and RevenueCat.
- The name filter word list (kept privately on the server), partly adapted from the lists named in game/assets/licenses/name-filter-word-lists-MIT.txt.
- The backend dependencies in backend/THIRD_PARTY_NOTICES.md and backend/licenses.
- The iOS notices in native/ios/licenses.
- Every file in game/assets/audio/music/ (home.ogg, the tracks of the levels that do not need Full Journey and each one's second track, <name>-2.ogg), in backend/public/level-music/ (the two tracks of each Full Journey level) and in backend/public/records/ (the twelve records, each with a quiet background layer under the track) was generated with ElevenLabs Music on the owner's paid plan (2026-12-06) and is used under ElevenLabs' music terms for indie games. The files in the two backend/public folders are kept on our server and downloaded by the app.
- The sound effect files game/assets/audio/wood-chime.wav, ready.wav, pad-down.wav, pad-up.wav, placed.wav, pop.wav, catch.wav, land.wav, miss.wav, valve.wav, bridge.wav, bridge-taut.wav, bridge-slack.wav, bridge-taut-water.wav, bridge-slack-water.wav, well-plunk.wav, well-drip.wav, drip.wav, slosh.wav, winch.wav, bolt.wav, teeter.wav, lever.wav, shore-wash.wav, reel.wav, spout.wav, footstep-2.wav, switch.wav, splash.wav, stamp.wav, hatch.wav, ignite.wav, rope-twang.wav, rope-creak.wav, gate-rattle.wav, locked.wav, putdown.wav, sink.wav, bonk.wav, pickup.wav, goal-lit.wav, lift.wav, wake.wav, water-lap.wav, footstep-1.wav, liftoff.wav, fizz.wav and the ten hop landings hop-<stone|log|wood|grass|sand>-1.wav and -2.wav, and the three ability sounds swap-sparkle.wav, lifesaver-pop.wav and throw-charge.wav were generated with ElevenLabs Sound Effects on the owner's paid plan (2026-12-06; liftoff.wav was layered and fizz.wav added 2026-12-07; pad-down.wav, pad-up.wav, placed.wav and pop.wav added 2026-12-12 in place of synth recipes, goal-lit.wav remade the same day, and the ability sounds added the same day, swap-sparkle.wav and lifesaver-pop.wav layered with a synthesised sparkle; bridge-taut.wav, bridge-slack.wav and their water versions remade 2026-12-13) and are used under ElevenLabs' terms.
- The character voice hits in game/assets/audio/voices/ and cane-tap.wav, moo.wav, cluck.wav, knock.wav, whistle.wav, raspberry-1.wav, raspberry-2.wav, bell-ting.wav, bellows.wav, foghorn-burp.wav, gull-fall.wav, dong.wav, basket-lid.wav and crab-claw-click.wav in game/assets/audio/ were cut from ElevenLabs Sound Effects takes made on the owner's paid plan or synthesised for this game (2026-12-23 to 2026-12-28); the ElevenLabs ones are used under ElevenLabs' terms.
- The sounds game/assets/audio/keeper-thump.wav, keeper-dip.wav, keeper-smash.wav and stamp-keeper-work.wav (a hum with thumps in it) are or contain ElevenLabs Sound Effects takes made on the owner's paid plan (2026-12-24) and used under ElevenLabs' terms.
- The sounds game/assets/audio/end-soft.wav, end-heavy.wav, ball-cradle.wav, hop-space-1.wav, hop-space-2.wav, hop-space-3.wav, head-boing.wav, feel-mad.wav and feel-startled.wav were synthesised for this game (2026-12-24). land.wav and bonk.wav are the ElevenLabs takes listed above with a synthesised layer added the same day.
- The envelope sounds game/assets/audio/envelope-flip.wav, envelope-seal.wav, envelope-flap.wav, envelope-slide.wav and envelope-unfold.wav (the chapter letter opening) are ElevenLabs Sound Effects generated on the owner's paid plan (2026-12-12) and used under ElevenLabs' terms.
- The item sound effect files game/assets/audio/item-up-<material>-<1|2>.wav and item-down-<material>-<1|2>.wav, for the materials wood, stone, metal, glass, cloth, fruit-seed, shell, paper, tech and crystal (40 files), were generated with ElevenLabs Sound Effects on the owner's paid plan (2026-12-12) and are used under ElevenLabs' terms.
- The background layers under the twelve records in backend/public/records/ are ElevenLabs Sound Effects generated on the owner's paid plan (2026-12-06) and used under ElevenLabs' terms, except the rain under rain_on_the_roof.ogg, which is the Kresiek recording "AMB Rain Loop 2" on OpenGameArt, CC0 (public domain, no credit needed; see audio-research/records-rain/SOURCES.md).
- The level background layers in game/assets/audio/layers/ (one quiet loop under each level's two tracks) are ElevenLabs Sound Effects generated on the owner's paid plan (2026-12-07) and used under ElevenLabs' terms.
- The Google Play game controller badge in game/assets/ui/platform, with its NOTICE.txt. It belongs to Google.
- The RevenueCat logo and the Shipaton wordmark in docs/images, and those marks where they appear in docs/branding/AfterYou-YouTube-Shipaton.png and docs/branding/AfterYou-YouTube-Devpost-Safe.png. They belong to their owners.
