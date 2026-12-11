import Foundation

struct ProxyNode: Equatable, Sendable {
    enum Kind: String, Sendable { case vmess, vless }
    let kind: Kind
    let name: String
    let host: String
    let port: Int
    let originalLink: String
}

enum Subscription {
    enum ParseError: LocalizedError {
        case noSupportedNodes

        var errorDescription: String? {
            "订阅中没有可识别的 VMess 或 VLESS 节点。"
        }
    }

    static func parse(_ body: String) throws -> [ProxyNode] {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let decoded = decodeBase64(text).flatMap { String(data: $0, encoding: .utf8) }
        var seen = Set<String>()
        let nodes = (decoded ?? text).components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .compactMap(parseLink)
            .filter { seen.insert($0.originalLink).inserted }
        guard !nodes.isEmpty else { throw ParseError.noSupportedNodes }
        return nodes
    }

    private static func parseLink(_ link: String) -> ProxyNode? {
        if link.hasPrefix("vmess://"),
           let data = decodeBase64(String(link.dropFirst("vmess://".count))),
           let config = try? JSONDecoder().decode(VMessConfig.self, from: data),
           !config.add.isEmpty, UUID(uuidString: config.id) != nil,
           (1...65535).contains(config.port) {
            return ProxyNode(kind: .vmess, name: config.ps ?? config.add,
                             host: config.add, port: config.port, originalLink: link)
        }
        guard let url = URLComponents(string: link), url.scheme == "vless",
              let user = url.user, UUID(uuidString: user) != nil,
              let host = url.host, !host.isEmpty,
              let port = url.port, (1...65535).contains(port) else { return nil }
        return ProxyNode(kind: .vless, name: url.fragment ?? host,
                         host: host, port: port, originalLink: link)
    }

    private static func decodeBase64(_ encoded: String) -> Data? {
        let normalized = String(encoded.filter { !$0.isWhitespace })
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padding = (4 - normalized.count % 4) % 4
        return Data(base64Encoded: normalized + String(repeating: "=", count: padding))
    }

    private struct VMessConfig: Decodable {
        enum CodingKeys: String, CodingKey { case add, id, ps, port }
        let add: String
        let id: String
        let ps: String?
        let port: Int

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            add = try values.decode(String.self, forKey: .add)
            id = try values.decode(String.self, forKey: .id)
            ps = try values.decodeIfPresent(String.self, forKey: .ps)
            if let number = try? values.decode(Int.self, forKey: .port) {
                port = number
            } else {
                let raw = try values.decode(String.self, forKey: .port)
                guard let number = Int(raw) else {
                    throw DecodingError.dataCorruptedError(forKey: .port, in: values,
                                                          debugDescription: "Invalid port")
                }
                port = number
            }
        }
    }
}
