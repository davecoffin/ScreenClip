import AppKit
import ScreenCaptureKit

/// Records one rectangle of one display to an mp4.
final class Recorder: NSObject, SCRecordingOutputDelegate, SCStreamDelegate {
    private var stream: SCStream?
    private var completion: ((Error?) -> Void)?

    /// `rect` is in points, relative to the display, origin at the top left.
    /// `completion` is called once on the main queue, when the file is ready or recording failed.
    func start(displayID: CGDirectDisplayID, rect: CGRect, to url: URL,
               completion: @escaping (Error?) -> Void) async throws {
        self.completion = completion

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "That display is no longer available."])
        }
        let me = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])

        // Native resolution, capped at 4096 px because H.264 decoders often can't go beyond it.
        let scale = min(CGFloat(filter.pointPixelScale), 4096 / max(rect.width, rect.height))
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = max(2, Int(rect.width * scale) / 2 * 2)   // H.264 needs even sizes
        config.height = max(2, Int(rect.height * scale) / 2 * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.showsCursor = true

        let outputConfig = SCRecordingOutputConfiguration()
        outputConfig.outputURL = url
        outputConfig.outputFileType = .mp4
        outputConfig.videoCodecType = .h264

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addRecordingOutput(SCRecordingOutput(configuration: outputConfig, delegate: self))
        self.stream = stream
        try await stream.startCapture()
    }

    func stop() {
        stream?.stopCapture { error in
            if let error { self.finish(error) }   // success arrives via recordingOutputDidFinishRecording
        }
    }

    private func finish(_ error: Error?) {
        DispatchQueue.main.async {
            self.completion?(error)
            self.completion = nil
            self.stream = nil
        }
    }

    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) { finish(nil) }
    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) { finish(error) }

    // Also fires when recording is stopped from the system's own menu bar control. The file may still
    // be finalizing, so give the recording output a moment to report success first.
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.finish(error) }
    }
}
