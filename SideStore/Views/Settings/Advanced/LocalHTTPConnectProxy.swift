import Foundation
import Network

/// A loopback-only HTTP CONNECT proxy. It forwards encrypted TCP streams without
/// inspecting or modifying TLS payloads.
final class LocalHTTPConnectProxy {
    static let shared = LocalHTTPConnectProxy()

    private let queue = DispatchQueue(label: "com.localstore.proxy", qos: .userInitiated)
    private let port = NWEndpoint.Port(rawValue: 8899)!
    private var listener: NWListener?
    private(set) var isRunning = false
    var onStateChange: ((Bool, Error?) -> Void)?

    private init() {}

    func start() {
        queue.async { [weak self] in
            guard let self, self.listener == nil else { return }
            do {
                let parameters = NWParameters.tcp
                parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(IPv4Address.loopback), port: self.port)
                let listener = try NWListener(using: parameters, on: self.port)
                listener.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.onStateChange?(true, nil)
                    case .failed(let error):
                        self.isRunning = false
                        self.onStateChange?(false, error)
                        self.listener?.cancel()
                        self.listener = nil
                    case .cancelled:
                        self.isRunning = false
                        self.onStateChange?(false, nil)
                        self.listener = nil
                    default:
                        break
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in
                    self?.accept(connection)
                }
                self.listener = listener
                // Bind explicitly to loopback; this proxy is not exposed to the LAN.
                listener.start(queue: self.queue)
            } catch {
                self.isRunning = false
                self.onStateChange?(false, error)
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isRunning = false
            self.listener?.cancel()
            self.listener = nil
            self.onStateChange?(false, nil)
        }
    }

    private func accept(_ client: NWConnection) {
        client.start(queue: queue)
        receiveConnectRequest(from: client, buffer: Data())
    }

    private func receiveConnectRequest(from client: NWConnection, buffer: Data) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            guard let self else { client.cancel(); return }
            if let error { self.reject(client, status: "502 Bad Gateway"); return }

            var requestData = buffer
            if let data { requestData.append(data) }
            guard requestData.count <= 16_384 else {
                self.reject(client, status: "431 Request Header Fields Too Large")
                return
            }

            guard let boundary = requestData.range(of: Data("\r\n\r\n".utf8)) else {
                if complete {
                    self.reject(client, status: "400 Bad Request")
                } else {
                    self.receiveConnectRequest(from: client, buffer: requestData)
                }
                return
            }

            let headerData = requestData[..<boundary.lowerBound]
            guard let header = String(data: headerData, encoding: .utf8),
                  let firstLine = header.components(separatedBy: "\r\n").first,
                  let target = Self.connectTarget(from: firstLine) else {
                self.reject(client, status: "400 Bad Request")
                return
            }

            let remainder = Data(requestData[boundary.upperBound...])
            self.openUpstream(for: target, client: client, initialPayload: remainder)
        }
    }

    private func openUpstream(for target: (host: String, port: NWEndpoint.Port), client: NWConnection, initialPayload: Data) {
        let upstream = NWConnection(host: NWEndpoint.Host(target.host), port: target.port, using: .tcp)
        upstream.stateUpdateHandler = { [weak self] state in
            guard let self else { client.cancel(); upstream.cancel(); return }
            switch state {
            case .ready:
                let response = Data("HTTP/1.1 200 Connection Established\r\nProxy-Agent: LocalStore\r\n\r\n".utf8)
                client.send(content: response, completion: .contentProcessed { error in
                    guard error == nil else { client.cancel(); upstream.cancel(); return }
                    if !initialPayload.isEmpty {
                        upstream.send(content: initialPayload, completion: .contentProcessed { sendError in
                            guard sendError == nil else { client.cancel(); upstream.cancel(); return }
                            self.relay(from: client, to: upstream)
                            self.relay(from: upstream, to: client)
                        })
                    } else {
                        self.relay(from: client, to: upstream)
                        self.relay(from: upstream, to: client)
                    }
                })
            case .failed:
                self.reject(client, status: "502 Bad Gateway")
                upstream.cancel()
            default:
                break
            }
        }
        upstream.start(queue: queue)
    }

    private func relay(from source: NWConnection, to destination: NWConnection) {
        source.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, complete, error in
            guard self != nil else { source.cancel(); destination.cancel(); return }
            if let error {
                source.cancel()
                destination.cancel()
                return
            }
            if let data, !data.isEmpty {
                destination.send(content: data, completion: .contentProcessed { sendError in
                    if sendError != nil {
                        source.cancel()
                        destination.cancel()
                    } else if complete {
                        source.cancel()
                        destination.cancel()
                    } else {
                        self?.relay(from: source, to: destination)
                    }
                })
            } else if complete {
                source.cancel()
                destination.cancel()
            } else {
                self?.relay(from: source, to: destination)
            }
        }
    }

    private func reject(_ connection: NWConnection, status: String) {
        let response = Data("HTTP/1.1 \(status)\r\nConnection: close\r\nContent-Length: 0\r\n\r\n".utf8)
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func connectTarget(from requestLine: String) -> (host: String, port: NWEndpoint.Port)? {
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 3, parts[0].uppercased() == "CONNECT" else { return nil }
        let authority = String(parts[1])

        let host: String
        let portString: String
        if authority.hasPrefix("["), let close = authority.firstIndex(of: "]") {
            host = String(authority[authority.index(after: authority.startIndex)..<close])
            let suffix = authority[authority.index(after: close)...]
            guard suffix.first == ":" else { return nil }
            portString = String(suffix.dropFirst())
        } else {
            guard let colon = authority.lastIndex(of: ":") else { return nil }
            host = String(authority[..<colon])
            portString = String(authority[authority.index(after: colon)...])
        }

        guard !host.isEmpty, let rawPort = UInt16(portString), rawPort > 0,
              let port = NWEndpoint.Port(rawValue: rawPort) else { return nil }
        return (host, port)
    }
}
