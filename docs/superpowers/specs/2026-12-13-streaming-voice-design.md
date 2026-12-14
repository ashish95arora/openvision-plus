# Streaming replies in the chosen Jarvis voice

Date: 2026-12-13  
Status: draft for review  
App: OpenVision

## Goal

Live video and streaming replies speak in the voice chosen in Settings. The online model's own voice is not played.

## Decisions

- Gemini Live, OpenAI Realtime live video, and Grok realtime replies use the Settings voice.
- The Settings voice is whichever engine is selected: Apple, Kokoro, Grok, or OpenAI.
- Speech starts when the first sentence of the answer is ready, then continues sentence by sentence.
- When the answer ends, any leftover words are spoken.
- If the user talks over the reply, that speech stops.
- If the chosen voice cannot speak, the Apple voice is used, the same fallback a normal reply already uses.
- If no answer words arrive, Jarvis stays quiet and does not fall back to the model's voice.
- Status lines such as "Live video mode active" use the Settings voice.
- Local on-device live video already uses the Settings voice and stays as it is.
- The AirPods stem bug is out of scope for this slice.

## Current state

- Normal replies already speak through the Settings voice.
- Cloud live video and Grok realtime play audio produced by the model, so the voice changes.
- Those services also send the answer as text.
- Local live video already speaks through the Settings voice.
- Some live-video status lines still use the Apple voice directly.

## Behavior

1. When a streaming reply starts, the app does not play the model's audio.
2. Answer text is collected as it arrives.
3. Each finished sentence is spoken with the Settings voice.
4. At the end of the answer, leftover text is spoken.
5. A new user utterance stops the current speech.
6. The on-screen transcript still shows the answer text.
7. History still saves the answer text.

## Error handling

- A missing Kokoro model, or a cloud voice that is not ready, falls back to the Apple voice.
- A streaming connection failure keeps the current error handling. No model voice is played as a fallback.

## Testing

Unit tests:

- A finished sentence is spoken before the whole answer has arrived.
- Leftover words are spoken when the answer ends.
- Model audio is not played.
- An interruption stops the Settings-voice speech.
- A missing chosen voice falls back to the Apple voice.
- Local live video still uses the Settings voice.

On-device checks:

- Start live video and confirm the reply uses the Settings voice.
- Start Grok realtime and confirm the reply uses the Settings voice.
- Interrupt a streaming reply and confirm the speech stops.
- Confirm a normal non-streaming reply still uses the Settings voice.

## Out of scope

- AirPods stem control
- Renaming the app to Jarvis
- Changing which live-video backend is used
