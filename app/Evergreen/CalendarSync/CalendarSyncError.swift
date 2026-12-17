enum CalendarSyncError: Error {
    /// No iCloud or on-phone calendar account to put the calendar in.
    case noSource
    /// What was last written can't be read while the phone is locked.
    case locked
}
