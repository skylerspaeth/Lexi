//
//  VoicePackStore.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/13/26.
//

import Foundation
import Observation

/// Keeps the voice packs on the device in step with the decks that need them.
/// A pack is installed only while some deck's voice language points at it, and
/// removed as soon as none does, so an unused voice never takes up space.
///
/// Downloads run on a background session (`VoicePackDownloader`), so leaving
/// the screen or the app doesn't stop them. This store is the only thing that
/// observes them, which is why it is a shared instance created at launch.
///
/// Installed packs live in Application Support, excluded from backups: they are
/// large, identical for everyone, and can be downloaded again, so they are
/// never synced.
@MainActor
@Observable
final class VoicePackStore {
    static let shared = VoicePackStore(downloader: VoicePackDownloader())

    enum State: Equatable {
        case notInstalled
        case downloading(Double)
        case installing
        case installed
        case failed(String)
    }

    private var states: [String: State] = [:]
    /// Packs deleted within the last moment, so the screen showing them can
    /// confirm they are gone and no longer take up space.
    private(set) var recentlyDeletedIDs: Set<String> = []
    /// Packs being downloaded or unpacked right now.
    @ObservationIgnored private var inFlight: Set<String> = []
    /// When each download began or last received data.
    @ObservationIgnored private var lastDataAt: [String: Date] = [:]
    @ObservationIgnored private var stallWatch: Task<Void, Never>?
    /// Downloads that have gone quiet, as they do when the server can't be
    /// reached. The system keeps trying them by itself.
    private(set) var stalledIDs: Set<String> = []
    /// Stuck downloads the user has dismissed the notice of.
    private(set) var dismissedIDs: Set<String> = []
    /// What the decks asked for the last time `reconcile` ran, so a job that
    /// finishes can settle against it.
    @ObservationIgnored private var lastRequired: [VoicePack] = []
    @ObservationIgnored private var lastRequiredIDs: Set<String> = []
    /// Until the decks have been looked at once, nothing may be deleted: the
    /// list of what they need is still empty, not known.
    @ObservationIgnored private var hasReconciled = false
    @ObservationIgnored private let packsDirectory: URL
    @ObservationIgnored private let downloader: VoicePackDownloader?

    /// Without a `downloader` nothing can be fetched, which is what tests
    /// want: they only look at what is already on disk.
    init(packsDirectory: URL = VoicePackStore.defaultPacksDirectory, downloader: VoicePackDownloader? = nil) {
        self.packsDirectory = packsDirectory
        self.downloader = downloader

        guard let downloader else { return }
        downloader.onProgress = { [weak self] id, fraction in
            guard let self else { return }
            Task { @MainActor in self.downloadProgressed(id, fraction) }
        }
        downloader.onFinish = { [weak self] id, result in
            guard let self else { return }
            Task { @MainActor in self.downloadFinished(id, result) }
        }
        Task { await resumeInterruptedWork(from: downloader) }
    }

    func state(of pack: VoicePack) -> State {
        if let state = states[pack.modelID] { return state }
        return isInstalled(pack) ? .installed : .notInstalled
    }

    /// Stops showing a stuck download until data arrives for it again. It
    /// stays with the system, which fetches it once it can, even with the app
    /// closed.
    func dismiss(_ pack: VoicePack) {
        dismissedIDs.insert(pack.modelID)
    }

    /// The folder holding an installed pack, or nil if it isn't installed.
    func directory(of pack: VoicePack) -> URL? {
        isInstalled(pack) ? directoryURL(for: pack) : nil
    }

    /// Every model that is on the device or on its way there, as the first
    /// catalog voice that uses it (voices of one model share it).
    var presentPacks: [VoicePack] {
        var seen = Set<String>()
        return VoicePack.catalog.filter { state(of: $0) != .notInstalled && seen.insert($0.modelID).inserted }
    }

    /// Passes on the system's completion handler for the background downloads
    /// it woke the app for.
    func setBackgroundCompletion(_ completion: @escaping @MainActor @Sendable () -> Void) {
        downloader?.setBackgroundCompletion(completion)
    }

    // MARK: - Decks

