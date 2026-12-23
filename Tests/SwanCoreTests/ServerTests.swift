// Author: Claude Opus 5.6 Low
// Date: 23-December-2026
// PURPOSE: Checks how LM Studio's and Tailscale's answers are read, and which addresses may be added. Uses made-up
//          answers; no server or network is contacted.
// SRP/DRY check: Pass - chat streaming is tested in SwanCoreTests.swift.
import Foundation
import Testing
@testable import SwanCore

@Test func studioModelsAreListedLoadedFirst() throws {
    let models = try LMStudio.parse(Data(#"""
        {"models":[{"type":"embedding","key":"e"},{"type":"llm","key":"a","display_name":"A","loaded_instances":[]},
        {"type":"llm","key":"z","display_name":"Z","params_string":"8B","quantization":{"name":"Q4"},"loaded_instances":[{"id":"z:1"}]}]}
        """#.utf8))
    #expect(models.map(\.key) == ["z", "a"] && models[0].loaded == ["z:1"] && models[0].detail == "8B, Q4")
}

@Test func tailscaleDevicesAreSorted() throws {
    let devices = try Tailscale.parse(Data(#"""
        # a warning line
        {"BackendState":"Running","Self":{"ID":"0","HostName":"me","UserID":1},"Peer":{
        "k1":{"ID":"1","HostName":"localhost","DNSName":"box.example.ts.net.","OS":"linux","UserID":1,"TailscaleIPs":["fd7a::1","100.64.0.1"],"Online":true},
        "k2":{"ID":"2","HostName":"phone","DNSName":"phone.example.ts.net.","OS":"iOS","UserID":2,"TailscaleIPs":["100.64.0.2"],"Online":true},
        "k3":{"ID":"3","HostName":"exit","DNSName":"se-1.mullvad.ts.net.","OS":"linux","UserID":3,"TailscaleIPs":["100.64.0.3"],"Online":true}}}
        """#.utf8))
    #expect(devices.map(\.name) == ["box", "phone"] && devices[0].address == "100.64.0.1")
    #expect(devices[0].own && devices[0].canServe && !devices[1].own && !devices[1].canServe)
    #expect(throws: EngineError.self) { try Tailscale.parse(Data(#"{"BackendState":"Stopped"}"#.utf8)) }
}

@Test func onlyPrivateAddressesCanBeAdded() throws {
    #expect(try SavedServer(name: "", typed: " 192.168.1.5:1234/ ").url.absoluteString == "http://192.168.1.5:1234/v1")
    #expect(try SavedServer(name: "", typed: "https://box.example.ts.net/v1").name == "box.example.ts.net")
    #expect(try SavedServer(name: "", typed: "box:1234").url.host() == "box")
    #expect(try SavedServer(name: "", typed: "localhost:1234").url.host() == "127.0.0.1")
    for bad in ["example.com", "134744072", "http://user:pass@192.168.1.5", "file:///etc", "", "http://192.168.1.5.example.com"] {
        #expect(throws: EngineError.self, "\(bad)") { try SavedServer(name: "", typed: bad) }
    }
}
