// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

/// The caller's voice between the network, which is uneven, and the speaker, which is not. 16 kHz, mono.
/// What waits here is delay. The least that waited in the last twenty seconds was never needed, and playing up to
/// one per cent faster or slower brings it to 20 ms. That follows the Wi-Fi, takes back the delay a pause of the
/// network left, and evens out the clocks of the phone and the Mac, which never run alike.
/// A call begins with the sound that piled up while it was set up: after a second what was not needed is left out at once, but for 40 ms.
public struct CallBuffer: Sendable {
    static let rate = 16_000
    /// What waits at most: 200 ms.
    static let most = rate / 5
    private static let spare = rate / 50, first = rate / 25, span = rate * 20
    /// 2 ms, over which the sound comes back after a gap or a cut, which would click otherwise.
    private static let ramp = 32

    private var ring = [Float](repeating: 0, count: most)
    private var start = 0
    public private(set) var waiting = 0
    /// How often the sound ran out, for the problem report.
    public private(set) var gaps = 0
    private var began = false
    /// The sound hardware runs.
    public private(set) var asked = false
    /// The sound ran out, or some was left out: the next does not follow on the last.
    private var broken = true
    /// The last sample that went in, and the last that went out.
    private var (newest, latest) = (Float(0), Float(0))
    private var (least, came) = (Int.max, 0)
    private var settled = false
    /// How much of what comes next is left out.
    private var surplus = 0
    /// What had piled up at the start, in milliseconds, for the problem report.
    public private(set) var piled = 0

    public init() {}

    /// The speed to play at from now on, every twenty seconds.
    public mutating func add(_ sound: [Int16]) -> Float? {
        if !began { (began, waiting) = (true, Self.first) }
        // Nobody listens yet.
        if !asked, waiting > Self.first { (start, waiting) = ((start + waiting - Self.first) % Self.most, Self.first) }
        // The first fifth of a second is the pile coming in.
        if settled || came > Self.rate / 5 { least = min(least, waiting) }
        if asked { came += sound.count }
        let cut = min(surplus, sound.count)
        let sound = sound.dropFirst(cut)
        surplus -= cut
        if cut > 0 { broken = true }
        let fits = min(sound.count, Self.most - waiting)
        for (i, sample) in sound.prefix(fits).enumerated() {
            var value = Float(sample) / 32768
            if broken, i < Self.ramp { value = newest + (value - newest) * Float(i + 1) / Float(Self.ramp) }
            ring[(start + waiting + i) % Self.most] = value
        }
        if fits > 0 {
            newest = ring[(start + waiting + fits - 1) % Self.most]
            waiting += fits
            broken = false
        }
        if fits < sound.count { broken = true }
        guard came >= (settled ? Self.span : Self.rate), least < .max else { return nil }
        defer { (least, came, settled) = (.max, 0, true) }
        guard settled else {
            surplus = max(least - Self.first, 0)
            piled = surplus * 1000 / Self.rate
            return nil
        }
        return 1 + min(max(Float(least - Self.spare) / Float(Self.span), -0.01), 0.01)
    }

    /// Called by the sound hardware: takes no memory. Fades out where nothing waits.
    public mutating func take(_ out: UnsafeMutableBufferPointer<Float>) {
        asked = true
        let ready = min(out.count, waiting)
        for i in 0..<ready { out[i] = ring[(start + i) % Self.most] }
        if ready > 0 { latest = out[ready - 1] }
        start = (start + ready) % Self.most
        waiting -= ready
        guard ready < out.count else { return }
        if began, !broken { gaps += 1 }
        for i in ready..<out.count {
            latest *= 0.9
            out[i] = latest
        }
        (broken, newest) = (true, latest)
    }
}
