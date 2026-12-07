import Foundation

/// Fichier ou dossier kDrive.
///
/// Unifie les schémas `FileV3` / `DirectoryV3` de l'API v3 : les dossiers
/// reviennent avec des champs plus pauvres que les fichiers, tout est donc
/// optionnel sauf l'essentiel.
struct DriveFile: Codable, Identifiable, Hashable, Sendable {
    let id: Int
    var name: String
    /// "dir" ou "file"
    let type: String
    let size: Int?
    let mimeType: String?
    /// Type fonctionnel renvoyé par l'API : image, video, audio, dir, pdf, text,
    /// spreadsheet, presentation, archive, code, font, unknown…
    let extensionType: String?
    /// Extension réelle du fichier côté serveur (ex. "txt"), indépendante du
    /// nom affiché qui peut masquer l'extension.
    let fileExtension: String?
    var isFavorite: Bool?
    var parentId: Int?
    var path: String?
    /// Couleur hexadécimale (#rrggbb) des dossiers, définie côté kDrive.
    var color: String?
    /// Catégories (tags) du fichier — renvoyées uniquement avec `with=categories`.
    var categories: [FileCategory]?
    /// Capacités serveur (`thumbnail`, `preview`…), renvoyées avec `with=supported_by`.
    var supportedBy: [String]? = nil
    /// Timestamps Unix (secondes)
    var addedAt: Double?
    var lastModifiedAt: Double?
    /// Dernière mise à jour du fichier (contenu, renommage, déplacement,
    /// tags…) — plus large que `lastModifiedAt` qui ne couvre que le contenu.
    var updatedAt: Double?

    var isDirectory: Bool { type == "dir" }

    /// Type fonctionnel mémoïsé, calculé une seule fois par version du fichier.
    ///
    /// `fileKind` était recalculé à chaque lecture : `isGIF` (extension du nom,
    /// champ `extension` et parsing du MIME), puis `extension_type`, puis le
    /// MIME, puis l'extension — avec des `lowercased()` à chaque étage. Une
    /// seule carte de la grille le lisait cinq à six fois par rendu
    /// (`tint`, `subtitle`, `symbolName`, comparaison `.folder`, `isVideo`),
    /// et le tri « Type » l'appelait deux fois **par comparaison**, donc
    /// O(n log n) fois. Le cache est invalidé par les propriétés dont il dépend.
    private static let kindCache = FileKindCache()

    var isImage: Bool { fileKind == .image }
    var isGIF: Bool {
        FileKind.isGIF(fileName: name, fileExtension: fileExtension,
                       mimeType: mimeType, isDirectory: isDirectory)
    }
    var isVideo: Bool { fileKind == .video }

    /// Vrai uniquement si le serveur a explicitement renvoyé `supported_by` sans `"thumbnail"`.
    var serverReportsNoThumbnail: Bool {
        guard let supportedBy else { return false }
        return !supportedBy.contains("thumbnail")
    }

    /// Fichier texte brut (.txt) : l'extension peut être absente du nom
    /// (fichiers synchronisés avec extension masquée), on se fie donc aussi au
    /// champ `extension` de l'API et au type MIME `text/plain`.
    var isPlainText: Bool {
        if (name as NSString).pathExtension.lowercased() == "txt" { return true }
        if fileExtension?.lowercased() == "txt" { return true }
        if mimeType?.lowercased() == "text/plain" { return true }
        return false
    }

    /// Propriété calculée : la valeur est mémorisée hors de la structure, qui
    /// reste un type valeur `Hashable` et `Sendable` (aucun état stocké ajouté).
    var fileKind: FileKind {
        Self.kindCache.kind(
            for: id,
            name: name,
            type: type,
            extensionType: extensionType,
            mimeType: mimeType,
            fileExtension: fileExtension,
            isDirectory: isDirectory
        )
    }

    /// Nom replié (minuscules, sans diacritiques) pour la recherche locale.
    ///
    /// Le repliage est mémorisé par nom : `localizedStandardContains` repliait
    /// casse et accents à **chaque** comparaison, sur le fil principal, pour
    /// chaque fichier de chaque passe de filtrage.
    var foldedName: String { Self.foldedSearchTerm(name) }

