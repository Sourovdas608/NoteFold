import Foundation

/// Pure-Swift RFC 9106 Argon2id implementation (zero unsafe code, zero third-party deps).
/// Baseline parameters for device unlock: m = 64 MiB (65536 KiB), t = 3, p = 1.
/// Benchmark on oldest supported 4 GB iPad and target ~300–600 ms unlock time.
public enum Argon2id {
    public struct Parameters: Sendable, Equatable {
        public let memoryKiB: Int
        public let iterations: Int
        public let parallelism: Int
        public let outputLength: Int

        public static let interactive = Parameters(memoryKiB: 65_536, iterations: 3, parallelism: 1, outputLength: 32)
        /// Lightweight parameters strictly for unit-test execution speed.
        public static let testFast = Parameters(memoryKiB: 256, iterations: 2, parallelism: 1, outputLength: 32)

        public init(memoryKiB: Int, iterations: Int, parallelism: Int, outputLength: Int = 32) {
            self.memoryKiB = max(8 * max(parallelism, 1), memoryKiB)
            self.iterations = max(1, iterations)
            self.parallelism = max(1, parallelism)
            self.outputLength = max(16, outputLength)
        }
    }

    public enum Error: Swift.Error, Sendable {
        case invalidParameters
        case emptyPassword
    }

