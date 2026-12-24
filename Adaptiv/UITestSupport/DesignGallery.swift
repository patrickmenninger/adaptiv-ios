#if DEBUG
import SwiftUI

/// The design's shared parts beside each other, for a screenshot. Debug builds, in UI-test mode only.
struct DesignGallery: View {
    @State private var tab = 0
    @State private var page = "Workout"
    @State private var filter = "All"
    @State private var feeling: Int? = 4
    @State private var showsPopup = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageTop { CircleButton(icon: .more, label: "Options") {} }
                PageTitle(icon: .sportLifting, color: Theme.cLift, title: "Upper body", subtitle: "Wednesday 23 December")
                HStack(alignment: .top, spacing: 28) {
                    Stat(value: "45m", label: "active time")
                    Stat(value: "17", unit: "/ 18", label: "sets")
                    Stat(value: "5,649", unit: "kg", label: "volume")
                }
                UnderlineTabs(tabs: [(0, "Week"), (1, "Month")], selection: $tab, fills: true)
                UnderlineTabs(
                    tabs: ["Workout", "Garmin", "Insights", "Notes"].map { ($0, $0) }, selection: $page)
                FilterPills(
                    options: ["All", "Lifting", "Run", "Bike", "Swim", "Other", "Archived"].map { ($0, $0) },
                    selection: $filter)
                ChoiceBar(
                    options: [(1, "Awful"), (2, "Poor"), (3, "Okay"), (4, "Good"), (5, "Great")], selection: $feeling)
                HStack {
                    Button("Start workout") {}.buttonStyle(.pill())
                    Button("Popup") { showsPopup = true }.buttonStyle(.pill(.quiet))
                }
                icons
                Text("Barbell row").font(.dm(22, .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 90)
                    .background { BluePanel() }
                Sky().frame(height: 80)
                Button("Add exercises") {}.buttonStyle(.pill(.large))
            }
            .padding(22)
        }
        .screenBackground()
        .popup(isPresented: $showsPopup, title: "Wednesday 23", subtitle: "1 of 2 done") {
            Button("Start workout") {}.buttonStyle(.pill(.large))
        }
    }

    private var icons: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 9), spacing: 12) {
            ForEach(Icon.allCases, id: \.self) { $0.view() }
        }
        .foregroundStyle(Theme.foreground)
    }
}
#endif
