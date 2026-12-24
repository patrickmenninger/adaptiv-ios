import AdaptivKit
import SwiftUI

/// Big records after "Finish", one screen each, on the blue sky.
struct RecordMomentsView: View {
    let moments: [RecordMoment]
    let type: String
    let title: String
    /// The last word: "See workout".
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    /// 0 to 1 while the number counts up.
    @State private var part = 0.0

    init(moments: [RecordMoment], type: String, title: String, done: @escaping () -> Void) {
        self.moments = moments
        self.type = type
        self.title = title
        self.done = done
    }

    var body: some View {
        let moment = moments[min(index, moments.count - 1)]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                WorkoutStyle.icon(type).view(26)
                Text(title).font(.dm(17, .medium)).lineLimit(1)
                Spacer(minLength: 8)
                if moments.count > 1 {
                    Text("\(index + 1) of \(moments.count)").font(.dm(16, .medium)).foregroundStyle(Theme.skyText)
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: 0) {
                Text("New record").font(.dm(18, .medium)).foregroundStyle(Theme.skyText)
                Text(moment.name).font(.dm(34, .bold)).padding(.top, 2).accessibilityAddTraits(.isHeader)
                if let kind = moment.kind { Text(kind).font(.dm(18, .medium)).foregroundStyle(Theme.skyText) }
                CountingText(value: moment.from + (moment.to - moment.from) * part, text: moment.text)
                    .font(.dm(92, .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.vertical, 12)
                Text(moment.gain).font(.dm(19, .semibold))
                Text(moment.previous ?? " ").font(.dm(16)).foregroundStyle(Theme.skyText).padding(.top, 3)
            }
            .id(moment.id)
            .transition(.asymmetric(insertion: .offset(x: 36).combined(with: .opacity), removal: .opacity))
            .accessibilityElement(children: .combine)
            Spacer()
            Button(index < moments.count - 1 ? "Next" : "See workout") { next() }
                .buttonStyle(.pill(.white))
                .accessibilityIdentifier("records.next")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26)
        .padding(.vertical, 20)
        .background { Sky() }
        .sensoryFeedback(.success, trigger: index, condition: { _, _ in true })
        .topOnSky()
        .onAppear { count() }
    }

    private func next() {
        guard index < moments.count - 1 else { return done() }
        withAnimation(.easeOut(duration: 0.3)) { index += 1 }
        count()
    }

    private func count() {
        part = reduceMotion ? 1 : 0
        if !reduceMotion { withAnimation(.easeOut(duration: 0.9).delay(0.2)) { part = 1 } }
    }
}

/// A number that runs from one value to the other.
private struct CountingText: View, Animatable {
    var value: Double
    let text: (Double) -> String

    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { Text(text(value)).monospacedDigit() }
}
