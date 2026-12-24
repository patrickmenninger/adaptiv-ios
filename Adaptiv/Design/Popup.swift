import SwiftUI

/// A card in the middle of the screen with everything else dimmed. The X or a tap beside it closes it.
private struct PopupModifier<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let subtitle: String?
    @ViewBuilder let card: () -> Card

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            PopupCard(title: title, subtitle: subtitle, card: card)
                .presentationBackground(.clear)
        }
        // The cover itself does not slide: the card fades in.
        .transaction(value: isPresented) { $0.disablesAnimations = true }
    }
}

private struct PopupCard<Card: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let card: () -> Card
    @Environment(\.dismiss) private var dismiss
    @State private var isShown = false

    var body: some View {
        ZStack {
            Theme.scrim
                .ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.dm(22, .bold)).foregroundStyle(Theme.foreground)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle {
                            Text(subtitle).font(.dm(14)).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 12)
                    Button { close() } label: {
                        Icon.close.view(16)
                            .foregroundStyle(Theme.muted)
                            .frame(width: 32, height: 32)
                            .background(Theme.soft, in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, -6)
                    .padding(.trailing, -6)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("popup.close")
                }
                ViewThatFits(in: .vertical) {
                    card()
                    ScrollView { card() }
                }
            }
            .padding(18)
            .background(Theme.sheet, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 12)
            .padding(.horizontal, 12)
            .frame(maxWidth: 460)
            .scaleEffect(isShown ? 1 : 0.96)
        }
        .opacity(isShown ? 1 : 0)
        .environment(\.closePopup, ClosePopup { close() })
        .onAppear { withAnimation(.easeOut(duration: 0.2)) { isShown = true } }
        .accessibilityAction(.escape) { close() }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.15)) {
            isShown = false
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
        }
    }
}

/// Closes the popup a view is in.
struct ClosePopup: Sendable {
    let action: @MainActor @Sendable () -> Void

    init(_ action: @escaping @MainActor @Sendable () -> Void = {}) { self.action = action }

    @MainActor func callAsFunction() { action() }
}

extension EnvironmentValues {
    @Entry var closePopup = ClosePopup()
}

extension View {
    func popup<Card: View>(
        isPresented: Binding<Bool>, title: String, subtitle: String? = nil, @ViewBuilder card: @escaping () -> Card
    ) -> some View {
        modifier(PopupModifier(isPresented: isPresented, title: title, subtitle: subtitle, card: card))
    }
}
