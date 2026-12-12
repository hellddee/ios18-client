import SwiftUI
import NetworkExtension
import Security

@main
struct Drift: App {
    var body: some Scene { WindowGroup { Home() } }
}

enum Vault {
    static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.hellddee.drift",
        kSecAttrAccount as String: "nodes"
    ]
    static func read() -> String {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    static func save(_ value: String) throws {
        let data = [kSecValueData as String: Data(value.utf8)]
        var status = SecItemUpdate(query as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            var item = query.merging(data) { _, new in new }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Config.Failure.invalid }
    }
}

struct Home: View {
    @State private var source = ""
    @State private var nodes = (try? Subscription.parse(Vault.read())) ?? []
    @State private var selected = 0
    @State private var manager: NETunnelProviderManager?
    @State private var status: NEVPNStatus = .disconnected
    @State private var busy = false
    @State private var message = ""
    private var active: Bool { [.connected,.connecting,.reasserting].contains(status) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(status == .connected ? "已连接" : active ? "正在连接" : status == .disconnecting ? "正在断开" : "未连接",
                          systemImage: status == .connected ? "lock.shield.fill" : "globe")
                    Button(active ? "断开连接" : "连接") { Task { await toggle() } }
                        .disabled(busy || status == .disconnecting || (!active && nodes.isEmpty))
                    if !message.isEmpty { Text(message).foregroundStyle(.red) }
                }
                Section("导入") {
                    SecureField("HTTPS 订阅地址或节点链接", text: $source)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("导入节点") { Task { await load() } }.disabled(source.isEmpty)
                }.disabled(busy || active)
                Section("节点") {
                    ForEach(nodes.indices, id: \.self) { index in
                        Button { selected = index } label: {
                            HStack {
                                Text(nodes[index].name).foregroundStyle(.primary)
                                Spacer()
                                Text(nodes[index].kind.rawValue.uppercased()).font(.caption)
                                if selected == index { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }.disabled(active || busy)
            }.navigationTitle("云渡")
        }
        .task {
            busy = true
            defer { busy = false }
            do { try await restore() } catch { message = "读取 VPN 配置失败" }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NEVPNStatusDidChange)) { _ in
            status = manager?.connection.status ?? .disconnected
        }
    }

    func restore() async throws {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        manager = managers.first { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Config.tunnelID }
        status = manager?.connection.status ?? .disconnected
    }

    func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            var body = source.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: body), url.scheme == "https" {
                let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      data.count <= 4_194_304 else { throw URLError(.badServerResponse) }
                body = String(decoding: data, as: UTF8.self)
            }
            let parsed = try Subscription.parse(body)
            try Vault.save(parsed.map(\.originalLink).joined(separator: "\n"))
            nodes = parsed
            selected = 0
            source = ""
            message = ""
        } catch is URLError { message = "订阅下载失败，请检查网络和地址" }
        catch { message = "无法导入，请检查节点格式或钥匙串权限" }
    }

    func toggle() async {
        guard !busy else { return }
        if active { manager?.connection.stopVPNTunnel(); return }
        guard nodes.indices.contains(selected) else { return }
        busy = true
        defer { busy = false }
        message = ""
        do {
            let config = try Config.make(nodes[selected].originalLink)
            try await restore()
            let vpn = manager ?? NETunnelProviderManager()
            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = Config.tunnelID
            proto.serverAddress = "云渡"
            vpn.protocolConfiguration = proto
            vpn.localizedDescription = "云渡"
            vpn.isEnabled = true
            try await vpn.saveToPreferences()
            try await vpn.loadFromPreferences()
            manager = vpn
            guard let session = vpn.connection as? NETunnelProviderSession else { throw Config.Failure.invalid }
            try session.startTunnel(options: ["config": config as NSString])
            status = session.status
        } catch { message = "连接失败，请检查节点、VPN 授权及应用签名" }
    }
}
