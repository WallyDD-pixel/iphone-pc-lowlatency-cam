import Foundation
import Network

final class UdpVideoSender {
    private let connection: NWConnection
    private let streamId: UInt16
    private let maxPayload = 1100

    init(host: String, port: UInt16, streamId: UInt16 = 1) {
        self.streamId = streamId
        connection = NWConnection(host: .init(host), port: .init(integerLiteral: port), using: .udp)
        connection.start(queue: .global(qos: .userInteractive))
    }

    func sendFrame(nalu: Data, frameId: UInt32, ptsUs: UInt64, keyframe: Bool, config: Bool) {
        let packetCount = UInt16((nalu.count + maxPayload - 1) / maxPayload)
        if packetCount == 0 { return }
        var offset = 0

        for packetId in 0..<packetCount {
            let remaining = nalu.count - offset
            let chunkSize = min(maxPayload, remaining)
            let chunk = nalu.subdata(in: offset..<(offset + chunkSize))
            offset += chunkSize

            var flags: UInt8 = 0
            if keyframe { flags |= 0b0000_0001 }
            if config { flags |= 0b0000_0010 }
            if packetId == packetCount - 1 { flags |= 0b0000_0100 }

            var packet = Data()
            packet.append(contentsOf: [0x49, 0x50, 0x43, 0x4D]) // "IPCM"
            packet.append(1) // version
            packet.append(flags)
            packet.append(contentsOf: withUnsafeBytes(of: streamId.bigEndian, Array.init))
            packet.append(contentsOf: withUnsafeBytes(of: frameId.bigEndian, Array.init))
            packet.append(contentsOf: withUnsafeBytes(of: packetId.bigEndian, Array.init))
            packet.append(contentsOf: withUnsafeBytes(of: packetCount.bigEndian, Array.init))
            packet.append(contentsOf: withUnsafeBytes(of: ptsUs.bigEndian, Array.init))
            packet.append(chunk)

            connection.send(content: packet, completion: .contentProcessed({ _ in }))
        }
    }
}
