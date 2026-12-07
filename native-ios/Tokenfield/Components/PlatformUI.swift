import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Color {
    static var nativePageBackground: Color { Color("PageBackground") }

    static var nativeCardBackground: Color {
        Color("CardBackground")
    }
}

extension View {
    @ViewBuilder func nativeEditingBar<Controls: View>(isEditing: Bool, @ViewBuilder controls: () -> Controls) -> some View {
        #if os(iOS)
        modifier(NativeBottomToolbarModifier(isVisible: isEditing, controls: controls()))
        #else
        self
        #endif
    }

    @ViewBuilder func nativeBottomActions<Controls: View>(@ViewBuilder controls: () -> Controls) -> some View {
        #if os(iOS)
        modifier(NativeBottomToolbarModifier(isVisible: true, controls: controls()))
        #else
        safeAreaInset(edge: .bottom, spacing: 0) { controls().padding(16).background(.bar) }
        #endif
    }

    @ViewBuilder func nativeExpandedActionLabel() -> some View {
        #if os(iOS)
        frame(maxWidth: .infinity)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeValidationFeedback(_ message: String?, identifier: String = "editor.validation") -> some View {
        #if os(iOS)
        safeAreaInset(edge: .bottom, spacing: 0) {
            if let message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, NativeLayoutMetrics.pageInset).padding(.vertical, 8)
                    .accessibilityIdentifier(identifier)
            }
        }
        #else
        self
        #endif
    }

    @ViewBuilder func nativeDecimalInput() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeNoCapitalization() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeInlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeScrollDismissesKeyboard() -> some View {
        #if os(iOS)
        scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeGroupedForm() -> some View {
        #if os(macOS)
        formStyle(.grouped)
        #else
        self
        #endif
    }

    @ViewBuilder func nativeEditorSize(height: CGFloat) -> some View {
        #if os(macOS)
        frame(width: 580, height: height)
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct NativeBottomToolbarModifier<Controls: View>: ViewModifier {
    let isVisible: Bool
    let controls: Controls
    @State private var keyboardVisible = false
    func body(content: Content) -> some View {
        content
            .toolbar {
                if isVisible {
                    if keyboardVisible {
                        ToolbarItemGroup(placement: .keyboard) {
                            controls.environment(\.nativeToolbarAction, true)
                                .environment(\.nativeKeyboardAction, true)
                        }
                    } else if #available(iOS 26, *) {
                        ToolbarItemGroup(placement: .bottomBar) {
                            controls.environment(\.nativeToolbarAction, true)
                        }.sharedBackgroundVisibility(.visible)
                    } else {
                        ToolbarItemGroup(placement: .bottomBar) {
                            controls.environment(\.nativeToolbarAction, true)
                        }
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardVisible = false
            }
    }
}
#endif

enum PlatformSettings {
    @MainActor static func openNotifications(using openURL: OpenURLAction) {
        #if os(macOS)
        let identifier = Bundle.main.bundleIdentifier ?? "space.lysandra.quotakeeper"
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?\(identifier)") { openURL(url) }
        #else
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        #endif
    }

    @MainActor static func dismissKeyboard() {
        #if os(macOS)
        NSApp.keyWindow?.makeFirstResponder(nil)
        #else
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }
}
