import SwiftUI

struct ContentView: View {
    @State private var host = "192.168.1.10"
    @State private var port = "5000"
    @State private var running = false
    @State private var controller: CameraStreamController?
    @State private var showQrScanner = false
    @State private var qrErrorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            Text("iPhone Low-Latency Cam")
                .font(.headline)
            Text("Preview desactive pour limiter la chauffe")
                .font(.footnote)
                .foregroundColor(.secondary)
            TextField("PC IP", text: $host).textFieldStyle(.roundedBorder)
            TextField("Port", text: $port).textFieldStyle(.roundedBorder)
            Button("Scanner QR") {
                showQrScanner = true
            }
            .buttonStyle(.bordered)
            Button(running ? "Stop" : "Start") {
                toggle()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
        .sheet(isPresented: $showQrScanner) {
            QRScannerView { payload in
                if let parsed = parseQrPayload(payload) {
                    host = parsed.host
                    port = "\(parsed.port)"
                    qrErrorMessage = nil
                    showQrScanner = false
                } else {
                    qrErrorMessage = "QR invalide. Format attendu: 192.168.1.42:5000"
                }
            }
        }
        .alert("Erreur QR", isPresented: Binding(
            get: { qrErrorMessage != nil },
            set: { if !$0 { qrErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(qrErrorMessage ?? "QR invalide")
        }
    }

    private func toggle() {
        if running {
            controller?.stop()
            controller = nil
            running = false
            return
        }
        guard let p = UInt16(port) else { return }
        let cfg = StreamConfig(host: host, videoPort: p, controlPort: p + 1)
        let stream = CameraStreamController(config: cfg)
        do {
            try stream.start()
            controller = stream
            running = true
        } catch {
            running = false
        }
    }

    private func parseQrPayload(_ payload: String) -> (host: String, port: UInt16)? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }

        if let url = URL(string: trimmed), url.scheme == "ipcam", let host = url.host, let port = url.port,
           (1...65535).contains(port) {
            return (host, UInt16(port))
        }

        let parts = trimmed.split(separator: ":", maxSplits: 1).map(String.init)
        if parts.count == 2, let p = UInt16(parts[1]), !parts[0].isEmpty {
            return (parts[0], p)
        }
        return nil
    }
}
