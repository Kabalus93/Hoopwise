import SwiftUI
import UniformTypeIdentifiers

#if targetEnvironment(macCatalyst) || os(macOS)
/// The bridge script as a file the coach saves (Settings → Claude Desktop).
/// Lifted from the iOS views so both apps share it (Mac native rebuild, 14 Dec 2026).
struct ConnectorBridgeDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pythonScript] }
    init() {}
    init(configuration: ReadConfiguration) throws {}
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(ConnectorBridgeScript.source.utf8))
    }
}
#endif
