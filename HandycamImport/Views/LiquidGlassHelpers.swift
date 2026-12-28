import SwiftUI

/// Native iOS 26+ Liquid Glass modifiers with graceful ultraThinMaterial fallbacks for iOS 17–18.
struct HandycamGlassCapsuleModifier: ViewModifier {
    var interactive: Bool = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(interactive ? .regular.interactive() : .regular, in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(0.28), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        }
    }
}

struct HandycamGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var interactive: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape
                        .strokeBorder(.white.opacity(0.24), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        }
    }
}

struct HandycamProminentGlassButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}

struct HandycamGlassButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

struct HandycamGlassContainer<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    func handycamGlassCapsule(interactive: Bool = false) -> some View {
        modifier(HandycamGlassCapsuleModifier(interactive: interactive))
    }

    func handycamGlassCard(cornerRadius: CGFloat = 24, interactive: Bool = false) -> some View {
        modifier(HandycamGlassCardModifier(cornerRadius: cornerRadius, interactive: interactive))
    }

    func handycamProminentGlassButton() -> some View {
        modifier(HandycamProminentGlassButtonModifier())
    }

    func handycamGlassButton() -> some View {
        modifier(HandycamGlassButtonModifier())
    }
}
