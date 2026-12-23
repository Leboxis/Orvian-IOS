import Foundation

/// Options de tri et de filtrage de la grille de fichiers.
///
/// `Codable` : le tri et les filtres choisis sont mémorisés par onglet
/// (`FileFiltersStore`) au lieu de repartir des valeurs par défaut à chaque
/// remontage de la vue.
struct FileFilters: Equatable, Hashable, Codable {
    /// Ordre de tri.
    enum SortMode: String, CaseIterable, Identifiable, Codable {
        case original, modifiedDate, addedDate, type, size, duration

        var id: String { rawValue }

        var title: String {
            switch self {
            case .original: return "Original"
            case .modifiedDate: return "Date de modification"
            case .addedDate: return "Date d'importation"
            case .type: return "Type"
            case .size: return "Taille"
            case .duration: return "Durée"
            }
        }

        var symbol: String {
            switch self {
            case .original: return "arrow.up.arrow.down"
            case .modifiedDate: return "calendar.badge.clock"
            case .addedDate: return "calendar.badge.plus"
            case .type: return "doc.text"
            case .size: return "externaldrive"
            case .duration: return "clock"
            }
        }
    }

    /// Sens du tri (croissant / décroissant).
    enum Direction: String, CaseIterable, Identifiable, Codable {
        case ascending, descending

        var id: String { rawValue }

        var title: String {
            switch self {
            case .ascending: return "Croissant"
            case .descending: return "Décroissant"
            }
        }

        var symbol: String {
            switch self {
            case .ascending: return "arrow.up"
            case .descending: return "arrow.down"
            }
        }
    }

