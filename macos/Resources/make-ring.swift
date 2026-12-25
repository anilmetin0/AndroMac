// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Generates the sound of an incoming call, as make-icon.swift does the icon: nothing in it is recorded.
// build.sh compiles and invokes it:  make-ring <output.caf>
//
// Four soft bell notes going up (E5, G5, B5, E6), twice, then a rest; four seconds, seven times. A note is a
// sine and two quieter overtones that die away. Notification Center plays a file of up to 30 seconds, in
// IMA4 among others, which makes 28 seconds about 300 KB.
import AVFoundation

let rate = 22_050.0, round = 4.0, rounds = 7
let samples = Int(rate * round) * rounds
let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples))!
buffer.frameLength = buffer.frameCapacity
let out = buffer.floatChannelData![0]
for i in 0..<samples { out[i] = 0 }

let notes = [659.26, 783.99, 987.77, 1318.51]
for start in 0..<rounds {
    for (step, pitch) in (notes + notes).enumerated() {
        let at = Double(start) * round + Double(step) * 0.16 + (step < notes.count ? 0 : 0.5)
        let first = Int(at * rate)
        for i in 0..<Int(1.2 * rate) {
            let t = Double(i) / rate
            let tone = sin(2 * .pi * pitch * t) + 0.3 * sin(4 * .pi * pitch * t) * exp(-6 * t) + 0.1 * sin(8 * .pi * pitch * t) * exp(-12 * t)
            // 4 ms to rise, so a note starts without a click.
            out[first + i] += Float(0.22 * min(1, t / 0.004) * exp(-4.5 * t) * tone)
        }
    }
}

let file = try AVAudioFile(forWriting: URL(fileURLWithPath: CommandLine.arguments[1]), settings: [
    AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
])
try file.write(from: buffer)
