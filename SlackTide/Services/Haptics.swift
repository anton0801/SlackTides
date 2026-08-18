import UIKit

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    /// The catch mark deserves a heavier knock — it has to be felt through a glove.
    static func catchLogged() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}
