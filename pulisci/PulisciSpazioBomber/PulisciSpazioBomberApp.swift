import SwiftUI
import Photos
import AVKit
import CryptoKit
import UIKit

@main
struct PulisciSpazioBomberApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

enum CleanupCategory: String, CaseIterable, Identifiable {
    case exactDuplicates = "Duplicati esatti"
    case similar = "Foto simili"
    case screenshots = "Screenshot"
    case largeVideos = "Video grandi"
    case livePhotos = "Live Photo"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .exactDuplicates: return "doc.on.doc"
        case .similar: return "photo.stack"
        case .screenshots: return "camera.viewfinder"
        case .largeVideos: return "video"
        case .livePhotos: return "livephoto"
        }
    }
    var explanation: String {
        switch self {
        case .exactDuplicates: return "Contenuto identico verificato con hash locale. Tieni almeno una copia."
        case .similar: return "Scatti molto simili vicini nel tempo. Controlla sempre l'anteprima."
        case .screenshots: return "Screenshot trovati nella libreria Foto."
        case .largeVideos: return "Video da almeno 50 MB, ordinati dal più pesante."
        case .livePhotos: return "Live Photo complete: foto più breve video. Eliminare rimuove entrambe."
        }
    }
}

struct Candidate: Identifiable, Hashable {
    let assetID: String
    let category: CleanupCategory
    let bytes: Int64
    let reason: String
    let suggested: Bool
    let isFavorite: Bool
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let duration: TimeInterval
    let isVideo: Bool
    var id: String { category.rawValue + "|" + assetID }
}

@MainActor
final class LibraryScanner: ObservableObject {
    @Published var authorization: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published var isScanning = false
    @Published var progress: Double = 0
    @Published var statusText = "Tocca Analizza per iniziare. Tutto resta sul telefono."
    @Published var candidates: [CleanupCategory: [Candidate]] = [:]
    @Published var selectedAssetIDs: Set<String> = []
    @Published var scannedCount = 0

    private var assetsByID: [String: PHAsset] = [:]
    private var bytesByID: [String: Int64] = [:]

    var selectedBytes: Int64 { selectedAssetIDs.reduce(0) { $0 + (bytesByID[$1] ?? 0) } }
    var totalCandidateBytes: Int64 {
        let ids = Set(candidates.values.flatMap { $0.map(\.assetID) })
        return ids.reduce(0) { $0 + (bytesByID[$1] ?? 0) }
    }

    func requestAndScan() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard authorization == .authorized || authorization == .limited else {
            statusText = "Permesso Foto negato. Attivalo in Impostazioni > Privacy e sicurezza > Foto."
            return
        }
        await scan()
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        selectedAssetIDs.removeAll()
        candidates = [:]
        progress = 0
        statusText = "Leggo la libreria Foto sul dispositivo…"
        defer { isScanning = false; progress = 1 }

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetch = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        fetch.enumerateObjects { asset, _, _ in assets.append(asset) }
        scannedCount = assets.count
        assetsByID = Dictionary(uniqueKeysWithValues: assets.map { ($0.localIdentifier, $0) })

        var result: [CleanupCategory: [Candidate]] = [:]
        var exactSeedGroups: [String: [PHAsset]] = [:]
        bytesByID = [:]

        for (index, asset) in assets.enumerated() {
            let bytes = Self.estimatedBytes(for: asset)
            bytesByID[asset.localIdentifier] = bytes
            if asset.mediaSubtypes.contains(.photoScreenshot) {
                result[.screenshots, default: []].append(makeCandidate(asset, .screenshots, bytes, "Screenshot", false))
            }
            if asset.mediaType == .video && bytes >= 50_000_000 {
                result[.largeVideos, default: []].append(makeCandidate(asset, .largeVideos, bytes, "Video pesante", false))
            }
            if asset.mediaSubtypes.contains(.photoLive) {
                result[.livePhotos, default: []].append(makeCandidate(asset, .livePhotos, bytes, "Foto + video Live", false))
            }
            if bytes > 0 {
                let key = "\(asset.mediaType.rawValue)|\(asset.pixelWidth)x\(asset.pixelHeight)|\(bytes)|\(Int(asset.duration.rounded()))"
                exactSeedGroups[key, default: []].append(asset)
            }
            if index % 100 == 0 {
                progress = assets.isEmpty ? 1 : Double(index) / Double(assets.count) * 0.55
                await Task.yield()
            }
        }

