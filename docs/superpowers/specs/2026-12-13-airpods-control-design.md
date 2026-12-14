# AirPods control

Date: 2026-12-13  
Status: draft for review  
App: OpenVision

## Goal

Let the user talk to Jarvis through AirPods the same way they use the app, and use a single AirPods press to start or stop that conversation when music is not playing.

## Decisions

- Wake word, conversation, and spoken replies can use the AirPods microphone and speakers.
- The conversation stays on the device that heard the wake word or received the AirPods press.
- A single press starts a conversation if Jarvis is idle, or stops and interrupts if Jarvis is listening or speaking.
- Double press is left to the system.
- While music or another app is playing, the stem stays with that app. Jarvis does not take the press.
- When nothing else is playing and Jarvis is the active listener, a press controls Jarvis.
- Replies use the same conversation path as the in-app session.

## Current state

- Idle listening can already use AirPods when they are connected, because the Hey Meta idle route prefers a non-glasses Bluetooth headset.
- There is no remote-command handling. An AirPods press does not start, stop, or interrupt Jarvis.
- After a wake word, the conversation route is chosen by the glasses policy, not by the device that heard the wake word.
- No Now Playing session is published, so iOS has no reason to send stem presses to Jarvis.

## Architecture

`AirPodsControlPolicy` is a pure helper. It decides:

- whether a stem press should be handled by Jarvis
- whether that press starts a session or stops/interrupts one
- which route a new conversation should keep

`RemoteControlService` publishes a Now Playing session only while Jarvis is the active listener and no other app is playing. It registers play, pause, and toggle-play-pause commands. A received command is forwarded to the voice agent.

The voice agent records the route that was active when a wake word or press started the session. Until that session ends, audio stays on that route.

## Behavior

### Voice through AirPods

1. If AirPods are connected and idle listening is on the phone/AirPods route, the wake word is heard through the AirPods mic.
2. Replies play through the AirPods.
3. If the wake word was heard on the phone, the conversation stays on the phone.
4. If the wake word was heard on the glasses, because Hey Meta coexistence is off, the conversation stays on the glasses.

### Stem press

1. If another app is playing audio, Jarvis ignores the press.
2. If Jarvis is idle, a press starts the same session as tapping the orb, and the conversation uses the AirPods.
3. If Jarvis is listening, thinking, or speaking, a press stops or interrupts, matching the in-app stop behavior.
4. After the session ends, idle listening returns to the current idle route policy.

### Music

- Jarvis keeps mixing with other audio.
- Jarvis publishes Now Playing only when it is the active listener and the audio session is not being used by another playing app.
- If music starts, Jarvis yields the stem. Wake-word listening can continue.

## Error handling

- If remote commands cannot be registered, voice control through AirPods still works and the Voice screen can show that stem control is unavailable.
- If AirPods disconnect during a conversation, the session falls back to the phone mic and speaker and continues.
- If a press arrives during meeting notes, it is ignored. Meeting notes keep the microphone.

## Testing

Unit tests:

- A press is ignored while another app is playing.
- A press starts a session when Jarvis is idle and nothing else is playing.
- A press stops or interrupts when a session is active.
- A conversation keeps the phone route if the wake word was heard on the phone.
- A conversation keeps the AirPods route if the wake word was heard on AirPods or the session was started by a press.
- A conversation keeps the glasses route if the wake word was heard on the glasses.

On-device checks:

- With AirPods connected, say the wake word and confirm the reply plays in the AirPods.
- Press once while idle and confirm a conversation starts.
- Press once while Jarvis is speaking and confirm the reply stops.
- Play music, press the stem, and confirm the music app handles the press.
- Disconnect AirPods mid-conversation and confirm the session continues on the phone.

## Out of scope

- Live video answers
- Keeping the chosen Jarvis voice during realtime streaming
- Renaming the app to Jarvis
- Custom AirPods gestures beyond the single press
- Taking stem control away from a music app that is currently playing
