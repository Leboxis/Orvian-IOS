import Foundation

/// Requête API décrit de façon déclarative.
struct Endpoint {
    var path: String
    var query: [URLQueryItem] = []

    /// Item répété façon PHP `types[]=…` (l'API kDrive attend ce format).
    static func array(_ name: String, _ values: [String]) -> [URLQueryItem] {
        values.map { URLQueryItem(name: "\(name)[]", value: $0) }
    }

    /// Remplace le tri par défaut par `order_by[]=…&order=asc|desc`.
    /// Sans tri demandé, conserve l'ordre serveur d'origine.
    func ordering(_ orderBy: [String], order: String) -> Endpoint {
        guard !orderBy.isEmpty else { return self }
        var copy = self
        copy.query.removeAll { $0.name == "order_by[]" || $0.name == "order" }
        copy.query.append(contentsOf: orderBy.map { URLQueryItem(name: "order_by[]", value: $0) })
        copy.query.append(URLQueryItem(name: "order", value: order))
        return copy
    }

    /// Search has a distinct contract; never apply the browsing order_by[] syntax.
    func searchOrdering(_ orderBy: [String], order: String) -> Endpoint {
        guard orderBy.count == 1, let field = orderBy.first,
              ["last_modified_at", "relevance"].contains(field) else { return self }
        var copy = self
        copy.query.removeAll {
            $0.name == "order_by" || $0.name == "order_by[]" || $0.name == "order" || $0.name.hasPrefix("order_for[")
        }
        copy.query.append(URLQueryItem(name: "order_by", value: field))
        copy.query.append(URLQueryItem(name: "order_for[\(field)]", value: order == "asc" ? "asc" : "desc"))
        return copy
    }
}

// MARK: - Endpoints kDrive utilisés par l'app
// En extension pour que `.favorites(...)`, `.categoryFiles(...)` etc.
// résolvent directement via la syntaxe à point partout dans le code.

extension Endpoint {
    /// Compte courant accessible avec le token (route historique kDrive).
    static var accounts: Endpoint { Endpoint(path: "/1/account") }

    /// Liste des comptes accessibles (spécification OpenAPI, repli si `/1/account` est vide).
    static var organizationAccounts: Endpoint { Endpoint(path: "/1/accounts") }

    /// Drives d'un compte.
    static func drives(accountId: Int) -> Endpoint {
        Endpoint(path: "/2/drive", query: [
            URLQueryItem(name: "account_id", value: String(accountId)),
            URLQueryItem(name: "per_page", value: "100"),
        ])
    }

    /// Drives accessibles sans préciser d'identifiant de compte (repli direct).
    static var accessibleDrives: Endpoint {
        Endpoint(path: "/2/drive", query: [
            URLQueryItem(name: "per_page", value: "100"),
        ])
    }

