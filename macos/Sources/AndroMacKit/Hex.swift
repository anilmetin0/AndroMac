private let hexDigits = Array("0123456789abcdef".utf8)

extension Sequence where Element == UInt8 {
    package var lowercaseHex: String {
        var bytes = [UInt8]()
        bytes.reserveCapacity(underestimatedCount * 2)
        for byte in self {
            bytes.append(hexDigits[Int(byte >> 4)])
            bytes.append(hexDigits[Int(byte & 15)])
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
