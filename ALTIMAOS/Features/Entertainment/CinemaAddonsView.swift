import SwiftUI

struct CinemaAddonsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject var store: CinemaAddonStore
    @AppStorage("cinema.lowBandwidth") private var lowBandwidth = true
    @State private var editor: Editor?
    @State private var selectedCatalog: CatalogSelection?
    @State private var pendingPlayback: LocalMediaItem?
    @State private var failedRemoval = false

    struct Editor: Identifiable {
        let id: UUID
        var url: String
    }

    private struct CatalogSelection: Identifiable {
        let addon: CinemaAddon
        let catalog: AddonCatalog
        var id: String { addon.id.uuidString + catalog.type + catalog.id }
    }

    var body: some View {
        List {
            Section {
                Toggle(env.translated("وضع النت الضعيف", "Low-bandwidth mode"), isOn: $lowBandwidth)
                Text(env.translated(
                    "يقدّم ٣٦٠p و٤٨٠p ويطلب من البث المتكيف نحو ١٫٥ ميغابت/ث. البث بجودة ثابتة يحتاج سرعة المصدر.",
                    "Prioritizes 360p and 480p and requests about 1.5 Mbps for adaptive streams. Fixed-quality streams retain their source bitrate."
                ))
                .font(.footnote).foregroundStyle(.secondary)
            }

            Section(env.translated("الإضافات", "Add-ons")) {
                Button {
                    editor = Editor(id: UUID(), url: "")
                } label: {
                    Label(env.translated("أضف رابط Manifest", "Add manifest URL"), systemImage: "plus")
                }

                ForEach(store.addons) { addon in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(addon.manifest.name).font(.headline)
                                Text(addon.manifestURL.host ?? "")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Menu {
                                Button(env.translated("تعديل الرابط", "Edit URL"), systemImage: "pencil") {
                                    editor = Editor(id: addon.id, url: addon.manifestURL.absoluteString)
                                }
                                Button(role: .destructive) {
                                    failedRemoval = !store.remove(addon.id)
                                } label: {
                                    Label(env.translated("حذف", "Delete"), systemImage: "trash")
                                }
                            } label: {
                                Label(env.translated("خيارات الإضافة", "Add-on options"), systemImage: "ellipsis.circle")
                                    .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                            }
                        }
                        ForEach(addon.manifest.catalogs ?? [], id: \.self) { catalog in
                            Button {
                                selectedCatalog = CatalogSelection(addon: addon, catalog: catalog)
                            } label: {
                                Label(catalog.name ?? catalog.id,
                                      systemImage: ["tv", "channel", "iptv"].contains(catalog.type) ? "dot.radiowaves.left.and.right" : "film")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .sheet(item: $editor) { editor in
            AddonEditorSheet(id: editor.id, input: editor.url, store: store)
        }
        .sheet(item: $selectedCatalog, onDismiss: {
            if let pendingPlayback { env.playAddonItem(pendingPlayback) }
            pendingPlayback = nil
        }) { selection in
            AddonCatalogSheet(addon: selection.addon, catalog: selection.catalog, store: store) {
                pendingPlayback = $0
            }
        }
        .alert(env.translated("تعذر حذف الإضافة", "Could not delete add-on"), isPresented: $failedRemoval) {
            Button(env.translated("حسناً", "OK"), role: .cancel) {}
        }
    }
}

private struct AddonEditorSheet: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State var input: String
    @ObservedObject var store: CinemaAddonStore
    @State private var error: String?
    @State private var saving = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                SecureField("https://…/manifest.json", text: $input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Text(env.translated("يُحفظ الرابط المهيّأ على هذا الجهاز داخل Keychain.", "Configured links are stored in Keychain on this device."))
                    .font(.caption).foregroundStyle(.secondary)
                if saving { ProgressView() }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(env.translated("رابط الإضافة", "Add-on URL"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(env.translated("إلغاء", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(env.translated("تحقق واحفظ", "Verify & save")) { saveTask = Task { await save() } }
                        .disabled(saving)
                }
            }
            .onDisappear { saveTask?.cancel() }
        }
    }

    @MainActor private func save() async {
        guard let url = AddonAPI.manifestURL(input) else {
            error = env.translated("أدخل رابط HTTPS صالحاً ينتهي بـ manifest.json.", "Enter a valid HTTPS manifest.json URL.")
            return
        }
        error = nil
        saving = true
        defer { saving = false }
        do {
            let manifest = try await AddonAPI.manifest(at: url)
            guard !Task.isCancelled else { return }
            guard store.update(CinemaAddon(id: id, manifestURL: url, manifest: manifest)) else {
                error = env.translated("تعذّر حفظ الرابط في Keychain.", "Couldn’t save the URL in Keychain.")
                return
            }
            dismiss()
        } catch {
            if !Task.isCancelled {
                self.error = env.translated("ما قدرنا نقرأ ملف التعريف. تحقق من الرابط وإعداداته.",
                                            "Couldn’t read the manifest. Check the configured link.")
            }
        }
    }
}

private struct AddonCatalogSheet: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let addon: CinemaAddon
    let catalog: AddonCatalog
    @ObservedObject var store: CinemaAddonStore
    let onPlay: (LocalMediaItem) -> Void

    @State private var titles: [AddonCatalogTitle] = []
    @State private var loading = true
    @State private var failed = false
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if loading { ProgressView() }
                if failed { Text(env.translated("تعذّر تحميل الكتالوج.", "Couldn’t load the catalog.")) }
                if !loading && !failed && titles.isEmpty {
                    Text(env.translated("الإضافة ما رجّعت عناوين.", "The add-on returned no entries."))
                }
                ForEach(titles.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { title in
                    NavigationLink(title.name) {
                        if (title.type ?? catalog.type) == "series",
                           addon.manifest.supports("meta", type: "series", id: title.id) {
                            AddonEpisodesView(addon: addon, series: title, store: store) { item in
                                onPlay(item)
                                dismiss()
                            }
                        } else {
                            AddonSourcesView(
                                title: title.name, mediaType: title.type ?? catalog.type,
                                videoID: title.id, store: store, preferredAddon: addon.id
                            ) { item in
                                onPlay(item)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(catalog.name ?? catalog.id)
            .searchable(text: $search)
            .toolbar { Button(env.translated("تم", "Done")) { dismiss() } }
            .task {
                defer { loading = false }
                do { titles = try await AddonAPI.catalog(addon, catalog) }
                catch { if !Task.isCancelled { failed = true } }
            }
        }
    }
}

private struct AddonEpisodesView: View {
    @EnvironmentObject private var env: AppEnvironment
    let addon: CinemaAddon
    let series: AddonCatalogTitle
    @ObservedObject var store: CinemaAddonStore
    let onPlay: (LocalMediaItem) -> Void
    @State private var episodes: [AddonEpisode] = []
    @State private var loading = true

    var body: some View {
        List {
            if loading {
                ProgressView()
            } else if episodes.isEmpty {
                Text(env.translated("ما قدرنا نجيب حلقات من الإضافة.", "No episodes could be loaded from this add-on."))
            }
            ForEach(episodes) { episode in
                let name = episode.title ?? episode.name ?? episode.id
                NavigationLink {
                    AddonSourcesView(title: name, mediaType: "series", videoID: episode.id,
                                     store: store, preferredAddon: addon.id, onPlay: onPlay)
                } label: {
                    VStack(alignment: .leading) {
                        Text(name)
                        if let season = episode.season, let number = episode.episode {
                            Text(env.translated("الموسم \(season) · الحلقة \(number)", "Season \(season) · Episode \(number)"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle(series.name)
        .task {
            defer { loading = false }
            episodes = (try? await AddonAPI.episodes(addon, type: "series", id: series.id)) ?? []
        }
    }
}

struct AddonSourcesView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject var store: CinemaAddonStore
    @AppStorage("cinema.lowBandwidth") private var lowBandwidth = true
    let title: String
    let mediaType: String
    let videoID: String
    let preferredAddon: UUID?
    let onPlay: (LocalMediaItem) -> Void

    struct ResultRow: Identifiable {
        let id = UUID()
        let addon: String
        let stream: AddonStream
    }

    private enum Batch {
        case streams(String, [AddonStream])
        case subtitles([AddonSubtitle])
        case failed
    }

    @State private var rows: [ResultRow] = []
    @State private var subtitles: [AddonSubtitle] = []
    @State private var subtitle: AddonSubtitle?
    @State private var loading = true
    @State private var failures = 0
    @State private var retry = 0

    init(title: String, mediaType: String, videoID: String, store: CinemaAddonStore,
         preferredAddon: UUID? = nil, onPlay: @escaping (LocalMediaItem) -> Void) {
        self.title = title
        self.mediaType = mediaType
        self.videoID = videoID
        self.store = store
        self.preferredAddon = preferredAddon
        self.onPlay = onPlay
    }

    private var orderedRows: [ResultRow] {
        guard lowBandwidth else { return rows }
        return rows.sorted { priority($0.stream) < priority($1.stream) }
    }

    var body: some View {
        List {
            if loading { ProgressView(env.translated("جاري جلب المصادر", "Finding sources")) }
            if !loading && rows.isEmpty {
                Text(env.translated("ما لقينا مصادر من الإضافات لهذا العنوان.", "The configured add-ons returned no sources for this title."))
            }
            if !loading && failures > 0 {
                Button(env.translated("بعض الإضافات ما ردّت. أعد المحاولة.", "Some add-ons failed. Try again.")) { retry += 1 }
            }
            if !subtitles.isEmpty {
                Picker(env.translated("الترجمة", "Subtitles"), selection: $subtitle) {
                    Text(env.translated("بدون ترجمة إضافية", "No add-on subtitles")).tag(nil as AddonSubtitle?)
                    ForEach(subtitles, id: \.self) { item in Text(item.lang ?? "—").tag(Optional(item)) }
                }
            }

            ForEach(orderedRows) { row in
                sourceRow(row)
            }
        }
        .navigationTitle(title)
        .task(id: retry) { await fetchSources() }
    }

    private func priority(_ stream: AddonStream) -> Int {
        guard let resolution = stream.resolution else { return 1 }
        return resolution <= 480 ? 0 : resolution < 1080 ? 2 : 3
    }

    private func sourceRow(_ row: ResultRow) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(row.stream.label.isEmpty ? row.addon : row.stream.label).font(.headline)
            if !row.stream.label.isEmpty { Text(row.addon).font(.caption).foregroundStyle(.secondary) }
            if row.stream.hasCustomHeaders {
                Text(env.translated("هذا المصدر يحتاج ترويسات تشغيل خاصة.", "This source requires custom playback headers."))
                    .font(.caption)
            } else if let raw = row.stream.url, let url = AddonAPI.webURL(raw, secure: false) {
                let isPlain = url.scheme?.lowercased() == "http"
                if let secureURL = isPlain ? AddonAPI.upgradedURL(url) : url {
                    Button(isPlain ? env.translated("جرّب النسخة HTTPS", "Try HTTPS version")
                           : env.translated("تشغيل على الآيباد", "Play on iPad")) {
                        let embeddedSubtitle = row.stream.subtitles?.first(where: {
                            ["ar", "ara"].contains($0.lang?.lowercased() ?? "") && $0.secureURL != nil
                        })?.secureURL
                        if let item = LocalMediaItem.addonStream(
                            url: secureURL, title: title, subtitle: subtitle?.secureURL ?? embeddedSubtitle,
                            lowBandwidth: lowBandwidth
                        ) {
                            onPlay(item)
                        }
                    }
                    if isPlain {
                        Text(env.translated("إذا المضيف ما يوفّر HTTPS، النسخة الآمنة ما رح تشتغل.",
                                            "Playback needs the source host to offer HTTPS."))
                            .font(.caption).foregroundStyle(.secondary)
                        Link(env.translated("افتح رابط HTTP خارج ALTIMA", "Open HTTP link outside ALTIMA"), destination: url)
                    }
                }
            } else if let raw = row.stream.externalUrl, let url = AddonAPI.webURL(raw, secure: true) {
                Link(env.translated("فتح في المصدر", "Open at source"), destination: url)
            } else if row.stream.infoHash != nil {
                Text(env.translated("تورنت فقط · يحتاج وسيط بث", "Torrent only · Requires a streaming bridge"))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(env.translated("صيغة المصدر غير مدعومة", "Unsupported source type")).font(.caption)
            }
        }
        .padding(.vertical, 5)
    }

    @MainActor private func fetchSources() async {
        rows = []
        subtitles = []
        subtitle = nil
        failures = 0
        loading = true
        defer { loading = false }
        let type = mediaType
        let id = videoID
        let preferred = preferredAddon
        let addons = store.addons
        await withTaskGroup(of: Batch.self) { group in
            for addon in addons {
                if addon.id == preferred || addon.manifest.supports("stream", type: type, id: id) {
                    group.addTask {
                        do { return .streams(addon.manifest.name, try await AddonAPI.streams(addon, type: type, id: id)) }
                        catch { return .failed }
                    }
                }
                if addon.manifest.supports("subtitles", type: type, id: id) {
                    group.addTask {
                        do { return .subtitles(try await AddonAPI.subtitles(addon, type: type, id: id)) }
                        catch { return .failed }
                    }
                }
            }
            for await batch in group {
                guard !Task.isCancelled else { return }
                switch batch {
                case let .streams(name, values):
                    rows += values.map { ResultRow(addon: name, stream: $0) }
                case let .subtitles(values):
                    let known = Set(subtitles)
                    subtitles += Set(values.filter { $0.secureURL != nil }).subtracting(known).sorted { ($0.lang ?? "") < ($1.lang ?? "") }
                    if subtitle == nil {
                        subtitle = subtitles.first { ["ar", "ara"].contains($0.lang?.lowercased() ?? "") }
                    }
                case .failed:
                    failures += 1
                }
            }
        }
    }
}
