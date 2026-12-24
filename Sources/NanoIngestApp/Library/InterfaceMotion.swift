import SwiftUI

/// Keep animation local to the element that changed. Never animate the split
/// view itself: native toolbars, focus, table selection and sheets own their timing.
struct InterfaceMotion {
    let reduced: Bool

    var selection: Animation? { reduced ? nil : .snappy(duration: 0.26, extraBounce: 0) }
    var feedback: Animation? { reduced ? nil : .easeOut(duration: 0.15) }
    var hover: Animation? { reduced ? nil : .easeOut(duration: 0.10) }
    // The engine emits a sample about every 200 ms. Never spring past a measured value.
    var progress: Animation? { reduced ? nil : .linear(duration: 0.18) }

    /// A final sample may be followed immediately by read-back or a new
    /// file. Settle at the measured endpoint without animating across it.
    func progress(to fraction: Double) -> Animation? {
        fraction > 0 && fraction < 1 ? progress : nil
    }

    var reveal: AnyTransition {
        reduced ? .identity : .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 7)),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        )
    }

    var badge: AnyTransition {
        reduced ? .identity : .opacity.combined(with: .scale(scale: 0.82))
    }
}

private enum SuppressMotion: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    // A subtree (for example a static preview) may request less motion, but it
    // must never animate against a system-wide Reduce Motion preference.
    var interfaceMotion: InterfaceMotion {
        get { InterfaceMotion(reduced: accessibilityReduceMotion || self[SuppressMotion.self]) }
        set { self[SuppressMotion.self] = newValue.reduced }
    }
}

/// Restrict digit changes to the counter. Unit names and adjacent controls stay put.
private struct CountChange: ViewModifier {
    @Environment(\.interfaceMotion) private var motion
    let value: Int64

    func body(content: Content) -> some View {
        content
            .monospacedDigit()
            .contentTransition(motion.reduced ? .identity : .numericText(value: Double(value)))
            .animation(motion.feedback, value: value)
    }
}

extension View {
    /// A title can change several times in one scan. Replace its text immediately,
    /// even when the surrounding layout or progress indicator is animating.
    func immediateTitle() -> some View {
        contentTransition(.identity)
            .transaction { $0.animation = nil }
    }

    func countChange<T: BinaryInteger>(_ value: T) -> some View {
        modifier(CountChange(value: Int64(clamping: value)))
    }
}