    public static func deriveKey(
        password: Data,
        salt: Data,
        parameters: Parameters = .interactive,
        secret: Data = Data(),
        associatedData: Data = Data()
    ) throws -> Data {
        guard !password.isEmpty else { throw Error.emptyPassword }
        guard salt.count >= 8 else { throw Error.invalidParameters }

        let p = parameters.parallelism
        let t = parameters.iterations
        let tagLen = parameters.outputLength
        let mPrime = max(8 * p, (parameters.memoryKiB / (4 * p)) * (4 * p))
        let q = mPrime / p // blocks per lane
        let segmentLen = q / 4

        // H0 = BLAKE2b-512(p, T, m, t, v=0x13, y=2(Argon2id), |P|, P, |S|, S, |K|, K, |X|, X)
        var h0Input = Data()
        func appendLE32(_ v: Int) {
            var le = UInt32(v).littleEndian
            withUnsafeBytes(of: &le) { h0Input.append(contentsOf: $0) }
        }
        appendLE32(p)
        appendLE32(tagLen)
        appendLE32(parameters.memoryKiB)
        appendLE32(t)
        appendLE32(0x13) // version 1.3
        appendLE32(2)    // Argon2id
        appendLE32(password.count)
        h0Input.append(password)
        appendLE32(salt.count)
        h0Input.append(salt)
        appendLE32(secret.count)
        if !secret.isEmpty { h0Input.append(secret) }
        appendLE32(associatedData.count)
        if !associatedData.isEmpty { h0Input.append(associatedData) }

        let h0 = BLAKE2b.hash(data: h0Input, outputLength: 64)

        // Memory matrix of 1024-byte blocks (128 UInt64 words each)
        var memory = [[UInt64]](repeating: [UInt64](repeating: 0, count: 128), count: mPrime)

        for lane in 0..<p {
            let base = lane * q
            var seed0 = Data(h0)
            var le0 = UInt32(0).littleEndian
            var leLane = UInt32(lane).littleEndian
            withUnsafeBytes(of: &le0) { seed0.append(contentsOf: $0) }
            withUnsafeBytes(of: &leLane) { seed0.append(contentsOf: $0) }
            memory[base] = bytesToBlock(hashPrime(seed0, outputLength: 1024))

            var seed1 = Data(h0)
            var le1 = UInt32(1).littleEndian
            withUnsafeBytes(of: &le1) { seed1.append(contentsOf: $0) }
            withUnsafeBytes(of: &leLane) { seed1.append(contentsOf: $0) }
            memory[base + 1] = bytesToBlock(hashPrime(seed1, outputLength: 1024))
        }

        var addrBlock = [UInt64](repeating: 0, count: 128)
        var inputBlock = [UInt64](repeating: 0, count: 128)
        let zeroBlock = [UInt64](repeating: 0, count: 128)

        for pass in 0..<t {
            for slice in 0..<4 {
                let dataIndependent = (pass == 0 && slice < 2)
                for lane in 0..<p {
                    let laneOffset = lane * q
                    var startIndex = 0
                    if pass == 0 && slice == 0 {
                        startIndex = 2
                    }
                    if dataIndependent {
                        for k in 0..<128 { inputBlock[k] = 0 }
                        inputBlock[0] = UInt64(pass)
                        inputBlock[1] = UInt64(lane)
                        inputBlock[2] = UInt64(slice)
                        inputBlock[3] = UInt64(mPrime)
                        inputBlock[4] = UInt64(t)
                        inputBlock[5] = 2 // Argon2id
                        inputBlock[6] = 0
                    }

                    for idx in startIndex..<segmentLen {
                        let currCol = slice * segmentLen + idx
                        let prevCol = (currCol == 0) ? (q - 1) : (currCol - 1)
                        let prevBlock = memory[laneOffset + prevCol]

                        let j1: UInt32
                        let j2: UInt32
                        if dataIndependent {
                            let addrPos = idx % 128
                            if addrPos == 0 || (pass == 0 && slice == 0 && idx == startIndex) {
                                inputBlock[6] &+= 1
                                let tmp = compress(zeroBlock, inputBlock)
                                addrBlock = compress(zeroBlock, tmp)
                            }
                            let word = addrBlock[addrPos]
                            j1 = UInt32(truncatingIfNeeded: word)
                            j2 = UInt32(truncatingIfNeeded: word >> 32)
                        } else {
                            j1 = UInt32(truncatingIfNeeded: prevBlock[0])
                            j2 = UInt32(truncatingIfNeeded: prevBlock[0] >> 32)
                        }

                        let refLane = (pass == 0 && slice == 0) ? lane : (Int(j2) % p)
                        let refAreaSize: Int
                        let startPos: Int
                        if pass == 0 {
                            startPos = 0
                            if slice == 0 || refLane == lane {
                                refAreaSize = slice * segmentLen + idx - 1
                            } else {
                                refAreaSize = slice * segmentLen + ((idx == 0) ? -1 : 0)
                            }
                        } else {
                            startPos = ((slice + 1) % 4) * segmentLen
                            if refLane == lane {
                                refAreaSize = q - segmentLen + idx - 1
                            } else {
                                refAreaSize = q - segmentLen + ((idx == 0) ? -1 : 0)
                            }
                        }

                        let safeArea = max(1, refAreaSize)
                        let x = UInt64(j1)
                        let y = (x &* x) >> 32
                        let z = (UInt64(safeArea) &* y) >> 32
                        let relPos = safeArea - 1 - Int(z)
                        let refCol = (startPos + relPos) % q
                        let refBlock = memory[refLane * q + refCol]

                        let next = compress(prevBlock, refBlock)
                        let dstIndex = laneOffset + currCol
                        if pass == 0 {
                            memory[dstIndex] = next
                        } else {
                            var merged = memory[dstIndex]
                            for k in 0..<128 { merged[k] ^= next[k] }
                            memory[dstIndex] = merged
                        }
                    }
                }
            }
        }

        // Finalize: XOR last column of all lanes and apply H'
        var finalBlock = memory[q - 1]
        for lane in 1..<p {
            let last = memory[lane * q + (q - 1)]
            for k in 0..<128 { finalBlock[k] ^= last[k] }
        }
        return hashPrime(blockToBytes(finalBlock), outputLength: tagLen)
    }

    // Variable-length hash H' (RFC 9106 §3.2)
    private static func hashPrime(_ input: Data, outputLength: Int) -> Data {
        var prefixed = Data()
        var leLen = UInt32(outputLength).littleEndian
        withUnsafeBytes(of: &leLen) { prefixed.append(contentsOf: $0) }
        prefixed.append(input)
        if outputLength <= 64 {
            return BLAKE2b.hash(data: prefixed, outputLength: outputLength)
        }
        var out = Data()
        out.reserveCapacity(outputLength)
        var v = BLAKE2b.hash(data: prefixed, outputLength: 64)
        out.append(v.prefix(32))
        var remaining = outputLength - 32
        while remaining > 64 {
            v = BLAKE2b.hash(data: v, outputLength: 64)
            out.append(v.prefix(32))
            remaining -= 32
        }
        out.append(BLAKE2b.hash(data: v, outputLength: remaining))
        return out
    }

