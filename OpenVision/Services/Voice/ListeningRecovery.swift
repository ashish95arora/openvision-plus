// A Now Playing claim or route change can stop the mic engine while listening still looks on.

import Foundation

enum ListeningRecovery {
    static func shouldRestart(isListening: Bool, engineRunning: Bool) -> Bool {
        isListening && !engineRunning
    }
}
