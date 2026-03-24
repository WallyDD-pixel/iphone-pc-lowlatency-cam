import Foundation
import CoreGraphics

struct StreamConfig {
    var host: String = "192.168.1.10"
    var videoPort: UInt16 = 5000
    var controlPort: UInt16 = 5001
    var width: Int32 = 1920
    var height: Int32 = 1080
    var fps: Int32 = 30
    var bitrateKbps: Int32 = 6000
}

struct ThermalProfile {
    var maxFPS: Int32
    var width: Int32
    var height: Int32
    var bitrateKbps: Int32
}

enum ThermalTier {
    case cool
    case warm
    case hot
}

func profile(for tier: ThermalTier) -> ThermalProfile {
    switch tier {
    case .cool:
        return .init(maxFPS: 30, width: 1920, height: 1080, bitrateKbps: 6000)
    case .warm:
        return .init(maxFPS: 30, width: 1280, height: 720, bitrateKbps: 3500)
    case .hot:
        return .init(maxFPS: 24, width: 1280, height: 720, bitrateKbps: 2500)
    }
}