        statusText = "Verifico i duplicati esatti con hash locale…"
        var exact: [Candidate] = []
        let seedGroups = exactSeedGroups.values.filter { $0.count > 1 }
        for (groupIndex, group) in seedGroups.enumerated() {
            var byHash: [String: [PHAsset]] = [:]
            for asset in group {
                if let hash = await Self.contentHash(for: asset) {
                    byHash[hash, default: []].append(asset)
                }
            }
            for duplicates in byHash.values where duplicates.count > 1 {
                let keeper = Self.keeper(in: duplicates, bytesByID: bytesByID)
                for asset in duplicates {
                    let isKeeper = asset.localIdentifier == keeper.localIdentifier
                    exact.append(makeCandidate(asset, .exactDuplicates, bytesByID[asset.localIdentifier] ?? 0,
                                               isKeeper ? "Copia da tenere" : "Copia identica in più", !isKeeper))
                }
            }
            progress = 0.55 + (seedGroups.isEmpty ? 0.2 : Double(groupIndex + 1) / Double(seedGroups.count) * 0.2)
        }
        result[.exactDuplicates] = exact

        statusText = "Cerco foto simili vicine nel tempo…"
        result[.similar] = await similarCandidates(from: assets)
        progress = 0.95

        for category in CleanupCategory.allCases {
            result[category]?.sort {
                if $0.suggested != $1.suggested { return $0.suggested && !$1.suggested }
                return $0.bytes > $1.bytes
            }
        }
        candidates = result
        let limitedNote = authorization == .limited ? " Accesso limitato: vedo solo le foto che hai selezionato per l'app." : ""
        statusText = "Analisi finita: \(assets.count) elementi controllati.\(limitedNote) Nessuna eliminazione automatica."
    }

    func asset(for candidate: Candidate) -> PHAsset? { assetsByID[candidate.assetID] }

    func toggle(_ candidate: Candidate) {
        if selectedAssetIDs.contains(candidate.assetID) { selectedAssetIDs.remove(candidate.assetID) }
        else { selectedAssetIDs.insert(candidate.assetID) }
    }

    func selectSuggested(in category: CleanupCategory) {
        for candidate in candidates[category] ?? [] where candidate.suggested && !candidate.isFavorite {
            selectedAssetIDs.insert(candidate.assetID)
        }
    }

    func selectAll(in category: CleanupCategory) {
        for candidate in candidates[category] ?? [] where !candidate.isFavorite {
            selectedAssetIDs.insert(candidate.assetID)
        }
    }

    func clearSelection(in category: CleanupCategory) {
        for candidate in candidates[category] ?? [] { selectedAssetIDs.remove(candidate.assetID) }
    }

    func deleteSelected() async {
        let assets = selectedAssetIDs.compactMap { assetsByID[$0] }
        guard !assets.isEmpty else { return }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
            statusText = "Spostati in Eliminati di recente. Lo spazio si libera davvero svuotando quell'album in Foto."
            await scan()
        } catch {
            statusText = "Eliminazione non completata: \(error.localizedDescription)"
        }
    }

    private func makeCandidate(_ asset: PHAsset, _ category: CleanupCategory, _ bytes: Int64,
                               _ reason: String, _ suggested: Bool) -> Candidate {
        Candidate(assetID: asset.localIdentifier, category: category, bytes: bytes, reason: reason,
                  suggested: suggested, isFavorite: asset.isFavorite, creationDate: asset.creationDate,
                  pixelWidth: asset.pixelWidth, pixelHeight: asset.pixelHeight,
                  duration: asset.duration, isVideo: asset.mediaType == .video)
    }

    private func similarCandidates(from assets: [PHAsset]) async -> [Candidate] {
        // Base volutamente prudente: solo foto scattate entro 15 minuti,
        // confronto dHash locale. Non scarica originali da iCloud.
        let photos = assets.filter { $0.mediaType == .image && !$0.mediaSubtypes.contains(.photoScreenshot) }
            .sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        var hashes: [String: UInt64] = [:]
        for (index, asset) in photos.enumerated() {
            if let hash = Self.dHash(for: asset) { hashes[asset.localIdentifier] = hash }
            if index % 100 == 0 { await Task.yield() }
        }
        var parent: [String: String] = [:]
        func find(_ id: String) -> String {
            var root = id
            while let next = parent[root], next != root { root = next }
            return root
        }
        func union(_ a: String, _ b: String) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[rb] = ra }
        }
        for i in photos.indices {
            guard let hi = hashes[photos[i].localIdentifier], let dateI = photos[i].creationDate else { continue }
            for j in (i + 1)..<min(photos.count, i + 13) {
                guard let hj = hashes[photos[j].localIdentifier], let dateJ = photos[j].creationDate else { continue }
                if dateJ.timeIntervalSince(dateI) > 15 * 60 { break }
                if (hi ^ hj).nonzeroBitCount <= 6 { union(photos[i].localIdentifier, photos[j].localIdentifier) }
            }
        }
        var groups: [String: [PHAsset]] = [:]
        let involved = Set(parent.keys).union(parent.values)
        for asset in photos where involved.contains(asset.localIdentifier) {
            groups[find(asset.localIdentifier), default: []].append(asset)
        }
        var output: [Candidate] = []
        for group in groups.values where group.count > 1 {
            let keeper = Self.keeper(in: group, bytesByID: bytesByID)
            for asset in group {
                let isKeeper = asset.localIdentifier == keeper.localIdentifier
                output.append(makeCandidate(asset, .similar, bytesByID[asset.localIdentifier] ?? 0,
                                            isKeeper ? "Migliore copia da tenere" : "Molto simile a un'altra foto", !isKeeper))
            }
        }
        return output
    }

    private static func keeper(in assets: [PHAsset], bytesByID: [String: Int64]) -> PHAsset {
        assets.sorted {
            if $0.isFavorite != $1.isFavorite { return $0.isFavorite && !$1.isFavorite }
            let b0 = bytesByID[$0.localIdentifier] ?? 0, b1 = bytesByID[$1.localIdentifier] ?? 0
            if b0 != b1 { return b0 > b1 }
            return ($0.creationDate ?? .distantFuture) < ($1.creationDate ?? .distantFuture)
        }.first!
    }

    private static func estimatedBytes(for asset: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: asset).reduce(0) { total, resource in
            if let number = resource.value(forKey: "fileSize") as? NSNumber { return total + number.int64Value }
            if let value = resource.value(forKey: "fileSize") as? Int64 { return total + value }
            return total
        }
    }

    private static func contentHash(for asset: PHAsset) async -> String? {
        var hasher = SHA256()
        let resources = PHAssetResource.assetResources(for: asset)
            .sorted { $0.type.rawValue < $1.type.rawValue }
        guard !resources.isEmpty else { return nil }
        for resource in resources {
            hasher.update(data: Data("\(resource.type.rawValue):".utf8))
            let ok: Bool = await withCheckedContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
                PHAssetResourceManager.default().requestData(for: resource, options: options,
                    dataReceivedHandler: { chunk in hasher.update(data: chunk) },
                    completionHandler: { error in continuation.resume(returning: error == nil) })
            }
            guard ok else { return nil }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func dHash(for asset: PHAsset) -> UInt64? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .fastFormat
        options.resizeMode = .exact
        var image: UIImage?
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 18, height: 16),
                                              contentMode: .aspectFill, options: options) { result, _ in image = result }
        guard let cg = image?.cgImage else { return nil }
        let width = 9, height = 8
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .low
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        var hash: UInt64 = 0
        var bit = 0
        for y in 0..<height {
            for x in 0..<(width - 1) {
                if pixels[y * width + x] > pixels[y * width + x + 1] { hash |= UInt64(1) << UInt64(bit) }
                bit += 1
            }
        }
        return hash
    }
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

