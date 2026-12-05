import CommonCrypto
import Darwin
import Foundation
import Testing

@testable import TagWriter

/// A hasher fed a file in several reads, its buffer kept between them (ADR 0234), gives the
/// digests of the whole file and of its payload that one pass over the bytes gives.
@Test func aFileHashedInPartsHashesAsAWhole() throws {
    let bytes = (0..<9_000_000).map { UInt8(truncatingIfNeeded: $0 &* 2_654_435_761 >> 13) }
    let url = scratchFolder().appendingPathComponent("hashed")
    try Data(bytes).write(to: url)
    let payload = [1_000..<5_000_000, 6_000_000..<8_999_000]
    let descriptor = open(url.path, O_RDONLY)
    try #require(descriptor >= 0)
    defer { close(descriptor) }
    var hasher = FileHasher(payload: payload)
    for end in [10, 4_194_304, 4_194_400, 8_500_000] {
        try hasher.hash(descriptor, upTo: end, url.path, faults: WriteFaults())
    }
    try hasher.hash(descriptor, upTo: nil, url.path, faults: WriteFaults())
    let hashes = hasher.finish()
    #expect(hashes.full == digest(bytes[...]))
    #expect(hashes.payload == digest(bytes[payload[0]] + bytes[payload[1]]))
    #expect(try fileHashes(url.path, payload: payload, faults: WriteFaults()) == hashes)
}

private func digest(_ bytes: ArraySlice<UInt8>) -> [UInt8] {
    var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
    _ = bytes.withUnsafeBytes { CC_SHA256($0.baseAddress, CC_LONG($0.count), &digest) }
    return digest
}
