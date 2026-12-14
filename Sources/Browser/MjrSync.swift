// MJR Sync via Cloudflare (v1.3.31) — client iOS/Mac mengikuti
// format yang sama persis dengan Windows (MjrSync.cs): Worker
// pengguna sendiri, payload terenkripsi ujung-ke-ujung, server
// hanya ciphertext + metadata. Koleksi: bookmarks, passwords,
// history, tabs, settings, readingList. Konflik last-write-wins
// per koleksi (Version lebih tinggi menang; sama -> UpdatedAt
// lebih baru menang).
import SwiftUI
import CryptoKit
import CommonCrypto

struct MjrSyncEnvelope: Codable {
    var Version: Int64
    var UpdatedAtUnixMs: Int64
    var DeviceId: String
    var CiphertextBase64: String
    var SaltBase64: String
}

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
        get { defaults.string(forKey: "mjrSyncEndpoint") ?? "" }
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

    private func request(_ method: String, _ path: String, body: Data? = nil) async throws -> (Data, Int) {
        let base = endpoint.hasSuffix("/") ? String(endpoint.dropLast()) : endpoint
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(token, forHTTPHeaderField: "X-Sync-Token")
        req.setValue(deviceId, forHTTPHeaderField: "X-Sync-Device")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: req)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Sync satu koleksi: ambil remote, bandingkan versi/waktu,
    /// yang menang diterapkan/didorong. `localPayload` = JSON
    /// plaintext lokal; `apply` menerima JSON plaintext pemenang.
    func syncCollection(_ name: String, passphrase: String,
                        localPayload: () -> Data,
                        apply: (Data) -> Void) async throws {
        let (remoteData, code) = try await request("GET", "/v1/collections/\(name)")
        let localVersion = Int64(defaults.integer(forKey: "mjrSyncVersion"))
        if code == 200, let remote = try? JSONDecoder().decode(MjrSyncEnvelope.self, from: remoteData) {
            let localUpdated = Int64(defaults.integer(forKey: "mjrSyncUpdated-\(name)"))
            let remoteWins = remote.Version > localVersion ||
                (remote.Version == localVersion && remote.UpdatedAtUnixMs > localUpdated)
            if remoteWins {
                guard let cipher = Data(base64Encoded: remote.CiphertextBase64),
                      let salt = Data(base64Encoded: remote.SaltBase64),
                      let plain = MjrSyncCrypto.decrypt(cipher, salt: salt, passphrase: passphrase) else {
                    throw NSError(domain: "MjrSync", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Dekripsi gagal — passphrase salah?"])
                }
                apply(plain)
                defaults.set(Int(remote.Version), forKey: "mjrSyncVersion")
                defaults.set(Int(remote.UpdatedAtUnixMs), forKey: "mjrSyncUpdated-\(name)")
                return
            }
        } else if code != 404 {
            throw NSError(domain: "MjrSync", code: code,
                          userInfo: [NSLocalizedDescriptionKey: "Server sync menjawab \(code)"])
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        guard let (cipher, salt) = MjrSyncCrypto.encrypt(localPayload(), passphrase: passphrase) else {
            throw NSError(domain: "MjrSync", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Enkripsi gagal"])
        }
        let envelope = MjrSyncEnvelope(Version: nextVersion(), UpdatedAtUnixMs: now,
                                       DeviceId: deviceId,
                                       CiphertextBase64: cipher.base64EncodedString(),
                                       SaltBase64: salt.base64EncodedString())
        let (_, putCode) = try await request("PUT", "/v1/collections/\(name)",
                                             body: JSONEncoder().encode(envelope))
        guard putCode == 200 || putCode == 201 || putCode == 204 else {
            throw NSError(domain: "MjrSync", code: putCode,
                          userInfo: [NSLocalizedDescriptionKey: "Upload sync gagal (\(putCode))"])
        }
        defaults.set(Int(now), forKey: "mjrSyncUpdated-\(name)")
    }

    func syncAll(store: DownloadStore, passphrase: String) async {
        guard !endpoint.isEmpty, !token.isEmpty, !passphrase.isEmpty else {
            statusText = "Isi endpoint, token, dan passphrase dulu"
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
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
            try await syncCollection("readingList", passphrase: passphrase, localPayload: {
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
                    SecureField("Token perangkat", text: $token)
                    SecureField("Passphrase sync", text: $passphrase)
                }
                Section {
                    Button(engine.isSyncing ? "Menyinkronkan…" : "Sync sekarang") {
                        engine.endpoint = endpoint.trimmingCharacters(in: .whitespaces)
                        engine.token = token.trimmingCharacters(in: .whitespaces)
                        Task { await engine.syncAll(store: store, passphrase: passphrase) }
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
