import CoreFoundation
import Foundation

public enum VolumeDescriptionParser {
    public static func string(from value: Any?) -> String {
        if let value = value as? String {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let value = value as? UUID {
            return value.uuidString
        }
        if let value = value as? NSUUID {
            return value.uuidString
        }
        guard let value else { return "" }

        let coreFoundationValue = value as CFTypeRef
        if CFGetTypeID(coreFoundationValue) == CFUUIDGetTypeID() {
            let uuid = unsafeBitCast(coreFoundationValue, to: CFUUID.self)
            return CFUUIDCreateString(kCFAllocatorDefault, uuid) as String
        }

        return String(describing: value)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