struct ContentView: View {
    @StateObject private var scanner = LibraryScanner()
    var body: some View {
        TabView {
            NavigationStack {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Libera spazio senza buttare ricordi").font(.headline)
                            Text(scanner.statusText).font(.subheadline).foregroundStyle(.secondary)
                            if scanner.isScanning { ProgressView(value: scanner.progress) }
                            Button(scanner.scannedCount == 0 ? "Analizza Foto" : "Analizza di nuovo") {
                                Task { await scanner.requestAndScan() }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(scanner.isScanning)
                            Text("Analisi 100% locale. Niente account, pubblicità o upload. Le dimensioni sono stime: con Foto iCloud ottimizzate lo spazio locale liberato può essere minore.")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                    if scanner.scannedCount > 0 {
                        Section("Risultati") {
                            ForEach(CleanupCategory.allCases) { category in
                                let items = scanner.candidates[category] ?? []
                                NavigationLink {
                                    CategoryView(scanner: scanner, category: category)
                                } label: {
                                    Label {
                                        VStack(alignment: .leading) {
                                            Text(category.rawValue)
                                            Text("\(items.count) elementi · \(formatBytes(items.reduce(0) { $0 + $1.bytes }))")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    } icon: { Image(systemName: category.icon) }
                                }
                            }
                        }
                        Section {
                            Text("Candidati unici stimati: \(formatBytes(scanner.totalCandidateBytes))")
                            Text("Selezionati: \(scanner.selectedAssetIDs.count) · \(formatBytes(scanner.selectedBytes))")
                                .fontWeight(.semibold)
                        }
                    }
                }
                .navigationTitle("Pulisci Spazio")
            }
            .tabItem { Label("Analisi", systemImage: "sparkles") }
            GuideView().tabItem { Label("Guida", systemImage: "gearshape") }
        }
    }
}

struct CategoryView: View {
    @ObservedObject var scanner: LibraryScanner
    let category: CleanupCategory
    @State private var showingDeleteConfirmation = false
    @State private var preview: Candidate?
    private var items: [Candidate] { scanner.candidates[category] ?? [] }

