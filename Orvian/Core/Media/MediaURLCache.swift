import Foundation

/// Cache session des URLs temporaires kDrive (pour AVPlayer et les images
/// haute résolution). Les URL sont publiques et signées : aucun en-tête
/// d'authentification n'est nécessaire côté AVFoundation.
actor MediaURLCache {
    static let shared = MediaURLCache()

    private struct Key: Hashable, Sendable {
        let driveId: Int
        let fileId: Int
        let credentialFingerprint: String
    }

    private struct Entry {
        let url: URL
        let expiresAt: Date
        var lastAccess: Date
    }
    private struct InFlightRequest {
        let id: UUID
        let task: Task<URL?, Never>
        var waiters: [UUID: CheckedContinuation<URL?, Never>]
    }
    private let maximumEntries = 256
    private var entries: [Key: Entry] = [:]
    private var inFlight: [Key: InFlightRequest] = [:]
    private var pendingPrefetchKeys: [Key] = []
    private var prefetchWorker: Task<Void, Never>?
    private let maxConcurrentPrefetch = 2
    private let service: KDriveService

    init(service: KDriveService = KDriveService()) {
        self.service = service
    }

    func url(driveId: Int, fileId: Int) async -> URL? {
        guard !Task.isCancelled else { return nil }
        let key = makeKey(driveId: driveId, fileId: fileId)
        removeExpiredEntries()
        if let entry = entries[key], entry.expiresAt > Date().addingTimeInterval(30) {
            entries[key]?.lastAccess = Date()
            return entry.url
        }
        entries[key] = nil
        let waiterID = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(returning: nil)
                    return
                }
                if var existing = inFlight[key] {
                    existing.waiters[waiterID] = continuation
                    inFlight[key] = existing
                    return
                }
                let requestID = UUID()
                let task = Task<URL?, Never> { [self] in
                    guard !Task.isCancelled else {
                        await self.finishRequest(key, requestID: requestID, url: nil)
                        return nil
                    }
                    let resolved: URL?
                    do {
                        let url = try await service.temporaryURL(driveId: driveId, fileId: fileId)
                        if !Task.isCancelled, key == makeKey(driveId: driveId, fileId: fileId) {
                            resolved = url
                        } else {
                            resolved = nil
                        }
                    } catch {
                        resolved = nil
                    }
                    await self.finishRequest(key, requestID: requestID, url: resolved)
                    return resolved
                }
                inFlight[key] = InFlightRequest(id: requestID, task: task, waiters: [waiterID: continuation])
            }
        } onCancel: {
            Task { await self.cancelWaiter(key, waiterID: waiterID) }
        }
    }

    private func finishRequest(_ key: Key, requestID: UUID, url: URL?) {
        guard inFlight[key]?.id == requestID,
              let request = inFlight.removeValue(forKey: key) else { return }
        if let url {
            entries[key] = Entry(url: url, expiresAt: Date().addingTimeInterval(3300), lastAccess: Date())
            removeExpiredEntries()
            if entries.count > maximumEntries,
               let oldest = entries.min(by: { $0.value.lastAccess < $1.value.lastAccess })?.key {
                entries[oldest] = nil
            }
        }
        for waiter in request.waiters.values {
            waiter.resume(returning: url)
        }
    }

    private func cancelWaiter(_ key: Key, waiterID: UUID) {
        guard let waiter = inFlight[key]?.waiters.removeValue(forKey: waiterID) else { return }
        waiter.resume(returning: nil)
        if inFlight[key]?.waiters.isEmpty == true {
            inFlight.removeValue(forKey: key)?.task.cancel()
        }
    }

    /// Demande une nouvelle URL signée sans réutiliser celle conservée en
    /// mémoire. Utilisé par le lecteur lorsqu'AVFoundation refuse une URL
    /// devenue invalide entre le préchargement et la lecture.
    func freshURL(driveId: Int, fileId: Int) async -> URL? {
        let key = makeKey(driveId: driveId, fileId: fileId)
        entries[key] = nil
        return await url(driveId: driveId, fileId: fileId)
    }

    /// Invalide l'URL signée mémorisée après un échec de lecture ou une
    /// expiration anticipée du lien côté stockage.
    func invalidate(driveId: Int, fileId: Int) {
        let key = makeKey(driveId: driveId, fileId: fileId)
        entries[key] = nil
        if let request = inFlight.removeValue(forKey: key) {
            request.task.cancel()
            for waiter in request.waiters.values {
                waiter.resume(returning: nil)
            }
        }
    }

    /// Le nettoyage ne modifie jamais les URL déjà détenues par un lecteur.
    private func removeExpiredEntries() {
        let minimumExpiry = Date().addingTimeInterval(30)
        entries = entries.filter { $0.value.expiresAt > minimumExpiry }
    }

    /// Ciblé sur l'ancien compte : un nettoyage différé ne purge pas le nouveau.
    func clear(credentialFingerprint: String) {
        entries = entries.filter { $0.key.credentialFingerprint != credentialFingerprint }
        pendingPrefetchKeys.removeAll { $0.credentialFingerprint == credentialFingerprint }
        for key in Array(inFlight.keys) where key.credentialFingerprint == credentialFingerprint {
            if let request = inFlight.removeValue(forKey: key) {
                request.task.cancel()
                for waiter in request.waiters.values {
                    waiter.resume(returning: nil)
                }
            }
        }
    }

    /// Pré-résolution régulée pour que le tap sur une vidéo démarre plus vite.
    /// La dernière position visible remplace les anciennes demandes en attente,
    /// avec deux appels réseau simultanés au maximum.
    func prefetch(driveId: Int, fileIds: [Int]) {
        removeExpiredEntries()
        let minimumExpiry = Date().addingTimeInterval(30)
        pendingPrefetchKeys = fileIds
            .map { makeKey(driveId: driveId, fileId: $0) }
            .filter {
                inFlight[$0] == nil
                    && (entries[$0]?.expiresAt ?? .distantPast) <= minimumExpiry
            }
        schedulePrefetchWorker()
    }

    /// Annule les résolutions préparatoires qui n'ont pas encore démarré.
    /// Les URL déjà obtenues restent disponibles dans le cache de session.
    func cancelPrefetch() {
        pendingPrefetchKeys.removeAll()
        prefetchWorker?.cancel()
        prefetchWorker = nil
    }

    private func schedulePrefetchWorker() {
        guard prefetchWorker == nil, !pendingPrefetchKeys.isEmpty else { return }
        prefetchWorker = Task { [weak self] in
            while let batch = await self?.popNextPrefetchBatch() {
                guard !Task.isCancelled else { break }
                await withTaskGroup(of: Void.self) { group in
                    for key in batch {
                        group.addTask { [weak self] in
                            _ = await self?.url(driveId: key.driveId, fileId: key.fileId)
                        }
                    }
                }
            }
            await self?.finishPrefetchWorker()
        }
    }

    private func popNextPrefetchBatch() -> [Key]? {
        guard !pendingPrefetchKeys.isEmpty else { return nil }
        let count = min(maxConcurrentPrefetch, pendingPrefetchKeys.count)
        let batch = Array(pendingPrefetchKeys.prefix(count))
        pendingPrefetchKeys.removeFirst(count)
        return batch
    }

    private func finishPrefetchWorker() {
        prefetchWorker = nil
        if !pendingPrefetchKeys.isEmpty {
            schedulePrefetchWorker()
        }
    }

    private func makeKey(driveId: Int, fileId: Int) -> Key {
        Key(
            driveId: driveId,
            fileId: fileId,
            credentialFingerprint: TokenStore.credentialFingerprint() ?? "signed-out"
        )
    }
}
