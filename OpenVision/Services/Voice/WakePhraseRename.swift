// The Jarvis rename updates only the old default wake phrase.
// A phrase the user chose themselves stays as they set it.

import Foundation

enum WakePhraseRename {
    static let oldDefault = "Ok Vision"
    static let newDefault = "Jarvis"

    static func migrated(_ saved: String) -> String {
        saved == oldDefault ? newDefault : saved
    }
}
