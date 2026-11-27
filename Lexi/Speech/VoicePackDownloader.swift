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

    /// Not a failure: the download should simply be restarted, from
    /// `resumeData` if there is any.
    struct Interrupted: Error {
        var resumeData: Data?
    }

    /// Where finished archives wait to be unpacked.
    let stagingDirectory: URL

    /// Called as bytes arrive: the pack's ID and the fraction done.
    var onProgress: (@Sendable (String, Double) -> Void)?
    /// Called once per download: the staged archive, or why there isn't one.
    var onFinish: (@Sendable (String, Result<URL, Error>) -> Void)?

    private let lock = NSLock()
    private var backgroundCompletion: (@MainActor @Sendable () -> Void)?
    private var createdSession: URLSession?
    /// Downloads picking up from resume data. Only touched on the session's
    /// delegate queue, which is serial.
    private var resumedTaskIDs: Set<Int> = []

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

    /// Downloads a pack, unless that is already under way, which includes a
    /// download the system kept running while the app was closed. A task's
    /// description carries the pack ID, which is how it is recognised then.
    func start(_ pack: VoicePack) {
        session.getAllTasks { [self] tasks in
            guard !tasks.contains(where: {
                $0.taskDescription == pack.modelID && ($0.state == .running || $0.state == .suspended)
            }) else { return }
            run(session.downloadTask(with: pack.archiveURL), packID: pack.modelID)
        }
    }

    /// Carries on an interrupted download from its `resumeData`, or starts it
    /// over without any, in place of whatever was started for the pack since.
    func restart(_ pack: VoicePack, resumeData: Data?) {
        session.getAllTasks { [self] tasks in
            discard(tasks, packID: pack.modelID)
            if let resumeData {
                let task = session.downloadTask(withResumeData: resumeData)
                resumedTaskIDs.insert(task.taskIdentifier)
                run(task, packID: pack.modelID)
            } else {
                run(session.downloadTask(with: pack.archiveURL), packID: pack.modelID)
            }
        }
    }

    func cancel(packID: String) {
        session.getAllTasks { [self] tasks in discard(tasks, packID: packID) }
    }

    private func run(_ task: URLSessionDownloadTask, packID: String) {
        task.taskDescription = packID
        task.resume()
    }

    /// Cancels the pack's tasks, taking their name away first so that nothing
    /// more is reported about them.
    private func discard(_ tasks: [URLSessionTask], packID: String) {
        for task in tasks where task.taskDescription == packID {
            task.taskDescription = nil
            task.cancel()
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

        // A resumed download answers 206, with the part that was still missing.
        if let http = downloadTask.response as? HTTPURLResponse, ![200, 206].contains(http.statusCode) {
            report(URLError(.badServerResponse), from: downloadTask, packID: id)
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

        // Swiping the app away cancels its downloads; the system says so, with
        // what is needed to resume, when the app next runs.
        let info = (error as NSError).userInfo
        if info[NSURLErrorBackgroundTaskCancelledReasonKey] as? Int == NSURLErrorCancelledReasonUserForceQuitApplication {
            onFinish?(id, .failure(Interrupted(resumeData: info[NSURLSessionDownloadTaskResumeData] as? Data)))
        } else {
            report(error, from: task, packID: id)
        }
    }

    /// A download that fails after resuming (the server's link may have expired
    /// since) is started over rather than given up on.
    private func report(_ error: Error, from task: URLSessionTask, packID: String) {
        let wasResumed = resumedTaskIDs.remove(task.taskIdentifier) != nil
        onFinish?(packID, .failure(wasResumed ? Interrupted() : error))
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
