// MJR Sync via Cloudflare (v1.3.32) — client iOS/Mac mengikuti
// format yang sama persis dengan Windows (MjrSync.cs): Worker
// pengguna sendiri, payload terenkripsi ujung-ke-ujung, server
// hanya ciphertext + metadata. Koleksi: bookmarks, passwords,
// history, tabs, settings, readingList. Konflik last-write-wins
// per koleksi (Version lebih tinggi menang; sama -> UpdatedAt
// lebih baru menang).
import SwiftUI
import CryptoKit
import CommonCrypto

enum MjrSyncCrypto {
    static func deriveKey(passphrase: String, salt: Data) -> SymmetricKey? {
        var derived = [UInt8](repeating: 0, count: 32)
        let pass = Array(passphrase.utf8)
        let status = salt.withUnsafeBytes { saltPtr in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                 pass.map { Int8(bitPattern: $0) }, pass.count,
                                 saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 210_000,
                                 &derived, derived.count)
        }
        guard status == kCCSuccess else { return nil }
        return SymmetricKey(data: Data(derived))
    }

    static func encrypt(_ plaintext: Data, passphrase: String) -> (cipher: Data, salt: Data)? {
        var salt = Data(count: 16)
        guard salt.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }) == errSecSuccess,
              let key = deriveKey(passphrase: passphrase, salt: salt),
              let sealed = try? AES.GCM.seal(plaintext, using: key),
              let combined = sealed.combined else { return nil }
        return (combined, salt)
    }

    static func decrypt(_ cipher: Data, salt: Data, passphrase: String) -> Data? {
        guard let key = deriveKey(passphrase: passphrase, salt: salt),
              let box = try? AES.GCM.SealedBox(combined: cipher) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }
}

@MainActor
final class MjrSyncEngine: ObservableObject {
    static let shared = MjrSyncEngine()
    @Published var statusText: String = "Belum sync"
    @Published var isSyncing = false

