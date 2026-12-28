import Foundation

public struct CinemaDownloadTask: Identifiable, Equatable {
    public enum Status: Equatable {
        case fetchingSubtitle
        case downloading(progress: Double, writtenMB: Double, totalMB: Double)
        case completed(filename: String, hasSRT: Bool)
        case failed(String)
        case cancelled

        public var isActive: Bool {
            switch self {
            case .fetchingSubtitle, .downloading: return true
            case .completed, .failed, .cancelled: return false
            }
        }
    }

    public let id: UUID
    public let title: String
    public let sourceURL: URL
    public var status: Status
    public var hasEmbeddedArabicSubs: Bool
}

@MainActor
public final class CinemaDownloadManager: NSObject, ObservableObject {
    @Published public private(set) var tasks: [CinemaDownloadTask] = []

    private let library: CinemaLibraryStore
    private let logger: DiagnosticLogger
    private var session: URLSession!
    private var activeURLTasks: [Int: UUID] = [:]
    private var urlTaskByID: [UUID: URLSessionDownloadTask] = [:]
    private var pendingMeta: [UUID: PendingDownload] = [:]
    private var lastProgressEmit: [UUID: Date] = [:]

    private struct PendingDownload {
        let stem: String
        let sourceURL: URL
        let srtData: Data?
        let isHardsubArabic: Bool
    }

    public init(library: CinemaLibraryStore, logger: DiagnosticLogger) {
        self.library = library
        self.logger = logger
        super.init()
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60 * 60
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    public func activeTask(for url: URL) -> CinemaDownloadTask? {
        tasks.first { $0.sourceURL == url && $0.status.isActive }
    }

    func startDownload(
        title: String,
        videoID: String?,
        mediaType: String?,
        streamURL: URL,
        requestHeaders: [String: String],
        isHardsubArabic: Bool,
        preferredSubtitleURL: URL?,
        fallbackSubtitleOptions: [CinemaSubtitleOption],
        addons: [CinemaAddon]
    ) {
        if let existing = activeTask(for: streamURL) {
            logger.info("Download", "Already downloading \(existing.title)")
            return
        }

        let ext = streamURL.pathExtension.lowercased()
        let lowerURL = streamURL.absoluteString.lowercased()
        if ext == "m3u8" || ext == "mpd" || lowerURL.contains(".m3u8?") || lowerURL.contains(".mpd?") {
            let task = CinemaDownloadTask(
                id: UUID(),
                title: title,
                sourceURL: streamURL,
                status: .failed("هذا المصدر بث HLS لا يدعم التنزيل المباشر — اختر مصدر MP4 أو MKV للتنزيل."),
                hasEmbeddedArabicSubs: isHardsubArabic
            )
            tasks.insert(task, at: 0)
            return
        }

        let taskID = UUID()
        tasks.insert(
            CinemaDownloadTask(
                id: taskID,
                title: title,
                sourceURL: streamURL,
                status: .fetchingSubtitle,
                hasEmbeddedArabicSubs: isHardsubArabic
            ),
            at: 0
        )

        Task { @MainActor [weak self] in
            guard let self else { return }

            var srtData: Data? = nil
            if !isHardsubArabic {
                var candidates: [URL] = []
                if let preferredSubtitleURL {
                    candidates.append(preferredSubtitleURL)
                }
                let arabicURLs = fallbackSubtitleOptions.filter(\.isArabic).map(\.url)
                let englishURLs = fallbackSubtitleOptions.filter { !$0.isArabic }.map(\.url)
                for url in arabicURLs + englishURLs where !candidates.contains(url) {
                    candidates.append(url)
                }
                if candidates.isEmpty, let videoID, !videoID.isEmpty {
                    let fetched = await AddonAPI.fetchSubtitleOptions(
                        from: addons,
                        type: mediaType ?? "series",
                        id: videoID
                    )
                    let fetchedArabic = fetched.filter(\.isArabic).map(\.url)
                    let fetchedEnglish = fetched.filter { !$0.isArabic }.map(\.url)
                    candidates = fetchedArabic + fetchedEnglish
                }

                guard let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: candidates) else {
                    self.updateStatus(
                        id: taskID,
                        status: .failed("التنزيل إجباري مع الترجمة: ما لقينا ملف ترجمة عربي أو إنجليزي صالح لهذا المصدر. اختر ترجمة أولاً أو مصدراً عربياً مدمجاً.")
                    )
                    return
                }
                srtData = SRTSubtitleParser.encodeSRT(cues: loaded.cues)
            } else if let preferredSubtitleURL,
                      let loaded = await AddonAPI.loadFirstWorkingSubtitle(from: [preferredSubtitleURL]) {
                srtData = SRTSubtitleParser.encodeSRT(cues: loaded.cues)
            }

            guard let current = self.tasks.first(where: { $0.id == taskID }), current.status.isActive else {
                return
            }

            let stem = Self.makeFilenameStem(title: title, videoID: videoID)
            var request = URLRequest(url: streamURL)
            for (key, value) in requestHeaders {
                request.setValue(value, forHTTPHeaderField: key)
            }

            let downloadTask = self.session.downloadTask(with: request)
            self.pendingMeta[taskID] = PendingDownload(
                stem: stem,
                sourceURL: streamURL,
                srtData: srtData,
                isHardsubArabic: isHardsubArabic
            )
            self.activeURLTasks[downloadTask.taskIdentifier] = taskID
            self.urlTaskByID[taskID] = downloadTask
            self.updateStatus(id: taskID, status: .downloading(progress: 0, writtenMB: 0, totalMB: 0))
            self.logger.info("Download", "Started download for \(stem) (srt=\(srtData != nil), hardsub=\(isHardsubArabic))")
            downloadTask.resume()
        }
    }