    var body: some View {
        List {
            Section {
                Text(category.explanation).font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Button("Seleziona suggeriti") { scanner.selectSuggested(in: category) }
                    Button("Tutti") { scanner.selectAll(in: category) }
                    Button("Nessuno") { scanner.clearSelection(in: category) }
                }.font(.subheadline)
                Text("I preferiti non vengono selezionati in blocco. Tocca l'anteprima per ingrandire, il cerchio per selezionare.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(items) { candidate in
                HStack(spacing: 12) {
                    Button { scanner.toggle(candidate) } label: {
                        Image(systemName: scanner.selectedAssetIDs.contains(candidate.assetID) ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                    }.buttonStyle(.plain)
                    Button { preview = candidate } label: {
                        HStack(spacing: 12) {
                            ThumbnailView(asset: scanner.asset(for: candidate))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(formatBytes(candidate.bytes)).fontWeight(.semibold)
                                    if candidate.suggested { Text("SUGGERITO").font(.caption2).foregroundStyle(.orange) }
                                    if candidate.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                                }
                                Text(candidate.reason).font(.subheadline)
                                Text(metadata(candidate)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(category.rawValue)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Text("\(scanner.selectedAssetIDs.count) selezionati in totale · \(formatBytes(scanner.selectedBytes)) stimati")
                    .font(.subheadline).fontWeight(.semibold)
                Button(role: .destructive) { showingDeleteConfirmation = true } label: {
                    Text("Elimina selezionati").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(scanner.selectedAssetIDs.isEmpty || scanner.isScanning)
            }.padding().background(.bar)
        }
        .confirmationDialog("Spostare \(scanner.selectedAssetIDs.count) elementi in Eliminati di recente?",
                            isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("Sì, elimina \(formatBytes(scanner.selectedBytes)) stimati", role: .destructive) {
                Task { await scanner.deleteSelected() }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("iOS chiederà un'ulteriore conferma. Restano recuperabili 30 giorni in Foto > Album > Eliminati di recente; svuota quell'album per liberare subito lo spazio.")
        }
        .sheet(item: $preview) { candidate in
            PreviewView(asset: scanner.asset(for: candidate), candidate: candidate)
        }
    }

    private func metadata(_ c: Candidate) -> String {
        var parts = ["\(c.pixelWidth)×\(c.pixelHeight)"]
        if c.isVideo { parts.append(String(format: "%.0f sec", c.duration)) }
        if let date = c.creationDate { parts.append(date.formatted(date: .abbreviated, time: .shortened)) }
        return parts.joined(separator: " · ")
    }
}

struct ThumbnailView: View {
    let asset: PHAsset?
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { ZStack { Color.gray.opacity(0.2); Image(systemName: "photo") } }
        }
        .frame(width: 64, height: 64).clipped().cornerRadius(8)
        .task(id: asset?.localIdentifier) { await load() }
    }
    private func load() async {
        guard let asset else { return }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .opportunistic
        image = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 192, height: 192),
                                                  contentMode: .aspectFill, options: options) { result, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if !degraded { continuation.resume(returning: result) }
            }
        }
    }
}

struct PreviewView: View {
    let asset: PHAsset?
    let candidate: Candidate
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack {
                if let player { VideoPlayer(player: player).frame(maxHeight: 520) }
                else if let image { Image(uiImage: image).resizable().scaledToFit() }
                else { ProgressView("Carico anteprima locale…") }
                Text("\(candidate.reason) · \(formatBytes(candidate.bytes)) stimati").padding()
                Spacer()
            }
            .navigationTitle("Anteprima")
            .toolbar { Button("Chiudi") { dismiss() } }
            .task { await load() }
            .onDisappear { player?.pause() }
        }
    }
    private func load() async {
        guard let asset else { return }
        if asset.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            let avAsset: AVAsset? = await withCheckedContinuation { continuation in
                PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { result, _, _ in
                    continuation.resume(returning: result)
                }
            }
            if let avAsset { player = AVPlayer(playerItem: AVPlayerItem(asset: avAsset)); return }
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        image = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 1400, height: 1400),
                                                  contentMode: .aspectFit, options: options) { result, _ in
                continuation.resume(returning: result)
            }
        }
    }
}

