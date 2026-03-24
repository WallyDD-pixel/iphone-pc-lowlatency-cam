import Foundation
import AVFoundation
import UIKit

final class CameraStreamController: NSObject {
    private let captureSession = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var encoder: H264Encoder?
    private var sender: UdpVideoSender?
    private let feedbackReceiver = ControlFeedbackReceiver()
    private(set) var config: StreamConfig
    private var thermalTier: ThermalTier = .cool

    init(config: StreamConfig) {
        self.config = config
        super.init()
        setupThermalObserver()
    }

    func start() throws {
        sender = UdpVideoSender(host: config.host, port: config.videoPort)
        if let sender {
            encoder = H264Encoder(config: config, sender: sender)
        }
        try feedbackReceiver.start(port: config.controlPort)
        feedbackReceiver.onFeedback = { [weak self] fb in
            self?.applyNetworkFeedback(fb)
        }

        captureSession.beginConfiguration()
        captureSession.sessionPreset = .hd1920x1080

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw NSError(domain: "Camera", code: 1)
        }
        let input = try AVCaptureDeviceInput(device: camera)
        if captureSession.canAddInput(input) { captureSession.addInput(input) }

        try camera.lockForConfiguration()
        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: config.fps)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: config.fps)
        if camera.isFocusModeSupported(.locked) { camera.focusMode = .locked }
        if camera.isExposureModeSupported(.locked) { camera.exposureMode = .locked }
        if camera.isVideoHDREnabled { camera.isVideoHDREnabled = false }
        camera.unlockForConfiguration()

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "camera.frame.queue", qos: .userInteractive))
        if captureSession.canAddOutput(videoOutput) { captureSession.addOutput(videoOutput) }

        captureSession.commitConfiguration()
        captureSession.startRunning()
    }

    func stop() {
        captureSession.stopRunning()
        encoder?.finish()
        feedbackReceiver.stop()
        encoder = nil
        sender = nil
    }

    private func setupThermalObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(thermalStateDidChange),
            name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil
        )
    }

    @objc private func thermalStateDidChange() {
        let state = ProcessInfo.processInfo.thermalState
        let newTier: ThermalTier
        switch state {
        case .nominal, .fair:
            newTier = .cool
        case .serious:
            newTier = .warm
        case .critical:
            newTier = .hot
        @unknown default:
            newTier = .warm
        }
        if newTier != thermalTier {
            thermalTier = newTier
            applyThermalProfile()
        }
    }

    private func applyThermalProfile() {
        let p = profile(for: thermalTier)
        config.fps = p.maxFPS
        config.width = p.width
        config.height = p.height
        config.bitrateKbps = p.bitrateKbps
        encoder?.updateBitrate(p.bitrateKbps)
    }

    private func applyNetworkFeedback(_ fb: ControlFeedback) {
        let clampedBitrate = max(1500, min(8000, fb.targetBitrateKbps))
        config.bitrateKbps = clampedBitrate
        config.fps = max(24, min(30, fb.targetFps))
        encoder?.updateBitrate(clampedBitrate)
    }
}

extension CameraStreamController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        encoder?.encode(buffer, pts: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
    }
}
