import Foundation

/// Which sky Today's scene shows: the hour of the workout on screen, and the hour now when it is about none.
extension AppModel {
    func sky(for date: Date?) -> Sky { .at(date ?? now, calendar: calendar) }
}
