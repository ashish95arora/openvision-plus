// Saves a fact the user wants Jarvis to remember.

import Foundation

struct MemoryTool: NativeTool {
    let name = "remember"
    let description = "Save a lasting fact about the user, such as their name, preference, or something they asked you to remember."
    let parametersSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "key": ["type": "string", "description": "Short name for the fact, such as name or coffee"],
            "value": ["type": "string", "description": "The fact to remember"]
        ],
        "required": ["key", "value"]
    ]

    func execute(args: [String: Any]) async throws -> String {
        let key = (args["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let value = (args["value"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !key.isEmpty, !value.isEmpty else { return "I need both what to remember and the detail." }
        return await MainActor.run {
            guard SettingsManager.shared.settings.memoryEnabled else {
                return "Memory is off, so I didn't save that."
            }
            SettingsManager.shared.setMemory(key: key, value: value)
            return "I'll remember that."
        }
    }
}
