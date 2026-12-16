import Foundation

/// Argon2 version 1.3 (RFC 9106), which PuTTY uses to turn a passphrase into a key. macOS has no
/// implementation of its own. Lanes are filled one after another, which gives the same result.
public enum Argon2 {
    public enum Variant: UInt32, Sendable {
        case d = 0, i = 1, id = 2
    }

    /// - Parameters:
    ///   - memory: In KiB. At least 8 for each lane.
    public static func hash(
        _ variant: Variant, password: Data, salt: Data, secret: Data = Data(), associated: Data = Data(),
        memory: Int, passes: Int, parallelism: Int, length: Int
    ) -> Data {
        precondition(parallelism > 0 && passes > 0 && length >= 4 && memory >= 8 * parallelism)
        let segment = memory / (4 * parallelism)
        let lane = segment * 4
        let total = lane * parallelism

        var seed = Data()
        for value in [parallelism, length, memory, passes, 0x13, Int(variant.rawValue)] { seed += word(value) }
        for field in [password, salt, secret, associated] { seed += word(field.count) + field }
        let start = Blake2b.hash(seed, length: 64)

        let words = 128
        let blocks = UnsafeMutablePointer<UInt64>.allocate(capacity: total * words)
        blocks.initialize(repeating: 0, count: total * words)
        // Two scratch blocks for mixing; then zeroes, the counter block and the addresses made from it.
        let scratch = UnsafeMutablePointer<UInt64>.allocate(capacity: 5 * words)
        scratch.initialize(repeating: 0, count: 5 * words)
        defer {
            // These hold material the key is derived from.
            memset_s(blocks, total * words * 8, 0, total * words * 8)
            memset_s(scratch, 5 * words * 8, 0, 5 * words * 8)
            blocks.deallocate()
            scratch.deallocate()
        }
        let zero = scratch + 2 * words, counter = scratch + 3 * words, addresses = scratch + 4 * words

        for laneIndex in 0..<parallelism {
            for column in 0..<2 {
                let bytes = longHash(start + word(column) + word(laneIndex), length: 1024)
                let block = blocks + (laneIndex * lane + column) * words
                bytes.withUnsafeBytes { raw in
                    for i in 0..<words {
                        block[i] = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: i * 8, as: UInt64.self))
                    }
                }
            }
        }

        for pass in 0..<passes {
            for slice in 0..<4 {
                let independent = variant == .i || (variant == .id && pass == 0 && slice < 2)
                for laneIndex in 0..<parallelism {
                    if independent {
                        let inputs = [pass, laneIndex, slice, total, passes, Int(variant.rawValue), 0]
                        for (i, value) in inputs.enumerated() { counter[i] = UInt64(value) }
                    }
                    let first = pass == 0 && slice == 0 ? 2 : 0
                    for index in first..<max(first, segment) {
                        let column = slice * segment + index
                        let current = blocks + (laneIndex * lane + column) * words
                        let previous = blocks + (laneIndex * lane + (column == 0 ? lane - 1 : column - 1)) * words

                        let random: UInt64
                        if independent {
                            if index == first || index % words == 0 {
                                counter[6] += 1
                                mix(zero, counter, into: addresses, adding: false, scratch)
                                mix(zero, addresses, into: addresses, adding: false, scratch)
                            }
                            random = addresses[index % words]
                        } else {
                            random = previous[0]
                        }

                        let firstSlice = pass == 0 && slice == 0
                        let otherLane = firstSlice ? laneIndex : Int((random >> 32) % UInt64(parallelism))
                        let finished = pass == 0 ? slice * segment : lane - segment
                        let area = otherLane == laneIndex ? finished + index - 1 : finished - (index == 0 ? 1 : 0)
                        let low = random & 0xffff_ffff
                        let skewed = (UInt64(area) * ((low * low) >> 32)) >> 32
                        let origin = pass == 0 || slice == 3 ? 0 : (slice + 1) * segment
                        let chosen = (origin + area - 1 - Int(skewed)) % lane
                        mix(previous, blocks + (otherLane * lane + chosen) * words, into: current, adding: pass > 0, scratch)
                    }
                }
            }
        }

        let last = blocks + (lane - 1) * words
        for laneIndex in 1..<max(1, parallelism) {
            let other = blocks + (laneIndex * lane + lane - 1) * words
            for i in 0..<words { last[i] ^= other[i] }
        }
        var final = Data(capacity: 1024)
        for i in 0..<words { withUnsafeBytes(of: last[i].littleEndian) { final.append(contentsOf: $0) } }
        return longHash(final, length: length)
    }

    private static func word(_ value: Int) -> Data {
        withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) }
    }

    /// The variable-length hash the RFC calls H'.
    private static func longHash(_ input: Data, length: Int) -> Data {
        let prefixed = word(length) + input
        if length <= 64 { return Blake2b.hash(prefixed, length: length) }
        var output = Data()
        var block = Blake2b.hash(prefixed, length: 64)
        while length - output.count > 64 {
            output += block.prefix(32)
            let remaining = length - output.count
            block = Blake2b.hash(block, length: min(64, remaining))
        }
        return output + block
    }

    /// The compression function G. `output` may be one of the inputs.
    private static func mix(
        _ x: UnsafeMutablePointer<UInt64>, _ y: UnsafeMutablePointer<UInt64>,
        into output: UnsafeMutablePointer<UInt64>, adding: Bool, _ scratch: UnsafeMutablePointer<UInt64>
    ) {
        let r = scratch, z = scratch + 128
        for i in 0..<128 {
            r[i] = x[i] ^ y[i]
            z[i] = r[i]
        }
        for row in 0..<8 { permute(z + row * 16, pair: 2) }
        for column in 0..<8 { permute(z + column * 2, pair: 16) }
        if adding {
            for i in 0..<128 { output[i] ^= r[i] ^ z[i] }
        } else {
            for i in 0..<128 { output[i] = r[i] ^ z[i] }
        }
    }

    /// The permutation P over sixteen words, stored as eight pairs that are `pair` words apart.
    @inline(__always)
    private static func permute(_ v: UnsafeMutablePointer<UInt64>, pair: Int) {
        @inline(__always) func at(_ i: Int) -> Int { (i >> 1) * pair + (i & 1) }
        @inline(__always) func add(_ a: UInt64, _ b: UInt64) -> UInt64 {
            a &+ b &+ 2 &* (a & 0xffff_ffff) &* (b & 0xffff_ffff)
        }
        @inline(__always) func turn(_ x: UInt64, _ n: UInt64) -> UInt64 { x >> n | x << (64 - n) }
        @inline(__always) func quarter(_ ia: Int, _ ib: Int, _ ic: Int, _ id: Int) {
            var a = v[at(ia)], b = v[at(ib)], c = v[at(ic)], d = v[at(id)]
            a = add(a, b); d = turn(d ^ a, 32)
            c = add(c, d); b = turn(b ^ c, 24)
            a = add(a, b); d = turn(d ^ a, 16)
            c = add(c, d); b = turn(b ^ c, 63)
            v[at(ia)] = a; v[at(ib)] = b; v[at(ic)] = c; v[at(id)] = d
        }
        quarter(0, 4, 8, 12); quarter(1, 5, 9, 13); quarter(2, 6, 10, 14); quarter(3, 7, 11, 15)
        quarter(0, 5, 10, 15); quarter(1, 6, 11, 12); quarter(2, 7, 8, 13); quarter(3, 4, 9, 14)
    }
}

