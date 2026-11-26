//
//  VoicePackDownloader.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/27/26.
//

import Foundation

/// Downloads voice pack archives on a background `URLSession`, so a download
/// carries on when the user leaves the screen, switches apps, or the system
/// ends the app, and the app is relaunched to hear that it finished.
///
/// A finished archive is moved into `stagingDirectory` straight away (the
/// system deletes its own copy when the delegate call returns) and reported;
/// unpacking is the store's job.
nonisolated final class VoicePackDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let sessionIdentifier = "net.skyspa.Lexi.voice-pack-downloads"

    /// Where finished archives wait to be unpacked.
    let stagingDirectory: URL

    /// Called as bytes arrive: the pack's ID and the fraction done.
    var onProgress: (@Sendable (String, Double) -> Void)?
    /// Called once per download: the staged archive, or why there isn't one.
    var onFinish: (@Sendable (String, Result<URL, Error>) -> Void)?

    private let lock = NSLock()
    private var backgroundCompletion: (@MainActor @Sendable () -> Void)?
    private var createdSession: URLSession?

    /// Made on first use, since it needs the downloader as its delegate, and
    /// only ever once: the lock covers callers on different threads, which a
    /// `lazy var` would not.
    private var session: URLSession {
        lock.withLock {
            if let createdSession { return createdSession }
            let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
            configuration.sessionSendsLaunchEvents = true
            configuration.waitsForConnectivity = true
            let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            createdSession = session
            return session
        }
    }

    init(stagingDirectory: URL = VoicePackDownloader.defaultStagingDirectory) {
        self.stagingDirectory = stagingDirectory
        super.init()
    }

    static var defaultStagingDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("VoicePackDownloads", isDirectory: true)
    }

    /// Starts downloading a pack. The task's description carries the pack ID,
    /// which is how a download is recognised after the app was relaunched.
    func start(_ pack: VoicePack) {
        let task = session.downloadTask(with: pack.archiveURL)
        task.taskDescription = pack.modelID
        task.resume()
    }

    func cancel(packID: String) {
        session.getAllTasks { tasks in
            tasks.filter { $0.taskDescription == packID }.forEach { $0.cancel() }
        }
    }

    /// The packs whose downloads the system is still running, which includes
    /// ones started before the app was last closed.
    func runningPackIDs() async -> Set<String> {
        let tasks = await session.allTasks
        return Set(tasks.compactMap { task in
            task.state == .running || task.state == .suspended ? task.taskDescription : nil
        })
    }

    /// Keeps the system's completion handler until the session has delivered
    /// every event it woke the app for.
    func setBackgroundCompletion(_ completion: @escaping @MainActor @Sendable () -> Void) {
        lock.withLock { backgroundCompletion = completion }
        _ = session
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let id = downloadTask.taskDescription, totalBytesExpectedToWrite > 0 else { return }
        onProgress?(id, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }

        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            onFinish?(id, .failure(URLError(.badServerResponse)))
            return
        }

        do {
            let fileManager = FileManager.default
            try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)

            var directory = stagingDirectory
            var excluded = URLResourceValues()
            excluded.isExcludedFromBackup = true
            try? directory.setResourceValues(excluded)

            let staged = stagingDirectory.appendingPathComponent("\(id).zip")
            try? fileManager.removeItem(at: staged)
            try fileManager.moveItem(at: location, to: staged)
            onFinish?(id, .success(staged))
        } catch {
            onFinish?(id, .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        // Success was already reported by `didFinishDownloadingTo`.
        guard let error, let id = task.taskDescription else { return }
        onFinish?(id, .failure(error))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let completion = lock.withLock { () -> (@MainActor @Sendable () -> Void)? in
            defer { backgroundCompletion = nil }
            return backgroundCompletion
        }
        guard let completion else { return }
        DispatchQueue.main.async(execute: completion)
    }
}