    public func cancel(id: UUID) {
        if let task = urlTaskByID.removeValue(forKey: id) {
            activeURLTasks.removeValue(forKey: task.taskIdentifier)
            task.cancel()
        }
        pendingMeta.removeValue(forKey: id)
        lastProgressEmit.removeValue(forKey: id)
        updateStatus(id: id, status: .cancelled)
    }

    public func dismissFinished(id: UUID) {
        tasks.removeAll { $0.id == id && !$0.status.isActive }
    }

    private func updateStatus(id: UUID, status: CinemaDownloadTask.Status) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].status = status
    }

    private static func makeFilenameStem(title: String, videoID: String?) -> String {
        var base = title
        if let videoID {
            let parts = videoID.split(separator: ":")
            if parts.count == 3,
               let s = Int(parts[1]),
               let e = Int(parts[2]) {
                let code = String(format: "S%02dE%02d", s, e)
                if !base.uppercased().contains(code) {
                    base += " \(code)"
                }
            }
        }
        let illegal = CharacterSet(charactersIn: "\\/:*?\"<>|\n\r\t")
        let cleaned = base.components(separatedBy: illegal).joined(separator: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "ALTIMA-Video" : String(cleaned.prefix(80))
    }

    private static func inferVideoExtension(from url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        let allowed: Set<String> = ["mp4", "mkv", "mov", "m4v", "avi", "webm", "ts"]
        return allowed.contains(ext) ? ext : "mp4"
    }

    private func finishDownload(urlTaskID: Int, tempLocation: URL?, response: URLResponse?, error: Error?) {
        guard let taskID = activeURLTasks.removeValue(forKey: urlTaskID) else { return }
        urlTaskByID.removeValue(forKey: taskID)
        lastProgressEmit.removeValue(forKey: taskID)
        guard let meta = pendingMeta.removeValue(forKey: taskID) else { return }

        if let error {
            let nsErr = error as NSError
            if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
                updateStatus(id: taskID, status: .cancelled)
            } else {
                updateStatus(id: taskID, status: .failed("فشل التنزيل: \(error.localizedDescription)"))
            }
            return
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            updateStatus(id: taskID, status: .failed("المصدر رفض التنزيل (HTTP \(http.statusCode))."))
            return
        }

        guard let tempLocation else {
            updateStatus(id: taskID, status: .failed("الملف المؤقت غير متاح بعد اكتمال التنزيل."))
            return
        }

        let fm = FileManager.default
        let size = (try? tempLocation.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 100_000 else {
            updateStatus(id: taskID, status: .failed("الملف المنزّل صغير جداً (\(size) بايت) — قد يكون رابط خطأ."))
            return
        }

        let root = CinemaLibraryStore.libraryDirectory
        let ext = Self.inferVideoExtension(from: response?.url ?? meta.sourceURL)
        var finalStem = meta.stem
        var videoDest = root.appendingPathComponent(finalStem).appendingPathExtension(ext)
        var counter = 2
        while fm.fileExists(atPath: videoDest.path) {
            finalStem = "\(meta.stem) (\(counter))"
            videoDest = root.appendingPathComponent(finalStem).appendingPathExtension(ext)
            counter += 1
        }

        do {
            try fm.moveItem(at: tempLocation, to: videoDest)
            var savedSRT = false
            if let srtData = meta.srtData {
                let srtDest = root.appendingPathComponent(finalStem).appendingPathExtension("srt")
                try srtData.write(to: srtDest, options: .atomic)
                savedSRT = true
            }
            library.rescan()
            updateStatus(id: taskID, status: .completed(filename: videoDest.lastPathComponent, hasSRT: savedSRT || meta.isHardsubArabic))
            logger.info("Download", "Saved \(videoDest.lastPathComponent) (srt=\(savedSRT))")
        } catch {
            updateStatus(id: taskID, status: .failed("تعذّر حفظ الملف في المكتبة المحلية."))
            logger.error("Download", "Save failed: \(error.localizedDescription)")
        }
    }
}

extension CinemaDownloadManager: URLSessionDownloadDelegate {
    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskKey = downloadTask.taskIdentifier
        let written = Double(totalBytesWritten) / (1024 * 1024)
        let total = totalBytesExpectedToWrite > 0 ? Double(totalBytesExpectedToWrite) / (1024 * 1024) : 0
        let progress = totalBytesExpectedToWrite > 0
            ? min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
            : 0
        Task { @MainActor [weak self] in
            guard let self, let id = self.activeURLTasks[taskKey] else { return }
            let now = Date()
            if let last = self.lastProgressEmit[id], now.timeIntervalSince(last) < 0.25 && progress < 1.0 {
                return
            }
            self.lastProgressEmit[id] = now
            self.updateStatus(id: id, status: .downloading(progress: progress, writtenMB: written, totalMB: total))
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskKey = downloadTask.taskIdentifier
        let response = downloadTask.response
        let safeCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("altima-dl-\(UUID().uuidString)")
        do {
            try FileManager.default.moveItem(at: location, to: safeCopy)
            Task { @MainActor [weak self] in
                self?.finishDownload(urlTaskID: taskKey, tempLocation: safeCopy, response: response, error: nil)
            }
        } catch {
            Task { @MainActor [weak self] in
                self?.finishDownload(urlTaskID: taskKey, tempLocation: nil, response: response, error: error)
            }
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let taskKey = task.taskIdentifier
        let response = task.response
        Task { @MainActor [weak self] in
            self?.finishDownload(urlTaskID: taskKey, tempLocation: nil, response: response, error: error)
        }
    }
}