/// BLAKE2b without a key (RFC 7693). Argon2 is built on it.
enum Blake2b {
    private static let iv: [UInt64] = [
        0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
        0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179,
    ]
    private static let sigma: [[Int]] = [
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
        [14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3],
        [11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4],
        [7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8],
        [9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13],
        [2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9],
        [12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11],
        [13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10],
        [6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5],
        [10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0],
    ]

    static func hash(_ input: Data, length: Int) -> Data {
        precondition((1...64).contains(length))
        var h = iv
        h[0] ^= 0x0101_0000 ^ UInt64(length)
        let bytes = [UInt8](input)
        var offset = 0
        repeat {
            let end = min(offset + 128, bytes.count)
            var m = [UInt64](repeating: 0, count: 16)
            for i in offset..<end { m[(i - offset) / 8] |= UInt64(bytes[i]) << UInt64((i - offset) % 8 * 8) }
            offset = end

            var v = h + iv
            v[12] ^= UInt64(end)
            if end == bytes.count { v[14] = ~v[14] }
            func quarter(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ x: UInt64, _ y: UInt64) {
                func turn(_ x: UInt64, _ n: UInt64) -> UInt64 { x >> n | x << (64 - n) }
                v[a] = v[a] &+ v[b] &+ x; v[d] = turn(v[d] ^ v[a], 32)
                v[c] = v[c] &+ v[d]; v[b] = turn(v[b] ^ v[c], 24)
                v[a] = v[a] &+ v[b] &+ y; v[d] = turn(v[d] ^ v[a], 16)
                v[c] = v[c] &+ v[d]; v[b] = turn(v[b] ^ v[c], 63)
            }
            for round in 0..<12 {
                let s = sigma[round % 10]
                quarter(0, 4, 8, 12, m[s[0]], m[s[1]]); quarter(1, 5, 9, 13, m[s[2]], m[s[3]])
                quarter(2, 6, 10, 14, m[s[4]], m[s[5]]); quarter(3, 7, 11, 15, m[s[6]], m[s[7]])
                quarter(0, 5, 10, 15, m[s[8]], m[s[9]]); quarter(1, 6, 11, 12, m[s[10]], m[s[11]])
                quarter(2, 7, 8, 13, m[s[12]], m[s[13]]); quarter(3, 4, 9, 14, m[s[14]], m[s[15]])
            }
            for i in 0..<8 { h[i] ^= v[i] ^ v[i + 8] }
        } while offset < bytes.count
        var output = Data()
        for value in h { withUnsafeBytes(of: value.littleEndian) { output.append(contentsOf: $0) } }
        return output.prefix(length)
    }
}
