import CryptoKit
import Foundation
import Observation

/// Résout les identifiants `FileCategory.categoryId` vers les catégories
/// complètes (nom, couleur). L'API ne renvoie que des IDs dans les fichiers ;
/// la liste des catégories du drive est chargée une fois par session puis
/// mise en cache (mémoire + disque SWR).
@MainActor
@Observable
final class CategoryLibrary {
    static let shared = CategoryLibrary()

    private var categoriesByDrive: [Int: [Int: Category]] = [:]
    @ObservationIgnored private var refreshGenerationByDrive: [Int: Int] = [:]

    @ObservationIgnored private var loadingByDrive: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var sessionGeneration = 0
    @ObservationIgnored private let diskDirectory: DiskDirectory

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OrvianCategories", isDirectory: true)
        self.diskDirectory = DiskDirectory(root: base)
    }

    func clear() {
        sessionGeneration &+= 1
        loadingByDrive.values.forEach { $0.cancel() }
        loadingByDrive.removeAll()
        categoriesByDrive.removeAll()
        refreshGenerationByDrive.removeAll()
        let dir = diskDirectory
        Task.detached(priority: .utility) { dir.purge() }
    }

    /// Index id → catégorie du drive, vide tant que le chargement n'a pas eu lieu.
    func categories(for driveId: Int) -> [Int: Category] {
        categoriesByDrive[driveId] ?? [:]
    }

    /// Indique si les catégories du drive ont déjà été chargées cette session
    /// (y compris pour un drive sans tag : liste vide ≠ jamais chargé).
    func hasLoaded(for driveId: Int) -> Bool {
        categoriesByDrive[driveId] != nil
    }

    /// Liste des catégories du drive déjà chargées (vide si aucune donnée).
    func categoryList(for driveId: Int) -> [Category] {
        categoriesByDrive[driveId].map { Array($0.values) } ?? []
    }

    /// Charge les catégories d'un drive : restaure le cache disque immédiatement
    /// (SWR) si disponible, puis revalide depuis le réseau en arrière-plan.
    func ensureLoaded(for driveId: Int) async {
        guard categoriesByDrive[driveId] == nil else { return }
        if let task = loadingByDrive[driveId] {
            await task.value
            return
        }
        let generation = sessionGeneration
        if let cached = loadFromDisk(driveId: driveId) {
            categoriesByDrive[driveId] = Dictionary(uniqueKeysWithValues: cached.map { ($0.id, $0) })
            let task = Task { _ = try? await self.refresh(for: driveId) }
            loadingByDrive[driveId] = task
            Task {
                await task.value
                if self.sessionGeneration == generation { self.loadingByDrive[driveId] = nil }
            }
            return
        }
        let task = Task { _ = try? await self.refresh(for: driveId) }
        loadingByDrive[driveId] = task
        await task.value
        if sessionGeneration == generation { loadingByDrive[driveId] = nil }
    }

    /// Les écrans qui présentent un état vide doivent distinguer une liste
    /// vide reçue du serveur d'un échec de chargement.
    func requireLoaded(for driveId: Int) async throws {
        await ensureLoaded(for: driveId)
        try Task.checkCancellation()
        guard hasLoaded(for: driveId) else { throw LoadingError.unavailable }
    }

    private enum LoadingError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Impossible de charger les tags. Vérifiez votre connexion et réessayez." }
    }

    /// Revalide le cache apres une creation, un renommage ou une suppression.
    @discardableResult
    func refresh(for driveId: Int) async throws -> [Category] {
        let session = sessionGeneration
        let credential = TokenStore.credentialFingerprint()
        let generation = (refreshGenerationByDrive[driveId] ?? 0) + 1
        refreshGenerationByDrive[driveId] = generation
        let categories = try await KDriveService().categories(driveId: driveId)
        guard !Task.isCancelled, sessionGeneration == session,
              credential == TokenStore.credentialFingerprint(),
              refreshGenerationByDrive[driveId] == generation else {
            return categoriesByDrive[driveId].map { Array($0.values) } ?? categories
        }
        categoriesByDrive[driveId] = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        saveToDisk(categories, driveId: driveId, credential: credential)
        return categories
    }

    func upsert(_ category: Category, for driveId: Int) {
        guard var categories = categoriesByDrive[driveId] else { return }
        categories[category.id] = category
        categoriesByDrive[driveId] = categories
        saveToDisk(Array(categories.values), driveId: driveId, credential: TokenStore.credentialFingerprint())
    }

    func remove(categoryId: Int, for driveId: Int) {
        guard var categories = categoriesByDrive[driveId] else { return }
        categories.removeValue(forKey: categoryId)
        categoriesByDrive[driveId] = categories
        saveToDisk(Array(categories.values), driveId: driveId, credential: TokenStore.credentialFingerprint())
    }

    private func diskURL(credential: String, driveId: Int) -> URL {
        let hash = SHA256.hash(data: Data("\(credential)|\(driveId)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        return diskDirectory.url(hash).appendingPathExtension("json")
    }

    private func loadFromDisk(driveId: Int) -> [Category]? {
        guard let credential = TokenStore.credentialFingerprint() else { return nil }
        let url = diskURL(credential: credential, driveId: driveId)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Category].self, from: data)
        else { return nil }
        return decoded
    }

    private func saveToDisk(_ categories: [Category], driveId: Int, credential: String?) {
        guard let credential else { return }
        let url = diskURL(credential: credential, driveId: driveId)
        let dir = diskDirectory
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(categories) else { return }
            _ = dir.write(data, to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
