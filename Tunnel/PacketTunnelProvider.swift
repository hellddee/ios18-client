import NetworkExtension
import Tun2SocksKit

final class PacketTunnelProvider: NEPacketTunnelProvider {
    override func startTunnel(options: [String: NSObject]?, completionHandler done: @escaping (Error?) -> Void) {
        guard let config = options?["config"] as? String else { done(Config.Failure.invalid); return }
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "192.0.2.1")
        let ipv4 = NEIPv4Settings(addresses: ["192.0.2.2"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [.default()]
        settings.ipv4Settings = ipv4
        let ipv6 = NEIPv6Settings(addresses: ["fd00::2"], networkPrefixLengths: [64])
        ipv6.includedRoutes = [.default()]
        settings.ipv6Settings = ipv6
        settings.dnsSettings = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
        settings.mtu = 1500
        setTunnelNetworkSettings(settings) { error in
            if let error { done(error); return }
            let result = config.withCString { StartProxy(UnsafeMutablePointer(mutating: $0)) }
            guard result == 0 else { done(Config.Failure.invalid); return }
            let yaml = """
            tunnel:
              mtu: 1500
            socks5:
              port: \(Config.port)
              address: 127.0.0.1
              udp: 'udp'
            misc:
              task-stack-size: 24576
              log-level: error
            """
            Socks5Tunnel.run(withConfig: .string(content: yaml)) { code in
                if code != 0 { self.cancelTunnelWithError(Config.Failure.invalid) }
            }
            done(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler done: @escaping () -> Void) {
        Socks5Tunnel.quit()
        StopProxy()
        done()
    }
}
