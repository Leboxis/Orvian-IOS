import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Typage visuel d'un élément : détermine icône et teinte discrète.
enum FileKind: String, CaseIterable {
    case folder
    case image
    case video
    case audio
    case pdf
    case text
    case spreadsheet
    case presentation
    case archive
    case code
    case other

    /// Priorité : `extension_type` de l'API, puis mime, puis extension du nom.
    init(extensionType: String?, mimeType: String?, fileName: String, isDirectory: Bool) {
        if isDirectory {
            self = .folder
            return
        }
        if let mapped = FileKind.fromExtensionType(extensionType) {
            self = mapped
            return
        }
        if let mimeType {
            self = FileKind.fromMimeType(mimeType)
            return
        }
        self = FileKind.fromFileName(fileName)
    }

    /// Calcule le type d'un fichier, GIF animé compris.
    ///
    /// Règle unique partagée par `DriveFile.fileKind` (qui la mémoïse) et par
    /// les tests : un GIF doit rester `.image` quel que soit
    /// l'`extension_type` renvoyé par l'API.
    static func compute(
        extensionType: String?,
        mimeType: String?,
        fileName: String,
        fileExtension: String?,
        isDirectory: Bool
    ) -> FileKind {
        if isGIF(fileName: fileName, fileExtension: fileExtension,
                 mimeType: mimeType, isDirectory: isDirectory) {
            return .image
        }
        return FileKind(extensionType: extensionType, mimeType: mimeType,
                        fileName: fileName, isDirectory: isDirectory)
    }

    /// Vrai pour un GIF, quel que soit le champ qui le révèle (nom, extension
    /// serveur ou MIME avec paramètres).
    static func isGIF(
        fileName: String,
        fileExtension: String?,
        mimeType: String?,
        isDirectory: Bool
    ) -> Bool {
        guard !isDirectory else { return false }
        return (fileName as NSString).pathExtension.lowercased() == "gif"
            || fileExtension?.lowercased() == "gif"
            || mimeType?.split(separator: ";").first?
                .trimmingCharacters(in: .whitespaces).lowercased() == "image/gif"
    }

