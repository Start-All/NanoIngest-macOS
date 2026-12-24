import SwiftUI

/// Appearance is a local window preference. It must not reload or export
/// camera rules, credentials or transfer state.
enum InterfaceStyle: String, EnvironmentKey {
    case native, classic

    static let storageKey = "interfaceStyle"
    static let defaultValue: Self = .native

    var usesNativeStyle: Bool {
        get { self == .native }
        set { self = newValue ? .native : .classic }
    }
}

extension EnvironmentValues {
    var interfaceStyle: InterfaceStyle {
        get { self[InterfaceStyle.self] }
        set { self[InterfaceStyle.self] = newValue }
    }
}

extension View {
    @ViewBuilder func primaryImportAction(_ style: InterfaceStyle, large: Bool = false) -> some View {
        if style == .classic {
            buttonStyle(.borderedProminent).controlSize(large ? .large : .regular)
        } else {
            self
        }
    }
}
