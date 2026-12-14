# Reliability: background wake word, Hey Meta, and location

Date: 2026-12-13  
Status: draft for review  
App: OpenVision, first slice of the Jarvis feature set

## Goal

Keep the wake word working when the iPhone is locked or the app is in the background, leave Meta’s original “Hey Meta” capability intact while Jarvis is idle, and ask for location permission once.

This spec covers only that reliability slice. Live video, AirPods conversation control, chosen-voice streaming, and the Jarvis rename are later slices.

## Current problems

- `VoiceAgentView` stops listening in `onDisappear`. Switching tabs, locking the phone, or leaving the Voice screen can drop the wake word.
- Nothing re-arms listening from app lifecycle events. Background audio is declared in `Info.plist`, but the listener is not kept alive.
- Idle wake-word listening currently prefers the glasses Bluetooth mic. Holding that mic is the likely reason “Hey Meta” sometimes stops working.
- `VoiceAgentViewModel.onAppear` calls `LocationService.requestPermission()` whenever location awareness is on, so the system prompt can appear again on every visit.
- `LocationService.fetchFreshLocation()` and `LocationHelper.currentPlace()` also request permission when status is `.notDetermined`.

## Decisions

- Idle listening and a live conversation use different audio routes.
- Default: leave the glasses free for Hey Meta. Idle wake word uses the iPhone mic, or AirPods when they are connected. The idle session does not select the glasses Bluetooth mic, even if the glasses are the current Bluetooth audio device.
- After the wake word, if glasses are connected and glasses mic is preferred, the conversation switches to the glasses.
- When the conversation ends, listening returns to the idle route.
- A Settings toggle turns the Hey Meta idle policy off. With the toggle off, idle wake word uses the glasses mic when the glasses are connected, even if that can block Hey Meta.
- While wake word is enabled, Jarvis keeps a background audio session so listening can continue after the phone locks.
- Location permission is requested once. The first Allow or Don’t Allow is remembered. Later launches never show the prompt again.
- If location was allowed, location awareness stays on and uses the saved permission. If it was denied, location awareness turns off. Changing the system permission later happens in the iOS Settings app.

## Architecture

Listening lifecycle moves off the Voice screen and onto the app.

`ListeningLifecycle` owns whether the wake-word listener should be running. It starts listening when onboarding is complete, wake word is enabled, and speech recognition is authorized. It keeps that listener running across tab changes and backgrounding. `VoiceAgentView` no longer stops listening just because the view disappeared. Meeting notes can still suspend the listener, because that path already owns the microphone for the duration of a meeting.

`AudioRoutePolicy` is a pure decision helper. Given the Hey Meta toggle, conversation state, glasses connection, glasses-mic preference, and whether the camera is streaming, it returns one of:

- idle phone or AirPods
- idle glasses
- conversation glasses
- conversation phone

`VoiceAgentViewModel.applyPreferredAudioRoute()` follows that policy instead of always preferring the glasses during idle listening.

`LocationPermissionPolicy` is a pure decision helper. It decides whether a prompt is allowed, whether location context may be used, and whether location awareness should be turned off after a denial.

`OpenVisionApp` observes scene phase and audio interruptions, and asks `ListeningLifecycle` to re-arm listening when the app becomes active or an interruption ends.

## Settings

New persisted field on `AppSettings`:

- `leaveGlassesFreeForMeta: Bool = true`

Settings → Voice gets a toggle labeled **Leave glasses free for Hey Meta**, next to the existing glasses-mic control.

- On: idle listening uses the iPhone or AirPods mic. Conversation can still use the glasses.
- Off: idle listening uses the glasses mic when the glasses are connected.

The existing lenient settings loader already fills missing keys from defaults, so an older `settings.json` keeps saved values and picks up this new field as on.

Location settings stay in Settings → Location & Weather. The permission row shows the saved system status. If permission was denied, the screen offers the existing Open Settings link. The app does not call `requestWhenInUseAuthorization()` again.

## Data flow

### Idle

1. App is active or backgrounded, wake word enabled, meeting notes idle.
2. `ListeningLifecycle` ensures `VoiceCommandService` is listening.
3. If `leaveGlassesFreeForMeta` is on, the idle session uses the built-in mic, or AirPods when AirPods are connected. It does not set the glasses as the preferred input.
4. Glasses stay available to Meta. Jarvis does not select the glasses HFP mic while idle.

### Wake and conversation

1. Wake word is detected on the idle route.
2. If glasses are registered, glasses mic is preferred, and the camera is not streaming, the session switches to the glasses for the conversation.
3. If the camera is streaming, conversation stays on the phone mic, matching the current HFP limitation during video.
4. After the session ends, including conversation-mode timeout, the route returns to the idle policy and listening re-arms.

### Background

1. Scene phase becomes background or inactive because the phone locked or the user switched apps.
2. If wake word is enabled, the listener keeps recording on the idle route. That active recording session is what keeps the app running in the background.
3. The orange microphone indicator remains visible while background listening is active.
4. If an audio interruption occurs, listening pauses. When the interruption ends and the session can resume, listening re-arms.
5. Force-quitting the app stops wake-word listening until the user opens the app again. iOS does not relaunch a third-party app for a custom wake word.

### Location

1. First time location is needed and status is `.notDetermined`, and the prompt has not been shown before, the app requests When In Use permission once.
2. A persisted flag `locationPermissionPrompted` is set when that request is made, and also when status is already authorized or denied on launch.
3. Allow: `locationEnabled` stays true. Location fetch uses the granted permission and the existing 10-minute cache.
4. Don’t Allow: `locationEnabled` becomes false. Location context is omitted from prompts.
5. Later launches read the saved authorization status and the prompted flag. They never request permission again.
6. `LocationHelper` and weather/note tools use the same policy. They do not show a second prompt.

## Error handling

- If background listening cannot start, the Voice screen shows a short status that wake word is paused, and `ListeningLifecycle` retries when the app becomes active or the interruption ends.
- If speech recognition is not authorized, listening does not start. The existing speech-authorization flow remains the place that asks for that permission.
- If the glasses route fails after wake, conversation falls back to the phone mic and continues.
- If location permission is denied, location-aware prompts and weather use no fresh location and do not prompt.
- If location fetch fails after permission was granted, the last cached location is used when present.

## Testing

Unit tests, no device hardware:

- Idle route is phone/AirPods when `leaveGlassesFreeForMeta` is on, even if glasses are connected and currently the Bluetooth audio device.
- Idle route is glasses when the toggle is off, glasses are connected, and glasses mic is preferred.
- After wake, conversation route is glasses when glasses mic is preferred and the camera is not streaming.
- Conversation stays on the phone mic while the camera is streaming.
- Location prompt is allowed only when status is `.notDetermined` and `locationPermissionPrompted` is false.
- After a denial, location awareness is off and a second prompt is not allowed.
- After a grant, location context may be used and a second prompt is not allowed.

On-device checks after implementation:

- Lock the phone, say the wake word, and confirm Jarvis answers.
- Switch to another app, return, and confirm the wake word still works without tapping the mic.
- With the Hey Meta toggle on and glasses connected, “Hey Meta” still works while Jarvis is idle.
- Turn the toggle off and confirm idle listening moves to the glasses mic.
- Open the app repeatedly after Allow, and after Don’t Allow, and confirm the location prompt does not return.

## Out of scope for this slice

- Grok live video streaming
- AirPods stem or conversation controls beyond using AirPods as the idle audio device when they are already connected
- Keeping the chosen Jarvis voice during realtime streaming
- Renaming the app to Jarvis
- Surviving a force-quit
- Changing the default wake phrase
