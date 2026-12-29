import Combine
import Foundation

enum TinyASRModelManagerError: LocalizedError, Equatable {
    case unknownPack(String)
    case httpStatus(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .unknownPack(let packID):
            "Unknown TinyASR language pack '\(packID)'."
        case .httpStatus(let code, let fileName):
            "Failed to download \(fileName) (HTTP \(code))."
        case .invalidResponse:
            "Received an unexpected response while downloading TinyASR models."
        }
    }
}

private final class TinyASRDownloadCoordinator: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private struct ActiveEntry {
        let fileName: String
        let fallbackExpectedBytes: Int64
        let onProgress: @Sendable (Double) -> Void
        let continuation: CheckedContinuation<URL, any Error>
    }

    private let lock = NSLock()
    private var entries: [Int: ActiveEntry] = [:]
    private var tasks: [Int: URLSessionDownloadTask] = [:]
    private var session: URLSession!

    init(configuration: URLSessionConfiguration) {
        super.init()
        self.session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    deinit {
        session.invalidateAndCancel()
    }

    func download(
        from url: URL,
        fileName: String,
        expectedBytes: Int64,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try Task.checkCancellation()

        let task = session.downloadTask(with: url)
        let taskID = task.taskIdentifier

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                lock.withLock {
                    entries[taskID] = ActiveEntry(
                        fileName: fileName,
                        fallbackExpectedBytes: max(expectedBytes, 1),
                        onProgress: onProgress,
                        continuation: continuation
                    )
                    tasks[taskID] = task
                }
                task.resume()
            }
        } onCancel: {
            let taskToCancel = lock.withLock { tasks[taskID] }
            taskToCancel?.cancel()
        }
    }

    func cancelAll() {
        let runningTasks = lock.withLock { Array(tasks.values) }
        for task in runningTasks {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let entry = lock.withLock { entries[downloadTask.taskIdentifier] }
        guard let entry else { return }

        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : entry.fallbackExpectedBytes
        let fraction = min(max(Double(totalBytesWritten) / Double(max(total, 1)), 0), 1)
        entry.onProgress(fraction)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskID = downloadTask.taskIdentifier
        let entry = lock.withLock { () -> ActiveEntry? in
            tasks.removeValue(forKey: taskID)
            return entries.removeValue(forKey: taskID)
        }
        guard let entry else { return }

        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            entry.continuation.resume(
                throwing: TinyASRModelManagerError.httpStatus(httpResponse.statusCode, entry.fileName)
            )
            return
        }

        let stagingURL = FileManager.default.temporaryDirectory.appendingPathComponent(
            "quill-tinyasr-\(UUID().uuidString).part"
        )
        do {
            try FileManager.default.moveItem(at: location, to: stagingURL)
            entry.onProgress(1.0)
            entry.continuation.resume(returning: stagingURL)
        } catch {
            try? FileManager.default.removeItem(at: stagingURL)
            entry.continuation.resume(throwing: error)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: (any Error)?
    ) {
        let taskID = task.taskIdentifier
        let entry = lock.withLock { () -> ActiveEntry? in
            tasks.removeValue(forKey: taskID)
            return entries.removeValue(forKey: taskID)
        }
        guard let entry else { return }

        if let urlError = error as? URLError, urlError.code == .cancelled {
            entry.continuation.resume(throwing: CancellationError())
        } else if let error {
            entry.continuation.resume(throwing: error)
        } else {
            entry.continuation.resume(throwing: TinyASRModelManagerError.invalidResponse)
        }
    }
}

@MainActor
final class TinyASRModelManager: ObservableObject {
    static let shared = TinyASRModelManager()

    let rootDirectory: URL

    @Published private(set) var installedPackIDs: Set<String> = []
    @Published private(set) var coreAssetsInstalled = false
    @Published private(set) var activeDownloads: [String: Double] = [:]
    @Published private(set) var statusMessage: String?
    @Published private(set) var lastError: String?

    private let fileManager: FileManager
    private let downloadCoordinator: TinyASRDownloadCoordinator
    private var downloadTasks: [String: Task<Void, Never>] = [:]

    init(
        rootDirectory: URL? = nil,
        sessionConfiguration: URLSessionConfiguration = .default,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            self.rootDirectory = appSupport
                .appendingPathComponent("Quill", isDirectory: true)
                .appendingPathComponent("TinyASR", isDirectory: true)
        }

