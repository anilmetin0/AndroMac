// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@testable import AndroMacKit
import Testing

@Suite struct CallBufferTests {
    /// A call of so many minutes on a made-up network: 20 ms at a time from the phone, `late` ms late, to a speaker that
    /// asks every 10 ms. `phoneAhead`: how much faster the phone's clock is.
    private func call(minutes: Int, phoneAhead: Double, late: (Int) -> Double) -> (gaps: Int, delay: [Int], step: Float) {
        var buffer = CallBuffer()
        var (speed, owed, delay, last, step) = (1.0, 0.0, [Int](), Float(0), Float(0))
        var (sent, arrives) = (0, late(0))
        let frame = [Int16](repeating: 16384, count: 320)
        let out = UnsafeMutableBufferPointer<Float>.allocate(capacity: 400)
        defer { out.deallocate() }
        for tick in 0..<minutes * 6000 {
            while arrives <= Double(tick) * 10 {
                delay.append(buffer.waiting / 16)
                if let new = buffer.add(frame) { speed = Double(new) }
                sent += 1
                arrives = max(arrives, Double(sent) * 20 / (1 + phoneAhead) + late(sent))
            }
            owed += 160 * speed
            let count = Int(owed)
            owed -= Double(count)
            buffer.take(.init(rebasing: out[0..<count]))
            for value in out[0..<count] { (step, last) = (max(step, abs(value - last)), value) }
        }
        return (buffer.gaps, delay, step)
    }

    /// Crystals differ by up to 100 millionths, 180 ms in half an hour: here in ten minutes.
    @Test(arguments: [0, 3e-4, -3e-4]) func clocksThatDifferNeitherAddDelayNorGaps(phoneAhead: Double) {
        let (gaps, delay, _) = call(minutes: 10, phoneAhead: phoneAhead) { Double($0 * 7919 % 13) }
        #expect(gaps == 0)
        #expect(delay.max()! <= 60)
    }

    @Test func aPauseOfTheNetworkLeavesNoDelay() {
        let (gaps, delay, step) = call(minutes: 3, phoneAhead: 0) { $0 == 1500 ? 500 : Double($0 * 7919 % 13) }
        #expect(gaps == 1)                                     // the pause itself, and nothing after it
        #expect(delay.max()! <= 200)
        #expect(delay.suffix(1500).max()! <= 60)
        #expect(step < 0.06)                                   // half of full scale would be a click
    }

    /// The phone records from before the Mac listens: a tenth of a second at once, as the call begins.
    @Test func whatPiledUpAtTheStartIsGoneAfterASecond() {
        let (gaps, delay, step) = call(minutes: 1, phoneAhead: 0) { $0 < 6 ? Double(100 - $0 * 20) : Double($0 * 7919 % 13) }
        #expect(gaps == 0)
        #expect(delay.dropFirst(60).max()! <= 80)
        #expect(step < 0.06)
    }

    @Test func moreThanFitsIsCutAndTheSoundGoesOn() {
        var buffer = CallBuffer()
        var out = [Float](repeating: 0, count: 160)
        out.withUnsafeMutableBufferPointer { buffer.take($0) }
        _ = buffer.add(.init(repeating: 1, count: 40_000))
        #expect(buffer.waiting == CallBuffer.most)
        _ = buffer.add([])
        #expect(buffer.waiting == CallBuffer.most)
        out = .init(repeating: 0, count: CallBuffer.most)
        out.withUnsafeMutableBufferPointer { buffer.take($0) }
        for _ in 0..<20 { _ = buffer.add(.init(repeating: 1, count: 320)) }
        #expect(buffer.waiting > 0)                            // and is not left out for good
    }
}
