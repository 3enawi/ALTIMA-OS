import SwiftUI
import AVFoundation

enum CinemaPlaybackFailure {
    case network, denied, unsupported, transport, unknown

    init(error: Error?, status: Int?) {
        if status == 401 || status == 403 { self = .denied; return }
        var next = error as NSError?
        for _ in 0..<5 {
            guard let current = next else { break }
            if current.domain == NSURLErrorDomain {
                switch URLError.Code(rawValue: current.code) {
                case .appTransportSecurityRequiresSecureConnection: self = .transport; return
                case .userAuthenticationRequired: self = .denied; return
                case .timedOut, .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
                     .cannotFindHost, .dnsLookupFailed:
                    self = .network
                    return
                default: break
                }
            }
            if current.domain == AVFoundationErrorDomain,
               [AVError.Code.fileFormatNotRecognized.rawValue, AVError.Code.decoderNotFound.rawValue].contains(current.code) {
                self = .unsupported
                return
            }
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        self = .unknown
    }

    var canRetry: Bool {
        switch self {
        case .network, .unknown: return true
        default: return false
        }
    }

    @MainActor func message(_ env: AppEnvironment) -> String {
        switch self {
        case .network: return env.translated("الاتصال انقطع أو المصدر ما ردّ بالوقت.", "The connection dropped or the source timed out.")
        case .denied: return env.translated("المصدر رفض الوصول. تحقق من صلاحية الرابط أو إعداد الإضافة.", "The source denied access. Check the link or add-on settings.")
        case .unsupported: return env.translated("المشغّل ما قدر يقرأ صيغة الفيديو أو ترميزه.", "The player could not decode this format.")
        case .transport: return env.translated("iPadOS رفض اتصال HTTP لهذا المصدر.", "iPadOS rejected HTTP for this source.")
        case .unknown: return env.translated("تعذّر التشغيل. جرّب مصدراً آخر أو مشغّل التوافق.", "Playback failed. Try another source or the compatibility engine.")
        }
    }
}

struct CinemaPlaybackContainer: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var item: LocalMediaItem
    @State private var compatibilityRequested = false
    @State private var retried = false
    @State private var playerID = UUID()
    @State private var enteringRelay = false
    @State private var relayURL = ""
    @State private var relayError = false
    @State private var relayResume = 0.0

    init(item: LocalMediaItem) {
        _item = State(initialValue: item)
    }

    var body: some View {
        playback
            .id(playerID)
            .sheet(isPresented: $enteringRelay) { relayForm }
    }

    @ViewBuilder private var playback: some View {
        #if canImport(VLCKit)
        let format = item.url.pathExtension.lowercased()
        let needsVLC = ["mkv", "ts", "m2ts", "avi", "flv", "webm", "wmv", "mpg", "mpeg", "ogv"].contains(format)
        if compatibilityRequested || item.compatibilityDecoder == true || needsVLC {
            CinemaCompatibilityPlayer(item: item, onFailure: recover,
                                      onLighterSource: lighterAction, onRelay: openRelay)
        } else {
            CinemaPlayerView(item: item, onCompatibilityRequested: { position in
                item.resumePositionSeconds = item.sourceReference?.live == true ? 0 : position
                compatibilityRequested = true
            }, onFailure: recover, onLighterSource: lighterAction, onRelay: openRelay)
        }
        #else
        CinemaPlayerView(item: item, onFailure: recover, onLighterSource: lighterAction, onRelay: openRelay)
        #endif
    }

    private var lighterAction: ((Double) -> Void)? {
        guard item.lighterStreamURL != nil else { return nil }
        return { position in
            guard let url = item.lighterStreamURL else { return }
            switchURL(url, position: position)
        }
    }

    private func recover(_ failure: CinemaPlaybackFailure, position: Double) -> Bool {
        guard env.parkedConfirmed, !env.cinemaMotionDetected else { return false }
        #if canImport(VLCKit)
        if !compatibilityRequested && item.compatibilityDecoder != true {
            switch failure {
            case .unsupported, .transport, .unknown, .network:
                compatibilityRequested = true
                item.compatibilityDecoder = true
                item.resumePositionSeconds = item.sourceReference?.live == true ? 0 : position
                playerID = UUID()
                return true
            case .denied:
                break
            }
        }
        #endif
        guard item.sourceReference?.live == true, failure.canRetry, !retried else { return false }
        retried = true
        item.resumePositionSeconds = 0
        playerID = UUID()
        return true
    }

    private func openRelay(_ position: Double) {
        relayResume = position
        relayError = false
        enteringRelay = true
    }

    private var relayForm: some View {
        NavigationStack {
            Form {
                Text(env.translated("ألصق رابط HTTPS للفيديو الذي جهّزه وسيطك. رابط الإضافة الأصلي يبقى كما هو.",
                                    "Paste the HTTPS playback URL from your relay. The add-on’s original URL stays unchanged."))
                SecureField("https://…", text: $relayURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                if relayError {
                    Text(env.translated("أدخل رابط فيديو HTTPS صالحاً.", "Enter a valid HTTPS media URL."))
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(env.translated("تشغيل عبر الوسيط", "Play via your relay"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(env.translated("إلغاء", "Cancel")) { enteringRelay = false; relayURL = "" }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(env.translated("تشغيل", "Play")) {
                        guard let url = AddonAPI.webURL(relayURL.trimmingCharacters(in: .whitespacesAndNewlines), secure: true) else {
                            relayError = true
                            return
                        }
                        enteringRelay = false
                        relayURL = ""
                        switchURL(url, position: relayResume)
                    }
                }
            }
        }
    }

    private func switchURL(_ url: URL, position: Double) {
        guard env.parkedConfirmed, !env.cinemaMotionDetected else { return }
        item.streamURL = url
        item.compatibilityDecoder = false
        item.lowBandwidth = true
        item.lighterStreamURL = nil
        item.resumePositionSeconds = item.sourceReference?.live == true ? 0 : position
        compatibilityRequested = false
        retried = false
        playerID = UUID()
    }
}
