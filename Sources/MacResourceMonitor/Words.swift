import Foundation

/// Numbers in words.
enum Words {
    static func size(_ bytes: Double) -> String {
        let megabytes = bytes / 1_048_576
        return megabytes < 1000 ? "\(Int(megabytes.rounded())) MB" : (megabytes / 1024).formatted(.number.precision(.fractionLength(1))) + " GB"
    }
    static func cores(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
    static func time(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes) 分鐘" }
        return minutes < 1440 ? "\(minutes / 60) 小時 \(minutes % 60) 分" : "\(minutes / 1440) 天 \(minutes % 1440 / 60) 小時"
    }
}