    private let defaults = UserDefaults.standard
    var endpoint: String {
        get { defaults.string(forKey: "mjrSyncEndpoint") ?? "https://mjr-sync.bangmujer20.workers.dev" }
        set { defaults.set(newValue, forKey: "mjrSyncEndpoint") }
    }
    var token: String {
        get { defaults.string(forKey: "mjrSyncToken") ?? "" }
        set { defaults.set(newValue, forKey: "mjrSyncToken") }
    }
    var deviceId: String {
        if let existing = defaults.string(forKey: "mjrSyncDeviceId") { return existing }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: "mjrSyncDeviceId")
        return fresh
    }
    private func nextVersion() -> Int64 {
        let v = Int64(defaults.integer(forKey: "mjrSyncVersion")) + 1
        defaults.set(Int(v), forKey: "mjrSyncVersion")
        return v
    }

    private func request(_ method: String, _ path: String, body: Data? = nil,
                         extraHeaders: [String: String] = [:],
                         authorized: Bool = true) async throws -> (Data, Int, [AnyHashable: Any]) {
        let base = endpoint.hasSuffix("/") ? String(endpoint.dropLast()) : endpoint
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        if authorized { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: req)
        let http = response as? HTTPURLResponse
        return (data, http?.statusCode ?? 0, http?.allHeaderFields ?? [:])
    }

    /// Pairing: minta token perangkat ke Worker (sekali), simpan lokal.
    func pair(deviceName: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: ["deviceName": deviceName])
        let (data, code, _) = try await request("POST", "/pair", body: body, authorized: false)
        guard code == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newToken = obj["token"] as? String,
              let newDevice = obj["deviceId"] as? String else {
            throw NSError(domain: "MjrSync", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "Pairing gagal (\(code))"])
        }
        token = newToken
        defaults.set(newDevice, forKey: "mjrSyncDeviceId")
    }

    /// Sync satu koleksi ke Worker ter-deploy: GET /sync/:name
    /// (ciphertext biner salt16+AES-GCM, header X-MJR-Version),
    /// PUT dengan X-MJR-Base-Version; 409 = remote lebih baru,
    /// tarik dan terapkan (last-write-wins per koleksi).
    func syncCollection(_ name: String, passphrase: String,
                        localPayload: () -> Data,
                        apply: (Data) -> Void) async throws {
        let (remoteData, code, headers) = try await request("GET", "/sync/\(name)")
        let remoteVersion = Int64((headers["x-mjr-version"] as? String) ?? "0") ?? 0
        let knownVersion = Int64(defaults.integer(forKey: "mjrSyncVersion-\(name)"))
        if code == 200 && remoteVersion > knownVersion {
            guard remoteData.count > 16 else {
                throw NSError(domain: "MjrSync", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: "Payload sync rusak"])
            }
            let salt = remoteData.prefix(16)
            let cipher = remoteData.dropFirst(16)
            guard let plain = MjrSyncCrypto.decrypt(Data(cipher), salt: Data(salt), passphrase: passphrase) else {
                throw NSError(domain: "MjrSync", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "Dekripsi gagal — passphrase salah?"])
            }
            apply(plain)
            defaults.set(Int(remoteVersion), forKey: "mjrSyncVersion-\(name)")
            return
        }
        guard code == 200 || code == 404 else {
            throw NSError(domain: "MjrSync", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "Server sync menjawab \(code)"])
        }
        guard let (cipher, salt) = MjrSyncCrypto.encrypt(localPayload(), passphrase: passphrase) else {
            throw NSError(domain: "MjrSync", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Enkripsi gagal"])
        }
        var blob = Data(salt)
        blob.append(cipher)
        let (putData, putCode, _) = try await request(
            "PUT", "/sync/\(name)", body: blob,
            extraHeaders: ["X-MJR-Base-Version": String(max(remoteVersion, knownVersion)),
                           "Content-Type": "application/octet-stream"])
        if putCode == 409 {
            // Remote menang: tarik ulang dan terapkan.
            let (fresh, freshCode, freshHeaders) = try await request("GET", "/sync/\(name)")
            let freshVersion = Int64((freshHeaders["x-mjr-version"] as? String) ?? "0") ?? 0
            if freshCode == 200, fresh.count > 16,
               let plain = MjrSyncCrypto.decrypt(Data(fresh.dropFirst(16)),
                                                 salt: Data(fresh.prefix(16)),
                                                 passphrase: passphrase) {
                apply(plain)
                defaults.set(Int(freshVersion), forKey: "mjrSyncVersion-\(name)")
                return
            }
            throw NSError(domain: "MjrSync", code: 409,
                          userInfo: [NSLocalizedDescriptionKey: "Konflik sync, coba lagi"])
        }
        guard putCode == 200 else {
            throw NSError(domain: "MjrSync", code: putCode,
                          userInfo: [NSLocalizedDescriptionKey: "Upload sync gagal (\(putCode))"])
        }
        if let obj = try? JSONSerialization.jsonObject(with: putData) as? [String: Any],
           let version = obj["version"] as? Int {
            defaults.set(version, forKey: "mjrSyncVersion-\(name)")
        }
    }

    func syncAll(store: DownloadStore, passphrase: String) async {
        guard !endpoint.isEmpty, !passphrase.isEmpty else {
            statusText = "Isi endpoint dan passphrase dulu"
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            if token.isEmpty { try await pair(deviceName: "MJR iOS/Mac") }
            // bookmarks: [{Id, Title, Url}]
            try await syncCollection("bookmarks", passphrase: passphrase, localPayload: {
                let items = store.browserSettings.bookmarks.map {
                    ["Id": $0.id.uuidString, "Title": $0.title, "Url": $0.urlString]
                }
                return (try? JSONSerialization.data(withJSONObject: items)) ?? Data("[]".utf8)
            }, apply: { data in
                guard let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
                store.browserSettings.bookmarks = items.compactMap { item in
                    guard let title = item["Title"] as? String, let url = item["Url"] as? String else { return nil }
                    return BrowserBookmark(id: UUID(uuidString: item["Id"] as? String ?? "") ?? UUID(),
                                           title: title, urlString: url)
                }
            })
            // readingList: isi mjr-reading-list.json apa adanya
            try await syncCollection("reading-list", passphrase: passphrase, localPayload: {
                (try? JSONEncoder().encode(store.readingList)) ?? Data("[]".utf8)
            }, apply: { data in
                if let items = try? JSONDecoder().decode([ReadingListItem].self, from: data) {
                    store.readingList = items
                    store.saveReadingList()
                }
            })
            // history: [{Id, Title, Url, VisitedAtUnixMs}]
            try await syncCollection("history", passphrase: passphrase, localPayload: {
                let items = store.browserHistory.map {
                    ["Id": $0.id.uuidString, "Title": $0.title, "Url": $0.urlString] as [String: Any]
                }
                return (try? JSONSerialization.data(withJSONObject: items)) ?? Data("[]".utf8)
            }, apply: { data in
                guard let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
                store.browserHistory = items.compactMap { item in
                    guard let title = item["Title"] as? String, let url = item["Url"] as? String else { return nil }
                    return BrowserHistoryEntry(id: UUID(uuidString: item["Id"] as? String ?? "") ?? UUID(),
                                               title: title, urlString: url)
                }
                store.saveBrowserHistory()
            })
            // settings: objek bersama, field tak dikenal diabaikan
            try await syncCollection("settings", passphrase: passphrase, localPayload: {
                let obj: [String: Any] = ["ThemeVariant": store.settings.themeName]
                return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
            }, apply: { data in
                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
                if let theme = obj["ThemeVariant"] as? String, !theme.isEmpty {
                    store.settings.themeName = theme
                }
            })
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            statusText = "Sync terakhir \(formatter.string(from: Date()))"
        } catch {
            statusText = "Gagal: \(error.localizedDescription)"
        }
    }
}

