import Foundation
import Darwin

enum OverlayClient {
    static let directory = "/var/mobile/Library/Caches/com.chaitu.andromeda.overlay"
    static let socketPath = directory + "/control.sock"
    static let maximumPacket = 4096

    static func address() -> sockaddr_un {
        var value = sockaddr_un()
        value.sun_family = sa_family_t(AF_UNIX)
        value.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(socketPath.utf8CString)
        withUnsafeMutableBytes(of: &value.sun_path) { storage in
            for i in 0..<min(bytes.count, storage.count) {
                storage[i] = UInt8(bitPattern: bytes[i])
            }
        }
        return value
    }

    static func configure(_ fd: Int32) {
        var enabled: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled,
                   socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 0, tv_usec: 200_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout,
                   socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout,
                   socklen_t(MemoryLayout<timeval>.size))
    }

    static func readPacket(_ fd: Int32) -> Data? {
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: 512)
        while result.count <= maximumPacket {
            let count = Darwin.recv(fd, &buffer, buffer.count, 0)
            guard count > 0 else { return nil }
            result.append(contentsOf: buffer.prefix(count))
            if let end = result.firstIndex(of: 10) {
                guard end <= maximumPacket else { return nil }
                return Data(result[..<end])
            }
        }
        return nil
    }

    @discardableResult
    static func writePacket(_ data: Data, to fd: Int32) -> Bool {
        guard data.count <= maximumPacket else { return false }
        var packet = data
        packet.append(10)
        return packet.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            var offset = 0
            while offset < raw.count {
                let count = Darwin.send(fd, base.advanced(by: offset), raw.count - offset, 0)
                guard count > 0 else { return false }
                offset += count
            }
            return true
        }
    }

    /// Local socket only. All operations are bounded; no network connections are made.
    static func request(_ command: OverlayCommand) -> OverlayReply? {
        guard let data = try? JSONEncoder().encode(command) else { return nil }
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        configure(fd)
        let oldFlags = fcntl(fd, F_GETFL)
        guard oldFlags >= 0, fcntl(fd, F_SETFL, oldFlags | O_NONBLOCK) >= 0 else { return nil }
        var addr = address()
        let connected = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if connected != 0 {
            guard errno == EINPROGRESS || errno == EAGAIN else { return nil }
            var event = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            guard Darwin.poll(&event, 1, 200) > 0 else { return nil }
            var error: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) == 0,
                  error == 0 else { return nil }
        }
        guard fcntl(fd, F_SETFL, oldFlags) >= 0,
              writePacket(data, to: fd), let reply = readPacket(fd) else { return nil }
        return try? JSONDecoder().decode(OverlayReply.self, from: reply)
    }
}
