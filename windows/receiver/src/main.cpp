#include <winsock2.h>
#include <ws2tcpip.h>
#include <cstdint>
#include <iostream>
#include <unordered_map>
#include <vector>
#include <chrono>
#include <string>
#include <algorithm>
#include <limits>

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
}

struct PacketHeader {
    char magic[4];
    uint8_t version;
    uint8_t flags;
    uint16_t streamId;
    uint32_t frameId;
    uint16_t packetId;
    uint16_t packetCount;
    uint64_t ptsUs;
};

struct FrameAssembly {
    uint16_t packetCount = 0;
    uint64_t ptsUs = 0;
    bool keyframe = false;
    std::vector<std::vector<uint8_t>> chunks;
    size_t received = 0;
};

static uint16_t read_be16(const uint8_t* p) { return (uint16_t(p[0]) << 8) | uint16_t(p[1]); }
static uint32_t read_be32(const uint8_t* p) { return (uint32_t(p[0]) << 24) | (uint32_t(p[1]) << 16) | (uint32_t(p[2]) << 8) | uint32_t(p[3]); }
static uint64_t read_be64(const uint8_t* p) {
    uint64_t v = 0;
    for (int i = 0; i < 8; ++i) v = (v << 8) | p[i];
    return v;
}

class Decoder {
public:
    bool init() {
        const AVCodec* codec = avcodec_find_decoder(AV_CODEC_ID_H264);
        if (!codec) return false;
        ctx_ = avcodec_alloc_context3(codec);
        if (!ctx_) return false;
        ctx_->thread_count = 1;
        ctx_->flags2 |= AV_CODEC_FLAG2_FAST;
        if (avcodec_open2(ctx_, codec, nullptr) < 0) return false;
        pkt_ = av_packet_alloc();
        frame_ = av_frame_alloc();
        return pkt_ && frame_;
    }

    ~Decoder() {
        if (pkt_) av_packet_free(&pkt_);
        if (frame_) av_frame_free(&frame_);
        if (ctx_) avcodec_free_context(&ctx_);
    }

    bool decodeAnnexB(const std::vector<uint8_t>& annexB, uint64_t ptsUs, int64_t& decodeDelayMsOut) {
        pkt_->data = const_cast<uint8_t*>(annexB.data());
        pkt_->size = static_cast<int>(annexB.size());
        pkt_->pts = static_cast<int64_t>(ptsUs);
        auto now = std::chrono::steady_clock::now();
        if (avcodec_send_packet(ctx_, pkt_) < 0) return false;
        int ret = avcodec_receive_frame(ctx_, frame_);
        if (ret == 0) {
            auto end = std::chrono::steady_clock::now();
            decodeDelayMsOut = std::chrono::duration_cast<std::chrono::milliseconds>(end - now).count();
            return true;
        }
        return false;
    }

private:
    AVCodecContext* ctx_ = nullptr;
    AVPacket* pkt_ = nullptr;
    AVFrame* frame_ = nullptr;
};

