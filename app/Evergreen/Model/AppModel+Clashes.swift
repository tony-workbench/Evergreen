import Foundation
import os

/// A meeting on a planned workout. The rules only find it and suggest a time (StandInAgent+SlotDefense.swift); it is asked
/// about on Today and in one notification, and the workout moves only on a yes. "Keep it" stands for that workout and those
/// meetings, until one of them has another time.
extension AppModel {
    /// The question on Today: the first clash that still stands.
    var openClash: MeetingClash? {
        // Read again each minute, so one whose workout has begun goes.
        _ = minute
        return clashes.first { stands($0) }
    }

    /// Whether the workout is still where the question found it, and still ahead.
    private func stands(_ clash: MeetingClash) -> Bool {
        guard let item = plan.first(where: { $0.id == clash.item }) else { return false }
        return item.slot == clash.slot && item.slot.start > now && completion(for: item) == nil
    }

    /// What a tick found: on Today, and said once each.
    func show(_ found: [MeetingClash]) {
        if clashes != found { clashes = found }
        guard onDevice, !found.isEmpty else { return }
        Task {
            // One answered meanwhile isn't said any more.
            for clash in found where stands(clash) && clashes.contains(where: { $0.id == clash.id }) { await triggers.ask(about: clash, now: now) }
        }
    }

    /// "Move": the calendar is looked at again, and the workout moves only if the time the person said yes to is still the
    /// one to suggest. Otherwise nothing moves, and Today says why.
    func moveOffMeeting(_ clash: MeetingClash) async {
        clashNote = nil
        let found = await lookForClashes()
        let noun = Activity.noun(clash.slot)
        guard let found else {
            clashNote = String(localized: "I can’t see your calendar right now, so I moved nothing.")
            return
        }
        clashes = found
        guard stands(clash), let current = found.first(where: { $0.item == clash.item }) else {
            clashNote = String(localized: "Your plan or calendar changed since I asked, so I left your \(noun) as it is.")
            return
        }
        guard current.offer == clash.offer, let to = current.proposed else {
            clashNote = String(localized: "Your calendar just changed, so I moved nothing. Here’s another look.")
            return
        }
        // Undo puts it back on the meeting, and that is an answer: it isn't asked about again.
        triggers.keep(current.keys)
        let isShorter = to.minutes < clash.slot.minutes
        record(
            AgentAction(
                id: "\(AgentAction.meetingMovePrefix)\(clash.item)-\(UUID().uuidString)", kind: isShorter ? .shrink : .move,
                planItemId: PlanEntryID(clash.item), before: clash.slot, after: to,
                reason: isShorter
                    ? String(localized: "Your calendar is busy then, so it is \(to.minutes) minutes to fit.")
                    : String(localized: "That's the nearest free time, so it stays close to when you planned it."),
                createdAt: now))
        clashes.removeAll { $0.item == clash.item }
        save()
        log("Moved your \(noun) off a meeting, as you said")
        await settleHomeDay(from: clash.slot, to: to)
        await notifier.withdraw(clash: clash.id)
        Task { await tick() }
    }

    /// "Keep it": the workout stays, and these meetings aren't asked about again.
    func keepOnMeeting(_ clash: MeetingClash) async {
        clashNote = nil
        triggers.keep(clash.keys)
        clashes.removeAll { $0.id == clash.id }
        log("Kept your \(Activity.noun(clash.slot)) beside a meeting")
        await notifier.withdraw(clash: clash.id)
    }

    /// A button on the notification. The app may just have been started by it, so the calendar is looked at first; an offer
    /// that no longer stands is not carried out.
    func answerClash(_ answer: Notifier.ClashAnswer, offer: String) async {
        openWhatWasLocked()
        guard canReadKept, let found = await lookForClashes() else { return }
        clashes = found
        let asked = found.first { $0.id == MeetingClash.id(ofOffer: offer) }
        switch answer {
        case .keep:
            if let asked { await keepOnMeeting(asked) }
        case .move:
            if let asked, asked.offer == offer {
                await moveOffMeeting(asked)
            } else {
                clashNote = String(localized: "Your plan or calendar changed since I asked, so I moved nothing.")
            }
        }
    }

    /// The clashes as the calendar is now; nil when no calendar can be looked at.
    private func lookForClashes() async -> [MeetingClash]? {
        await readCalendarEdits()
        let busy = await refreshBusy()
        guard calendarWasChecked || !onDevice else { return nil }
        triggers.settleChosen(plan: plan, busy: busy)
        return StandInAgent().tick(snapshot(busy: busy)).clashes
    }
}
