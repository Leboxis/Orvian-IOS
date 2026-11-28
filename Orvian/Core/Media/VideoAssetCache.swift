import AVFoundation
import Foundation

/// Prépare les vidéos à partir des URLs temporaires signées de kDrive.
///
/// AVFoundation ne reçoit jamais le jeton kDrive : KDriveService obtient une
/// URL temporaire via MediaURLCache, puis AVURLAsset travaille directement
/// avec cette URL publique et limitée dans le temps.
@MainActor
final class VideoAssetCache {
    static let shared = VideoAssetCache()

    private struct Key: Hashable {
        let driveId: Int
        let fileId: Int
        let credentialFingerprint: String
    }

    private let maximumEntries = 16
    private var assets: [Key: AVURLAsset] = [:]
    private var insertionOrder: [Key] = []
    private var prefetchTasks: [Key: Task<Void, Never>] = [:]
    private var refreshRequired: Set<Key> = []
    private var generations: [Key: UUID] = [:]
    private var pendingURLInvalidations: [Key: (id: UUID, task: Task<Void, Never>)] = [:]

    init() {}

    /// Obtient une URL signée et prépare l'asset pour AVPlayer. La validation
    /// de la lisibilité est laissée à AVPlayer afin qu'un contrôle préalable
    /// trop strict ne bloque pas des formats que le lecteur sait décoder.
    func asset(driveId: Int, fileId: Int) async -> AVURLAsset? {
        let key = makeKey(driveId: driveId, fileId: fileId)
        if let asset = assets[key], !refreshRequired.contains(key) {
            touchOrder(key)
            return asset
        }

        let generation = generations[key] ?? UUID()
        generations[key] = generation
        if let invalidation = pendingURLInvalidations[key] {
            await invalidation.task.value
            guard !Task.isCancelled, generations[key] == generation,
                  key == makeKey(driveId: driveId, fileId: fileId) else { return nil }
            if pendingURLInvalidations[key]?.id == invalidation.id {
                pendingURLInvalidations[key] = nil
            }
        }
        let needsRefresh = refreshRequired.contains(key)
        guard !Task.isCancelled else { return nil }
        let url = needsRefresh
            ? await MediaURLCache.shared.freshURL(driveId: driveId, fileId: fileId)
            : await MediaURLCache.shared.url(driveId: driveId, fileId: fileId)
        guard let url,
              !Task.isCancelled, generations[key] == generation,
              key == makeKey(driveId: driveId, fileId: fileId),
              url.scheme?.lowercased() == "https",
              url.host != nil
        else { return nil }
        refreshRequired.remove(key)

        // La résolution d'URL suspend le MainActor : le préchargement et le
        // lecteur peuvent se réveiller ensemble. Réutiliser le premier asset
        // publié conserve les propriétés déjà chargées par AVFoundation.
        if let asset = assets[key], asset.url == url, !refreshRequired.contains(key) {
            touchOrder(key)
            return asset
        }

        // Pas d'option « durée précise » : elle force un parsing complet des
        // tables de samples avant la première frame, uniquement pour servir le
        // tri par durée des grilles. La durée issue du moov suffit largement.
        let asset = AVURLAsset(url: url)
        assets[key] = asset
        touchOrder(key)
        trimIfNeeded()
        return asset
    }

    func prefetch(driveId: Int, fileIds: [Int]) {
        let requestedKeys = Set(fileIds.map { makeKey(driveId: driveId, fileId: $0) })
        for existingKey in Array(prefetchTasks.keys) where !requestedKeys.contains(existingKey) {
            prefetchTasks.removeValue(forKey: existingKey)?.cancel()
        }
        for fileId in fileIds {
            let key = makeKey(driveId: driveId, fileId: fileId)
            guard assets[key] == nil, prefetchTasks[key] == nil else { continue }

            prefetchTasks[key] = Task { [weak self] in
                guard let self, !Task.isCancelled else { return }
                if let asset = await self.asset(driveId: driveId, fileId: fileId), !Task.isCancelled {
                    do {
                        // Ne jamais invalider l'URL si `isPlayable == false` :
                        // les formats gérés par VLC (MKV/AVI…) réutilisent cette URL.
                        _ = try await asset.load(.isPlayable)
                    } catch {
                        if !Task.isCancelled,
                           self.assets[key] === asset,
                           key == self.makeKey(driveId: driveId, fileId: fileId) {
                            self.invalidate(driveId: driveId, fileId: fileId)
                        }
                    }
                }
                self.prefetchTasks[key] = nil
            }
        }
    }

    func cancelPrefetch(driveId: Int, fileId: Int) {
        let key = makeKey(driveId: driveId, fileId: fileId)
        prefetchTasks.removeValue(forKey: key)?.cancel()
    }

    func prefetchVideo(driveId: Int, fileId: Int) async {
        let key = makeKey(driveId: driveId, fileId: fileId)
        prefetch(driveId: driveId, fileIds: [fileId])
        guard let task = prefetchTasks[key] else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelPrefetch(driveId: driveId, fileId: fileId)
            }
        }
    }

    func cancelPrefetch() {
        prefetchTasks.values.forEach { $0.cancel() }
        prefetchTasks.removeAll()
    }

    func clear() {
        cancelPrefetch()
        assets.removeAll()
        insertionOrder.removeAll()
        refreshRequired.removeAll()
        generations.removeAll()
        pendingURLInvalidations.values.forEach { $0.task.cancel() }
        pendingURLInvalidations.removeAll()
    }

    /// Oublie l'asset et force la prochaine préparation à demander une
    /// nouvelle URL signée à Infomaniak.
    func invalidate(driveId: Int, fileId: Int) {
        let key = makeKey(driveId: driveId, fileId: fileId)
        generations[key] = UUID()
        prefetchTasks[key]?.cancel()
        prefetchTasks[key] = nil
        assets[key] = nil
        insertionOrder.removeAll { $0 == key }
        refreshRequired.insert(key)
        // Finish every older invalidation before resolving the replacement URL;
        // otherwise freshURL can join an obsolete request or be cancelled later.
        let previous = pendingURLInvalidations[key]?.task
        let id = UUID()
        let task = Task { [weak self] in
            await previous?.value
            guard let self, key == self.makeKey(driveId: driveId, fileId: fileId) else { return }
            await MediaURLCache.shared.invalidate(driveId: driveId, fileId: fileId)
        }
        pendingURLInvalidations[key] = (id, task)
    }

    private func makeKey(driveId: Int, fileId: Int) -> Key {
        Key(
            driveId: driveId,
            fileId: fileId,
            credentialFingerprint: TokenStore.credentialFingerprint() ?? "signed-out"
        )
    }

    private func touchOrder(_ key: Key) {
        insertionOrder.removeAll { $0 == key }
        insertionOrder.append(key)
    }

    private func trimIfNeeded() {
        while insertionOrder.count > maximumEntries {
            let oldest = insertionOrder.removeFirst()
            assets[oldest] = nil
        }
    }
}
