import Foundation
import Network

/// Lightweight local HTTP upload server (Windows PC -> iPad CinemaLibrary) streaming chunks straight to FileHandle.
@MainActor
public final class WiFiDropServer: ObservableObject {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var port: UInt16 = 8080
    @Published public private(set) var sessionPIN: String = "000000"
    @Published public private(set) var statusMessage: String = "Stopped"
    @Published public private(set) var lastUploadedFile: String?
    @Published public private(set) var bytesUploadedCurrent: Int64 = 0

    public var onFileUploaded: ((URL) -> Void)?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.altimaos.wifi-drop")
    private let logger: DiagnosticLogger
    private let allowedExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mp3", "m4a", "aac", "wav", "flac", "srt", "vtt"
    ]

    public init(logger: DiagnosticLogger) {
        self.logger = logger
    }

    public func toggle() {
        if isRunning { stop() } else { start() }
    }

    public func start() {
        guard !isRunning else { return }
        sessionPIN = String(format: "%06d", Int.random(in: 100_000...999_999))
        do {
            let preferredPort = NWEndpoint.Port(rawValue: 8080) ?? .any
            let newListener = try NWListener(using: .tcp, on: preferredPort)
            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.port = newListener.port?.rawValue ?? 8080
                        self.statusMessage = "Ready on port \(self.port)"
                        self.logger.info("WiFiDrop", "Started HTTP server on port \(self.port)")
                    case let .failed(error):
                        self.isRunning = false
                        self.statusMessage = "Failed: \(error.localizedDescription)"
                        self.logger.error("WiFiDrop", "Server failed: \(error.localizedDescription)")
                    case .cancelled:
                        self.isRunning = false
                        self.statusMessage = "Stopped"
                    default:
                        break
                    }
                }
            }
            let pin = sessionPIN
            let allowed = allowedExtensions
            let dropQueue = queue
            newListener.newConnectionHandler = { [weak self] connection in
                guard let self else { return }
                dropQueue.async {
                    self.handleConnection(connection, expectedPIN: pin, allowedExtensions: allowed, queue: dropQueue)
                }
            }
            newListener.start(queue: queue)
            listener = newListener
        } catch {
            statusMessage = "Error: \(error.localizedDescription)"
            logger.error("WiFiDrop", "Could not start listener: \(error.localizedDescription)")
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        statusMessage = "Stopped"
        bytesUploadedCurrent = 0
        logger.info("WiFiDrop", "Stopped HTTP server.")
    }

    private nonisolated func handleConnection(
        _ connection: NWConnection,
        expectedPIN: String,
        allowedExtensions: Set<String>,
        queue: DispatchQueue
    ) {
        connection.start(queue: queue)
        var headerBuffer = Data()

        func readHeaders() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
                guard let self else {
                    connection.cancel()
                    return
                }
                if let error {
                    Task { @MainActor [weak self] in
                        self?.logger.warn("WiFiDrop", "Header read error: \(error.localizedDescription)")
                    }
                    connection.cancel()
                    return
                }
                if let data {
                    headerBuffer.append(data)
                }
                if let range = headerBuffer.range(of: Data("\r\n\r\n".utf8)) {
                    let headerData = headerBuffer[..<range.lowerBound]
                    let leftover = Data(headerBuffer[range.upperBound...])
                    let headerString = String(decoding: headerData, as: UTF8.self)
                    self.routeRequest(
                        headerString: headerString,
                        initialBody: leftover,
                        connection: connection,
                        expectedPIN: expectedPIN,
                        allowedExtensions: allowedExtensions
                    )
                } else if headerBuffer.count > 32_768 || isComplete {
                    self.sendResponse(connection, status: "400 Bad Request", contentType: "text/plain", body: "Invalid HTTP headers")
                } else {
                    readHeaders()
                }
            }
        }
        readHeaders()
    }

    private nonisolated func routeRequest(
        headerString: String,
        initialBody: Data,
        connection: NWConnection,
        expectedPIN: String,
        allowedExtensions: Set<String>
    ) {
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendResponse(connection, status: "400 Bad Request", contentType: "text/plain", body: "Empty request")
            return
        }
        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else {
            sendResponse(connection, status: "400 Bad Request", contentType: "text/plain", body: "Malformed request line")
            return
        }
        let method = parts[0].uppercased()
        let rawTarget = parts[1]

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        if method == "GET" && (rawTarget == "/" || rawTarget.hasPrefix("/?")) {
            sendResponse(connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Self.uploadHTML())
            return
        }

        if method == "POST" && rawTarget.hasPrefix("/upload") {
            let components = URLComponents(string: "http://local\(rawTarget)")
            let pin = components?.queryItems?.first(where: { $0.name == "pin" })?.value ?? headers["x-altima-pin"] ?? ""
            guard pin == expectedPIN else {
                sendResponse(connection, status: "403 Forbidden", contentType: "text/plain; charset=utf-8", body: "Invalid 6-digit PIN.")
                return
            }
            let rawName = components?.queryItems?.first(where: { $0.name == "name" })?.value ?? ""
            let sanitized = Self.sanitizeFilename(rawName)
            let ext = (sanitized as NSString).pathExtension.lowercased()
            guard !sanitized.isEmpty, allowedExtensions.contains(ext) else {
                sendResponse(connection, status: "400 Bad Request", contentType: "text/plain; charset=utf-8", body: "Unsupported file type. Allowed: MP4, MOV, M4V, MP3, M4A, AAC, WAV, FLAC, SRT, VTT.")
                return
            }
            let contentLength = Int64(headers["content-length"] ?? "") ?? -1
            guard contentLength > 0 else {
                sendResponse(connection, status: "411 Length Required", contentType: "text/plain; charset=utf-8", body: "Missing Content-Length header.")
                return
            }
            streamUploadToDisk(
                filename: sanitized,
                expectedLength: contentLength,
                initialBody: initialBody,
                connection: connection
            )
            return
        }

        sendResponse(connection, status: "404 Not Found", contentType: "text/plain", body: "Not found")
    }

    private nonisolated func streamUploadToDisk(
        filename: String,
        expectedLength: Int64,
        initialBody: Data,
        connection: NWConnection
    ) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let libraryDir = docs.appendingPathComponent("CinemaLibrary", isDirectory: true)
        try? FileManager.default.createDirectory(at: libraryDir, withIntermediateDirectories: true)

        var destination = libraryDir.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = (filename as NSString).deletingPathExtension
            let ext = (filename as NSString).pathExtension
            destination = libraryDir.appendingPathComponent("\(base)_\(Int(Date().timeIntervalSince1970)).\(ext)")
        }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        guard let handle = try? FileHandle(forWritingTo: destination) else {
            sendResponse(connection, status: "500 Internal Server Error", contentType: "text/plain", body: "Cannot open file for writing.")
            return
        }

        var written: Int64 = 0
        if !initialBody.isEmpty {
            let take = Int(min(Int64(initialBody.count), expectedLength))
            handle.write(initialBody.prefix(take))
            written += Int64(take)
        }

        func finishUpload() {
            try? handle.close()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.lastUploadedFile = destination.lastPathComponent
                self.bytesUploadedCurrent = 0
                self.statusMessage = "Uploaded \(destination.lastPathComponent)"
                self.logger.info("WiFiDrop", "Saved \(destination.lastPathComponent) (\(written) bytes)")
                self.onFileUploaded?(destination)
            }
            sendResponse(connection, status: "200 OK", contentType: "text/plain; charset=utf-8", body: "OK: Saved \(destination.lastPathComponent)")
        }

        if written >= expectedLength {
            finishUpload()
            return
        }

        func readNextChunk() {
            let remaining = expectedLength - written
            let maxRead = Int(min(remaining, 131_072)) // 128 KB chunks — safe for 3 GB RAM
            connection.receive(minimumIncompleteLength: 1, maximumLength: maxRead) { [weak self] data, _, isComplete, error in
                guard let self else {
                    try? handle.close()
                    connection.cancel()
                    return
                }
                if let error {
                    try? handle.close()
                    try? FileManager.default.removeItem(at: destination)
                    Task { @MainActor [weak self] in
                        self?.bytesUploadedCurrent = 0
                        self?.logger.error("WiFiDrop", "Upload aborted: \(error.localizedDescription)")
                    }
                    connection.cancel()
                    return
                }
                if let data, !data.isEmpty {
                    let take = Int(min(Int64(data.count), expectedLength - written))
                    handle.write(data.prefix(take))
                    written += Int64(take)
                    if written % (2 * 1024 * 1024) < 131_072 {
                        let progress = written
                        Task { @MainActor [weak self] in
                            self?.bytesUploadedCurrent = progress
                        }
                    }
                }
                if written >= expectedLength {
                    finishUpload()
                } else if isComplete {
                    try? handle.close()
                    try? FileManager.default.removeItem(at: destination)
                    self.sendResponse(connection, status: "400 Bad Request", contentType: "text/plain", body: "Incomplete upload.")
                } else {
                    readNextChunk()
                }
            }
        }
        readNextChunk()
    }

    private nonisolated func sendResponse(_ connection: NWConnection, status: String, contentType: String, body: String) {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(bodyData)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private nonisolated static func sanitizeFilename(_ raw: String) -> String {
        let last = URL(fileURLWithPath: raw.replacingOccurrences(of: "\\", with: "/")).lastPathComponent
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|")
        return last
            .replacingOccurrences(of: "..", with: "")
            .components(separatedBy: forbidden)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func uploadHTML() -> String {
        """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1" />
        <title>ALTIMA OS — Wi-Fi Drop</title>
        <style>
          body{margin:0;background:#0b0d10;color:#f5f7fa;font-family:-apple-system,Segoe UI,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;padding:20px}
          .card{background:#15181e;border:1px solid #262b35;border-radius:20px;max-width:520px;width:100%;padding:28px;box-sizing:border-box}
          h1{margin:0 0 6px;font-size:22px;letter-spacing:1px}
          .sub{color:#8e96a4;font-size:13px;margin-bottom:20px}
          input[type=text],input[type=file]{width:100%;padding:12px;border-radius:12px;border:1px solid #262b35;background:#0b0d10;color:#fff;box-sizing:border-box;margin-bottom:14px;font-size:15px}
          button{width:100%;padding:14px;border:0;border-radius:12px;background:#e03a3e;color:#fff;font-weight:700;font-size:15px;cursor:pointer}
          .prog{margin-top:16px;font-size:13px;color:#cbd5e1;white-space:pre-line}
          .bar{height:8px;background:#262b35;border-radius:99px;overflow:hidden;margin-top:8px}
          .fill{height:100%;width:0%;background:#e03a3e;transition:width .1s}
        </style>
        </head>
        <body>
          <div class="card">
            <h1>ALTIMA OS · Wi-Fi Drop</h1>
            <div class="sub">Drag MP4 / MOV / M4V / MP3 / SRT / VTT directly to your iPad (إرسال مباشر للآيباد).</div>
            <label style="font-size:12px;color:#8e96a4">6-Digit PIN (shown on iPad)</label>
            <input id="pin" type="text" maxlength="6" placeholder="123456" />
            <input id="files" type="file" multiple accept=".mp4,.mov,.m4v,.mp3,.m4a,.aac,.wav,.flac,.srt,.vtt" />
            <button onclick="upload()">Upload to Cinema Library</button>
            <div class="bar"><div id="fill" class="fill"></div></div>
            <div id="status" class="prog">Ready.</div>
          </div>
          <script>
          async function upload(){
            const pin=document.getElementById('pin').value.trim();
            const files=document.getElementById('files').files;
            const status=document.getElementById('status');
            const fill=document.getElementById('fill');
            if(!pin||pin.length!==6){status.textContent='Enter the 6-digit PIN from your iPad.';return;}
            if(!files.length){status.textContent='Select one or more files first.';return;}
            for(const f of files){
              status.textContent='Uploading '+f.name+'...';
              await new Promise((res)=>{
                const xhr=new XMLHttpRequest();
                xhr.open('POST','/upload?name='+encodeURIComponent(f.name)+'&pin='+encodeURIComponent(pin));
                xhr.upload.onprogress=(e)=>{if(e.lengthComputable){fill.style.width=Math.round((e.loaded/e.total)*100)+'%';}};
                xhr.onload=()=>{status.textContent=xhr.responseText;res();};
                xhr.onerror=()=>{status.textContent='Network error while uploading '+f.name;res();};
                xhr.send(f);
              });
            }
          }
          </script>
        </body>
        </html>
        """
    }
}
