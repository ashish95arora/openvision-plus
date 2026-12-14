# Streaming voice implementation plan

Date: 2026-12-13  
Spec: `docs/superpowers/specs/2026-12-13-streaming-voice-design.md`

## Files

- Create `OpenVision/Services/TTS/StreamingVoicePolicy.swift` for transcript accumulation, sentence readiness, model-audio suppression, and Apple fallback.
- Create `OpenVisionTests/StreamingVoicePolicyTests.swift`.
- Modify `OpenVision/Views/VoiceAgent/VoiceAgentViewModel.swift` so Gemini Live, OpenAI Realtime, and Grok realtime speak the Settings voice and do not play model audio.
- Modify `OpenVision/Services/GrokRealtime/GrokRealtimeService.swift` so transcript deltas reach the voice agent.

## Tasks

1. Write failing policy tests.
2. Implement the policy until those tests pass.
3. Wire live video and Grok realtime to the policy.
4. Run the full unit test suite, build, and install on the iPhone.
