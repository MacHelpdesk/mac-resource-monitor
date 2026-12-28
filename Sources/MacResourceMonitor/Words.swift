import Foundation

/// Numbers in words.
enum Words {
    static func size(_ bytes: Double) -> String {
        let megabytes = bytes / 1_048_576
        return megabytes < 1000 ? "\(Int(megabytes.rounded())) MB" : (megabytes / 1024).formatted(.number.precision(.fractionLength(1))) + " GB"
    }
    static func gigabytes(_ bytes: Double) -> String { (bytes / 1_073_741_824).formatted(.number.precision(.fractionLength(0...1))) }
    /// Always with one digit after the point, so that it does not jump.
    static func steadyGigabytes(_ bytes: Double) -> String { (bytes / 1_073_741_824).formatted(.number.precision(.fractionLength(1)).grouping(.never)) }
    static func percent(_ part: Double) -> String { "\(Int((part * 100).rounded()))%" }
    static func cores(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
    /// What works a little is not told as nothing.
    static func smallCores(_ value: Double) -> String { value > 0 && value < 0.05 ? "不到 0.1 核" : "\(cores(value)) 核" }
    static func time(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes) 分鐘" }
        return minutes < 1440 ? "\(minutes / 60) 小時 \(minutes % 60) 分" : "\(minutes / 1440) 天 \(minutes % 1440 / 60) 小時"
    }
}
