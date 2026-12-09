import CoreWLAN
import Foundation

let iface = CWWiFiClient.shared().interface()!
let channel = iface.wlanChannel()
print("cur|\(iface.rssiValue())|\(channel?.channelNumber ?? 0)|\(channel?.channelBand.rawValue ?? 0)|\(Int(iface.transmitRate()))")

// "cur" mode: compiled binary, current interface only (instant). A
// compiled binary gets no scan results (no Location attribution), but
// the current channel/RSSI above needs no permission. Full scans run
// through the swift interpreter, which macOS does attribute.
if CommandLine.arguments.contains("cur") {
    exit(0)
}

do {
    let nets = try iface.scanForNetworks(withName: nil)
    let sorted = nets.sorted { $0.rssiValue > $1.rssiValue }
    for net in sorted {
        guard let ssid = net.ssid else { continue }
        let clean = ssid.replacingOccurrences(of: "|", with: " ")
        print("net|\(clean)|\(net.rssiValue)|\(net.wlanChannel?.channelNumber ?? 0)")
    }
} catch {
    print("err|\(error)")
}
