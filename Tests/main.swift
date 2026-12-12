import Foundation

let identifier = "00000000-0000-4000-8000-000000000001"
let vless = "vless://\(identifier)@example.org:443#Test"
let vmessData = try JSONSerialization.data(withJSONObject: [
    "id": identifier, "add": "example.com", "port": "8443", "ps": "Demo"
])
let vmess = "vmess://" + vmessData.base64EncodedString()
let subscription = [vless, vmess, vless].joined(separator: "\r\n")
let nodes = try Subscription.parse(subscription)
precondition(nodes.count == 2)
precondition(nodes[0].kind == .vless && nodes[0].name == "Test")
precondition(nodes[1].kind == .vmess && nodes[1].port == 8443)
let decoded = try Subscription.parse(Data(subscription.utf8).base64EncodedString())
precondition(decoded == nodes)
for invalid in ["", "vmess://invalid", "vless://bad@example.org:443",
                "vless://\(identifier)@example.org:0"] {
    do {
        _ = try Subscription.parse(invalid)
        fatalError("Invalid subscription accepted")
    } catch Subscription.ParseError.noSupportedNodes {
        continue
    }
}
print("Subscription tests passed")
