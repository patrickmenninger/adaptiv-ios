import AdaptivKit
import SwiftUI

/// One of the coach's questions.
struct PlanQuestionField: View {
    let question: PlanQuestion
    @Binding var form: PlanRequestForm
    let error: String?

    var body: some View {
        BuilderField(label: question.title, error: error) {
            if let help = question.help {
                Text(help)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            input
        }
    }

    @ViewBuilder private var input: some View {
        switch question.kind {
        case .single(let options):
            ForEach(options) { option in
                row(option, symbol: form.isPicked(option.value, question.id) ? "largecircle.fill.circle" : "circle") {
                    form.set(option.value, for: question.id)
                }
            }
            if !question.required {
                Button("No preference") { form.set("", for: question.id) }
                    .font(.subheadline)
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
            }
        case .multi(let options):
            ForEach(options) { option in
                row(option, symbol: form.isPicked(option.value, question.id) ? "checkmark.square.fill" : "square") {
                    form.toggle(option.value, for: question.id)
                }
            }
        case .number(_, _, _, let increment):
            TextField("", text: text)
                .keyboardType(increment == 1 ? .numberPad : .decimalPad)
                .builderInput()
                .accessibilityLabel(question.title)
                .accessibilityIdentifier(AccessibilityID.planField(question.id))
        case .date:
            day
        case .text(let maxLength):
            TextField("", text: text.limited(to: maxLength), axis: maxLength > 200 ? .vertical : .horizontal)
                .lineLimit(maxLength > 200 ? 3...8 : 1...1)
                .autocorrectionDisabled(maxLength <= 200)
                .builderInput()
                .accessibilityLabel(question.title)
                .accessibilityIdentifier(AccessibilityID.planField(question.id))
        }
    }

    private var text: Binding<String> {
        Binding(get: { form.text(question.id) }, set: { form.set($0, for: question.id) })
    }

    private func row(_ option: PlanQuestion.Option, symbol: String, pick: @escaping () -> Void) -> some View {
        let isPicked = form.isPicked(option.value, question.id)
        return Button(action: pick) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .foregroundStyle(isPicked ? Theme.structureText : Theme.muted)
                    .accessibilityHidden(true)
                Text(option.label)
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.planOption(question.id, option.value))
    }

    /// Empty until a day is chosen.
    @ViewBuilder private var day: some View {
        if let chosen = form.date(question.id) {
            DatePicker(
                question.title,
                selection: Binding(
                    get: { PickerValues.date(chosen) },
                    set: {
                        if let day = PickerValues.calendarDate($0) { form.set(day.description, for: question.id) }
                    }),
                in: PickerValues.date(min(chosen, form.minEventDate))...,
                displayedComponents: .date
            )
            .labelsHidden()
            .environment(\.calendar, PickerValues.calendar)
            .environment(\.timeZone, .gmt)
            .accessibilityIdentifier(AccessibilityID.planField(question.id))
        } else {
            Button("Choose a date") { form.set(form.minEventDate.description, for: question.id) }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier(AccessibilityID.planField(question.id))
        }
    }
}