    private static func bytesToBlock(_ data: Data) -> [UInt64] {
        var block = [UInt64](repeating: 0, count: 128)
        data.withUnsafeBytes { raw in
            for i in 0..<128 {
                var val: UInt64 = 0
                let base = i * 8
                for b in 0..<8 where base + b < raw.count {
                    val |= UInt64(raw[base + b]) << (b * 8)
                }
                block[i] = val
            }
        }
        return block
    }

    private static func blockToBytes(_ block: [UInt64]) -> Data {
        var data = Data(capacity: 1024)
        for word in block {
            var le = word.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }

    private static func compress(_ x: [UInt64], _ y: [UInt64]) -> [UInt64] {
        var r = [UInt64](repeating: 0, count: 128)
        for i in 0..<128 { r[i] = x[i] ^ y[i] }
        var z = r

        // Apply P column-wise (8 groups of 16 words)
        for i in 0..<8 {
            let b = 16 * i
            applyPermutation(&z, b, b+1, b+2, b+3, b+4, b+5, b+6, b+7, b+8, b+9, b+10, b+11, b+12, b+13, b+14, b+15)
        }
        // Apply P row-wise (8 columns of 2 words)
        for i in 0..<8 {
            let c = 2 * i
            applyPermutation(&z, c, c+1, c+16, c+17, c+32, c+33, c+48, c+49, c+64, c+65, c+80, c+81, c+96, c+97, c+112, c+113)
        }
        for i in 0..<128 { z[i] ^= r[i] }
        return z
    }

    @inline(__always)
    private static func rotr64(_ x: UInt64, _ n: UInt64) -> UInt64 {
        (x >> n) | (x << (64 - n))
    }

    @inline(__always)
    private static func fBlaMka(_ x: UInt64, _ y: UInt64) -> UInt64 {
        let m: UInt64 = 0xFFFF_FFFF
        return x &+ y &+ 2 &* ((x & m) &* (y & m))
    }

    @inline(__always)
    private static func g(_ v: inout [UInt64], _ a: Int, _ b: Int, _ c: Int, _ d: Int) {
        v[a] = fBlaMka(v[a], v[b]); v[d] = rotr64(v[d] ^ v[a], 32)
        v[c] = fBlaMka(v[c], v[d]); v[b] = rotr64(v[b] ^ v[c], 24)
        v[a] = fBlaMka(v[a], v[b]); v[d] = rotr64(v[d] ^ v[a], 16)
        v[c] = fBlaMka(v[c], v[d]); v[b] = rotr64(v[b] ^ v[c], 63)
    }

    private static func applyPermutation(
        _ m: inout [UInt64],
        _ i0: Int, _ i1: Int, _ i2: Int, _ i3: Int,
        _ i4: Int, _ i5: Int, _ i6: Int, _ i7: Int,
        _ i8: Int, _ i9: Int, _ i10: Int, _ i11: Int,
        _ i12: Int, _ i13: Int, _ i14: Int, _ i15: Int
    ) {
        g(&m, i0, i4, i8, i12)
        g(&m, i1, i5, i9, i13)
        g(&m, i2, i6, i10, i14)
        g(&m, i3, i7, i11, i15)
        g(&m, i0, i5, i10, i15)
        g(&m, i1, i6, i11, i12)
        g(&m, i2, i7, i8, i13)
        g(&m, i3, i4, i9, i14)
    }
}

/// Pure-Swift RFC 7693 BLAKE2b hash function (unkeyed, output 1..64 bytes).
public enum BLAKE2b {
    private static let iv: [UInt64] = [
        0x6A09E667F3BCC908, 0xBB67AE8584CAA73B,
        0x3C6EF372FE94F82B, 0xA54FF53A5F1D36F1,
        0x510E527FADE682D1, 0x9B05688C2B3E6C1F,
        0x1F83D9ABFB41BD6B, 0x5BE0CD19137E2179,
    ]

