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

    /// The bytes of a file picked for import, without loading them into memory:
    /// a large deck would get the app killed. They are mapped from a private
    /// copy, since the original can change or vanish while the import sheet is
    /// up. The mapping outlives the copy's name, so it is removed right away.
    static func contents(of url: URL) throws -> Data {
        let copy = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.copyItem(at: url, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        return try Data(contentsOf: copy, options: .alwaysMapped)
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

    /// Reads asset entries by their exact archive path: `nil` if there is no
    /// such entry, it can't be read, or it declares a size over
    /// `maxAssetEntrySize`. The archive is indexed once, since searching it
    /// for each clip made a large deck's import take minutes.
    static func assetReader(for zipData: Data) -> (String) -> Data? {
        guard let (archive, entries) = index(zipData) else { return { _ in nil } }
        return { path in
            guard let entry = entries[path], entry.uncompressedSize <= maxAssetEntrySize else { return nil }
            var data = Data()
            guard (try? archive.extract(entry) { chunk in data.append(chunk) }) != nil else { return nil }
            return data
        }
    }

    private static func index(_ zipData: Data) -> (archive: Archive, entries: [String: Entry])? {
        // `pathEncoding:` (rather than omitting the argument) picks the
        // current throwing initializer over the deprecated failable
        // `preferredEncoding:`-labeled one, which `try?` would otherwise
        // resolve to just as happily.
        guard let archive = try? Archive(data: zipData, accessMode: .read, pathEncoding: nil) else { return nil }
        return (archive, Dictionary(archive.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first }))
    }
}
