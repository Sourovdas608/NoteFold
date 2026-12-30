import Foundation
import NotefoldCore
#if canImport(AVFoundation)
import AVFoundation
#endif

// MARK: - Time-Synced Audio & Transcript Models

public struct TranscriptSegment: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let startSeconds: Double
    public let endSeconds: Double
    public let text: String
    public let speaker: String?
    public let confidence: Double

    public init(
        id: UUID = UUID(),
        startSeconds: Double,
        endSeconds: Double,
        text: String,
        speaker: String? = nil,
        confidence: Double = 0.94
    ) {
        self.id = id
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.text = text
        self.speaker = speaker
        self.confidence = confidence
    }
}

public struct AudioClipRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let documentID: UUID
    public var fileName: String
    public var startedAt: Date
    public var durationSeconds: Double
    public var transcript: [TranscriptSegment]

    public init(
        id: UUID = UUID(),
        documentID: UUID,
        fileName: String,
        startedAt: Date = Date(),
        durationSeconds: Double,
        transcript: [TranscriptSegment] = []
    ) {
        self.id = id
        self.documentID = documentID
        self.fileName = fileName
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.transcript = transcript
    }
}

// MARK: - Timekeeper (Pomodoro, Stopwatch, Timer — Non-Manipulative Streaks)

public enum TimekeeperMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case pomodoro = "Pomodoro"
    case timer = "Timer"
    case stopwatch = "Stopwatch"

    public var id: String { rawValue }
}

public struct TimekeeperSnapshot: Sendable, Equatable {
    public var mode: TimekeeperMode = .pomodoro
    public var isRunning: Bool = false
    public var remainingSeconds: TimeInterval = 25 * 60
    public var elapsedSeconds: TimeInterval = 0
    public var pomodoroLengthSeconds: TimeInterval = 25 * 60
    public var streaksEnabled: Bool = false // Non-manipulative default
    public var completedSessionsToday: Int = 0

    public init() {}

    public var formattedDisplay: String {
        let total = max(0, Int(mode == .stopwatch ? elapsedSeconds : remainingSeconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public mutating func tick(by seconds: TimeInterval = 1.0) {
        guard isRunning else { return }
        if mode == .stopwatch {
            elapsedSeconds += seconds
        } else {
            remainingSeconds = max(0, remainingSeconds - seconds)
            if remainingSeconds == 0 {
                isRunning = false
                completedSessionsToday += 1
            }
        }
    }

    public mutating func reset() {
        isRunning = false
        elapsedSeconds = 0
        remainingSeconds = mode == .pomodoro ? pomodoroLengthSeconds : 15 * 60
    }
}

// MARK: - AVFoundation Lecture Audio Recorder (Contextual Mic Permission Only!)

#if canImport(AVFoundation) && os(iOS)
public final class LectureAudioRecorder: NSObject, @unchecked Sendable {
    private var recorder: AVAudioRecorder?
    public private(set) var isRecording = false
    public private(set) var recordingURL: URL?

    public func requestPermissionAndStart(outputURL: URL) async -> Result<Void, Error> {
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            return .failure(NSError(domain: "Notefold.Audio", code: 403, userInfo: [NSLocalizedDescriptionKey: "Microphone permission denied. You can enable it in Settings."]))
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let rec = try AVAudioRecorder(url: outputURL, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()
            self.recorder = rec
            self.recordingURL = outputURL
            self.isRecording = true
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    public func currentPowerLevel() -> Float {
        guard let r = recorder, r.isRecording else { return 0 }
        r.updateMeters()
        let db = r.averagePower(forChannel: 0)
        return max(0, min(1, (db + 55.0) / 55.0))
    }

    public func stop() -> TimeInterval {
        let dur = recorder?.currentTime ?? 0
        recorder?.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return dur
    }
}
#endif
