import Foundation
import Network
import WebKit

/// Proxy untuk BROWSING di WKWebView (v1.2.83).
///
/// Download sudah lama memakai proxy lewat URLSession (`connectionProxyDictionary`
/// di DownloadEngine), tapi WKWebView mengabaikan konfigurasi itu. Sejak iOS 17,
/// WebKit menyediakan API publik `WKWebsiteDataStore.proxyConfigurations` yang
/// menerima `ProxyConfiguration` dari framework Network — termasuk SOCKS5, yang
/// dipakai ByeDPIBg di 127.0.0.1:10800.
///
/// Perilaku:
/// - Proxy mati / host kosong / port di luar 1...65535: konfigurasi dikosongkan,
///   browsing kembali direct. Bukan bypass diam-diam: kalau proxy ON tapi tidak
///   terjangkau, WebKit menggagalkan load dengan error yang terlihat.
/// - Dipasang ke data store SEBELUM WebView dibuat (tab baru) dan ke store
///   default bersama saat setting berubah; tab yang sudah terbuka sebelum
///   toggle berubah perlu sekali reload (ditangani pemanggil).
/// - iOS 16 ke bawah: API tidak ada — helper menjadi no-op dan browsing tetap
///   direct. Download via proxy tidak terpengaruh (jalur URLSession terpisah).
enum BrowsingProxy {
    static func apply(to dataStore: WKWebsiteDataStore, enabled: Bool, type: String, host: String, port: Int) {
        if #available(iOS 17.0, macOS 14.0, *) {
            dataStore.proxyConfigurations = configurations(enabled: enabled, type: type, host: host, port: port)
        }
    }

    static func applyToDefaultStore(enabled: Bool, type: String, host: String, port: Int) {
        apply(to: WKWebsiteDataStore.default(), enabled: enabled, type: type, host: host, port: port)
    }

    @available(iOS 17.0, macOS 14.0, *)
    static func configurations(enabled: Bool, type: String, host: String, port: Int) -> [ProxyConfiguration] {
        guard enabled, !host.isEmpty, (1...65535).contains(port),
              let proxyPort = NWEndpoint.Port(rawValue: UInt16(port)) else { return [] }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: proxyPort)
        if type.uppercased() == "SOCKS" {
            return [ProxyConfiguration(socksv5Proxy: endpoint)]
        }
        return [ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: nil)]
    }
}
