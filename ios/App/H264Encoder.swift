import Foundation
import VideoToolbox
import CoreMedia

final class H264Encoder {
    private var compressionSession: VTCompressionSession?
    private var frameId: UInt32 = 0
    private let sender: UdpVideoSender

    init(config: StreamConfig, sender: UdpVideoSender) {
        self.sender = sender
        setup(config: config)
    }

    private func setup(config: StreamConfig) {
        VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: config.width,
            height: config.height,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: compressionCallback,
            refcon: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            compressionSessionOut: &compressionSession
        )
        guard let session = compressionSession else { return }

        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Main_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: 1 as CFTypeRef)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: Int(config.bitrateKbps * 1000) as CFTypeRef)
        VTCompressionSessionPrepareToEncodeFrames(session)
    }

    func updateBitrate(_ kbps: Int32) {
        guard let session = compressionSession else { return }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: Int(kbps * 1000) as CFTypeRef)
    }

    func encode(_ imageBuffer: CVImageBuffer, pts: CMTime) {
        guard let session = compressionSession else { return }
        let frameProps: CFDictionary? = nil
        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: imageBuffer,
            presentationTimeStamp: pts,
            duration: CMTime.invalid,
            frameProperties: frameProps,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
    }

    func finish() {
        if let session = compressionSession {
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
        }
        compressionSession = nil
    }

    private let compressionCallback: VTCompressionOutputCallback = {
        outputCallbackRefCon, _, status, _, sampleBuffer in
        guard status == noErr, let sampleBuffer else { return }
        let encoder = Unmanaged<H264Encoder>.fromOpaque(outputCallbackRefCon!).takeUnretainedValue()
        encoder.handle(sampleBuffer: sampleBuffer)
    }

    private func handle(sampleBuffer: CMSampleBuffer) {
        guard CMSampleBufferDataIsReady(sampleBuffer) else { return }
        guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }

        let isKeyFrame: Bool = {
            guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) else {
                return false
            }
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFDictionary.self)
            let notSync = CFDictionaryContainsKey(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_NotSync).toOpaque())
            return !notSync
        }()

        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        CMBlockBufferGetDataPointer(dataBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &totalLength, dataPointerOut: &dataPointer)
        guard let dataPointer else { return }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ptsUs = UInt64(max(0, Int64((Double(pts.value) / Double(pts.timescale)) * 1_000_000)))

        var offset = 0
        let avccHeaderLength = 4
        while offset + avccHeaderLength < totalLength {
            let naluLengthData = Data(bytes: dataPointer.advanced(by: offset), count: avccHeaderLength)
            let naluLength = naluLengthData.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
            offset += avccHeaderLength
            if offset + Int(naluLength) > totalLength { break }

            let nalu = Data(bytes: dataPointer.advanced(by: offset), count: Int(naluLength))
            offset += Int(naluLength)

            sender.sendFrame(
                nalu: nalu,
                frameId: frameId,
                ptsUs: ptsUs,
                keyframe: isKeyFrame,
                config: false
            )
        }
        frameId &+= 1
    }
}