    /// Vérifie que le nom replié contient chaque mot-clé replié.
    ///
    /// Les mots-clés sont repliés une seule fois par passe (voir `FileFilters`)
    /// au lieu d'être repliés pour chaque fichier comparé : la comparaison
    /// devient un `contains` sur deux chaînes déjà normalisées.
    func matchesSearchKeywords(_ foldedKeywords: [String]) -> Bool {
        guard !foldedKeywords.isEmpty else { return true }
        let name = foldedName
        return foldedKeywords.allSatisfy { name.contains($0) }
    }

    /// Replie un terme pour la recherche locale. Le cache évite de refaire le
    /// repliage d'un nom déjà vu (listes longues, passes répétées) ; il est
    /// borné et `NSCache` est sûr depuis n'importe quel thread.
    static func foldedSearchTerm(_ term: String) -> String {
        let key = term as NSString
        if let cached = foldedNameCache.object(forKey: key) {
            return cached as String
        }
        let folded = term
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
        foldedNameCache.setObject(folded as NSString, forKey: key)
        return folded
    }

    private static let foldedNameCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        // Quelques milliers de noms couvrent largement une liste affichée et
        // ses passes de tri successives, sans garder en mémoire tous les
        // fichiers jamais parcourus.
        cache.countLimit = 4_000
        return cache
    }()

    enum CodingKeys: String, CodingKey {
        case id, name, type, size, path
        case mimeType
        case mimeTypeSnake = "mime_type"
        case extensionType
        case extensionTypeSnake = "extension_type"
        case fileExtension = "extension"
        case isFavorite
        case isFavoriteSnake = "is_favorite"
        case parentId
        case parentIdSnake = "parent_id"
        case color
        case categories
        case supportedBy
        case supportedBySnake = "supported_by"
        case addedAt
        case addedAtSnake = "added_at"
        case lastModifiedAt
        case lastModifiedAtSnake = "last_modified_at"
        case updatedAt
        case updatedAtSnake = "updated_at"
    }
}

extension DriveFile {
    /// Le décodage accepte indifféremment camelCase (v3) et snake_case (v2) :
    /// les listes de fichiers kDrive renvoient encore des clés snake_case
    /// (`mime_type`, `extension_type`, `parent_id`, `added_at`…), certains
    /// endpoints récents les renvoient en camelCase. Sans cette tolérance,
    /// ces champs restaient nuls et tous les tris/filtres basés dessus
    /// (dates, type, médias, favoris) cessaient de fonctionner.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? "file"
        size = try c.decodeIfPresent(Int.self, forKey: .size)
        path = try c.decodeIfPresent(String.self, forKey: .path)
        mimeType = Self.decode(c, camel: .mimeType, snake: .mimeTypeSnake)
        extensionType = Self.decode(c, camel: .extensionType, snake: .extensionTypeSnake)
        fileExtension = Self.decode(c, camel: .fileExtension, snake: .fileExtension)
        isFavorite = Self.decode(c, camel: .isFavorite, snake: .isFavoriteSnake)
        parentId = Self.decode(c, camel: .parentId, snake: .parentIdSnake)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        categories = try c.decodeIfPresent([FileCategory].self, forKey: .categories)
        supportedBy = Self.decode(c, camel: .supportedBy, snake: .supportedBySnake)
        addedAt = Self.decode(c, camel: .addedAt, snake: .addedAtSnake)
        lastModifiedAt = Self.decode(c, camel: .lastModifiedAt, snake: .lastModifiedAtSnake)
        // Repli sur `last_modified_at` pour les réponses qui n'exposent pas
        // `updated_at` (entrées d'activités notamment).
        updatedAt = Self.decode(c, camel: .updatedAt, snake: .updatedAtSnake)
            ?? lastModifiedAt
    }

    /// Décode une valeur en essayant d'abord la clé camelCase, puis la clé
    /// snake_case. Retourne nil si les deux sont absentes ou nulles.
    private static func decode<T: Decodable>(
        _ c: KeyedDecodingContainer<CodingKeys>,
        camel: CodingKeys,
        snake: CodingKeys
    ) -> T? {
        if let value = try? c.decode(T.self, forKey: camel) {
            return value
        }
        return try? c.decode(T.self, forKey: snake)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(size, forKey: .size)
        try c.encodeIfPresent(path, forKey: .path)
        try c.encodeIfPresent(mimeType, forKey: .mimeTypeSnake)
        try c.encodeIfPresent(extensionType, forKey: .extensionTypeSnake)
        try c.encodeIfPresent(fileExtension, forKey: .fileExtension)
        try c.encodeIfPresent(isFavorite, forKey: .isFavoriteSnake)
        try c.encodeIfPresent(parentId, forKey: .parentIdSnake)
        try c.encodeIfPresent(color, forKey: .color)
        try c.encodeIfPresent(categories, forKey: .categories)
        try c.encodeIfPresent(supportedBy, forKey: .supportedBySnake)
        try c.encodeIfPresent(addedAt, forKey: .addedAtSnake)
        try c.encodeIfPresent(lastModifiedAt, forKey: .lastModifiedAtSnake)
        try c.encodeIfPresent(updatedAt, forKey: .updatedAtSnake)
    }
}