int main(int argc, char** argv) {
    uint16_t listenPort = 5000;
    uint16_t feedbackPort = 0;
    int32_t obsWidth = 1920;
    int32_t obsHeight = 1080;

    auto printUsage = []() {
        std::cout
            << "Usage: receiver.exe [options]\n"
            << "  --listen-port <port>    UDP video input port (default: 5000)\n"
            << "  --feedback-port <port>  UDP feedback output port (default: listen+1)\n"
            << "  --obs-width <px>        Preferred target width for feedback (default: 1920)\n"
            << "  --obs-height <px>       Preferred target height for feedback (default: 1080)\n";
    };
    auto parsePort = [](const char* raw, const char* name, bool& ok) -> uint16_t {
        try {
            int v = std::stoi(raw);
            if (v < 1 || v > 65535) {
                std::cerr << "Invalid " << name << ": " << raw << " (expected 1..65535)\n";
                ok = false;
                return 0;
            }
            return static_cast<uint16_t>(v);
        } catch (...) {
            std::cerr << "Invalid " << name << ": " << raw << "\n";
            ok = false;
            return 0;
        }
    };
    auto parseDimension = [](const char* raw, const char* name, int minValue, int maxValue, bool& ok) -> int32_t {
        try {
            int v = std::stoi(raw);
            if (v < minValue || v > maxValue) {
                std::cerr << "Invalid " << name << ": " << raw << " (expected " << minValue << ".." << maxValue << ")\n";
                ok = false;
                return minValue;
            }
            return static_cast<int32_t>(v);
        } catch (...) {
            std::cerr << "Invalid " << name << ": " << raw << "\n";
            ok = false;
            return minValue;
        }
    };

    bool validArgs = true;
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        auto hasValue = [&](int index) { return index + 1 < argc; };
        if (arg == "--listen-port") {
            if (!hasValue(i)) {
                std::cerr << "Missing value for --listen-port\n";
                validArgs = false;
                break;
            }
            listenPort = parsePort(argv[++i], "--listen-port", validArgs);
        } else if (arg == "--feedback-port") {
            if (!hasValue(i)) {
                std::cerr << "Missing value for --feedback-port\n";
                validArgs = false;
                break;
            }
            feedbackPort = parsePort(argv[++i], "--feedback-port", validArgs);
        } else if (arg == "--obs-width") {
            if (!hasValue(i)) {
                std::cerr << "Missing value for --obs-width\n";
                validArgs = false;
                break;
            }
            obsWidth = parseDimension(argv[++i], "--obs-width", 320, 7680, validArgs);
        } else if (arg == "--obs-height") {
            if (!hasValue(i)) {
                std::cerr << "Missing value for --obs-height\n";
                validArgs = false;
                break;
            }
            obsHeight = parseDimension(argv[++i], "--obs-height", 240, 4320, validArgs);
        } else if (arg == "--help" || arg == "-h") {
            printUsage();
            return 0;
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            validArgs = false;
            break;
        }
    }
    if (!validArgs) {
        printUsage();
        return 2;
    }
    if (feedbackPort == 0) {
        if (listenPort == std::numeric_limits<uint16_t>::max()) {
            std::cerr << "Cannot infer feedback port from listen port 65535. Use --feedback-port explicitly.\n";
            return 2;
        }
        feedbackPort = static_cast<uint16_t>(listenPort + 1);
    }

    std::cout
        << "receiver config: listenPort=" << listenPort
        << " feedbackPort=" << feedbackPort
        << " obsTarget=" << obsWidth << "x" << obsHeight
        << "\n";

    WSADATA wsaData{};
    if (WSAStartup(MAKEWORD(2, 2), &wsaData) != 0) {
        std::cerr << "WSAStartup failed\n";
        return 1;
    }

    SOCKET sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (sock == INVALID_SOCKET) {
        std::cerr << "socket failed\n";
        return 1;
    }

    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(listenPort);
    addr.sin_addr.s_addr = INADDR_ANY;
    if (bind(sock, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) == SOCKET_ERROR) {
        std::cerr << "bind failed\n";
        return 1;
    }
    SOCKET feedbackSock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (feedbackSock == INVALID_SOCKET) {
        std::cerr << "feedback socket failed\n";
        return 1;
    }

    u_long nonBlocking = 1;
    ioctlsocket(sock, FIONBIO, &nonBlocking);

    Decoder decoder;
    if (!decoder.init()) {
        std::cerr << "decoder init failed\n";
        return 1;
    }

    std::unordered_map<uint32_t, FrameAssembly> assembly;
    uint64_t receivedPackets = 0;
    uint64_t completeFrames = 0;
    uint64_t droppedFrames = 0;
    uint64_t prevDropped = 0;
    uint64_t prevPackets = 0;
    auto statTick = std::chrono::steady_clock::now();
    sockaddr_in lastSender{};
    bool hasSender = false;

    std::vector<uint8_t> buf(1500);
    while (true) {
        sockaddr_in from{};
        int fromLen = sizeof(from);
        int n = recvfrom(sock, reinterpret_cast<char*>(buf.data()), static_cast<int>(buf.size()), 0, reinterpret_cast<sockaddr*>(&from), &fromLen);
        if (n <= 0) {
            Sleep(1);
        } else {
            receivedPackets++;
            lastSender = from;
            hasSender = true;
            if (n < 24) continue;
            if (!(buf[0] == 'I' && buf[1] == 'P' && buf[2] == 'C' && buf[3] == 'M')) continue;

            PacketHeader h{};
            h.version = buf[4];
            h.flags = buf[5];
            h.streamId = read_be16(&buf[6]);
            h.frameId = read_be32(&buf[8]);
            h.packetId = read_be16(&buf[12]);
            h.packetCount = read_be16(&buf[14]);
            h.ptsUs = read_be64(&buf[16]);

            auto& f = assembly[h.frameId];
            if (f.packetCount == 0) {
                f.packetCount = h.packetCount;
                f.ptsUs = h.ptsUs;
                f.keyframe = (h.flags & 0x01) != 0;
                f.chunks.resize(h.packetCount);
            }
            if (h.packetId < f.chunks.size() && f.chunks[h.packetId].empty()) {
                f.chunks[h.packetId].assign(buf.begin() + 24, buf.begin() + n);
                f.received++;
            }

            if (f.received == f.packetCount) {
                std::vector<uint8_t> annexB;
                for (const auto& c : f.chunks) {
                    annexB.push_back(0x00);
                    annexB.push_back(0x00);
                    annexB.push_back(0x00);
                    annexB.push_back(0x01);
                    annexB.insert(annexB.end(), c.begin(), c.end());
                }
                int64_t decodeMs = 0;
                if (decoder.decodeAnnexB(annexB, f.ptsUs, decodeMs)) {
                    completeFrames++;
                } else {
                    droppedFrames++;
                }
                assembly.erase(h.frameId);
            }
        }

        auto now = std::chrono::steady_clock::now();
        if (std::chrono::duration_cast<std::chrono::milliseconds>(now - statTick).count() >= 1000) {
            uint64_t deltaPackets = receivedPackets - prevPackets;
            uint64_t deltaDropped = droppedFrames - prevDropped;
            prevPackets = receivedPackets;
            prevDropped = droppedFrames;
            uint8_t lossPct = deltaPackets == 0 ? 0 : static_cast<uint8_t>(std::min<uint64_t>(100, (deltaDropped * 100) / deltaPackets));
            int32_t targetBitrateKbps = 6000;
            int32_t targetFps = 30;
            int32_t targetWidth = obsWidth;
            int32_t targetHeight = obsHeight;
            if (lossPct > 6) {
                targetBitrateKbps = 3500;
                targetWidth = 1280;
                targetHeight = 720;
            }
            if (lossPct > 12) {
                targetBitrateKbps = 2500;
                targetFps = 24;
                targetWidth = 1280;
                targetHeight = 720;
            }

            std::cout
                << "packets=" << receivedPackets
                << " frames=" << completeFrames
                << " dropped=" << droppedFrames
                << " lossPct=" << int(lossPct)
                << " inFlight=" << assembly.size()
                << "\n";
            statTick = now;

            // Jitter buffer 1 frame: drop les assemblages trop anciens.
            if (assembly.size() > 2) {
                auto it = assembly.begin();
                assembly.erase(it);
                droppedFrames++;
            }

            if (hasSender) {
                uint8_t feedback[19]{};
                auto writeBe32 = [](uint8_t* p, int32_t v) {
                    uint32_t u = static_cast<uint32_t>(v);
                    p[0] = static_cast<uint8_t>((u >> 24) & 0xFF);
                    p[1] = static_cast<uint8_t>((u >> 16) & 0xFF);
                    p[2] = static_cast<uint8_t>((u >> 8) & 0xFF);
                    p[3] = static_cast<uint8_t>(u & 0xFF);
                };
                writeBe32(&feedback[0], targetBitrateKbps);
                writeBe32(&feedback[4], targetFps);
                writeBe32(&feedback[8], targetWidth);
                writeBe32(&feedback[12], targetHeight);
                feedback[16] = lossPct;
                feedback[17] = 0;
                feedback[18] = 20;

                sockaddr_in feedbackAddr = lastSender;
                feedbackAddr.sin_port = htons(feedbackPort);
                sendto(
                    feedbackSock,
                    reinterpret_cast<const char*>(feedback),
                    sizeof(feedback),
                    0,
                    reinterpret_cast<sockaddr*>(&feedbackAddr),
                    sizeof(feedbackAddr)
                );
            }
        }
    }

    closesocket(sock);
    closesocket(feedbackSock);
    WSACleanup();
    return 0;
}
