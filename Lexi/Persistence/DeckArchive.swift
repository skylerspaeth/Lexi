//
//  DeckArchive.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import ZIPFoundation

/// Reads and writes the `.lexideck` container. All ZIPFoundation usage is isolated
/// here so the rest of the app only ever deals in `LexiDeckExportDocument`.
enum DeckArchive {
    private static let manifestEntryPath = "manifest.json"

    static func makeZipData(for document: LexiDeckExportDocument) throws -> Data {
        let manifestData = try DeckExportCoding.encoder.encode(document)
        let archive = try Archive(accessMode: .create)

        try archive.addEntry(
            with: manifestEntryPath,
            type: .file,
            uncompressedSize: Int64(manifestData.count),
            provider: { position, size in
                manifestData.subdata(in: Int(position) ..< Int(position) + size)
            }
        )

        return archive.data ?? Data()
    }

    static func readDocument(from zipData: Data) throws -> LexiDeckExportDocument {
        do {
            let archive = try Archive(data: zipData, accessMode: .read)
            guard let entry = archive[manifestEntryPath] else {
                throw DeckImportError.malformedFile
            }

            var manifestData = Data()
            _ = try archive.extract(entry) { chunk in manifestData.append(chunk) }

            return try DeckExportCoding.decoder.decode(LexiDeckExportDocument.self, from: manifestData)
        } catch let error as DeckImportError {
            throw error
        } catch {
            throw DeckImportError.malformedFile
        }
    }
}