    /// The packs the given decks need: one per distinct model (two voices of
    /// one Kokoro model need it once), taken from decks that haven't been
    /// deleted.
    static func requiredPacks(for decks: [Deck]) -> [VoicePack] {
        var seen = Set<String>()
        return decks
            .filter { $0.deletedAt == nil }
            .compactMap(\.voicePack)
            .filter { seen.insert($0.modelID).inserted }
    }

    /// The decks that need a pack's model, in the order given.
    static func decks(using pack: VoicePack, in decks: [Deck]) -> [Deck] {
        decks.filter { $0.deletedAt == nil && $0.voicePack?.modelID == pack.modelID }
    }

    // MARK: - Reconciling

    /// Makes the device match `required`: downloads what is missing, stops
    /// downloads nobody needs any more, and deletes every installed pack that
    /// isn't in the list. Returns at once; the downloads run in the background.
    /// Failed downloads are tried again.
    func reconcile(requiredPacks required: [VoicePack]) {
        hasReconciled = true
        // Nothing is heard from a download while the app is suspended, so one
        // that wasn't stalled gets a fresh chance before it counts as that.
        for id in lastDataAt.keys where !stalledIDs.contains(id) { lastDataAt[id] = Date() }
        reconcile(requiredPacks: required, retryingFailures: true)
    }

    /// Starts (or retries) the download for a pack a deck needs, without
    /// waiting for the next reconcile.
    func retry(_ pack: VoicePack) {
        start(pack)
    }

    private func settle() {
        guard hasReconciled else { return }
        reconcile(requiredPacks: lastRequired, retryingFailures: false)
    }

    private func reconcile(requiredPacks required: [VoicePack], retryingFailures: Bool) {
        lastRequired = required
        lastRequiredIDs = Set(required.map(\.modelID))

        // Only a download can be interrupted; an unpack runs to the end and is
        // cleaned up when it finishes.
        for id in inFlight where !lastRequiredIDs.contains(id) {
            if case .downloading = states[id] {
                downloader?.cancel(packID: id)
                states[id] = .notInstalled
                inFlight.remove(id)
            }
        }
        removeUnneededPacks()

        for pack in required {
            switch state(of: pack) {
            case .notInstalled: start(pack)
            case .failed where retryingFailures: start(pack)
            case .failed, .downloading, .installing, .installed: break
            }
        }
    }

    // MARK: - Downloading

    private func start(_ pack: VoicePack) {
        guard !inFlight.contains(pack.modelID), state(of: pack) != .installed else { return }
        guard let downloader else {
            states[pack.modelID] = .failed(URLError(.notConnectedToInternet).localizedDescription)
            return
        }
        inFlight.insert(pack.modelID)
        states[pack.modelID] = .downloading(0)
        expectData(pack.modelID)
        dismissedIDs.remove(pack.modelID)
        downloader.start(pack)
    }

    private func downloadProgressed(_ id: String, _ fraction: Double) {
        guard inFlight.contains(id) else { return }
        if case .installing = states[id] { return }
        if case .notInstalled = states[id] { return }
        states[id] = .downloading(fraction)
        dismissedIDs.remove(id)
        expectData(id)
    }

    private func downloadFinished(_ id: String, _ result: Result<URL, Error>) {
        guard let pack = VoicePack.catalog.first(where: { $0.modelID == id }) else { return }

        switch result {
        case .success(let archive):
            unpack(archive, pack: pack)
        case .failure(let interrupted as VoicePackDownloader.Interrupted):
            inFlight.insert(id)
            if case .downloading = states[id] {} else { states[id] = .downloading(0) }
            expectData(id)
            downloader?.restart(pack, resumeData: interrupted.resumeData)
            // Stops it again if no deck needs the pack any more.
            settle()
        case .failure(let error):
            states[id] = .failed(error.localizedDescription)
            inFlight.remove(id)
            settle()
        }
    }

    /// Notes that a download began or received data, and watches for it going
    /// quiet. Nothing reports that, so it is looked for while any job runs.
    private func expectData(_ id: String) {
        lastDataAt[id] = Date()
        guard stallWatch == nil else { return }
        stallWatch = Task {
            repeat {
                try? await Task.sleep(for: .seconds(1))
                let quiet = inFlight.filter { Date().timeIntervalSince(lastDataAt[$0] ?? .now) > 15 }
                if quiet != stalledIDs { stalledIDs = quiet }
            } while !inFlight.isEmpty
            stallWatch = nil
        }
    }

