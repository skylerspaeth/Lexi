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
    /// Unpacks a zip file (such as a voice model) into `destination`, which is
    /// created if needed. Entries that would land outside it are refused.
    nonisolated static func unzip(_ archiveURL: URL, to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        try FileManager.default.unzipItem(at: archiveURL, to: destination)
    }

    /// `nonisolated` so `makeZipData`'s `@concurrent` body can read it
    /// without hopping back to the main actor.
    private nonisolated static let manifestEntryPath = "manifest.json"

    /// A declared entry size past this is refused rather than read — this
    /// archive may be from an untrusted source (AirDrop, Files, a share
    /// extension), and a real clip is well under it (§14, the 30s/64kbps
    /// recording cap works out to well under 1MB).
    private static let maxAssetEntrySize: UInt64 = 8 * 1_024 * 1_024

    /// Runs off the main actor — building the archive is the one part of
    /// export that can take real time once audio is involved (§12).
    /// `bundle` is plain `Codable`/`Data` (`Sendable`), so this needs no
    /// isolation of its own.
    @concurrent
    static func makeZipData(for bundle: DeckExportBundle) async throws -> Data {
        let manifestData = try DeckExportCoding.encoder.encode(bundle.document)
        let archive = try Archive(accessMode: .create)

        try archive.addEntry(
            with: manifestEntryPath,
            type: .file,
            uncompressedSize: Int64(manifestData.count),
            provider: { position, size in
                manifestData.subdata(in: Int(position) ..< Int(position) + size)
            }
        )

        for (path, data) in bundle.assetFiles {
            try archive.addEntry(
                with: path,
                type: .file,
                uncompressedSize: Int64(data.count),
                provider: { position, size in
                    data.subdata(in: Int(position) ..< Int(position) + size)
                }
            )
        }

        return archive.data ?? Data()
    }

    static func readManifest<Document: Decodable>(_ type: Document.Type, from zipData: Data) throws -> Document {
        do {
            let archive = try Archive(data: zipData, accessMode: .read)
            guard let entry = archive[manifestEntryPath] else {
                throw DeckImportError.malformedFile
            }

            var manifestData = Data()
            _ = try archive.extract(entry) { chunk in manifestData.append(chunk) }

            return try DeckExportCoding.decoder.decode(type, from: manifestData)
        } catch let error as DeckImportError {
            throw error
        } catch {
            throw DeckImportError.malformedFile
        }
    }

    /// Reads one asset entry by its exact archive path. Returns `nil` if the
    /// entry doesn't exist, can't be read, or declares a size over
    /// `maxAssetEntrySize` — never partially reads an oversized entry.
    static func readAssetData(named path: String, from zipData: Data) -> Data? {
        // `pathEncoding:` (rather than omitting the argument) picks the
        // current throwing initializer over the deprecated failable
        // `preferredEncoding:`-labeled one, which `try?` would otherwise
        // resolve to just as happily.
        guard let archive = try? Archive(data: zipData, accessMode: .read, pathEncoding: nil),
              let entry = archive[path],
              entry.uncompressedSize <= maxAssetEntrySize else {
            return nil
        }

        var data = Data()
        guard (try? archive.extract(entry) { chunk in data.append(chunk) }) != nil else {
            return nil
        }
        return data
    }
}