/// Page curseur renvoyée par les endpoints v3 (`NavigatorResponse`).
struct CursorPage<T: Decodable>: Decodable {
    let result: String?
    let data: [T]?
    let cursor: String?
    let hasMore: Bool?

    init(result: String? = "success", data: [T]?, cursor: String? = nil, hasMore: Bool? = nil) {
        self.result = result
        self.data = data
        self.cursor = cursor
        self.hasMore = hasMore
    }

    enum CodingKeys: String, CodingKey {
        case result, data, cursor
        case hasMore = "has_more"
    }
}

/// Réponse de l'endpoint `count` d'un dossier v3 : vraie quantité d'éléments,
/// indépendante de la pagination des listes.
struct DirectoryCount: Decodable {
    let count: Int
    let files: Int
    let directories: Int
}

/// Réponse simple `{ result, data }`.
struct DataResponse<T: Decodable>: Decodable {
    let result: String?
    let data: T?
}

/// `GET /2/drive/{id}/files/{id}/temporary_url`
struct TemporaryURL: Decodable {
    let temporaryUrl: String

    enum CodingKeys: String, CodingKey {
        case temporaryUrl = "temporary_url"
    }
}

/// Cache du type fonctionnel, indexé par fichier **et** par les propriétés
/// dont dépend le calcul.
///
/// Un identifiant seul ne suffit pas : le même `id` peut changer de nom, de
/// type ou de MIME (renommage optimiste, `apply(mutation)`, réponse serveur
/// plus fraîche). La signature comparée couvre donc exactement les entrées de
/// `FileKind.init` ; une valeur différente recalcule et remplace l'entrée.
/// `NSCache` est thread-safe et borné, comme le cache de noms repliés.
private final class FileKindCache: @unchecked Sendable {
    private struct Entry {
        let signature: Signature
        let kind: FileKind
    }

    private struct Signature: Equatable {
        let name: String
        let type: String
        let extensionType: String?
        let mimeType: String?
        let fileExtension: String?
        let isDirectory: Bool
    }

    private let cache: NSCache<NSNumber, EntryBox> = {
        let cache = NSCache<NSNumber, EntryBox>()
        // Une grille affichée dépasse rarement quelques milliers de cartes ;
        // le tri et les passes de filtrage réutilisent ensuite ces entrées.
        cache.countLimit = 8_000
        return cache
    }()

    /// `NSCache` n'accepte que des classes : une petite boîte immuable évite
    /// d'allouer un objet par lecture.
    private final class EntryBox {
        let entry: Entry
        init(_ entry: Entry) { self.entry = entry }
    }

    func kind(
        for id: Int,
        name: String,
        type: String,
        extensionType: String?,
        mimeType: String?,
        fileExtension: String?,
        isDirectory: Bool
    ) -> FileKind {
        let signature = Signature(
            name: name,
            type: type,
            extensionType: extensionType,
            mimeType: mimeType,
            fileExtension: fileExtension,
            isDirectory: isDirectory
        )
        let key = NSNumber(value: id)
        if let cached = cache.object(forKey: key), cached.entry.signature == signature {
            return cached.entry.kind
        }
        let kind = FileKind.compute(
            extensionType: extensionType,
            mimeType: mimeType,
            fileName: name,
            fileExtension: fileExtension,
            isDirectory: isDirectory
        )
        cache.setObject(EntryBox(Entry(signature: signature, kind: kind)), forKey: key)
        return kind
    }
}

extension DriveFile {
    /// Racine du drive (id 1).
    static func root(name: String) -> DriveFile {
        DriveFile(
            id: 1,
            name: name,
            type: "dir",
            size: nil,
            mimeType: nil,
            extensionType: nil,
            fileExtension: nil,
            isFavorite: nil,
            parentId: nil,
            path: nil,
            color: nil,
            categories: nil,
            addedAt: nil,
            lastModifiedAt: nil,
            updatedAt: nil
        )
    }
}
