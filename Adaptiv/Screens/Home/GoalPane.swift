import AdaptivKit
import PhotosUI
import SwiftUI

/// The primary goal, swiped up from Home: its picture and the days to go, a bar for every week and what is on
/// the way. Dragging it down goes back.
struct GoalPane: View {
    /// Nil without a primary goal.
    let goalID: UUID?
    let close: () -> Void
    let drag: AnyGesture<DragGesture.Value>

    var body: some View {
        Group {
            if let goalID {
                GoalPaneContent(id: goalID, close: close, drag: drag)
                    .id(goalID)
            } else {
                NoGoal(close: close)
                    .simultaneousGesture(drag)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg.ignoresSafeArea())
    }
}

private struct NoGoal: View {
    let close: () -> Void
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Spacer()
                CircleButton(icon: .chevronDown, label: "Back to today", action: close)
            }
            Text("What are you training for?").font(.dm(28, .bold)).foregroundStyle(Theme.foreground)
            Text("With a goal, this page counts down to it and shows every week on the way.")
                .font(.dm(16)).foregroundStyle(Theme.muted)
            Button("Set a goal") { navigator.open(.newGoal) }.buttonStyle(.pill())
        }
        .padding(22)
    }
}

private struct GoalPaneContent: View {
    let id: UUID
    let close: () -> Void
    let drag: AnyGesture<DragGesture.Value>

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model: RemoteViewModel<GoalViewData>
    @State private var picked: PhotosPickerItem?
    @State private var picture: UIImage?
    @State private var hasOwn = false
    @State private var isPicking = false
    @State private var pictureFailed = false
    /// The week the finger is on, counted over all groups.
    @State private var heldWeek: Int?

