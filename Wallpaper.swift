import Foundation
import UniformTypeIdentifiers

struct Wallpaper: Identifiable, Hashable {
    let id: String
    let name: String
    let data: Data

    static func == (lhs: Wallpaper, rhs: Wallpaper) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct TendiesPackage: Codable {
    let formatVersion: Int
    let name: String
    let imageBase64: String

    init(name: String, imageData: Data) {
        self.formatVersion = 1
        self.name = name
        self.imageBase64 = imageData.base64EncodedString()
    }

    var imageData: Data? {
        Data(base64Encoded: imageBase64)
    }
}

struct TendiesDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
