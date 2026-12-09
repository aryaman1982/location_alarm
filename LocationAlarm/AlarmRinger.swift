import AVFoundation
import AudioToolbox

/// Loud looping beep that plays even when the silent switch is on.
final class AlarmRinger {
    static let shared = AlarmRinger()
    private var player: AVAudioPlayer?
    private var vibrateTimer: Timer?

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(data: Self.beepWAV())
        player?.numberOfLoops = -1
        player?.volume = 1.0
        player?.play()
        vibrateTimer?.invalidate()
        vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }

    func stop() {
        player?.stop(); player = nil
        vibrateTimer?.invalidate(); vibrateTimer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Builds a 1-second "beep-beep-pause" WAV in memory (no audio file needed).
    private static func beepWAV() -> Data {
        let rate = 44100, seconds = 1.0
        let n = Int(Double(rate) * seconds)
        var samples = [Int16](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / Double(rate)
            let on = (t < 0.15) || (t > 0.30 && t < 0.45)
            if on { samples[i] = Int16(sin(2 * .pi * 1000 * t) * 28000) }
        }
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + n * 2))
        d.append("WAVEfmt ".data(using: .ascii)!); u32(16); u16(1); u16(1)
        u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(UInt32(n * 2))
        samples.withUnsafeBytes { d.append(contentsOf: $0) }
        return d
    }
}