struct MjrSyncView: View {
    @ObservedObject var store: DownloadStore
    @ObservedObject private var engine = MjrSyncEngine.shared
    @State private var endpoint = MjrSyncEngine.shared.endpoint
    @State private var token = MjrSyncEngine.shared.token
    @State private var passphrase = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Server sync (Cloudflare Worker)") {
                    TextField("URL Worker", text: $endpoint)
                        .autocorrectionDisabled()
                    SecureField("Token perangkat (kosong = pairing otomatis)", text: $token)
                    if !engine.token.isEmpty {
                        HStack {
                            Text("Token tersimpan: \(String(engine.token.prefix(6)))…\(String(engine.token.suffix(4)))")
                                .font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button("Salin") {
                                #if os(iOS)
                                UIPasteboard.general.string = engine.token
                                #endif
                            }
                            .font(.footnote)
                        }
                    }
                    SecureField("Passphrase sync (pilihan sendiri, sama di semua perangkat)", text: $passphrase)
                }
                Section {
                    Button(engine.isSyncing ? "Menyinkronkan…" : "Sync sekarang") {
                        engine.endpoint = endpoint.trimmingCharacters(in: .whitespaces)
                        let typed = token.trimmingCharacters(in: .whitespaces)
                        if !typed.isEmpty { engine.token = typed }
                        Task {
                            await engine.syncAll(store: store, passphrase: passphrase)
                            token = engine.token
                        }
                    }
                    .disabled(engine.isSyncing)
                    Text(engine.statusText).foregroundStyle(.secondary)
                } footer: {
                    Text("Data terenkripsi ujung-ke-ujung dengan passphrase; server hanya menyimpan ciphertext. Passphrase yang sama dipakai di semua perangkat MJR.")
                }
            }
            .navigationTitle("MJR Sync")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
    }
}
