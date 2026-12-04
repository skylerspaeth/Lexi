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
            let archive = try Archive(data: zipData, accessMode: .read, pathEncoding: nil)
            guard let entry = archive[manifestEntryPath] else {
                throw DeckImportError.malformedFile
            }

            let manifestData = try extract(entry, from: archive, limit: DeckImportLimits.maxManifestBytes)
            return try DeckExportCoding.decoder.decode(type, from: manifestData)
        } catch let error as DeckImportError {
            throw error
        } catch {
            throw DeckImportError.malformedFile
        }
    }

    /// Reads asset entries by their exact archive path: `nil` if there is no
    /// such entry, it can't be read, or it is over
    /// `DeckImportLimits.maxAssetBytes`. The archive is indexed once, since
    /// searching it for each clip made a large deck's import take minutes.
    nonisolated static func assetReader(for zipData: Data) -> (String) -> Data? {
        guard let (archive, entries) = index(zipData) else { return { _ in nil } }
        return { path in
            entries[path].flatMap { try? extract($0, from: archive, limit: DeckImportLimits.maxAssetBytes) }
        }
    }

    /// The size each entry says it unpacks to, by path.
    static func entrySizes(in zipData: Data) -> [String: UInt64] {
        index(zipData)?.entries.mapValues(\.uncompressedSize) ?? [:]
    }

    private nonisolated static func index(_ zipData: Data) -> (archive: Archive, entries: [String: Entry])? {
        // `pathEncoding:` (rather than omitting the argument) picks the
        // current throwing initializer over the deprecated failable
        // `preferredEncoding:`-labeled one, which `try?` would otherwise
        // resolve to just as happily.
        guard let archive = try? Archive(data: zipData, accessMode: .read, pathEncoding: nil) else { return nil }
        return (archive, Dictionary(archive.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first }))
    }

    /// One entry's bytes, refusing anything over `limit`. The size an entry
    /// declares is only its own claim (a zip bomb declares little and inflates
    /// to gigabytes), so unpacking also stops as soon as it is exceeded.
    private nonisolated static func extract(_ entry: Entry, from archive: Archive, limit: UInt64) throws -> Data {
        guard entry.uncompressedSize <= limit else { throw DeckImportError.tooLarge }

        var data = Data()
        _ = try archive.extract(entry) { chunk in
            guard UInt64(data.count + chunk.count) <= entry.uncompressedSize else { throw DeckImportError.malformedFile }
            data.append(chunk)
        }
        return data
    }
}
