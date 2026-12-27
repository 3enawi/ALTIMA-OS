import SwiftUI
import UniformTypeIdentifiers

public struct MusicAndAudioView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var importing = false
    @State private var search = ""
    @State private var audioPosition = 0.0
    @State private var scrubbing = false
    @State private var showingEQ = false

    public var body: some View {
        let p = env.palette

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CockpitHeading(title: env.translated("الصوت", "Audio"), detail: env.audio.currentRouteDescription,
                               icon: "waveform", palette: p)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 20) {
                        player.frame(width: 340)
                        library.frame(minWidth: 390)
                    }
                    VStack(spacing: 20) {
                        player
                        library
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1150)
            .frame(maxWidth: .infinity)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case let .success(urls) = result { urls.forEach { env.library.importFile(from: $0) } }
        }
        .sheet(isPresented: $showingEQ) { equalizer }
    }

    private var player: some View {
        let p = env.palette
        let audio = env.audio
        let hasTrack = audio.currentAudioURL != nil

        return OEMCard(palette: p, padding: 22) {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "waveform")
                    .font(.system(size: 58, weight: .light))
                    .foregroundStyle(p.accent)
                    .frame(maxWidth: .infinity, minHeight: 126)
                    .background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityHidden(true)
                Text(hasTrack ? audio.currentAudioTitle : env.translated("اختر مقطعاً", "Choose a track"))
                    .font(.title2.weight(.semibold)).lineLimit(2)
                if hasTrack {
                    Slider(value: $audioPosition, in: 0...max(audio.currentAudioDuration, 0.01)) { editing in
                        scrubbing = editing
                        if !editing { audio.seekAudio(to: audioPosition) }
                    }
                    .tint(p.accent)
                    .accessibilityLabel(env.translated("موضع التشغيل", "Playback position"))
                    .onChange(of: audio.currentAudioTime, initial: true) { _, value in
                        if !scrubbing { audioPosition = value }
                    }
                    HStack {
                        Text(formatTime(audioPosition))
                        Spacer()
                        Text(formatTime(audio.currentAudioDuration))
                    }
                    .font(.footnote.monospacedDigit()).foregroundStyle(p.secondaryText)
                    HStack {
                        Button { audio.seekAudio(to: audio.currentAudioTime - 10) } label: {
                            Label(env.translated("ترجيع ١٠ ثوانٍ", "Back 10 seconds"), systemImage: "gobackward.10").labelStyle(.iconOnly)
                        }
                        Button { audio.togglePlayPause() } label: {
                            Image(systemName: audio.isPlayingLocalAudio ? "pause.fill" : "play.fill")
                                .accessibilityLabel(audio.isPlayingLocalAudio ? env.translated("إيقاف مؤقت", "Pause") : env.translated("تشغيل", "Play"))
                        }
                        Button { audio.seekAudio(to: audio.currentAudioTime + 10) } label: {
                            Label(env.translated("تقديم ١٠ ثوانٍ", "Forward 10 seconds"), systemImage: "goforward.10").labelStyle(.iconOnly)
                        }
                    }
                    .font(.title3).buttonStyle(CockpitButtonStyle(palette: p))
                }
                HStack {
                    Image(systemName: "speaker.wave.2").accessibilityHidden(true)
                    Slider(value: Binding(get: { audio.playbackVolume }, set: { audio.setPlaybackVolume($0) }), in: 0...1)
                        .accessibilityLabel(env.translated("صوت المشغّل", "Player volume"))
                        .tint(p.accent)
                }
                Button { showingEQ = true } label: {
                    Label(env.translated("ضبط الصوت", "Equalizer"), systemImage: "slider.horizontal.3")
                }
                .buttonStyle(CockpitButtonStyle(palette: p))
                if let error = audio.playbackError { Text(error).font(.footnote).foregroundStyle(.orange) }
            }
        }
    }

    private var library: some View {
        let p = env.palette
        let tracks = env.library.items.filter { $0.kind == .audio && (search.isEmpty || $0.displayTitle.localizedCaseInsensitiveContains(search)) }
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(env.translated("المكتبة", "Library")).font(.title2.weight(.semibold))
                Spacer()
                Button { importing = true } label: {
                    Label(env.translated("استيراد", "Import"), systemImage: "plus")
                }
                .buttonStyle(CockpitButtonStyle(palette: p, primary: true))
            }
            TextField(env.translated("ابحث في المقاطع", "Find a track"), text: $search)
                .padding(14).background(p.surface, in: RoundedRectangle(cornerRadius: 12))
            if tracks.isEmpty {
                Text(search.isEmpty ? env.translated("استورد ملفات صوتية من تطبيق الملفات.", "Import audio from the Files app.")
                     : env.translated("ما في نتائج لهذا البحث.", "No tracks match your search."))
                    .foregroundStyle(p.secondaryText).padding(.vertical, 12)
            }
            LazyVStack(spacing: 2) {
                ForEach(tracks) { track in
                    let selected = env.audio.currentAudioURL == track.url
                    Button {
                        if selected { env.audio.togglePlayPause() }
                        else { env.audio.playLocalAudio(url: track.url, title: track.displayTitle) }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: selected && env.audio.isPlayingLocalAudio ? "waveform" : "music.note")
                                .foregroundStyle(p.accent).frame(width: 28)
                            Text(track.displayTitle).lineLimit(1)
                            Spacer()
                            Image(systemName: selected && env.audio.isPlayingLocalAudio ? "pause.fill" : "play.fill")
                        }
                        .padding(.horizontal, 12).frame(minHeight: 54)
                        .background(selected ? p.surfaceElevated : p.surface, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            ForEach(env.library.shortcuts.filter { $0.category == "music" }) { shortcut in
                Button {
                    env.openExternalURL(primary: shortcut.primaryURL, fallback: shortcut.fallbackURL)
                } label: {
                    Label(shortcut.name, systemImage: "arrow.up.right.square")
                }
                .buttonStyle(CockpitButtonStyle(palette: p))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var equalizer: some View {
        let p = env.palette
        return NavigationStack {
            Form {
                Picker(env.translated("الإعداد المسبق", "Preset"), selection: Binding(
                    get: { env.audio.selectedPreset }, set: { env.audio.applyPreset($0) }
                )) {
                    ForEach(AltimaEQPreset.allCases) { Text($0.rawValue).tag($0) }
                }
                ForEach(AudioEngineService.eqFrequencies.indices, id: \.self) { index in
                    let frequency = AudioEngineService.eqFrequencies[index]
                    VStack(alignment: .leading) {
                        Text(String(format: "%.0f Hz · %+.0f dB", frequency, env.audio.bandGains[index]))
                            .monospacedDigit()
                        Slider(value: Binding(get: { env.audio.bandGains[index] }, set: { env.audio.bandGains[index] = $0 }), in: -10...10)
                            .accessibilityLabel(Text(String(format: "%.0f Hz", frequency)))
                    }
                }
                Toggle(env.translated("محدد الذروة", "Peak limiter"), isOn: Binding(
                    get: { env.audio.limiterEnabled }, set: { env.audio.limiterEnabled = $0 }
                ))
            }
            .tint(p.accent)
            .navigationTitle(env.translated("ضبط الصوت", "Equalizer"))
            .toolbar { Button(env.translated("تم", "Done")) { showingEQ = false } }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
