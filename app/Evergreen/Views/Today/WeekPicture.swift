import SwiftUI

/// The week as one picture: seven days side by side, today first. A session
/// the person added is a small picture of its hour's sky; a suggested one is a
/// dashed frame with a plus, and tapping it adds it (press and hold for "Not
/// now" and "Why"). Under them each day's events on the person's own calendars
/// are grey bars at their hours.
struct WeekPicture: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var why: WeekPlan.Session?
    @State private var adding: Set<String> = []

    /// A day's block: room for its sky and two short lines, in this picture only.
    static let blockHeight: CGFloat = 56
    /// The sky part of a block; its words are on the hill under it. A little over half, so both read.
    private static let skyHeight: CGFloat = 30
    /// The grey square that says what the grey bars are: about as tall as the footnote beside it.
    private static let swatch: CGFloat = 14

    struct Block: Identifiable, Equatable {
        enum Kind: Equatable { case added, done, missed, suggested }

        var id: String
        var kind: Kind
        /// "Run"
        var title: String
        /// "7 AM", "7:30 AM", "6 PM"
        var time: String
        var start: Date
        /// Stands in for a name too long for a narrow day.
        var symbol = Activity.symbol("")
    }

    /// The picture's seven days: today and the six after it. The day letters, the blocks and the week's counts all
    /// start here, so they can't fall out of step.
    static let dayCount = WeekStrip.dayCount
    /// This many blocks at one time make it the week's usual time, said once.
    private static let sharedCount = 2

    static func firstDay(now: Date, calendar: Calendar) -> Date { calendar.startOfDay(for: now) }

    /// "S M T W T F S" under the columns, from the same first day as the blocks.
    static func letters(now: Date, calendar: Calendar) -> [String] {
        WeekStrip.letters(from: firstDay(now: now, calendar: calendar), calendar: calendar)
    }

    /// Each of the seven days from today with its blocks in time order.
    static func days(plan: [PlanItem], suggestions: [WeekPlan.Session], state: (PlanItem) -> Block.Kind, now: Date, calendar: Calendar) -> [[Block]] {
        let today = firstDay(now: now, calendar: calendar)
        return (0..<dayCount).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            func time(_ date: Date) -> String { SuggestionWords.time(date, calendar) }
            let added = plan.filter { calendar.isDate($0.slot.start, inSameDayAs: day) }.map {
                Block(
                    id: $0.id, kind: state($0), title: Activity.title($0.slot), time: time($0.slot.start), start: $0.slot.start,
                    symbol: Activity.symbol($0.slot.activityType))
            }
            let suggested = suggestions.compactMap { session -> Block? in
                guard let slot = session.after, calendar.isDate(slot.start, inSameDayAs: day) else { return nil }
                return Block(
                    id: session.id, kind: .suggested, title: Activity.title(slot), time: time(slot.start), start: slot.start,
                    symbol: Activity.symbol(slot.activityType))
            }
            return (added + suggested).sorted { $0.start < $1.start }
        }
    }

    var body: some View {
        let days = Self.days(
            plan: model.plan, suggestions: model.openSuggestions,
            state: model.blockKind,
            now: model.now, calendar: model.calendar)
        let letters = Self.letters(now: model.now, calendar: model.calendar)
        let common = Self.commonTime(days)
        let rows = max(1, days.map(\.count).max() ?? 1)
        let busy = busyDays
        let hasBusy = busy.contains { !$0.isEmpty }
        VStack(alignment: .leading, spacing: Theme.sm) {
            columns(days, letters: letters, common: common, rows: rows, busy: hasBusy ? busy : nil)
            footer(days, common: common, hasBusy: hasBusy)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Theme.changeSeconds), value: days)
        .sheet(item: $why) { BasesSheet(session: $0) }
    }

    /// The person's own events on each of the seven days.
    private var busyDays: [[ClosedRange<Double>]] {
        let today = Self.firstDay(now: model.now, calendar: model.calendar)
        return (0..<Self.dayCount).map { offset in
            let day = model.calendar.date(byAdding: .day, value: offset, to: today) ?? today
            return WeekBusyStrip.spans(model.busyNow, on: day, calendar: model.calendar)
        }
    }

    private func columns(_ days: [[Block]], letters: [String], common: String?, rows: Int, busy: [[ClosedRange<Double>]]?) -> some View {
        HStack(alignment: .top, spacing: Theme.xs) {
            ForEach(Array(days.enumerated()), id: \.offset) { offset, blocks in
                VStack(spacing: Theme.xs) {
                    ForEach(blocks) { block in view(block, common: common) }
                    // Every column is as tall as the fullest, so the baseline is one line.
                    if blocks.count < rows { Spacer(minLength: 0).frame(height: CGFloat(rows - blocks.count) * (Self.blockHeight + Theme.xs) - Theme.xs) }
                    if let busy {
                        WeekBusyStrip(spans: busy[offset])
                            .accessibilityElement()
                            .accessibilityLabel("\(Self.dayName(offset, now: model.now, calendar: model.calendar)): \(busy[offset].count) on your calendar")
                    }
                    Rectangle().fill(offset == 0 ? Theme.text : Theme.rule).frame(height: offset == 0 ? Theme.xxs : Theme.borderWidth)
                    Text(letters[offset])
                        .font(.footnote.weight(offset == 0 ? .semibold : .regular))
                        .foregroundStyle(offset == 0 ? Theme.text : Theme.textMuted)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The time most blocks share, said once (a block says its time only when it differs), and what the grey bars are.
    @ViewBuilder private func footer(_ days: [[Block]], common: String?, hasBusy: Bool) -> some View {
        if common != nil || hasBusy {
            HStack(spacing: Theme.sm) {
                if let common { (days.flatMap(\.self).allSatisfy { $0.time == common } ? Text("All at \(common)") : Text("Most at \(common)")) }
                Spacer(minLength: 0)
                if hasBusy {
                    RoundedRectangle(cornerRadius: Theme.radiusMark, style: .continuous).fill(Theme.rule).frame(width: Self.swatch, height: Self.swatch)
                        .accessibilityHidden(true)
                    Text("Your calendar")
                }
            }
            .font(.footnote)
            .foregroundStyle(Theme.textMuted)
        }
    }

    private static func dayName(_ offset: Int, now: Date, calendar: Calendar) -> String {
        let today = firstDay(now: now, calendar: calendar)
        return SuggestionWords.weekday(calendar.date(byAdding: .day, value: offset, to: today) ?? today, calendar)
    }

    /// The sessions on the plan in the picture's seven days, and how many of them are done: the solid blocks, so the
    /// sentence beside the buddy counts exactly what the picture draws. A suggestion is not planned until it is added.
    static func counts(plan: [PlanItem], state: (PlanItem) -> Block.Kind, now: Date, calendar: Calendar) -> (planned: Int, done: Int) {
        let blocks = days(plan: plan, suggestions: [], state: state, now: now, calendar: calendar).flatMap(\.self)
        return (blocks.count, blocks.filter { $0.kind == .done }.count)
    }

    /// The time most of the week's blocks share, when at least two do.
    static func commonTime(_ days: [[Block]]) -> String? {
        let counts = Dictionary(grouping: days.flatMap(\.self), by: \.time).mapValues(\.count)
        guard let most = counts.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), most.value >= sharedCount else { return nil }
        return most.key
    }

    @ViewBuilder
    private func view(_ block: Block, common: String?) -> some View {
        if block.kind == .suggested, let session = model.openSuggestions.first(where: { $0.id == block.id }) {
            suggested(block, session, common: common)
        } else {
            onPlan(block, common: common)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(block))
        }
    }

    /// "Run at 7 AM, on your plan"
    private func spoken(_ block: Block) -> Text {
        switch block.kind {
        case .done: Text("\(block.title) at \(block.time), done")
        case .missed: Text("\(block.title) at \(block.time), missed")
        case .added, .suggested: Text("\(block.title) at \(block.time), on your plan")
        }
    }

    private static let shape = RoundedRectangle(cornerRadius: Theme.radiusBlock, style: .continuous)

    /// The name, and the time only when it isn't the one most blocks share.
    private func words(_ block: Block, common: String?) -> some View {
        VStack(spacing: 0) {
            // Whole, smaller, or as its symbol: never cut off.
            ViewThatFits(in: .horizontal) {
                Text(block.title).font(.caption.weight(.semibold))
                Text(block.title).font(.caption2.weight(.semibold))
                Image(systemName: block.symbol).font(.body.weight(.semibold))
            }
            .lineLimit(1)
            if block.time != common { Text(block.time).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(Theme.smallestWordScale) }
        }
        .padding(.horizontal, Theme.xxs)
    }

    /// A suggestion: an empty frame with a plus, which fills with its sky once it is added.
    private func suggested(_ block: Block, _ session: WeekPlan.Session, common: String?) -> some View {
        Button {
            adding.insert(block.id)
            Task {
                await model.accept(session)
                adding.remove(block.id)
            }
        } label: {
            VStack(spacing: Theme.xxs) {
                Image(systemName: "plus").font(.caption.weight(.bold)).foregroundStyle(Theme.accent).accessibilityHidden(true)
                words(block, common: common).foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, minHeight: Self.blockHeight)
            .overlay { Self.shape.strokeBorder(Theme.controlBorder, style: StrokeStyle(lineWidth: Theme.borderWidth, dash: Theme.dash)) }
            .contentShape(Self.shape)
            .opacity(adding.contains(block.id) ? Theme.dimmedOpacity : 1)
        }
        .buttonStyle(RowPressStyle())
        .contextMenu {
            Button("Not now") { Task { await model.decline(session) } }
            Button("Why") { why = session }
        }
        .accessibilityLabel("Suggested: \(SuggestionWords.headline(session))")
        .accessibilityHint("Adds it to your plan. Press and hold for Not now and Why")
    }

    /// On the plan: its hour's sky over the near hill, which carries the words. A missed one has lost its colour.
    @ViewBuilder private func onPlan(_ block: Block, common: String?) -> some View {
        if block.kind == .missed {
            words(block, common: common)
                .foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity, minHeight: Self.blockHeight)
                .background(Theme.rule, in: Self.shape)
        } else {
            let sky = Sky.at(block.start, calendar: model.calendar)
            VStack(spacing: 0) {
                SkyPicture(sky: sky, picture: Self.skyHeight)
                    .frame(height: Self.skyHeight)
                    .overlay {
                        if block.kind == .done {
                            Image(systemName: "checkmark.circle.fill").font(.body.weight(.bold)).foregroundStyle(Theme.surface, Theme.success)
                        }
                    }
                words(block, common: common)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: Self.blockHeight - Self.skyHeight)
                    .background(sky.wordHill(dark: scheme == .dark))
            }
            .clipShape(Self.shape)
        }
    }
}
