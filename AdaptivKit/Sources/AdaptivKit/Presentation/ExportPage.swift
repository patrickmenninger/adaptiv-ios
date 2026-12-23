import Foundation

// The words of the web app's Export page.

public enum ExportText {
    public static let title = "Export data"
    public static let subtitle = "CSV files of your own data."
    /// The sentence under the subtitle, around the column name that is set in monospace.
    public static let introStart = "Timestamps are UTC ISO 8601; "
    public static let introColumn = "local_date"
    public static let introEnd =
        " is the date in your profile timezone. Missing values are empty cells, never zero."
    public static let loadFailed = "Could not load the exports."
    public static let fileFailed = "The file could not be saved on this iPhone. Try again."

    public static func downloadLabel(_ title: String) -> String {
        "Download \(title) CSV"
    }
}
