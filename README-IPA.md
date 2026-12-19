# Parallel Blindness — native iOS/iPadOS IPA route

Native SwiftUI app, bundle `nz.charlie.parallelblindness`, version 1.0 build 1,
iPhone and iPad. It embeds the full 200-chapter game (`ParallelBlindness/game.html`),
forwards the game's speech to native AVSpeechSynthesizer voices, adds haptic
ticks, VoiceOver-labelled native controls (Stop speech, Test voice, Import files),
and ship-empty import slots for Song 153 MP3, the web-swing video, voice WAVs,
SF2 soundfont, MIDIs and sounds packs. Nothing personal is bundled.

## Status

Repo BlindCharlieSmith2020/ParallelBlindness exists and the source is pushed to
main. Charlotte cannot add workflow files, so the IPA does not exist yet. It
will be built by GitHub Actions once Charlie pastes the workflow below, then
Charlotte will fetch the artifact, verify the bare IPA inside, and attach it.
The app icon travels as icon-1024.png.b64 because the GitHub connector pushes
UTF-8 text only; the workflow decodes it back to icon-1024.png before building.

## Step 1 — Done: repo created, source pushed

Charlie created BlindCharlieSmith2020/ParallelBlindness and allowed Muse
access; Charlotte pushed the complete source to branch main.

## Step 2 — Charlie pastes the workflow file

1. Open the new-file page for the workflows folder:
   https://github.com/BlindCharlieSmith2020/ParallelBlindness/new/main/.github/workflows/
2. In the filename box type exactly `build-ipa.yml`
3. Paste the whole contents of `parallel-blindness-build-ipa.yml`
   (select all in the file, copy, paste — do not count spaces).
4. Commit the file on branch `main`.
5. Tell Charlotte it is committed. She will read it back and confirm the path.

## Step 3 — Run the build

The workflow is named **Build unsigned IPA**. It runs automatically on a push
to `main`, and can also be run by hand:

GitHub repo → **Actions** → **Build unsigned IPA** →
**Run workflow** → branch **main** → green **Run workflow** button.

Charlotte will watch the run, read the log if it fails, fetch the artifact
named **ParallelBlindness-unsigned-ipa**, unzip it herself, verify the bare
`ParallelBlindness-1.0-build1-unsigned.ipa` (executable, bundle ID, version,
bundled game), and attach that bare IPA. Never rename an artifact zip to .ipa.

## Install and test checklist

Install the bare IPA with AltStore as a normal app (it is not a VoiceOver
voice app, so it can also live in LiveContainer to save a slot). Then check:

1. App opens to the game; status line says all 200 chapters loaded.
2. VoiceOver swipe through the game controls; double tap Move.
3. Native buttons at the bottom: Stop speech, Test voice, Import files.
4. Test voice speaks with a native voice and a success haptic.
5. Start a chapter and hear character lines in native TTS.
6. Import files: each slot opens the picker, nothing is greyed out,
   success and errors are announced in words.
7. Wall hums and door beacons in an explorable room, with haptic ticks.

Tell Charlotte exactly what VoiceOver reads if any step does not match.


## DualSense / iPad haptics update (2026-12-19)

Charlie iPad M3. Native GameController DualSense haptics bridge (left/right handles, triggers, adaptive-trigger resistance/vibration/weapon/feedback where available), iPad/iPhone Core Haptics + UIKit fallback, web vibration fallback, controller never required. Every interaction classified: buttons/choices, doors/walls, hidden items, surface footsteps, car engine/road bumps/surface changes/turns/braking, swing, roundabout, hug, bodily, sick, catheter pain/relief, portal, news, Daniel, resurrection and act themes. Intensity slider 0–150 percent saved.