    static func driveInfo(driveId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)")
    }

    /// Contenu d'un dossier (dossiers en premier, puis fichiers, par nom).
    /// `with=is_favorite,categories,path` : ces champs ne sont renvoyés que sur
    /// demande explicite (cf. app kDrive officielle). `path` fournit le chemin
    /// complet depuis la racine du drive, affiché dans la fiche « Détails ».
    /// Le nombre total d'éléments ne se lit pas ici (l'endpoint rejette un
    /// paramètre `total`) : il passe par l'endpoint `count` dédié.
    static func directoryContent(driveId: Int, directoryId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/\(directoryId)/files",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "order_by[]", value: "type"),
                URLQueryItem(name: "order_by[]", value: "name"),
                URLQueryItem(name: "order", value: "asc"),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Nombre d'éléments d'un dossier (total, fichiers, dossiers).
    /// Le contenu paginé ne renvoyant pas de total, c'est cet endpoint dédié
    /// qui fournit la vraie quantité, indépendamment de la pagination.
    static func directoryCount(driveId: Int, directoryId: Int) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/files/\(directoryId)/count")
    }

    /// Nombre total d'éléments du drive entier : comptage récursif
    /// (`depth=unlimited`) appliqué à la racine technique (id 1).
    static func driveCount(driveId: Int) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/files/1/count",
                 query: [URLQueryItem(name: "depth", value: "unlimited")])
    }

    /// Total des fichiers du dossier et de tous ses descendants, calculé côté serveur.
    static func directorySize(driveId: Int, directoryId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(directoryId)/sizes",
                 query: [URLQueryItem(name: "depth", value: "unlimited")])
    }

    /// Fichiers récemment modifiés / uploadés (/3/drive/{id}/files/last_modified).
    static func lastModified(driveId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/last_modified",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Fichiers récents du drive (/3/drive/{id}/files/recents).
    static func recents(driveId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/recents",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Flux d'activités récentes (/3/drive/{id}/files/activities).
    static func activities(driveId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/activities",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Favoris du drive (`is_favorite` est implicite et appliqué côté client).
    static func favorites(driveId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/favorites",
            query: [
                URLQueryItem(name: "with", value: "categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Fichiers d'une catégorie : endpoint dédié `/categories/{id}/files` sans filtre
    /// de type, repli sur `/files/search` dès qu'un filtre `types[]` est actif.
    static func categoryFiles(
        driveId: Int,
        categoryId: Int,
        cursor: String?,
        limit: Int = 60,
        types: [String] = []
    ) -> Endpoint {
        if types.isEmpty {
            return Endpoint(
                path: "/3/drive/\(driveId)/categories/\(categoryId)/files",
                query: [
                    URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                    URLQueryItem(name: "limit", value: String(limit)),
                ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
            )
        }
        return Endpoint(
            path: "/3/drive/\(driveId)/files/search",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "category", value: String(categoryId)),
                URLQueryItem(name: "depth", value: "unlimited"),
            ] + Endpoint.array("types", types) + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    static func intersectionFiles(
        driveId: Int,
        selection: TagIntersection,
        cursor: String?,
        limit: Int = 60,
        types: [String] = []
    ) -> Endpoint {
        var endpoint = search(driveId: driveId, query: selection.query, directoryId: nil,
                              cursor: cursor, limit: limit, types: types)
        // URLQueryItem encodes the AND operator inside the single category value.
        endpoint.query.append(URLQueryItem(name: "category", value: selection.categoryExpression))
        return endpoint
    }

    /// Recherche récursive de fichiers dans un dossier (ou tout le drive) et ses sous-dossiers.
    ///
    /// `types` laisse le serveur restreindre la nature des résultats
    /// (`image`, `video`, `dir`…). Sans valeur, la requête reste identique à
    /// celle d'avant : aucun paramètre n'est ajouté.
    static func search(
        driveId: Int,
        query: String,
        directoryId: Int?,
        cursor: String?,
        limit: Int = 60,
        types: [String] = []
    ) -> Endpoint {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "depth", value: "unlimited"),
        ]
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            queryItems.append(URLQueryItem(name: "query", value: trimmed))
        }
        queryItems.append(contentsOf: Endpoint.array("types", types))
        if let directoryId {
            queryItems.append(URLQueryItem(name: "directory_id", value: String(directoryId)))
        }
        if let cursor {
            queryItems.append(URLQueryItem(name: "cursor", value: cursor))
        }
        return Endpoint(path: "/3/drive/\(driveId)/files/search", query: queryItems)
    }

    /// Fiche complète d'un fichier (v3). Contrairement aux listes (dont la
    /// recherche par tag), elle renvoie toujours les catégories et le favori.
    /// `with=path` fournit aussi le chemin complet (Emplacement de la fiche).
    static func fileInfo(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/files/\(fileId)",
            query: [URLQueryItem(name: "with", value: "is_favorite,categories,path")]
        )
    }

    /// Contenu de la corbeille (v3, pagination curseur).
    static func trashContent(driveId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/trash",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Contenu d'un dossier dans la corbeille (v3, pagination curseur).
    static func trashDirectoryContent(driveId: Int, directoryId: Int, cursor: String?, limit: Int = 60) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/trash/\(directoryId)/files",
            query: [
                URLQueryItem(name: "with", value: "is_favorite,categories,supported_by"),
                URLQueryItem(name: "limit", value: String(limit)),
            ] + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
        )
    }

    /// Nombre d'éléments dans la corbeille (v2).
    static func trashCount(driveId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/trash/count")
    }

    /// Vider définitivement toute la corbeille : DELETE (v2).
    static func emptyTrash(driveId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/trash")
    }

    /// Suivi d'une tâche asynchrone Infomaniak (`result == "asynchronous"`).
    static func asyncTask(uuid: String) -> Endpoint {
        Endpoint(path: "/1/async/tasks/\(uuid)")
    }

    /// Catégories du drive : GET pour lister, POST pour en créer une.
    static func categories(driveId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/categories")
    }

    /// Catégorie individuelle : PUT pour modifier/renommer, DELETE pour supprimer (v2).
    static func category(driveId: Int, categoryId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/categories/\(categoryId)")
    }

    /// Miniature d'un fichier. L'API choisit elle-même la représentation
    /// disponible ; des dimensions forcées ont empêché certains posters vidéo
    /// fraîchement générés d'être renvoyés.
    static func thumbnail(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)/thumbnail")
    }

    /// Miniature d'un fichier corbeillé (même format que `.thumbnail`).
    static func trashedThumbnail(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/trash/\(fileId)/thumbnail")
    }

    /// Restaurer un fichier depuis la corbeille : POST JSON
    /// `{"destination_directory_id": …}` (v2).
    static func restore(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/trash/\(fileId)/restore")
    }

    /// Aperçu image redimensionné côté serveur (v2, 10…10 000 px, qualité 1…100).
    static func preview(driveId: Int, fileId: Int, width: Int, height: Int, quality: Int = 88) -> Endpoint {
        let clampedWidth = min(max(width, 10), 10_000)
        let clampedHeight = min(max(height, 10), 10_000)
        let clampedQuality = min(max(quality, 1), 100)
        return Endpoint(
            path: "/2/drive/\(driveId)/files/\(fileId)/preview",
            query: [
                URLQueryItem(name: "width", value: String(clampedWidth)),
                URLQueryItem(name: "height", value: String(clampedHeight)),
                URLQueryItem(name: "quality", value: String(clampedQuality)),
            ]
        )
    }

    /// URL temporaire signée pour l'accès au contenu d'un fichier.
    static func temporaryURL(driveId: Int, fileId: Int, duration: Int = 3600) -> Endpoint {
        Endpoint(
            path: "/2/drive/\(driveId)/files/\(fileId)/temporary_url",
            query: [URLQueryItem(name: "duration", value: String(duration))]
        )
    }

    /// Favori : POST pour ajouter, DELETE pour retirer (même chemin).
    static func favorite(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)/favorite")
    }

    /// Catégorie (tag) d'un fichier : POST pour appliquer, DELETE pour retirer (v2).
    static func fileCategory(driveId: Int, fileId: Int, categoryId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)/categories/\(categoryId)")
    }

    /// Catégorie (tag) appliquée à plusieurs fichiers en un seul appel (v2) :
    /// POST pour appliquer, DELETE pour retirer, corps JSON `{"file_ids": […]}`.
    /// Cf. `kDriveAddCategoryOnFilesV2` / `kDriveRemoveCategoryOnFilesV2`.
    static func bulkFileCategory(driveId: Int, categoryId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/categories/\(categoryId)")
    }

    /// Créer un dossier : POST JSON `{"name": …}` (v3).
    static func createFolder(driveId: Int, directoryId: Int) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/files/\(directoryId)/directory")
    }

    /// Upload d'un fichier : POST corps brut (`application/octet-stream`).
    /// `conflict=rename` : le serveur renomme si le nom existe déjà.
    static func upload(
        driveId: Int,
        directoryId: Int,
        fileName: String,
        totalSize: Int,
        lastModifiedAt: Int,
        clientToken: String? = nil
    ) -> Endpoint {
        var query = [
            URLQueryItem(name: "directory_id", value: String(directoryId)),
            URLQueryItem(name: "file_name", value: fileName),
            URLQueryItem(name: "total_size", value: String(totalSize)),
            URLQueryItem(name: "last_modified_at", value: String(lastModifiedAt)),
            URLQueryItem(name: "conflict", value: "rename"),
            URLQueryItem(name: "with", value: "capabilities,conversion_capabilities,sorted_name"),
        ]
        if let clientToken, !clientToken.isEmpty {
            query.append(URLQueryItem(name: "client_token", value: clientToken))
        }
        return Endpoint(path: "/3/drive/\(driveId)/upload", query: query)
    }

    /// Ouvre une session pour les fichiers volumineux.
    static func startUploadSession(driveId: Int) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/upload/session/start")
    }

    /// Remplace le contenu d'un fichier existant (nouvelle version) : avec
    /// `file_id`, le nom, le dossier et le conflit sont déduits par l'API.
    static func uploadContent(
        driveId: Int,
        fileId: Int,
        totalSize: Int,
        lastModifiedAt: Int,
        totalChunkHash: String? = nil
    ) -> Endpoint {
        var query = [
            URLQueryItem(name: "file_id", value: String(fileId)),
            URLQueryItem(name: "total_size", value: String(totalSize)),
            URLQueryItem(name: "last_modified_at", value: String(lastModifiedAt)),
            URLQueryItem(name: "with", value: "capabilities,conversion_capabilities,sorted_name"),
        ]
        if let totalChunkHash, !totalChunkHash.isEmpty {
            query.append(URLQueryItem(name: "total_chunk_hash", value: totalChunkHash))
        }
        return Endpoint(path: "/3/drive/\(driveId)/upload", query: query)
    }

    /// Ferme la session et renvoie le fichier définitivement créé.
    static func finishUploadSession(driveId: Int, token: String) -> Endpoint {
        Endpoint(
            path: "/3/drive/\(driveId)/upload/session/\(token)/finish",
            query: [URLQueryItem(name: "with", value: "capabilities,conversion_capabilities,sorted_name")]
        )
    }

    /// Annule une session incomplète après une erreur ou une annulation.
    static func cancelUploadSession(driveId: Int, token: String) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/upload/session/\(token)")
    }

    /// Supprimer un fichier (le déplacer dans la corbeille).
    static func trash(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)")
    }

    /// Supprimer définitivement un fichier/dossier de la corbeille (v2).
    static func permanentDelete(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/trash/\(fileId)")
    }

    /// Renommer un fichier ou dossier.
    static func rename(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)/rename")
    }

    /// Changer la couleur d'un dossier : POST JSON `{"color": "#rrggbb"}` (v2).
    static func updateFolderColor(driveId: Int, fileId: Int) -> Endpoint {
        Endpoint(path: "/2/drive/\(driveId)/files/\(fileId)/color")
    }

    /// Déplacer un fichier ou dossier dans un autre dossier (v3).
    static func move(driveId: Int, fileId: Int, destinationDirectoryId: Int) -> Endpoint {
        Endpoint(path: "/3/drive/\(driveId)/files/\(fileId)/move/\(destinationDirectoryId)")
    }
}