    /// Traduit l'`extension_type` de l'API ; nil si inconnu ou non exploitable.
    private static func fromExtensionType(_ raw: String?) -> FileKind? {
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "dir": return .folder
        case "file", "unknown", "font", "diagram", "form", "email", "model":
            return nil
        case "text": return .text
        default:
            return FileKind(rawValue: raw.lowercased())
        }
    }

    private static func fromMimeType(_ mime: String) -> FileKind {
        let lower = mime.lowercased()
        if lower.hasPrefix("image/") { return .image }
        if lower.hasPrefix("video/") { return .video }
        if lower.hasPrefix("audio/") { return .audio }
        if lower == "application/pdf" { return .pdf }
        if lower.contains("spreadsheet") || lower.contains("excel") { return .spreadsheet }
        if lower.contains("presentation") || lower.contains("powerpoint") || lower.hasPrefix("text/calendar") {
            return .presentation
        }
        if lower.contains("zip") || lower.contains("tar") || lower.contains("rar") || lower.contains("7z") || lower.contains("gzip") {
            return .archive
        }
        if lower.hasPrefix("text/") { return .text }
        return .other
    }

    private static func fromFileName(_ name: String) -> FileKind {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "heic", "gif", "webp", "tif", "tiff", "avif", "bmp":
            return .image
        case "mp4", "mov", "mkv", "avi", "m4v", "webm", "wmv", "mpg", "mpeg":
            return .video
        case "mp3", "m4a", "aac", "wav", "flac", "ogg", "aiff":
            return .audio
        case "pdf":
            return .pdf
        case "txt", "rtf", "md", "pages", "doc", "docx", "odt":
            return .text
        case "xls", "xlsx", "numbers", "csv", "ods":
            return .spreadsheet
        case "ppt", "pptx", "key", "odp":
            return .presentation
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "iso", "dmg":
            return .archive
        case "swift", "js", "ts", "py", "rb", "go", "rs", "c", "h", "cpp", "java", "json", "xml", "yml", "yaml", "html", "css", "sh":
            return .code
        default:
            return .other
        }
    }

    /// L'API peut-elle produire une miniature pour ce type ?
    var supportsThumbnail: Bool {
        switch self {
        case .image, .video, .pdf:
            return true
        default:
            return false
        }
    }

    var symbolName: String {
        switch self {
        case .folder: return "folder.fill"
        case .image: return "photo"
        case .video: return "play.rectangle.fill"
        case .audio: return "waveform"
        case .pdf: return "doc.richtext.fill"
        case .text: return "doc.text.fill"
        case .spreadsheet: return "tablecells.fill"
        case .presentation: return "chart.bar.doc.horizontal.fill"
        case .archive: return "doc.zipper"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .other: return "doc.fill"
        }
    }

    var label: String {
        switch self {
        case .folder: return "Dossier"
        case .image: return "Image"
        case .video: return "Vidéo"
        case .audio: return "Audio"
        case .pdf: return "PDF"
        case .text: return "Document texte"
        case .spreadsheet: return "Tableur"
        case .presentation: return "Présentation"
        case .archive: return "Archive"
        case .code: return "Code"
        case .other: return "Fichier"
        }
    }

    /// Teinte par type — volontairement désaturées et douces, avec des
    /// variantes sombre et contraste renforcé calculées par le système.
    var tint: Color {
        switch self {
        case .folder: return Self.folderTint
        case .image: return Self.imageTint
        case .video: return Self.videoTint
        case .audio: return Self.audioTint
        case .pdf: return Self.pdfTint
        case .text: return Self.textTint
        case .spreadsheet: return Self.spreadsheetTint
        case .presentation: return Self.presentationTint
        case .archive: return Self.archiveTint
        case .code: return Self.codeTint
        case .other: return Self.otherTint
        }
    }

    private static let folderTint = FileKind.adaptiveTint(red: 0.26, green: 0.52, blue: 0.96)
    private static let imageTint = FileKind.adaptiveTint(red: 0.94, green: 0.35, blue: 0.62)
    private static let videoTint = FileKind.adaptiveTint(red: 0.98, green: 0.45, blue: 0.21)
    private static let audioTint = FileKind.adaptiveTint(red: 0.56, green: 0.38, blue: 0.94)
    private static let pdfTint = FileKind.adaptiveTint(red: 0.94, green: 0.30, blue: 0.30)
    private static let textTint = FileKind.adaptiveTint(red: 0.35, green: 0.45, blue: 0.60)
    private static let spreadsheetTint = FileKind.adaptiveTint(red: 0.13, green: 0.65, blue: 0.47)
    private static let presentationTint = FileKind.adaptiveTint(red: 0.95, green: 0.60, blue: 0.16)
    private static let archiveTint = FileKind.adaptiveTint(red: 0.63, green: 0.48, blue: 0.23)
    private static let codeTint = FileKind.adaptiveTint(red: 0.16, green: 0.62, blue: 0.65)
    private static let otherTint = FileKind.adaptiveTint(red: 0.45, green: 0.48, blue: 0.53)

    private static func adaptiveTint(red: Double, green: Double, blue: Double) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor { traits in
            let base = UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: 1)
            let dark = base.blended(with: .white, fraction: 0.18)
            let normal = traits.userInterfaceStyle == .dark ? dark : base
            guard traits.accessibilityContrast == .high else { return normal }
            return normal.blended(with: traits.userInterfaceStyle == .dark ? .white : .black, fraction: 0.22)
        })
        #else
        return Color(red: red, green: green, blue: blue)
        #endif
    }
}

#if canImport(UIKit)
private extension UIColor {
    func blended(with other: UIColor, fraction: CGFloat) -> UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        var otherRed: CGFloat = 0
        var otherGreen: CGFloat = 0
        var otherBlue: CGFloat = 0
        var otherAlpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        other.getRed(&otherRed, green: &otherGreen, blue: &otherBlue, alpha: &otherAlpha)
        return UIColor(
            red: red + (otherRed - red) * fraction,
            green: green + (otherGreen - green) * fraction,
            blue: blue + (otherBlue - blue) * fraction,
            alpha: alpha + (otherAlpha - alpha) * fraction
        )
    }
}
#endif
