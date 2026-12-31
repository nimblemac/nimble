import Foundation
import Network

/// Waits on this Mac only (127.0.0.1) for the browser to come back from ChatGPT, then closes.
final class CallbackListener: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "nimble.callback")
    private var visits: AsyncStream<String>.Continuation?
    let paths: AsyncStream<String>
    private static let longestRequest = 16_384
    private static let page = """
    <!doctype html><html lang="en"><meta charset="utf-8"><title>Nimble</title><style>body{margin:0;height:100vh;display:grid;place-items:center;\
    background:radial-gradient(60% 55% at 50% 42%,#12443b,#08211e 55%,#040f0e);color:#f3f7f5;font:500 28px system-ui;letter-spacing:-.03em}</style>\
    <p>You can go back to Nimble.</p></html>
    """

    init(port: NWEndpoint.Port) throws {
        let setup = NWParameters.tcp
        setup.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        listener = try NWListener(using: setup)
        var later: AsyncStream<String>.Continuation?
        paths = AsyncStream { later = $0 }
        visits = later
    }

    /// Starts before the browser opens, so the answer can't arrive too early.
    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [weak self] in self?.serve($0) }
        let states = AsyncStream<NWListener.State> { later in listener.stateUpdateHandler = { later.yield($0) } }
        listener.start(queue: queue)
        for await state in states {
            switch state {
            case .ready: return listener.port?.rawValue ?? 0
            case .failed(let error), .waiting(let error): throw error
            case .cancelled: throw CancellationError()
            default: continue
            }
        }
        throw CancellationError()
    }

    func stop() {
        listener.cancel()
        visits?.finish()
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: Self.longestRequest) { [weak self] data, _, _, _ in
            let line = data.map { String(decoding: $0, as: UTF8.self) }?.split(separator: "\r\n").first?.split(separator: " ") ?? []
            let isAnswer = line.count >= 2 && line[0] == "GET" && line[1].hasPrefix("/auth/callback")
            let body = isAnswer ? Self.page : ""
            let head = "HTTP/1.1 \(isAnswer ? "200 OK" : "404 Not Found")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
            connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
            if isAnswer { self?.visits?.yield(String(line[1])) }
        }
    }
}
