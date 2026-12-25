import SwiftUI

/// "Bench press" with a small "Barbell" after it: the equipment is not part of the name. Older names that do have it
/// ("Barbell Row") do not say it twice.
struct ExerciseName: View {
    let name: String
    let equipment: String?
    var size: CGFloat = 18
    var weight = Font.Weight.bold
    var quiet = Theme.muted

    var body: some View {
        if let equipment, !name.localizedCaseInsensitiveContains(equipment) {
            Text("\(Text(name).font(.dm(size, weight)))  \(Text(equipment).font(.dm(14)).foregroundStyle(quiet))")
        } else {
            Text(name).font(.dm(size, weight))
        }
    }
}