    init(id: UUID, close: @escaping () -> Void, drag: AnyGesture<DragGesture.Value>) {
        self.id = id
        self.close = close
        self.drag = drag
        _model = State(initialValue: RemoteViewModel(request: ViewRequest<GoalViewData>.goal(id)))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let view = model.value {
                let page = GoalBuildPage(view)
                top(page).simultaneousGesture(drag)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        weeks(page)
                        stops(page)
                        links(view)
                    }
                    .padding(22)
                }
                .scrollIndicators(.hidden)
            } else if let error = model.state.error {
                backButton
                ErrorView(
                    title: error.title, message: error.message,
                    retry: error.isRetryable ? { Task { await load() } } : nil
                )
                .padding(22)
            } else {
                backButton
                LoadingCards(count: 3).padding(22)
            }
        }
        .task(id: loadKey) { await load() }
        .photosPicker(isPresented: $isPicking, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in if let item { Task { await use(item) } } }
        .alert("The picture could not be used.", isPresented: $pictureFailed) { Button("OK", role: .cancel) {} }
    }

    private var backButton: some View {
        HStack {
            Spacer()
            CircleButton(icon: .chevronDown, label: "Back to today", action: close)
        }
        .padding(.horizontal, 22)
        .simultaneousGesture(drag)
    }

    // MARK: - Picture

    private func top(_ page: GoalBuildPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Menu {
                    Button("Choose a picture") { isPicking = true }
                    if hasOwn { Button("Use the standard picture", role: .destructive) { removeOwn() } }
                } label: {
                    glass(.camera)
                }
                .accessibilityLabel("Change picture")
                Spacer()
                Button(action: close) { glass(.chevronDown) }
                    .accessibilityLabel("Back to today")
                    .accessibilityIdentifier("goal.close")
            }
            .buttonStyle(.plain)
            Spacer(minLength: 24)
            if let days = page.days {
                (Text(days).font(.dm(76, .light)).kerning(-3) + Text(" \(page.daysUnit)").font(.dm(20)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(page.name).font(.dm(20, .bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                if let date = page.date { Text(date).font(.dm(16, .medium)) }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .frame(height: 230)
        .background {
            ZStack {
                if let picture {
                    // In an overlay, so that a wide picture does not widen the page.
                    Color.clear.overlay { Image(uiImage: picture).resizable().scaledToFill() }
                } else {
                    Sky()
                }
                LinearGradient(
                    colors: [.black.opacity(0.18), .black.opacity(0.1), .black.opacity(0.72)], startPoint: .top,
                    endPoint: .bottom)
            }
            .clipped()
            .ignoresSafeArea(edges: .top)
        }
    }

    private func glass(_ icon: Icon) -> some View {
        icon.view(20)
            .frame(width: 44, height: 44)
            .background(Color(red: 8 / 255, green: 24 / 255, blue: 56 / 255).opacity(0.38), in: Circle())
            .contentShape(Circle())
    }

    private func showPicture() {
        picture = GoalPictures.image(id, source: model.value?.goal.image.src)
        hasOwn = GoalPictures.hasOwn(id)
    }

    private func use(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
            try GoalPictures.save(data, for: id)
            showPicture()
        } catch {
            pictureFailed = true
        }
        picked = nil
    }

    private func removeOwn() {
        do { try GoalPictures.remove(id) } catch { pictureFailed = true }
        showPicture()
    }

    // MARK: - Weeks

    @ViewBuilder private func weeks(_ page: GoalBuildPage) -> some View {
        let all = page.groups.flatMap(\.weeks)
        let read = heldWeek.flatMap { all.indices.contains($0) ? all[$0] : nil }
        SectionTitle(title: read?.name ?? "This week", detail: read?.time ?? page.thisWeek)
        if !page.groups.isEmpty {
            WeekBars(groups: page.groups, selected: $heldWeek)
                .padding(.top, 14)
            HStack(spacing: 16) {
                key("Done") { RoundedRectangle(cornerRadius: 3).fill(Theme.doneBar) }
                key("Planned") { RoundedRectangle(cornerRadius: 3).fill(Theme.planBar) }
                if page.hasUnplanned {
                    key("Not planned yet") {
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
        }
    }

    private func key<Mark: View>(_ name: String, @ViewBuilder _ mark: () -> Mark) -> some View {
        HStack(spacing: 6) {
            mark().frame(width: 10, height: 10)
            Text(name).font(.dm(13)).foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - On the way

    @ViewBuilder private func stops(_ page: GoalBuildPage) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("On the way").font(.dm(20, .bold)).foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Add a date") { navigator.open(.goal(id)) }
                .font(.dm(15, .medium))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
        }
        .padding(.top, 18)
        if page.stops.isEmpty {
            Text("Races and tests before your goal show here.").font(.dm(15)).foregroundStyle(Theme.muted)
        }
        ForEach(page.stops) { stop in
            HStack(spacing: 18) {
                Text(stop.date).font(.dm(15)).foregroundStyle(Theme.muted).frame(minWidth: 52, alignment: .leading)
                Text(stop.name).font(.dm(16, .semibold)).foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(stop.remaining).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            .frame(minHeight: 48)
            .accessibilityElement(children: .combine)
            Hairline()
        }
        if let plannedTo = page.plannedTo {
            HStack {
                Button("Plan the next week") { navigator.openCalendar() }
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                Spacer()
                Text(plannedTo).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            .frame(minHeight: 48)
        }
    }

    /// Everything else about goals has a page of its own.
    private func links(_ view: GoalViewData) -> some View {
        HStack {
            Button(view.plan == nil ? "Edit, or plan with your coach" : "Goal and plan") { navigator.open(.goal(id)) }
                .accessibilityIdentifier("goal.details")
            Spacer()
            Button("All goals") { navigator.open(.goals) }
        }
        .font(.dm(15, .medium))
        .foregroundStyle(Theme.structureText)
        .frame(minHeight: 44)
        .padding(.top, 10)
    }

    // MARK: - Loading

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, api: dependencies.api)
        showPicture()
    }
}

/// A bar for every week up to the goal, grouped by phase or month: done over planned, a dashed outline where
/// nothing is planned yet.
struct WeekBars: View {
    let groups: [GoalBuildPage.Group]
    @Binding var selected: Int?
    var height: CGFloat = 120
    var showsLabels = true

    var body: some View {
        let count = max(groups.reduce(0) { $0 + $1.weeks.count }, 1)
        GeometryReader { proxy in
            let (width, gap, groupGap) = sizes(proxy.size.width)
            HStack(alignment: .bottom, spacing: groupGap) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .bottom, spacing: gap) {
                            ForEach(group.weeks) { week in
                                bar(week).frame(width: width)
                                    .opacity(held == nil || held == week.id ? 1 : 0.4)
                            }
                        }
                        .frame(height: height, alignment: .bottom)
                        if showsLabels {
                            Rectangle().fill(group.isCurrent ? Theme.structureText : Theme.line).frame(height: 2)
                            Text(group.label)
                                .font(.dm(13, group.isCurrent ? .bold : .regular))
                                .foregroundStyle(group.isCurrent ? Theme.foreground : Theme.muted)
                                .lineLimit(1)
                                .fixedSize()
                                .frame(width: 0, alignment: .leading)
                                // A short phase has no room for its name beside the next one's.
                                .opacity(fits(group, width: width, gap: gap) ? 1 : 0)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .frame(height: height + (showsLabels ? 30 : 0))
        .holdToRead($selected) { point, size in week(at: point.x, width: size.width) }
        .accessibilityElement()
        .accessibilityLabel("Planned and done time for \(count) weeks")
    }

    private var held: CalendarDate? {
        let all = groups.flatMap(\.weeks)
        return selected.flatMap { all.indices.contains($0) ? all[$0].id : nil }
    }

    private func sizes(_ room: CGFloat) -> (width: CGFloat, gap: CGFloat, groupGap: CGFloat) {
        let count = max(groups.reduce(0) { $0 + $1.weeks.count }, 1)
        let gap: CGFloat = count > 30 ? 1.5 : 3
        let groupGap: CGFloat = groups.count > 1 ? 7 : 0
        let bars = room - gap * CGFloat(count - groups.count) - groupGap * CGFloat(groups.count - 1)
        return (min(max(bars / CGFloat(count), 1), 26), gap, groupGap)
    }

    /// The week whose bar is nearest.
    private func week(at x: CGFloat, width room: CGFloat) -> Int? {
        let (width, gap, groupGap) = sizes(room)
        var middles: [CGFloat] = []
        var start: CGFloat = 0
        for group in groups where !group.weeks.isEmpty {
            for place in group.weeks.indices { middles.append(start + CGFloat(place) * (width + gap) + width / 2) }
            start += CGFloat(group.weeks.count) * (width + gap) - gap + groupGap
        }
        return middles.indices.min { abs(middles[$0] - x) < abs(middles[$1] - x) }
    }

    private func fits(_ group: GoalBuildPage.Group, width: CGFloat, gap: CGFloat) -> Bool {
        group.isCurrent || CGFloat(group.label.count) * 7 <= CGFloat(group.weeks.count) * (width + gap) + 6
    }

    @ViewBuilder private func bar(_ week: GoalBuildPage.Week) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if let planned = week.planned {
            let tall = max(planned, week.done)
            shape.fill(week.isCurrent ? Theme.heat2 : Theme.planBar)
                .frame(height: max(height * tall, 3))
                .overlay(alignment: .bottom) {
                    shape.fill(Theme.doneBar).frame(height: height * week.done)
                }
        } else if week.done > 0 {
            shape.fill(Theme.doneBar).frame(height: max(height * week.done, 3))
        } else {
            shape.strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1, dash: [2, 2])).frame(height: 24)
        }
    }
}
