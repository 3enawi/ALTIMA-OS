import SwiftUI

struct CinemaPlaybackContainer: View {
    let item: LocalMediaItem
    @State private var compatibilityRequested = false

    var body: some View {
        #if canImport(VLCKit)
        let supportsCompatibility = item.streamURL == nil || item.streamURL?.scheme?.lowercased() == "https"
        let format = item.url.pathExtension.lowercased()
        if supportsCompatibility && (compatibilityRequested || item.compatibilityDecoder == true ||
                                      ["mkv", "webm", "avi"].contains(format)) {
            CinemaCompatibilityPlayer(item: item)
        } else {
            CinemaPlayerView(item: item, onCompatibilityRequested: supportsCompatibility ? {
                compatibilityRequested = true
            } : nil)
        }
        #else
        CinemaPlayerView(item: item)
        #endif
    }
}
