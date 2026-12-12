import Foundation

enum Config {
    static let tunnelID = "app.hellddee.drift.tunnel"
    static let port = 21809
    static func make(_ link: String) throws -> String {
        var fields = [String: String]()
        let proto: String
        if link.hasPrefix("vmess://") {
            proto = "vmess"
            let encoded = String(link.dropFirst(8)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            guard let data = Data(base64Encoded: encoded + String(repeating: "=", count: (4 - encoded.count % 4) % 4)),
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.invalid }
            fields = object.mapValues { String(describing: $0) }
        } else {
            proto = "vless"
            guard let url = URLComponents(string: link), url.scheme == proto else { throw Failure.invalid }
            for item in url.queryItems ?? [] { fields[item.name] = item.value }
            fields["id"] = url.user
            fields["add"] = url.host
            fields["port"] = url.port.map { String($0) }
            fields["net"] = fields["type"]
            fields["tls"] = fields["security"]
        }
        guard let address = fields["add"], let id = fields["id"],
              let port = Int(fields["port"] ?? ""), (1...65535).contains(port) else { throw Failure.invalid }
        let network = fields["net"] ?? "tcp"
        let security = fields["tls"].flatMap { $0.isEmpty ? nil : $0 } ?? "none"
        guard ["tcp","ws","grpc"].contains(network), ["tls","none","reality"].contains(security) else { throw Failure.invalid }
        var user: [String: Any] = ["id": id]
        if proto == "vmess" {
            user["security"] = fields["scy"] ?? "auto"
            user["alterId"] = Int(fields["aid"] ?? "") ?? 0
        } else {
            user["encryption"] = "none"
            user["flow"] = fields["flow"]
        }
        var stream: [String: Any] = ["network": network, "security": security]
        let host = fields["host"].flatMap { $0.isEmpty ? nil : $0 } ?? address
        let serverName = fields["sni"].flatMap { $0.isEmpty ? nil : $0 } ?? host
        if security == "tls" { stream["tlsSettings"] = ["serverName": serverName] }
        if security == "reality" {
            guard let key = fields["pbk"] else { throw Failure.invalid }
            stream["realitySettings"] = ["serverName": serverName, "publicKey": key,
                "shortId": fields["sid"] ?? "", "fingerprint": fields["fp"] ?? "chrome"]
        }
        if network == "ws" {
            stream["wsSettings"] = ["path": fields["path"] ?? "/", "headers": ["Host": host]] as [String: Any]
        }
        if network == "grpc" { stream["grpcSettings"] = ["serviceName": fields["serviceName"] ?? fields["path"] ?? ""] }
        let remote: [String: Any] = ["address": address, "port": port, "users": [user]]
        let outbound: [String: Any] = ["protocol": proto, "settings": ["vnext": [remote]], "streamSettings": stream]
        let inbound: [String: Any] = ["listen": "127.0.0.1", "port": Self.port, "protocol": "socks", "settings": ["udp": true]]
        let data = try JSONSerialization.data(withJSONObject: ["inbounds": [inbound], "outbounds": [outbound]])
        return String(decoding: data, as: UTF8.self)
    }
    enum Failure: Error { case invalid }
}