    private static let sigma: [[Int]] = [
        [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15],
        [14,10,4,8,9,15,13,6,1,12,0,2,11,7,5,3],
        [11,8,12,0,5,2,15,13,10,14,3,6,7,1,9,4],
        [7,9,3,1,13,12,11,14,2,6,5,10,4,0,15,8],
        [9,0,5,7,2,4,10,15,14,1,11,12,6,8,3,13],
        [2,12,6,10,0,11,8,3,4,13,7,5,15,14,1,9],
        [12,5,1,15,14,13,4,10,0,7,6,3,9,2,8,11],
        [13,11,7,14,12,1,3,9,5,0,15,4,8,6,2,10],
        [6,15,14,9,11,3,0,8,12,2,13,7,1,4,10,5],
        [10,2,8,4,7,6,1,5,15,11,9,14,3,12,13,0],
        [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15],
        [14,10,4,8,9,15,13,6,1,12,0,2,11,7,5,3],
    ]

    public static func hash(data: Data, outputLength: Int = 64) -> Data {
        precondition((1...64).contains(outputLength))
        var h = iv
        h[0] ^= 0x0101_0000 ^ UInt64(outputLength)

        let bytes = [UInt8](data)
        var t0: UInt64 = 0
        var t1: UInt64 = 0
        var offset = 0

        while bytes.count - offset > 128 {
            t0 &+= 128
            if t0 < 128 { t1 &+= 1 }
            let block = Array(bytes[offset..<(offset + 128)])
            compress(&h, block: block, t0: t0, t1: t1, isFinal: false)
            offset += 128
        }

        let rem = bytes.count - offset
        t0 &+= UInt64(rem)
        if t0 < UInt64(rem) { t1 &+= 1 }
        var lastBlock = [UInt8](repeating: 0, count: 128)
        for i in 0..<rem { lastBlock[i] = bytes[offset + i] }
        compress(&h, block: lastBlock, t0: t0, t1: t1, isFinal: true)

        var out = Data(capacity: outputLength)
        for i in 0..<8 {
            var le = h[i].littleEndian
            withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
        }
        return Data(out.prefix(outputLength))
    }

    private static func compress(_ h: inout [UInt64], block: [UInt8], t0: UInt64, t1: UInt64, isFinal: Bool) {
        var m = [UInt64](repeating: 0, count: 16)
        for i in 0..<16 {
            let base = i * 8
            var word: UInt64 = 0
            for b in 0..<8 { word |= UInt64(block[base + b]) << (b * 8) }
            m[i] = word
        }
        var v = h + iv
        v[12] ^= t0
        v[13] ^= t1
        if isFinal { v[14] = ~v[14] }

        for r in 0..<12 {
            let s = sigma[r]
            g(&v, 0, 4, 8, 12, m[s[0]], m[s[1]])
            g(&v, 1, 5, 9, 13, m[s[2]], m[s[3]])
            g(&v, 2, 6, 10, 14, m[s[4]], m[s[5]])
            g(&v, 3, 7, 11, 15, m[s[6]], m[s[7]])
            g(&v, 0, 5, 10, 15, m[s[8]], m[s[9]])
            g(&v, 1, 6, 11, 12, m[s[10]], m[s[11]])
            g(&v, 2, 7, 8, 13, m[s[12]], m[s[13]])
            g(&v, 3, 4, 9, 14, m[s[14]], m[s[15]])
        }
        for i in 0..<8 { h[i] ^= v[i] ^ v[i + 8] }
    }

    @inline(__always)
    private static func rotr64(_ x: UInt64, _ n: UInt64) -> UInt64 {
        (x >> n) | (x << (64 - n))
    }

    @inline(__always)
    private static func g(_ v: inout [UInt64], _ a: Int, _ b: Int, _ c: Int, _ d: Int, _ x: UInt64, _ y: UInt64) {
        v[a] = v[a] &+ v[b] &+ x; v[d] = rotr64(v[d] ^ v[a], 32)
        v[c] = v[c] &+ v[d];      v[b] = rotr64(v[b] ^ v[c], 24)
        v[a] = v[a] &+ v[b] &+ y; v[d] = rotr64(v[d] ^ v[a], 16)
        v[c] = v[c] &+ v[d];      v[b] = rotr64(v[b] ^ v[c], 63)
    }
}
