# Rename the app to Jarvis

Date: 2026-12-14  
Status: draft for review  
App: OpenVision

## Goal

The app people install and open is named Jarvis. The home screen uses a cleaned-up version of the provided J mark.

## Decisions

- The visible app name is Jarvis.
- The default wake phrase is Jarvis.
- If the saved wake phrase is still the old default, "Ok Vision", it is updated to Jarvis. A custom wake phrase stays as the user set it.
- The app identity changes, so this build installs as a new Jarvis app. The current OpenVision app stays on the phone until it is deleted.
- The home screen icon is the navy J with the coral, yellow, and blue speech bubbles, larger and cleaner, on the cream background. The words JARVIS and the tagline are not on the home screen icon.
- The full logo can be used inside the app where there is room for the words.
- Internal code names can stay OpenVision.
- The AirPods stem bug stays pinned and is not part of this change.

## Current state

- The home screen name is OpenVision.
- The default wake phrase is Ok Vision. The phone may already be using Jarvis as the saved phrase.
- The bundle identifier is the current OpenVision identifier.
- The current app icon is the OpenVision icon.

## Behavior

1. After install, the home screen shows Jarvis and the new J icon.
2. A fresh install listens for the wake phrase Jarvis.
3. An existing saved phrase of Ok Vision becomes Jarvis.
4. Permission prompts and other user-facing OpenVision names say Jarvis.
5. The new app does not replace the old OpenVision install.

## Testing

- The built app's display name is Jarvis.
- The default wake phrase is Jarvis.
- A saved phrase of Ok Vision migrates to Jarvis.
- A custom saved phrase is left unchanged.
- The app icon asset is the J mark, with no wordmark.

On-device checks:

- Install the build and confirm the home screen shows Jarvis and the new icon.
- Confirm the old OpenVision app is still installed separately.
- Confirm saying Jarvis starts a conversation if that is the saved wake phrase.

## Out of scope

- AirPods stem control
- Live video answers
- Renaming internal Swift types and file headers
