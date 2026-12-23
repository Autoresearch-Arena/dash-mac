// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: Lists the machines on your Tailscale network and looks for model servers on one of them. Asks the
//          Tailscale program already on this Mac; no Tailscale account or key is needed here.
// SRP/DRY check: Pass - servers that are found are saved by ServerList.swift.
import Foundation

public struct TailscaleDevice: Sendable, Hashable, Identifiable {
    public let id, name, address, system: String
    public let online: Bool
    /// Yours, or a tagged machine of your network. False for a machine someone else shared with you.
    public let own: Bool
    /// Tagged machines belong to a network, not a person. A company can have hundreds, so they are only looked at when asked.
    public let tagged: Bool
    /// Phones and TVs do not run model servers.
    public var canServe: Bool { online && !["iOS", "android", "tvOS"].contains(system) }
    /// Tagged machines and those other people shared wait for a button.
    var isWorthAsking: Bool { canServe && own && !tagged }
}

public struct Tailscale: Sendable {
    public init() {}

    private static let programs = ["/Applications/Tailscale.app/Contents/MacOS/Tailscale", "/opt/homebrew/bin/tailscale", "/usr/local/bin/tailscale"]
    private static var program: String? { programs.first(where: FileManager.default.isExecutableFile) }
    public static var isInstalled: Bool { program != nil }

    public func devices() async throws -> [TailscaleDevice] {
        guard let program = Self.program else { throw EngineError(message: "Tailscale is not installed on this Mac.") }
        let result = try await Command.run(URL(filePath: program), ["status", "--json"], seconds: 10)
        guard result.succeeded else { throw EngineError(message: "Tailscale did not answer. Is it switched on?") }
        return try Self.parse(result.output)
    }

    /// Your own machines that are on and could have a model server: few enough to look at without being asked.
    public func ownMachines() async throws -> [TailscaleDevice] { try await devices().filter(\.isWorthAsking) }

    static func parse(_ data: Data) throws -> [TailscaleDevice] {
        struct Status: Decodable {
            struct Device: Decodable {
                let ID: String
                let HostName: String
                let DNSName: String?
                let OS: String?
                let UserID: Int?
                let TailscaleIPs: [String]?
                let Online: Bool?
                let Tags: [String]?
            }
            let BackendState: String
            let `Self`: Device?
            let Peer: [String: Device]?
        }
        // The program may print a warning line before the data.
        let status = try JSONDecoder().decode(Status.self, from: data.drop { $0 != UInt8(ascii: "{") })
        guard status.BackendState == "Running" else { throw EngineError(message: "Tailscale is not connected.") }
        return (status.Peer ?? [:]).values.compactMap { device in
            // Mullvad's exit servers also appear in the list, by the hundred.
            guard let address = device.TailscaleIPs?.first(where: { !$0.contains(":") }),
                  device.DNSName?.contains(".mullvad.ts.net") != true else { return nil }
            // The first part of the network name is what Tailscale's own app shows; the host name can be "localhost".
            let name = device.DNSName?.split(separator: ".").first.map(String.init) ?? device.HostName
            return TailscaleDevice(id: device.ID, name: name, address: address, system: device.OS ?? "", online: device.Online ?? false,
                                   own: device.UserID == status.Self?.UserID || device.Tags?.isEmpty == false,
                                   tagged: device.Tags?.isEmpty == false)
        }
        .sorted { ($0.online ? 0 : 1, $0.name) < ($1.online ? 0 : 1, $1.name) }
    }

    /// The usual ports of the four common model servers. One small request to each.
    private static let ports = [(1234, "LM Studio"), (11434, "Ollama"), (8080, "llama.cpp"), (8000, "vLLM")]

    public func servers(on device: TailscaleDevice) async -> [SavedServer] {
        await withTaskGroup(of: SavedServer?.self) { group in
            for (port, kind) in Self.ports {
                group.addTask {
                    let server = SavedServer(name: "\(kind) on \(device.name)", url: URL(string: "http://\(device.address):\(port)/v1")!)
                    return await LocalModels().answers(LocalServer(name: server.name, url: server.url, key: nil, origin: .saved)) ? server : nil
                }
            }
            return await group.reduce(into: []) { if let found = $1 { $0.append(found) } }.sorted { $0.name < $1.name }
        }
    }
}