    /// Orientation des vidéos (sélection unique et exclusive).
    /// `Codable` : l'orientation est persistée dans le cache disque des
    /// métadonnées vidéo pour survivre aux relances de l'app.
    enum Orientation: String, CaseIterable, Identifiable, Codable, Sendable {
        case portrait, landscape, square

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .portrait: return "rectangle.portrait"
            // `rectangle` (sans suffixe) est le rectangle paysage : il
            // n'existe pas de `rectangle.landscape` dans SF Symbols, d'où
            // l'icône vide dans le menu de filtres.
            case .landscape: return "rectangle"
            case .square: return "square"
            }
        }
        /// Variante pleine du symbole : marque l'orientation active dans le
        /// sélecteur d'une seule ligne de logos du menu de filtres.
        var filledSymbol: String {
            switch self {
            case .portrait: return "rectangle.portrait.fill"
            case .landscape: return "rectangle.fill"
            case .square: return "square.fill"
            }
        }

        /// Symbole affiché dans le menu de filtres : plein quand
        /// l'orientation est active, contour sinon.
        func symbol(selected: Bool) -> String {
            selected ? filledSymbol : symbol
        }

        var title: String {
            switch self {
            case .portrait: return "Portrait"
            case .landscape: return "Paysage"
            case .square: return "Carré"
            }
        }
    }

    /// Type de média affiché.
    enum MediaFilter: String, CaseIterable, Identifiable, Codable {
        case all, videos, images, folders, other

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "Tout"
            case .videos: return "Vidéos"
            case .images: return "Images"
            case .folders: return "Dossiers"
            case .other: return "Autres"
            }
        }

        /// Icône affichée dans le sélecteur compact du menu de filtres.
        var symbol: String {
            switch self {
            case .all: return "square.grid.2x2"
            case .videos: return "video"
            case .images: return "photo"
            case .folders: return "folder"
            case .other: return "doc"
            }
        }
        /// Variante pleine du symbole : marque l'option active dans le sélecteur
        /// d'une seule ligne de logos du menu de filtres.
        var filledSymbol: String {
            switch self {
            case .all: return "square.grid.2x2.fill"
            case .videos: return "video.fill"
            case .images: return "photo.fill"
            case .folders: return "folder.fill"
            case .other: return "doc.fill"
            }
        }

        /// Symbole affiché dans le menu de filtres : plein quand l'option est
        /// active, contour sinon. Les libellés restent lus par VoiceOver.
        func symbol(selected: Bool) -> String {
            selected ? filledSymbol : symbol
        }
    }

    var sort: SortMode = .original
    var direction: Direction = .descending
    var orientation: Orientation? = nil
    /// Limite l'affichage aux vidéos dont le plus grand côté atteint 3 840 px.
    var highResolutionVideosOnly = false
    var media: MediaFilter = .all
    /// Ne garder que les fichiers, en masquant les dossiers (les dossiers
    /// réapparaissent dès que l'option est désactivée).
    var filesOnly = false

    /// Types kDrive (`types[]`) qui expriment le filtre média côté serveur.
    ///
    /// `nil` quand la sélection n'est pas exprimable : « Tout » ne filtre
    /// rien, et « Autres » est une négation (tout sauf images, vidéos et
    /// dossiers) que l'API ne sait pas représenter. Ces deux cas, ainsi que
    /// `filesOnly`, restent donc filtrés localement.
    ///
    /// L'API n'accepte `types[]` que sur `/files/search` : c'est
    /// `FileSource.supportsServerMediaTypes` qui décide si ces valeurs
    /// peuvent réellement partir dans la requête.
    var serverMediaTypes: [String]? {
        switch media {
        case .all: return nil
        case .videos: return ["video"]
        case .images: return ["image"]
        case .folders: return ["dir"]
        case .other: return nil
        }
    }

    /// Vrai quand le serveur a déjà appliqué le filtre média de cette source.
    /// Les deux conditions doivent tenir ensemble : l'endpoint accepte
    /// `types[]`, et la sélection est exprimable.
    nonisolated func serverHandlesMedia(_ source: FileSource?) -> Bool {
        guard let source, source.supportsServerMediaTypes else { return false }
        return serverMediaTypes != nil
    }

    /// Tris exprimables par l'API kDrive (`order_by[]`) : les appliquer côté
    /// serveur garantit que la pagination entière respecte le tri, pas
    /// seulement les éléments déjà chargés. `nil` pour les tris restant
    /// locaux (durée : métadonnées vidéo) ou l'ordre serveur d'origine.
    var serverOrderBy: [String]? {
        switch sort {
        case .original, .duration: return nil
        case .modifiedDate: return ["updated_at"]
        case .addedDate: return ["added_at"]
        case .type: return ["type"]
        case .size: return ["size"]
        }
    }

    var serverOrder: String {
        direction == .descending ? "desc" : "asc"
    }

    /// Vrai dès qu'un tri ou un filtre diffère du comportement par défaut.
    var isActive: Bool {
        sort != .original || orientation != nil || highResolutionVideosOnly || media != .all || filesOnly
    }

    /// Vrai quand un critère que le serveur sait appliquer a changé : le filtre
    /// média (endpoint compatible et sélection exprimable) ou le tri. Un
    /// changement de ces critères impose de repartir de la première page, car
    /// les pages déjà chargées ne les respectent pas.
    nonisolated func requiresServerReload(from old: FileFilters, source: FileSource?) -> Bool {
        if old.sort != sort || old.direction != direction {
            // Un tri purement local (durée) ne justifie aucune relecture.
            if old.serverOrderBy != nil || serverOrderBy != nil { return true }
        }
        return old.serverHandlesMedia(source) != serverHandlesMedia(source)
            || (serverHandlesMedia(source) && old.media != media)
    }

    /// Applique les filtres (média, orientation et définition vidéo, recherche)
    /// et le tri local (durée) sur une liste brute. Partagé entre la grille et
    /// la visionneuse pour garantir exactement le même ordre des éléments.
    ///
    /// `source` indique d'où vient la liste. Quand son endpoint honore
    /// `serverOrderBy` (voir `FileSource.supportedServerOrdering`), le tri
    /// serveur suffit et le tri local est ignoré : re-trier ne ferait que
    /// répéter le travail et risquerait de dériver du comparateur serveur.
    /// Quand l'endpoint n'accepte pas l'ordre demandé — recherche et tags
    /// n'autorisent que la date de modification, la cascade `recents` non
    /// plus — le tri local prend le relais, sinon `Taille`, `Type` et
    /// `Date d'importation` n'auraient aucun effet sur ces écrans.
    /// `nil` (source inconnue) vaut « trier en local ».
    ///
    /// La fonction ne dépend plus d'un type isolé : `nonisolated`, et les
    /// métadonnées vidéo arrivent sous forme d'instantané (`VideoMetadataSnapshot`)
    /// au lieu du store. La passe complète — filtres puis tri de plusieurs
    /// milliers d'éléments — peut donc s'exécuter hors du MainActor, et chaque
    /// lecture de métadonnée devient une simple table `fileId → info` au lieu
    /// d'une clé chaîne « empreinte-drive-fichier » reconstruite par fichier.
    nonisolated func visible(
        _ items: [DriveFile],
        searchText: String,
        metadata: VideoMetadataSnapshot,
        source: FileSource?
    ) -> [DriveFile] {
        var result = items

        // Le filtre local reste appliqué même quand le serveur a reçu
        // `types[]` : il est idempotent quand le serveur a bien filtré, et il
        // évite d'afficher des résultats non filtrés si l'API ignorait le
        // paramètre. La délégation au serveur sert à *obtenir* les bons
        // éléments au fil de la pagination, pas à se dispenser de vérifier.
        switch media {
        case .all: break
        case .videos: result = result.filter(\.isVideo)
        case .images: result = result.filter(\.isImage)
        case .folders: result = result.filter(\.isDirectory)
        case .other: result = result.filter { !$0.isVideo && !$0.isImage && !$0.isDirectory }
        }

        // Ne garder que les fichiers de la liste : les dossiers sont masqués.
        if filesOnly {
            result = result.filter { !$0.isDirectory }
        }

        if let orientation {
            result = result.filter { file in
                guard file.isVideo, let info = metadata.info(for: file.id) else { return false }
                return info.orientation == orientation
            }
        }

        if highResolutionVideosOnly {
            result = result.filter { file in
                guard file.isVideo, let info = metadata.info(for: file.id) else { return false }
                return info.is4KOrAbove
            }
        }

        // Mots-clés repliés une seule fois pour toute la passe : chaque fichier
        // n'est ensuite comparé qu'à des chaînes déjà normalisées.
        let keywords = searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map { DriveFile.foldedSearchTerm(String($0)) }
        if !keywords.isEmpty {
            result = result.filter { $0.matchesSearchKeywords(keywords) }
        }

        result = sorted(result, metadata: metadata, source: source)

        return result
    }

    nonisolated private func sorted(
        _ files: [DriveFile],
        metadata: VideoMetadataSnapshot,
        source: FileSource?
    ) -> [DriveFile] {
        guard sort != .original else { return files }
        // L'ordre demandé est déjà celui du serveur : trier en local ne
        // ferait que le refaire sur les seules pages chargées.
        if let source,
           let requested = serverOrderBy,
           requested.allSatisfy({ source.supportedServerOrdering.contains($0) }) {
            return files
        }

        return files.sorted { lhs, rhs in
            switch sort {
            case .original:
                return false
            case .modifiedDate:
                return ordered(lhs.updatedAt ?? lhs.lastModifiedAt ?? -.infinity, rhs.updatedAt ?? rhs.lastModifiedAt ?? -.infinity, lhs: lhs, rhs: rhs)
            case .addedDate:
                return ordered(lhs.addedAt ?? -.infinity, rhs.addedAt ?? -.infinity, lhs: lhs, rhs: rhs)
            case .type:
                return ordered(lhs.fileKind.rawValue, rhs.fileKind.rawValue, lhs: lhs, rhs: rhs)
            case .size:
                return ordered(lhs.size ?? -1, rhs.size ?? -1, lhs: lhs, rhs: rhs)
            case .duration:
                let lhsDuration = metadata.info(for: lhs.id)?.duration ?? -1
                let rhsDuration = metadata.info(for: rhs.id)?.duration ?? -1
                return ordered(lhsDuration, rhsDuration, lhs: lhs, rhs: rhs)
            }
        }
    }

    /// Départage deux valeurs égales par leur nom, dans l'ordre « Finder »
    /// (`localizedStandardCompare` : accents et nombres — « fichier 2 » avant
    /// « fichier 10 »). Ce comparateur ICU reste donc volontairement hors du
    /// chemin chaud : il n'est appelé que sur des égalités de critère, jamais
    /// pour la comparaison principale. Les égalités de recherche, elles,
    /// passent par le nom replié mémorisé (`DriveFile.foldedName`).
    private func ordered<Value: Comparable>(
        _ lhsValue: Value,
        _ rhsValue: Value,
        lhs: DriveFile,
        rhs: DriveFile
    ) -> Bool {
        if lhsValue == rhsValue {
            let nameOrder = lhs.name.localizedStandardCompare(rhs.name)
            if nameOrder == .orderedSame {
                return lhs.id < rhs.id
            }
            return nameOrder == .orderedAscending
        }
        return direction == .descending ? lhsValue > rhsValue : lhsValue < rhsValue
    }
}

// Build trigger