struct GuideView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Prima guarda qui") {
                    guide("Spazio iPhone", "Impostazioni > Generali > Spazio iPhone. Tocca le app più pesanti: iOS propone spesso allegati grandi e app inutilizzate.")
                    guide("Foto iCloud", "Impostazioni > [tuo nome] > iCloud > Foto > Ottimizza spazio iPhone. Gli originali restano su iCloud, sul telefono restano versioni leggere.")
                    guide("Eliminati di recente", "Foto > Album > Eliminati di recente > Seleziona > Elimina tutto. Solo così lo spazio torna libero subito.")
                }
                Section("Cache e app") {
                    guide("Nessuna app pulisce le altre", "iOS non permette a un'app di svuotare cache di WhatsApp, Instagram o altre app. Diffida da chi promette miracoli.")
                    guide("Disattiva app inutilizzate", "In Spazio iPhone, 'Disattiva app inutilizzate' rimuove l'app ma conserva documenti e dati.")
                    guide("Reinstalla solo se serve", "Eliminare e reinstallare un'app può svuotarne la cache, ma perdi dati locali non sincronizzati. Controlla prima backup/login.")
                    guide("WhatsApp", "WhatsApp > Impostazioni > Spazio e dati > Gestisci spazio: elimina video e file grandi chat per chat.")
                    guide("Messaggi", "Impostazioni > Messaggi > Conserva messaggi: valuta 1 anno invece di Per sempre, solo se non ti servono le vecchie chat.")
                }
                Section("Impostazioni di questa app") {
                    Button("Apri impostazioni app") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    Text("Da lì puoi cambiare il permesso Foto. Con 'Accesso limitato' l'analisi vede solo gli elementi scelti.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }.navigationTitle("Guida spazio")
        }
    }
    private func guide(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fontWeight(.semibold)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }.padding(.vertical, 2)
    }
}
