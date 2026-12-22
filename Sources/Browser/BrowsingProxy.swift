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

    enum ProbeOutcome {
        case disabled
        case connected(status: Int, milliseconds: Int)
        case reachableOnly(String)
        case unreachable(String)
    }

    /// Uji nyata (v1.2.97): permintaan HTTPS kecil LEWAT proxy,
    /// bukan sekadar konfigurasi terpasang. Kalau gagal, cek TCP
    /// untuk membedakan proxy mati vs proxy hidup tapi internet
    /// lewat proxy yang gagal. Completion di main queue.
    static func probe(enabled: Bool, type: String, host: String, port: Int,
                      completion: @escaping (ProbeOutcome) -> Void) {
        guard enabled, !host.isEmpty, (1...65535).contains(port) else {
            completion(.disabled)
            return
        }
        let config = URLSessionConfiguration.ephemeral
        var proxy: [AnyHashable: Any] = [:]
        // Kunci dictionary yang sama dengan DownloadEngine (raw
        // CFNetwork keys; konstanta kCFNetworkProxies* macOS-only).
        if type.uppercased() == "SOCKS" {
            proxy["SOCKSEnable"] = true
            proxy["SOCKSProxy"] = host
            proxy["SOCKSPort"] = port
        } else {
            proxy["HTTPEnable"] = true
            proxy["HTTPProxy"] = host
            proxy["HTTPPort"] = port
            proxy["HTTPSEnable"] = true
            proxy["HTTPSProxy"] = host
            proxy["HTTPSPort"] = port
        }
        config.connectionProxyDictionary = proxy
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config)
        var request = URLRequest(url: URL(string: "https://www.gstatic.com/generate_204")!)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let started = Date()
        session.dataTask(with: request) { _, response, error in
            session.invalidateAndCancel()
            if let http = response as? HTTPURLResponse, error == nil {
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                DispatchQueue.main.async { completion(.connected(status: http.statusCode, milliseconds: ms)) }
                return
            }
            let message = error?.localizedDescription ?? "tidak ada respons"
            tcpReachable(host: host, port: port) { reachable in
                DispatchQueue.main.async {
                    completion(reachable ? .reachableOnly(message) : .unreachable(message))
                }
            }
        }.resume()
    }

    private static func tcpReachable(host: String, port: Int, completion: @escaping (Bool) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else { completion(false); return }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        let lock = NSLock()
        var finished = false
        let finish: (Bool) -> Void = { ok in
            lock.lock()
            let first = !finished
            finished = true
            lock.unlock()
            guard first else { return }
            connection.cancel()
            completion(ok)
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready: finish(true)
            case .failed, .cancelled: finish(false)
            default: break
            }
        }
        connection.start(queue: .global(qos: .utility))
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) { finish(false) }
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

/// Profil proxy tersimpan (v1.3.51): daftar proxy + ganti cepat.
/// Disimpan terpisah di UserDefaults supaya skema AppSettings
/// tidak berubah (decode settings lama tidak boleh gagal hanya
/// karena field baru). Proxy aktif tetap field proxy* di
/// AppSettings; profil hanya jalan pintas mengisinya.
struct ProxyProfile: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var type: String // HTTP / SOCKS
    var host: String
    var port: Int
    var label: String { name.isEmpty ? "\(host):\(port)" : name }
    var detail: String { "\(type) \(host):\(port)" }
}

enum ProxyProfiles {
    private static let key = "mjr-proxy-profiles"
    static func load() -> [ProxyProfile] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([ProxyProfile].self, from: data) else { return [] }
        return decoded
    }
    static func save(_ profiles: [ProxyProfile]) {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    /// Simpan proxy saat ini sebagai profil; duplikat host/port/type
    /// yang sama tidak ditambah dua kali.
    @discardableResult
    static func addCurrent(type: String, host: String, port: Int) -> [ProxyProfile] {
        var profiles = load()
        let cleanHost = host.trimmingCharacters(in: .whitespaces)
        guard !cleanHost.isEmpty, (1...65535).contains(port) else { return profiles }
        if !profiles.contains(where: { $0.type == type && $0.host == cleanHost && $0.port == port }) {
            profiles.append(ProxyProfile(name: "\(cleanHost):\(port)", type: type, host: cleanHost, port: port))
            save(profiles)
        }
        return profiles
    }
}
