import Foundation
import SwiftUI
import UIKit
import ZIPFoundation

/// Ikon aplikasi dari paket unduhan (IPA / APK / EXE) untuk baris
/// unduhan (v1.2.92, permintaan user). IPA & APK adalah ZIP: ikon
/// diambil dari entri di dalamnya (IPA: Payload/*.app lewat
/// Info.plist CFBundleIconFiles, fallback nama AppIcon/Icon;
/// APK: res/mipmap|drawable *launcher*/*icon* terbesar). EXE:
/// parser PE membaca resource RT_GROUP_ICON/RT_ICON (PNG langsung,
/// DIB 24/32bpp dikonversi). Semua kegagalan -> nil -> ikon
/// kategori generik seperti sebelumnya. Ikon yang hanya ada di
/// dalam Assets.car (IPA) atau adaptive-icon XML (APK) tidak
/// terbaca dan jatuh ke ikon generik — batas yang disadari.
/// Hasil (termasuk kegagalan) di-cache di disk per path+ukuran+
/// mtime supaya baris yang muncul lagi tidak mem-parsing ulang.
enum PackageIcon {
    static let supportedExtensions: Set<String> = ["ipa", "apk", "exe"]

    // MARK: - Cache

    private static var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("PackageIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func cacheKey(for fileURL: URL) -> String? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? -1
        let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        guard size >= 0 else { return nil }
        // FNV-1a 64-bit atas path|ukuran|mtime.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in "\(fileURL.path)|\(size)|\(mtime)".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    /// Data PNG ikon (dari cache atau ekstraksi baru). Aman dipanggil
    /// dari background queue; nil = tidak ada ikon yang terbaca.
    static func cachedIconData(for fileURL: URL) -> Data? {
        guard supportedExtensions.contains(fileURL.pathExtension.lowercased()),
              let key = cacheKey(for: fileURL) else { return nil }
        let pngURL = cacheDir.appendingPathComponent(key + ".png")
        let noneURL = cacheDir.appendingPathComponent(key + ".none")
        if let data = try? Data(contentsOf: pngURL), !data.isEmpty { return data }
        if FileManager.default.fileExists(atPath: noneURL.path) { return nil }
        let data = extractIconData(for: fileURL)
        if let data, !data.isEmpty {
            try? data.write(to: pngURL, options: .atomic)
            return data
        }
        try? Data().write(to: noneURL, options: .atomic)
        return nil
    }

    private static func extractIconData(for fileURL: URL) -> Data? {
        switch fileURL.pathExtension.lowercased() {
        case "ipa": return zipIconData(fileURL: fileURL, kind: .ipa)
        case "apk": return zipIconData(fileURL: fileURL, kind: .apk)
        case "exe": return exeIconData(fileURL: fileURL)
        default: return nil
        }
    }

    // MARK: - ZIP (IPA / APK)

    private enum ZipKind { case ipa, apk }

    private static func zipIconData(fileURL: URL, kind: ZipKind) -> Data? {
        guard let archive = try? Archive(url: fileURL, accessMode: .read) else { return nil }
        var entries: [Entry] = []
        for entry in archive {
            if entry.type == .file { entries.append(entry) }
            if entries.count > 50_000 { break }
        }
        let candidates: [Entry]
        switch kind {
        case .ipa: candidates = ipaIconCandidates(entries: entries, archive: archive)
        case .apk: candidates = apkIconCandidates(entries: entries)
        }
        for entry in candidates {
            guard entry.uncompressedSize > 0, entry.uncompressedSize <= 8_000_000,
                  let data = extractEntryData(archive: archive, entry: entry),
                  UIImage(data: data) != nil else { continue }
            return data
        }
        return nil
    }

    private static func extractEntryData(archive: Archive, entry: Entry) -> Data? {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("mjr-pkgicon-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard (try? archive.extract(entry, to: tmp)) != nil else { return nil }
        return try? Data(contentsOf: tmp)
    }

    private static func ipaIconCandidates(entries: [Entry], archive: Archive) -> [Entry] {
        // Payload/<Nama>.app/Info.plist -> direktori .app
        guard let plistEntry = entries.first(where: { entry in
            let parts = entry.path.split(separator: "/")
            return parts.count == 3 && parts[0] == "Payload"
                && parts[1].hasSuffix(".app") && parts[2] == "Info.plist"
        }) else { return [] }
        let appDir = plistEntry.path.split(separator: "/").prefix(2).joined(separator: "/") + "/"
        let appEntries = entries.filter {
            $0.path.hasPrefix(appDir) && !$0.path.dropFirst(appDir.count).contains("/")
        }
        // Nama ikon dari Info.plist (CFBundleIcons / CFBundleIconFiles).
        var iconNames: [String] = []
        if plistEntry.uncompressedSize <= 1_000_000,
           let data = extractEntryData(archive: archive, entry: plistEntry),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let dict = plist as? [String: Any] {
            if let icons = dict["CFBundleIcons"] as? [String: Any],
               let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
               let files = primary["CFBundleIconFiles"] as? [String] {
                iconNames += files
            }
            if let files = dict["CFBundleIconFiles"] as? [String] { iconNames += files }
            if let file = dict["CFBundleIconFile"] as? String { iconNames.append(file) }
        }
        var ranked: [Entry] = []
        if !iconNames.isEmpty {
            let bases = iconNames.map { name -> String in
                name.hasSuffix(".png") ? String(name.dropLast(4)) : name
            }
            ranked = appEntries.filter { entry in
                let file = (entry.path as NSString).lastPathComponent
                guard file.hasSuffix(".png") else { return false }
                let stem = String(file.dropLast(4))
                return bases.contains { stem == $0 || stem.hasPrefix($0 + "@") }
            }
        }
        if ranked.isEmpty {
            // Fallback: AppIcon*.png / Icon*.png di akar .app.
            ranked = appEntries.filter { entry in
                let file = (entry.path as NSString).lastPathComponent.lowercased()
                return file.hasSuffix(".png")
                    && (file.contains("appicon") || file.hasPrefix("icon"))
            }
        }
        return ranked.sorted { $0.uncompressedSize > $1.uncompressedSize }
    }

    private static func apkIconCandidates(entries: [Entry]) -> [Entry] {
        let densities = ["xxxhdpi", "xxhdpi", "xhdpi", "hdpi", "mdpi", "ldpi"]
        func score(_ entry: Entry) -> Int {
            let path = entry.path.lowercased()
            var s = 0
            for (i, d) in densities.enumerated() where path.contains(d) {
                s += (densities.count - i) * 100
                break
            }
            if path.contains("mipmap") { s += 50 }
            let file = (path as NSString).lastPathComponent
            if file == "ic_launcher.png" || file == "ic_launcher_round.png"
                || file == "ic_launcher.webp" || file == "ic_launcher_round.webp" { s += 40 }
            if file.contains("foreground") || file.contains("background") { s -= 30 }
            return s
        }
        return entries.filter { entry in
            let path = entry.path.lowercased()
            guard path.hasPrefix("res/") else { return false }
            let file = (path as NSString).lastPathComponent
            guard file.hasSuffix(".png") || file.hasSuffix(".webp") else { return false }
            return file.contains("launcher") || file.contains("icon")
        }.sorted {
            let a = score($0), b = score($1)
            return a != b ? a > b : $0.uncompressedSize > $1.uncompressedSize
        }
    }

    // MARK: - EXE (PE resources)

    private struct PEReader {
        let data: Data
        func u16(_ offset: Int) -> UInt16? {
            guard offset >= 0, offset + 2 <= data.count else { return nil }
            return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
        }
        func u32(_ offset: Int) -> UInt32? {
            guard offset >= 0, offset + 4 <= data.count else { return nil }
            return UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8)
                | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
        }
        func bytes(_ offset: Int, _ count: Int) -> Data? {
            guard offset >= 0, count >= 0, offset + count <= data.count else { return nil }
            return data.subdata(in: offset..<(offset + count))
        }
    }

    private static func exeIconData(fileURL: URL) -> Data? {
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { return nil }
        let r = PEReader(data: data)
        guard r.u16(0) == 0x5A4D,                       // "MZ"
              let peOffset = r.u32(0x3C).map(Int.init),
              r.u32(peOffset) == 0x0000_4550,           // "PE\0\0"
              let sectionCount = r.u16(peOffset + 6).map(Int.init),
              let optionalSize = r.u16(peOffset + 20).map(Int.init)
        else { return nil }
        let optional = peOffset + 24
        guard let magic = r.u16(optional) else { return nil }
        let dirsOffset: Int
        switch magic {
        case 0x10B: dirsOffset = optional + 96          // PE32
        case 0x20B: dirsOffset = optional + 112         // PE32+
        default: return nil
        }
        // Direktori resource = indeks 2.
        guard let resourceRVA = r.u32(dirsOffset + 2 * 8).map(Int.init), resourceRVA > 0
        else { return nil }
        // Peta RVA -> offset file lewat tabel section.
        struct Section { var virtualSize: Int; var virtualAddress: Int; var rawSize: Int; var rawPointer: Int }
        var sections: [Section] = []
        let sectionTable = optional + optionalSize
        for i in 0..<sectionCount {
            let s = sectionTable + i * 40
            guard let vs = r.u32(s + 8).map(Int.init),
                  let va = r.u32(s + 12).map(Int.init),
                  let rs = r.u32(s + 16).map(Int.init),
                  let rp = r.u32(s + 20).map(Int.init) else { return nil }
            sections.append(Section(virtualSize: vs, virtualAddress: va, rawSize: rs, rawPointer: rp))
        }
        func fileOffset(forRVA rva: Int) -> Int? {
            for s in sections {
                let span = max(s.virtualSize, s.rawSize)
                if rva >= s.virtualAddress, rva < s.virtualAddress + span {
                    return s.rawPointer + (rva - s.virtualAddress)
                }
            }
            return nil
        }
        guard let resourceBase = fileOffset(forRVA: resourceRVA) else { return nil }

        // Jalan direktori resource: tipe -> id -> bahasa -> data entry.
        // Mengembalikan [id: (offset, size)] untuk satu tipe resource.
        func resources(ofType type: UInt32) -> [UInt32: (offset: Int, size: Int)] {
            func entries(at dirOffset: Int) -> [(id: UInt32, target: Int, isDir: Bool)] {
                guard let named = r.u16(dirOffset + 12).map(Int.init),
                      let ids = r.u16(dirOffset + 14).map(Int.init),
                      named + ids <= 4096 else { return [] }
                var out: [(UInt32, Int, Bool)] = []
                for i in 0..<(named + ids) {
                    let e = dirOffset + 16 + i * 8
                    guard let name = r.u32(e), let target = r.u32(e + 4) else { break }
                    out.append((name, Int(target & 0x7FFF_FFFF), target & 0x8000_0000 != 0))
                }
                return out
            }
            var result: [UInt32: (Int, Int)] = [:]
            for typeEntry in entries(at: resourceBase) where typeEntry.id == type && typeEntry.isDir {
                for idEntry in entries(at: resourceBase + typeEntry.target) where idEntry.isDir {
                    for langEntry in entries(at: resourceBase + idEntry.target) where !langEntry.isDir {
                        let de = resourceBase + langEntry.target
                        if let rva = r.u32(de).map(Int.init),
                           let size = r.u32(de + 4).map(Int.init),
                           let offset = fileOffset(forRVA: rva),
                           result[idEntry.id] == nil {
                            result[idEntry.id] = (offset, size)
                        }
                    }
                }
            }
            return result
        }

        let groups = resources(ofType: 14)             // RT_GROUP_ICON
        let icons = resources(ofType: 3)               // RT_ICON
        guard let group = groups.values.first,
              let groupData = r.bytes(group.offset, min(group.size, 65_536)),
              groupData.count >= 6 else { return nil }
        let gr = PEReader(data: groupData)
        guard let count = gr.u16(4).map(Int.init), count > 0, count <= 256 else { return nil }
        struct Candidate { var area: Int; var bitCount: Int; var id: UInt32 }
        var candidates: [Candidate] = []
        for i in 0..<count {
            let e = 6 + i * 14
            guard e + 14 <= groupData.count else { break }
            let width = groupData[e] == 0 ? 256 : Int(groupData[e])
            let height = groupData[e + 1] == 0 ? 256 : Int(groupData[e + 1])
            let bitCount = gr.u16(e + 6).map(Int.init) ?? 0
            let id = gr.u16(e + 12).map(UInt32.init) ?? 0
            candidates.append(Candidate(area: width * height, bitCount: bitCount, id: id))
        }
        candidates.sort { ($0.area, $0.bitCount) > ($1.area, $1.bitCount) }
        for candidate in candidates {
            guard let icon = icons[candidate.id],
                  icon.size > 0, icon.size <= 8_000_000,
                  let bytes = r.bytes(icon.offset, icon.size) else { continue }
            if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]), UIImage(data: bytes) != nil {
                return bytes                            // ikon PNG (Vista+)
            }
            if let png = dibToPNG(bytes) { return png } // ikon DIB lama
        }
        return nil
    }

    /// Konversi ikon DIB (BITMAPINFOHEADER + XOR bitmap + AND mask)
    /// 24/32bpp BI_RGB menjadi PNG. Di luar itu nil.
    private static func dibToPNG(_ dib: Data) -> Data? {
        let r = PEReader(data: dib)
        guard let headerSize = r.u32(0).map(Int.init), headerSize >= 40,
              let width = r.u32(4).map({ Int(Int32(bitPattern: $0)) }), width > 0, width <= 1024,
              let rawHeight = r.u32(8).map({ Int(Int32(bitPattern: $0)) }), rawHeight != 0,
              let bitCount = r.u16(14).map(Int.init), bitCount == 24 || bitCount == 32,
              r.u32(16) == 0                            // BI_RGB saja
        else { return nil }
        let topDown = rawHeight < 0
        let height = abs(rawHeight) / 2                 // XOR + AND mask
        guard height > 0, height <= 1024 else { return nil }
        let xorStride = ((width * bitCount + 31) / 32) * 4
        let maskStride = ((width + 31) / 32) * 4
        let xorStart = headerSize
        let maskStart = xorStart + xorStride * height
        guard maskStart + maskStride * height <= dib.count else { return nil }
        let bytesPerPixel = bitCount / 8
        // Alpha 32bpp yang semuanya nol = tidak ada alpha asli,
        // pakai AND mask.
        var hasAlpha = false
        if bitCount == 32 {
            for y in 0..<height where !hasAlpha {
                for x in 0..<width where dib[xorStart + y * xorStride + x * 4 + 3] != 0 {
                    hasAlpha = true
                    break
                }
            }
        }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            let srcY = topDown ? y : (height - 1 - y)   // DIB umumnya bottom-up
            for x in 0..<width {
                let src = xorStart + srcY * xorStride + x * bytesPerPixel
                let dst = (y * width + x) * 4
                rgba[dst] = dib[src + 2]                // R (sumber BGR/BGRA)
                rgba[dst + 1] = dib[src + 1]            // G
                rgba[dst + 2] = dib[src]                // B
                if hasAlpha {
                    rgba[dst + 3] = dib[src + 3]
                } else {
                    let maskByte = dib[maskStart + srcY * maskStride + x / 8]
                    let masked = (maskByte >> (7 - (x % 8))) & 1
                    rgba[dst + 3] = masked == 1 ? 0 : 255
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let image = CGImage(width: width, height: height,
                                  bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil,
                                  shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: image).pngData()
    }
}

/// Ikon baris unduhan: logo paket (IPA/APK/EXE selesai) bila
/// terbaca, selain itu ikon kategori generik seperti sebelumnya.
struct PackageIconView: View {
    var item: DownloadItem
    @EnvironmentObject var store: DownloadStore
    @State private var icon: UIImage?

    var body: some View {
        ZStack {
            if let icon {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(item.category.mjrTint.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: item.category.systemImage)
                    .foregroundStyle(item.category.mjrTint)
                    .font(.system(size: 18, weight: .semibold))
            }
        }
        .task(id: "\(item.id.uuidString)-\(item.state.rawValue)") { await load() }
    }

    private func load() async {
        guard item.state == .completed,
              PackageIcon.supportedExtensions.contains(
                (item.fileName as NSString).pathExtension.lowercased())
        else { return }
        let url = store.downloadsDir.appendingPathComponent(item.fileName)
        let data = await Task.detached(priority: .utility) {
            PackageIcon.cachedIconData(for: url)
        }.value
        if let data, let image = UIImage(data: data) { icon = image }
    }
}

/// Ikon paket untuk baris File Saya (v1.3.52): file IPA/APK/EXE
/// di mana pun lokasinya menampilkan ikon aplikasi aslinya, sama
/// seperti baris unduhan. Ekstraksi di background + cache disk
/// yang sama; gagal/tidak didukung -> ikon kategori generik.
struct FilePackageIconView: View {
    var url: URL
    var size: CGFloat = 52
    var fallbackSymbol: String
    var fallbackTint: Color
    @State private var icon: UIImage?

    var body: some View {
        ZStack {
            if let icon {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.27))
            } else {
                RoundedRectangle(cornerRadius: size * 0.27)
                    .fill(Color.mjrSurfaceMuted)
                    .frame(width: size, height: size)
                Image(systemName: fallbackSymbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(fallbackTint)
            }
        }
        .task(id: url.path) { await load() }
    }

    private func load() async {
        guard PackageIcon.supportedExtensions.contains(url.pathExtension.lowercased()) else { return }
        let fileURL = url
        let data = await Task.detached(priority: .utility) {
            PackageIcon.cachedIconData(for: fileURL)
        }.value
        if let data, let image = UIImage(data: data) { icon = image }
    }
}
