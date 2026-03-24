import Foundation
import Network

struct ControlFeedback {
    let targetBitrateKbps: Int32
    let targetFps: Int32
    let targetWidth: Int32
    let targetHeight: Int32
    let lossPct: UInt8
    let rttMs: UInt16
}

final class ControlFeedbackReceiver {
    private var listener: NWListener?
    var onFeedback: ((ControlFeedback) -> Void)?

    func start(port: UInt16) throws {
        listener = try NWListener(using: .udp, on: .init(integerLiteral: port))
        listener?.newConnectionHandler = { [weak self] conn in
            conn.start(queue: .global(qos: .userInitiated))
            self?.receive(on: conn)
        }
        listener?.start(queue: .global(qos: .userInitiated))
    }

    private func receive(on conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, _ in
            defer { self?.receive(on: conn) }
            guard let data, data.count >= 16 else { return }
            let bytes = [UInt8](data)
            guard let self else { return }
            let bitrate = self.readBE32(bytes, 0)
            let fps = self.readBE32(bytes, 4)
            let width = self.readBE32(bytes, 8)
            let height = self.readBE32(bytes, 12)
            let loss = bytes.count > 16 ? bytes[16] : 0
            let rtt: UInt16 = bytes.count > 18 ? UInt16(bytes[17]) << 8 | UInt16(bytes[18]) : 0
            self.onFeedback?(.init(
                targetBitrateKbps: bitrate,
                targetFps: fps,
                targetWidth: width,
                targetHeight: height,
                lossPct: loss,
                rttMs: rtt
            ))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func readBE32(_ bytes: [UInt8], _ start: Int) -> Int32 {
        let value = (UInt32(bytes[start]) << 24)
            | (UInt32(bytes[start + 1]) << 16)
            | (UInt32(bytes[start + 2]) << 8)
            | UInt32(bytes[start + 3])
        return Int32(bitPattern: value)
    }
}