        let config = sessionConfiguration.copy() as? URLSessionConfiguration ?? .default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 60 * 15
        self.downloadCoordinator = TinyASRDownloadCoordinator(configuration: config)

        refreshInstalledState()
    }

    var isReady: Bool {
        fileManager.fileExists(atPath: vadURL.path) && !installedPackIDs.isEmpty
    }

    var hasLIDModel: Bool {
        fileManager.fileExists(atPath: lidURL.path)
    }

    var isDownloading: Bool {
        !activeDownloads.isEmpty
    }

    var overallProgress: Double {
        guard !activeDownloads.isEmpty else { return 0 }
        let total = activeDownloads.values.reduce(0, +)
        return min(max(total / Double(activeDownloads.count), 0), 1)
    }

    var vadURL: URL {
        rootDirectory.appendingPathComponent(TinyASRCatalog.vadAsset.fileName)
    }

    var lidURL: URL {
        rootDirectory.appendingPathComponent(TinyASRCatalog.lidAsset.fileName)
    }

    var paraURL: URL {
        rootDirectory.appendingPathComponent(TinyASRCatalog.paraAsset.fileName)
    }

    func localURL(forPackID packID: String) -> URL {
        let fileName = TinyASRCatalog.pack(id: packID)?.fileName ?? "\(packID).tzf"
        return rootDirectory.appendingPathComponent(fileName)
    }

    func isPackInstalled(_ packID: String) -> Bool {
        installedPackIDs.contains(packID)
    }

    func installedSizeBytes(for packID: String) -> Int64? {
        let url = localURL(forPackID: packID)
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber else {
            return nil
        }
        return fileSize.int64Value
    }

    func refreshInstalledState() {
        var installed = Set<String>()
        for pack in TinyASRCatalog.packs {
            if fileManager.fileExists(atPath: localURL(forPackID: pack.id).path) {
                installed.insert(pack.id)
            }
        }
        installedPackIDs = installed
        coreAssetsInstalled = TinyASRCatalog.supportAssets.allSatisfy { asset in
            fileManager.fileExists(atPath: rootDirectory.appendingPathComponent(asset.fileName).path)
        }
    }

    func downloadDefaultSetup() async {
        await downloadPack(TinyASRCatalog.defaultPackID)
    }

    func ensureCoreAssetsInstalled() async {
        let targetPackID = installedPackIDs.contains(TinyASRCatalog.defaultPackID)
            ? TinyASRCatalog.defaultPackID
            : (installedPackIDs.sorted().first ?? TinyASRCatalog.defaultPackID)
        await downloadPack(targetPackID)
    }

    func downloadPack(_ packID: String) async {
        guard let pack = TinyASRCatalog.pack(id: packID) else {
            lastError = TinyASRModelManagerError.unknownPack(packID).localizedDescription
            return
        }

        if let existingTask = downloadTasks[packID] {
            await existingTask.value
            return
        }

        lastError = nil
        activeDownloads[packID] = 0.0

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.activeDownloads.removeValue(forKey: packID)
                self.downloadTasks.removeValue(forKey: packID)
                self.refreshInstalledState()
                if self.activeDownloads.isEmpty {
                    self.statusMessage = nil
                }
            }

            do {
                try self.ensureRootDirectory()

                let missingSupport = TinyASRCatalog.supportAssets.filter { asset in
                    !self.fileManager.fileExists(
                        atPath: self.rootDirectory.appendingPathComponent(asset.fileName).path
                    )
                }

                let packDestination = self.localURL(forPackID: pack.id)
                let needsPack = !self.fileManager.fileExists(atPath: packDestination.path)

                let totalWeightMB = missingSupport.reduce(0.0) { $0 + $1.sizeMB } + (needsPack ? pack.sizeMB : 0.0)
                var completedWeightMB = 0.0

                for asset in missingSupport {
                    try Task.checkCancellation()
                    let destination = self.rootDirectory.appendingPathComponent(asset.fileName)
                    self.statusMessage = "Downloading \(asset.displayName)…"

                    let baseWeight = completedWeightMB
                    do {
                        try await self.downloadAndExtract(
                            from: asset.downloadURL,
                            to: destination,
                            fileName: asset.compressedFileName,
                            expectedMB: asset.sizeMB,
                            onProgress: { [weak self] itemProgress in
                                let combined = (baseWeight + itemProgress * asset.sizeMB) / max(totalWeightMB, 0.1)
                                let clamped = min(max(combined, 0), 1)
                                DispatchQueue.main.async { [weak self] in
                                    MainActor.assumeIsolated {
                                        guard let self, self.activeDownloads[packID] != nil else { return }
                                        self.activeDownloads[packID] = clamped
                                    }
                                }
                            }
                        )
                    } catch {
                        if !asset.isRequired && !(error is CancellationError) {
                            QuillLogger.network.warning(
                                "Optional TinyASR asset \(asset.fileName) failed to download: \(error.localizedDescription)"
                            )
                        } else {
                            throw error
                        }
                    }

                    completedWeightMB += asset.sizeMB
                    self.refreshInstalledState()
                }

                if needsPack {
                    try Task.checkCancellation()
                    self.statusMessage = "Downloading \(pack.displayName)…"
                    let baseWeight = completedWeightMB
                    try await self.downloadAndExtract(
                        from: pack.downloadURL,
                        to: packDestination,
                        fileName: pack.compressedFileName,
                        expectedMB: pack.sizeMB,
                        onProgress: { [weak self] itemProgress in
                            let combined = (baseWeight + itemProgress * pack.sizeMB) / max(totalWeightMB, 0.1)
                            let clamped = min(max(combined, 0), 1)
                            DispatchQueue.main.async { [weak self] in
                                MainActor.assumeIsolated {
                                    guard let self, self.activeDownloads[packID] != nil else { return }
                                    self.activeDownloads[packID] = clamped
                                }
                            }
                        }
                    )
                }

                self.activeDownloads[packID] = 1.0
                self.refreshInstalledState()
            } catch is CancellationError {
                QuillLogger.network.info("Cancelled TinyASR download for pack \(packID)")
            } catch {
                QuillLogger.network.error("TinyASR download failed for \(packID): \(error.localizedDescription)")
                self.lastError = error.localizedDescription
            }
        }

        downloadTasks[packID] = task
        await task.value
    }

    func deletePack(_ packID: String) throws {
        downloadTasks[packID]?.cancel()
        downloadTasks.removeValue(forKey: packID)
        activeDownloads.removeValue(forKey: packID)

        let url = localURL(forPackID: packID)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        refreshInstalledState()
    }

    func cancelDownloads() {
        for task in downloadTasks.values {
            task.cancel()
        }
        downloadTasks.removeAll()
        downloadCoordinator.cancelAll()
        activeDownloads.removeAll()
        statusMessage = nil
    }

    private func ensureRootDirectory() throws {
        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
    }

    private func downloadAndExtract(
        from url: URL,
        to destinationURL: URL,
        fileName: String,
        expectedMB: Double,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let expectedBytes = Int64(expectedMB * 1_000_000)
        let downloadedTempURL = try await downloadCoordinator.download(
            from: url,
            fileName: fileName,
            expectedBytes: expectedBytes,
            onProgress: { downloadFraction in
                onProgress(downloadFraction * 0.90)
            }
        )

        defer {
            try? FileManager.default.removeItem(at: downloadedTempURL)
        }

        try Task.checkCancellation()
        statusMessage = "Unpacking \(destinationURL.lastPathComponent)…"

        try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            if try GzipDecompressor.isGzipCompressedFile(at: downloadedTempURL) {
                try GzipDecompressor.decompressFile(at: downloadedTempURL, to: destinationURL)
            } else {
                let fm = FileManager.default
                let parent = destinationURL.deletingLastPathComponent()
                try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                let stagingURL = parent.appendingPathComponent(
                    ".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp"
                )
                try fm.copyItem(at: downloadedTempURL, to: stagingURL)
                do {
                    if fm.fileExists(atPath: destinationURL.path) {
                        _ = try fm.replaceItemAt(destinationURL, withItemAt: stagingURL)
                    } else {
                        try fm.moveItem(at: stagingURL, to: destinationURL)
                    }
                } catch {
                    try? fm.removeItem(at: stagingURL)
                    throw error
                }
            }
        }.value

        onProgress(1.0)
    }
}