    private func unpack(_ archive: URL, pack: VoicePack) {
        inFlight.insert(pack.modelID)
        states[pack.modelID] = .installing

        let id = pack.modelID
        let directory = packsDirectory
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Self.unpack(archive, packID: id, into: directory) }
            }.value
            try? FileManager.default.removeItem(at: archive)

            switch result {
            case .success: states[id] = .installed
            case .failure(let error): states[id] = .failed(error.localizedDescription)
            }
            inFlight.remove(id)
            // The decks may have changed while this ran: a pack that finished
            // after nobody wanted it is removed now.
            settle()
        }
    }

    /// Picks up where the app left off: downloads the system kept running
    /// while the app was closed, and archives that arrived but were never
    /// unpacked because the app was suspended first.
    private func resumeInterruptedWork(from downloader: VoicePackDownloader) async {
        for id in await downloader.runningPackIDs() where !inFlight.contains(id) {
            inFlight.insert(id)
            states[id] = states[id] ?? .downloading(0)
            expectData(id)
        }

        let staged = (try? FileManager.default.contentsOfDirectory(
            at: downloader.stagingDirectory, includingPropertiesForKeys: nil
        )) ?? []
        for archive in staged where archive.lastPathComponent.hasSuffix(".zip") {
            let id = String(archive.lastPathComponent.dropLast(".zip".count))
            guard let pack = VoicePack.catalog.first(where: { $0.modelID == id }), !inFlight.contains(id) else { continue }
            unpack(archive, pack: pack)
        }
    }

    /// Deletes every pack folder no deck needs, including leftovers from packs
    /// that are no longer in the catalog.
    private func removeUnneededPacks() {
        let fileManager = FileManager.default

        if let names = try? fileManager.contentsOfDirectory(atPath: packsDirectory.path) {
            for name in names where !lastRequiredIDs.contains(name) {
                // Scratch folders belong to an unpack that may still be running.
                if name.hasPrefix(".installing-"), !inFlight.isEmpty { continue }

                let url = packsDirectory.appendingPathComponent(name, isDirectory: true)
                try? fileManager.removeItem(at: url)
                states[name] = .notInstalled
                Task { await SherpaEngine.shared.unloadModel(at: url) }

                if !name.hasPrefix(".") { announceDeletion(of: name) }
            }
        }

        // A failed download isn't worth showing once nobody needs the pack.
        for (id, state) in states where !lastRequiredIDs.contains(id) && !inFlight.contains(id) {
            if case .failed = state { states[id] = .notInstalled }
        }
    }

    private func announceDeletion(of id: String) {
        recentlyDeletedIDs.insert(id)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            recentlyDeletedIDs.remove(id)
        }
    }

    // MARK: - Storage

    nonisolated static var defaultPacksDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("VoicePacks", isDirectory: true)
    }

    private func directoryURL(for pack: VoicePack) -> URL {
        packsDirectory.appendingPathComponent(pack.modelID, isDirectory: true)
    }

    private func isInstalled(_ pack: VoicePack) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: directoryURL(for: pack).path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }

    /// How much room a folder takes on disk.
    nonisolated static func diskBytes(at directory: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        guard let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: Array(keys)) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in files {
            total += Int64((try? file.resourceValues(forKeys: keys).totalFileAllocatedSize) ?? 0)
        }
        return total
    }

    /// Extracts into a scratch folder first and moves the result into place,
    /// so a failed or interrupted install never leaves a half-written pack
    /// that would look installed.
    nonisolated private static func unpack(_ archive: URL, packID: String, into packsDirectory: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: packsDirectory, withIntermediateDirectories: true)

        var directoryURL = packsDirectory
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        try? directoryURL.setResourceValues(excluded)

        let scratch = packsDirectory.appendingPathComponent(".installing-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: scratch) }

        try DeckArchive.unzip(archive, to: scratch)

        let extracted = scratch.appendingPathComponent(packID, isDirectory: true)
        guard fileManager.fileExists(atPath: extracted.path) else { throw CocoaError(.fileReadCorruptFile) }

        let final = packsDirectory.appendingPathComponent(packID, isDirectory: true)
        try? fileManager.removeItem(at: final)
        try fileManager.moveItem(at: extracted, to: final)
    }
}
