import SwiftUI
import SafariServices
import UIKit
import UniformTypeIdentifiers

struct CinemaAddonsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject var store: CinemaAddonStore
    @AppStorage("cinema.qualityMode") private var qualityModeRaw = CinemaQualityMode.balanced.rawValue
    @State private var editor: Editor?
    @State private var failedRemoval = false
    @State private var importing = false
    @State private var pastingBulk = false
    @State private var importStatus: String?

    struct Editor: Identifiable {
        let id: UUID
        var url: String
    }

    private var activeQualityMode: CinemaQualityMode {
        CinemaQualityMode(rawValue: qualityModeRaw) ?? .balanced
    }

    var body: some View {
        let isArabic = env.language == .arabic
        List {
            Section(env.translated("جودة البث المفضلة", "Preferred stream quality")) {
                Picker(env.translated("وضع الجودة", "Quality mode"), selection: $qualityModeRaw) {
                    ForEach(CinemaQualityMode.allCases) { mode in
                        Text(mode.shortTitle(isArabic: isArabic)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text(activeQualityMode.description(isArabic: isArabic))
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Section(env.translated("الإضافات", "Add-ons")) {
                Button {
                    editor = Editor(id: UUID(), url: "")
                } label: {
                    Label(env.translated("أضف رابط Manifest", "Add manifest URL"), systemImage: "plus")
                }

                Button { importing = true } label: {
                    Label(env.translated("استيراد التجهيز الكامل (JSON أو قائمة روابط)", "Import Setup File (JSON or URL List)"), systemImage: "square.and.arrow.down")
                }
                Button { pastingBulk = true } label: {
                    Label(env.translated("لصق مجموعة روابط أو ملف JSON", "Paste URLs or Setup JSON"), systemImage: "doc.on.clipboard")
                }
                if let importStatus { Text(importStatus).font(.footnote).foregroundStyle(.secondary) }

                ForEach(store.addons) { addon in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(addon.manifest.name).font(.headline)
                                HStack(spacing: 6) {
                                    Text(addon.manifestURL.host ?? "")
                                        .font(.caption).foregroundStyle(.secondary)
                                    let isSub = addon.manifest.resources.contains(where: { $0.name == "subtitles" })
                                        || (addon.manifestURL.host?.lowercased().contains("subdl") == true)
                                    if isSub {
                                        Text(env.translated("ترجمة عربية تلقائية", "Auto Arabic Subs"))
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.green.opacity(0.2)))
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                            Spacer()
                            Menu {
                                Button(env.translated("تحديث ملف التعريف", "Refresh manifest"), systemImage: "arrow.clockwise") {
                                    Task { await refreshManifests([addon]) }
                                }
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

                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .text, .utf8PlainText, .data]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let rawData = try? Data(contentsOf: url), rawData.count <= 512_000 else {
                importStatus = env.translated("تعذّر فتح الملف من تطبيق Files.", "Could not read file from Files.")
                return
            }
            applyImportedData(rawData)
        }
        .sheet(isPresented: $pastingBulk) {
            BulkSetupPasteSheet { rawData in
                applyImportedData(rawData)
            }
        }
        .sheet(item: $editor) { editor in
            AddonEditorSheet(id: editor.id, input: editor.url, store: store)
        }
        .alert(env.translated("تعذر حذف الإضافة", "Could not delete add-on"), isPresented: $failedRemoval) {
            Button(env.translated("حسناً", "OK"), role: .cancel) {}
        }
    }

    @MainActor private func applyImportedData(_ rawData: Data) {
        guard let bundle = CinemaSetupImporter.parse(data: rawData) else {
            importStatus = env.translated(
                "ما لقينا روابط HTTPS/manifest.json صالحة أو بيانات تجهيز JSON.",
                "No valid HTTPS manifest.json URLs or setup JSON found."
            )
            return
        }
        let outcome = env.applyCinemaSetup(bundle)
        var parts: [String] = []
        if outcome.savedTMDB { parts.append("TMDB") }
        if outcome.savedOMDb { parts.append("OMDb") }
        let addonCount = bundle.addons?.count ?? 0
        if addonCount > 0 { parts.append("\(addonCount) " + env.translated("إضافات", "add-ons")) }
        let summary = parts.isEmpty ? env.translated("محدث مسبقاً", "Already up to date") : parts.joined(separator: " + ")
        if !outcome.addonsToRefresh.isEmpty {
            importStatus = env.translated("تم تجهيز \(summary) · جاري تحديث ملفات التعريف…",
                                          "Imported \(summary) · Refreshing manifests…")
            Task { await refreshManifests(outcome.addonsToRefresh) }
        } else {
            importStatus = env.translated("تم تجهيز \(summary) بنجاح.", "Successfully imported \(summary).")
        }
    }

    @MainActor private func refreshManifests(_ records: [CinemaAddon]) async {
        let confirmed = await withTaskGroup(of: (CinemaAddon, AddonManifest?).self, returning: Int.self) { group in
            for record in records {
                group.addTask { (record, try? await AddonAPI.manifest(at: record.manifestURL)) }
            }
            var count = 0
            for await (record, manifest) in group {
                if let manifest {
                    store.applyManifest(manifest, to: record)
                    count += 1
                }
            }
            return count
        }
        importStatus = env.translated("ملفات التعريف المتاحة \(confirmed) من \(records.count) · الروابط محفوظة",
                                      "Manifests reachable \(confirmed) of \(records.count) · Links saved")
    }

}

private struct BulkSetupPasteSheet: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    let onImport: (Data) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text(env.translated(
                    "ألصق محتوى ALTIMA-setup.json بالكامل أو الصق عدة روابط manifest.json (رابط بكل سطر).",
                    "Paste your ALTIMA-setup.json contents or paste multiple manifest.json URLs (one per line)."
                ))
                .font(.footnote)
                .foregroundStyle(.secondary)

                Button {
                    if let clip = UIPasteboard.general.string {
                        text = clip
                    }
                } label: {
                    Label(env.translated("لصق من الحافظة", "Paste from Clipboard"), systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)

                TextEditor(text: $text)
                    .font(.system(.caption, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1)
                    )
            }
            .padding()
            .navigationTitle(env.translated("استيراد دفعة واحدة", "Bulk Import"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(env.translated("إلغاء", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(env.translated("حفظ وتجهيز الكل", "Import All")) {
                        if let data = text.data(using: .utf8) {
                            onImport(data)
                        }
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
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

struct CinemaAddonCatalogsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @ObservedObject var store: CinemaAddonStore
    @ObservedObject private var watch: CinemaWatchStore
    let live: Bool
    let onPlay: ((LocalMediaItem) -> Void)?

    init(store: CinemaAddonStore, watch: CinemaWatchStore, live: Bool, onPlay: ((LocalMediaItem) -> Void)? = nil) {
        self.store = store
        self.watch = watch
        self.live = live
        self.onPlay = onPlay
    }

    @State private var selectedCatalog: CatalogSelection?
    @State private var pendingPlayback: LocalMediaItem?
    @State private var filter = ""
    @State private var showHidden = false
    @State private var showForeign = false
    @State private var scanningEmpty = false
    @State private var scanStatus: String?

    private struct CatalogSelection: Identifiable {
        let addon: CinemaAddon
        let catalog: AddonCatalog
        var id: String { "\(addon.id.uuidString):\(catalog.type):\(catalog.id)" }
    }

    private var catalogs: [CatalogSelection] {
        store.addons.flatMap { addon in
            (addon.manifest.catalogs ?? []).filter { $0.isLive == live }.map {
                CatalogSelection(addon: addon, catalog: $0)
            }
        }
    }

    var body: some View {
        let available = catalogs
        let term = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = available.filter { entry in
            if live && !showHidden && (entry.catalog.requiresSearchOnly || store.isCatalogHidden(addon: entry.addon, catalog: entry.catalog)) {
                return false
            }
            if live && !showForeign && entry.catalog.isNonArabicOrEnglishOrJunk {
                return false
            }
            return term.isEmpty
                || (entry.catalog.name ?? entry.catalog.id).localizedCaseInsensitiveContains(term)
                || entry.addon.manifest.name.localizedCaseInsensitiveContains(term)
        }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(live ? env.translated("اللايف", "Live TV") : env.translated("كتالوجات الأفلام والمسلسلات", "Movie and series catalogs"))
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if live && !available.isEmpty {
                    Button {
                        Task { await scanAndHideEmpty(visible) }
                    } label: {
                        if scanningEmpty {
                            ProgressView()
                        } else {
                            Label(env.translated("فحص وحذف الفاضي", "Clean empty"), systemImage: "sparkles")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(scanningEmpty)

                    Menu {
                        Toggle(env.translated("إظهار اللغات الأخرى", "Show other languages"), isOn: $showForeign)
                        Toggle(env.translated("إظهار المخفي", "Show hidden folders"), isOn: $showHidden)
                        if !store.hiddenCatalogKeys.isEmpty {
                            Divider()
                            Button(env.translated("استعادة جميع المجلدات المخفية", "Restore hidden folders")) {
                                store.restoreHiddenCatalogs()
                                scanStatus = env.translated("تمت استعادة المجلدات المخفية.", "Hidden folders restored.")
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.title3)
                    }
                    .accessibilityLabel(env.translated("فلتر المجلدات", "Folder filters"))
                }
            }
            if let scanStatus {
                Text(scanStatus).font(.caption).foregroundStyle(.secondary)
            }
            if live && !watch.favorites.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(watch.favorites) { channel in
                            Button {
                                env.tuneChannel(id: channel.id)
                            } label: {
                                Label(channel.title, systemImage: "star.fill")
                            }
                            .buttonStyle(.bordered)
                            .contextMenu {
                                Button(env.translated("إزالة من المفضلة", "Remove favorite"), role: .destructive) {
                                    watch.toggleFavorite(channel)
                                }
                            }
                        }
                    }
                }
            }
            if live, let error = env.channelError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            if available.isEmpty {
                ContentUnavailableView {
                    Label(live ? env.translated("ما في كتالوج قنوات مباشرة", "No live channel catalogs")
                          : env.translated("ما في كتالوجات أفلام أو مسلسلات", "No movie or series catalogs"),
                          systemImage: "rectangle.stack")
                } description: {
                    Text(env.translated("بعد ما تضيف المصدر وتتحدث بياناته، يظهر الكتالوج إذا الإضافة بتوفّره.",
                                        "Catalogs appear after you add a source and its manifest advertises them."))
                } actions: {
                    if live {
                        Button(env.translated("إدارة الإضافات", "Manage add-ons")) { env.preferredCinemaTab = 5 }
                    }
                }
            } else {
                TextField(env.translated("ابحث باسم الكتالوج أو الإضافة", "Find a catalog or add-on"), text: $filter)
                    .textFieldStyle(.roundedBorder)
                List {
                    if visible.isEmpty {
                        Text(env.translated("ما في مجلدات مطابقة. يمكنك إظهار المخفي من زر الفلتر.", "No matching folders. Toggle filters to view hidden items."))
                    }
                    ForEach(visible) { entry in
                        Button {
                            selectedCatalog = entry
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.catalog.name ?? entry.catalog.id)
                                Text(entry.addon.manifest.name).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.hideCatalog(addon: entry.addon, catalog: entry.catalog)
                            } label: {
                                Label(env.translated("حذف", "Hide"), systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                store.hideCatalog(addon: entry.addon, catalog: entry.catalog)
                            } label: {
                                Label(env.translated("إخفاء المجلد", "Hide folder"), systemImage: "eye.slash")
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .sheet(item: $selectedCatalog, onDismiss: {
            guard let item = pendingPlayback else { return }
            pendingPlayback = nil
            if let onPlay { onPlay(item) } else { env.playAddonItem(item) }
        }) { entry in
            AddonCatalogSheet(addon: entry.addon, catalog: entry.catalog, store: store) {
                pendingPlayback = $0
            }
        }
    }

    @MainActor private func scanAndHideEmpty(_ entries: [CatalogSelection]) async {
        guard !entries.isEmpty else { return }
        scanningEmpty = true
        defer { scanningEmpty = false }
        var emptyPairs: [(CinemaAddon, AddonCatalog)] = []
        await withTaskGroup(of: (CatalogSelection, Bool).self) { group in
            for entry in entries {
                group.addTask {
                    do {
                        let items = try await AddonAPI.catalog(entry.addon, entry.catalog)
                        return (entry, items.isEmpty)
                    } catch {
                        return (entry, false)
                    }
                }
            }
            for await (entry, isEmpty) in group where isEmpty {
                emptyPairs.append((entry.addon, entry.catalog))
            }
        }
        if !emptyPairs.isEmpty {
            store.hideCatalogs(emptyPairs)
        }
        scanStatus = env.translated(
            "تم فحص \(entries.count) مجلد — تم إخفاء \(emptyPairs.count) مجلد فاضي.",
            "Scanned \(entries.count) folders — hid \(emptyPairs.count) empty folders."
        )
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
                    Text(catalog.isLive
                         ? env.translated("المجلد فاضي — تم إخفاؤه تلقائياً من اللايف.", "This folder is empty — automatically hidden from Live TV.")
                         : env.translated("الإضافة ما رجّعت عناوين.", "The add-on returned no entries."))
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
                                videoID: title.id, store: store, preferredAddon: addon.id, live: catalog.isLive
                            ) { item in
                                onPlay(item)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(catalog.name ?? catalog.id)
            .searchable(text: $search, prompt: Text(catalog.isLive
                        ? env.translated("ابحث عن قناة", "Find a channel")
                        : env.translated("ابحث داخل الكتالوج", "Search this catalog")))
            .toolbar { Button(env.translated("تم", "Done")) { dismiss() } }
            .task {
                defer { loading = false }
                do {
                    let result = try await AddonAPI.catalog(addon, catalog)
                    titles = result
                    if result.isEmpty && catalog.isLive {
                        store.hideCatalog(addon: addon, catalog: catalog)
                    }
                } catch {
                    if !Task.isCancelled { failed = true }
                }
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
    @AppStorage("cinema.qualityMode") private var qualityModeRaw = CinemaQualityMode.balanced.rawValue
    let title: String
    let mediaType: String
    let videoID: String
    let preferredAddon: UUID?
    let live: Bool
    let resumePosition: Double

    private var reference: CinemaSourceReference {
        .init(title: title, type: mediaType, videoID: videoID, addonID: preferredAddon, live: live)
    }
    let onPlay: (LocalMediaItem) -> Void

    struct ResultRow: Identifiable {
        let id = UUID()
        let addon: String
        let stream: AddonStream
    }

    enum SubtitleChoice: Equatable {
        case auto
        case off
        case track(CinemaSubtitleOption)
    }

    private enum Batch {
        case streams(String, [AddonStream])
        case subtitles([AddonSubtitle])
        case failed
    }

    @State private var rows: [ResultRow] = []
    @State private var sortedRows: [ResultRow] = []
    @State private var hiddenForeignCount = 0
    @State private var favorite = false
    @State private var rawSubtitles: [AddonSubtitle] = []
    @State private var subtitleOptions: [CinemaSubtitleOption] = []
    @State private var subtitleChoice: SubtitleChoice = .auto
    @State private var showingSubtitleSheet = false
    @State private var loading = true
    @State private var failures = 0
    @State private var retry = 0
    @State private var safariSource: URL?
    @State private var showSafari = false

    @Environment(\.openURL) private var openURL

    init(title: String, mediaType: String, videoID: String, store: CinemaAddonStore,
         preferredAddon: UUID? = nil, live: Bool = false, resumePosition: Double = 0,
         onPlay: @escaping (LocalMediaItem) -> Void) {
        self.title = title
        self.mediaType = mediaType
        self.videoID = videoID
        self.store = store
        self.preferredAddon = preferredAddon
        self.live = live
        self.resumePosition = resumePosition
        self.onPlay = onPlay
    }

    private var activeQualityMode: CinemaQualityMode {
        CinemaQualityMode(rawValue: qualityModeRaw) ?? .balanced
    }

    private var subtitleChoiceLabel: String {
        let isArabic = env.language == .arabic
        switch subtitleChoice {
        case .auto:
            return isArabic ? "تلقائي (ذكي — يمنع تداخل الترجمة)" : "Auto (smart — prevents double subs)"
        case .off:
            return isArabic ? "بدون ترجمة (إيقاف)" : "Off (no external subtitles)"
        case let .track(option):
            return option.label
        }
    }

    private func rebuildSortedRows() {
        let mode = activeQualityMode
        let filtered = rows.filter { !$0.stream.isNonArabicOrEnglish }
        hiddenForeignCount = rows.count - filtered.count
        sortedRows = filtered.sorted { lhs, rhs in
            let lScore = lhs.stream.qualitySortScore(mode: mode, addonName: lhs.addon)
            let rScore = rhs.stream.qualitySortScore(mode: mode, addonName: rhs.addon)
            if lScore != rScore { return lScore < rScore }
            return lhs.addon.localizedCaseInsensitiveCompare(rhs.addon) == .orderedAscending
        }
    }

    var body: some View {
        let isArabic = env.language == .arabic
        List {
            Section {
                Picker(isArabic ? "وضع الجودة" : "Quality mode", selection: $qualityModeRaw) {
                    ForEach(CinemaQualityMode.allCases) { mode in
                        Text(mode.shortTitle(isArabic: isArabic)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                if !live {
                    Button {
                        showingSubtitleSheet = true
                    } label: {
                        HStack {
                            Label(isArabic ? "الترجمة" : "Subtitles", systemImage: "captions.bubble")
                            Spacer()
                            Text(subtitleChoiceLabel)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }

                if !loading, let best = sortedRows.first(where: { $0.stream.url.flatMap { AddonAPI.webURL($0, secure: false) } != nil }) {
                    Button {
                        playOriginal(best)
                    } label: {
                        Label(
                            isArabic ? "شغّل أفضل مصدر (\(activeQualityMode.shortTitle(isArabic: true)))"
                                     : "Play best source (\(activeQualityMode.shortTitle(isArabic: false)))",
                            systemImage: "play.circle.fill"
                        )
                        .font(.headline)
                    }
                }
            }

            Section {
                if loading { ProgressView(env.translated("جاري جلب المصادر", "Finding sources")) }
                if !loading && sortedRows.isEmpty {
                    Text(env.translated("ما لقينا مصادر عربية أو إنجليزية لهذا العنوان.", "No Arabic or English sources were found for this title."))
                }
                if hiddenForeignCount > 0 {
                    Text(env.translated("تم إخفاء \(hiddenForeignCount) مصدر بلغات غير العربي والإنجليزي.",
                                        "Filtered out \(hiddenForeignCount) non-Arabic/English sources."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !loading && failures > 0 {
                    Button(env.translated("بعض الإضافات ما ردّت. أعد المحاولة.", "Some add-ons failed. Try again.")) { retry += 1 }
                }

                ForEach(sortedRows) { row in
                    sourceRow(row)
                }
            }
        }
        .navigationTitle(title)
        .toolbar {
            if live {
                Button {
                    env.cinemaWatch.toggleFavorite(reference)
                    favorite = env.cinemaWatch.favorites.contains { $0.id == reference.id }
                    env.broadcastPlaybackStatus()
                } label: {
                    Label(favorite ? env.translated("إزالة من المفضلة", "Remove favorite")
                          : env.translated("أضف للمفضلة", "Save favorite"),
                          systemImage: favorite ? "star.fill" : "star")
                }
            }
        }
        .onAppear { favorite = env.cinemaWatch.favorites.contains { $0.id == reference.id } }
        .onChange(of: qualityModeRaw) { _, _ in rebuildSortedRows() }
        .task(id: retry) { await fetchSources() }
        .sheet(isPresented: $showingSubtitleSheet) {
            SubtitleSelectionSheet(
                options: subtitleOptions,
                selection: $subtitleChoice,
                isArabic: isArabic
            )
        }
        .sheet(isPresented: $showSafari, onDismiss: { safariSource = nil }) {
            if let safariSource { AddonSafariPlayer(url: safariSource) }
        }
        .onChange(of: env.cinemaMotionDetected) { _, moving in
            if moving { showSafari = false }
        }
    }

    private func playOriginal(_ row: ResultRow, compatibility: Bool = false) {
        guard env.parkedConfirmed, !env.cinemaMotionDetected,
              let raw = row.stream.url, let url = AddonAPI.webURL(raw, secure: false) else { return }
        let isHardsub = row.stream.likelyHasBurnedArabicSubtitles(addonName: row.addon)
        let embeddedSubtitle = row.stream.subtitles?.first(where: {
            $0.isArabic && $0.playbackURL != nil
        })?.playbackURL

        let selectedURL: URL?
        let disableAutoSubs: Bool
        switch subtitleChoice {
        case .off:
            selectedURL = nil
            disableAutoSubs = true
        case let .track(option):
            selectedURL = option.url
            disableAutoSubs = true
        case .auto:
            if isHardsub {
                selectedURL = nil
                disableAutoSubs = true
            } else {
                selectedURL = subtitleOptions.first(where: \.isArabic)?.url ?? embeddedSubtitle
                disableAutoSubs = false
            }
        }

        let mode = activeQualityMode
        if var item = LocalMediaItem.addonStream(url: url, title: title,
                                                subtitle: selectedURL,
                                                lowBandwidth: mode == .saver,
                                                compatibilityDecoder: compatibility,
                                                requestHeaders: row.stream.requestHeaders,
                                                qualityMode: mode,
                                                availableSubtitles: subtitleOptions,
                                                autoSubtitlesDisabled: disableAutoSubs) {
            item.sourceReference = reference
            if !live {
                item.resumePositionSeconds = max(resumePosition,
                    env.cinemaWatch.recent.first(where: { $0.id == reference.id })?.position ?? 0)
            }
            let currentRank = row.stream.lowBandwidthRank ?? .infinity
            item.lighterStreamURL = rows.filter { ($0.stream.lowBandwidthRank ?? .infinity) < currentRank }
                .sorted { ($0.stream.lowBandwidthRank ?? .infinity) < ($1.stream.lowBandwidthRank ?? .infinity) }
                .compactMap { $0.stream.url.flatMap { AddonAPI.webURL($0, secure: false) } }
                .first { $0 != url }
            onPlay(item)
        }
    }

    private func sourceRow(_ row: ResultRow) -> some View {
        let isHardsub = row.stream.likelyHasBurnedArabicSubtitles(addonName: row.addon)
        let res = row.stream.resolution
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.stream.label.isEmpty ? row.addon : row.stream.label)
                    .font(.headline)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Text(row.addon).font(.caption).foregroundStyle(.secondary)
                if let res {
                    let resLabel = res >= 2160 ? "4K" : "\(res)p"
                    let resColor: Color = res >= 720 ? .green : .orange
                    Text(resLabel)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(resColor.opacity(0.2)))
                        .foregroundStyle(resColor)
                }
                if isHardsub {
                    Text(env.translated("عربي مدمج", "Hardsub AR"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.2)))
                        .foregroundStyle(.orange)
                } else if !live && !subtitleOptions.isEmpty {
                    Text(env.translated("أصلي + SubDL", "Clean + SubDL"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.blue.opacity(0.2)))
                        .foregroundStyle(.blue)
                }
                if row.stream.hasCustomHeaders {
                    Text("Headers")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.gray.opacity(0.22)))
                        .foregroundStyle(.secondary)
                }
            }
            if let raw = row.stream.url, let url = AddonAPI.webURL(raw, secure: false) {
                HStack(spacing: 10) {
                    Button {
                        playOriginal(row)
                    } label: {
                        Label(env.translated("شغّل داخل ALTIMA", "Play in ALTIMA"), systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(env.palette.accent)

                    if !live && row.stream.isDirectDownloadable {
                        DownloadSourceButton(
                            downloads: env.downloads,
                            url: url,
                            isArabic: env.language == .arabic
                        ) {
                            let preferredURL: URL?
                            switch subtitleChoice {
                            case let .track(option): preferredURL = option.url
                            case .auto: preferredURL = subtitleOptions.first(where: \.isArabic)?.url
                            case .off: preferredURL = subtitleOptions.first(where: \.isArabic)?.url
                            }
                            env.downloads.startDownload(
                                title: title,
                                videoID: videoID,
                                mediaType: mediaType,
                                streamURL: url,
                                requestHeaders: row.stream.requestHeaders,
                                isHardsubArabic: isHardsub,
                                preferredSubtitleURL: preferredURL,
                                fallbackSubtitleOptions: subtitleOptions,
                                addons: store.addons
                            )
                        }
                    }

                    Menu {
                        #if canImport(VLCKit)
                        Button {
                            playOriginal(row, compatibility: true)
                        } label: {
                            Label(env.translated("محرك التوافق الداخلي (VLCKit)", "Internal compatibility (VLCKit)"), systemImage: "sparkles.tv")
                        }
                        #endif
                        Button {
                            safariSource = url
                            showSafari = true
                        } label: {
                            Label(env.translated("افتح في عارض Safari", "Open in Safari viewer"), systemImage: "safari")
                        }
                        if let vlc = AddonAPI.vlcURL(for: url) {
                            Button {
                                guard env.parkedConfirmed, !env.cinemaMotionDetected else { return }
                                openURL(vlc) { accepted in
                                    if !accepted {
                                        safariSource = url
                                        showSafari = true
                                    }
                                }
                            } label: {
                                Label(env.translated("افتح في تطبيق VLC الخارجي", "Open in external VLC"), systemImage: "arrow.up.forward.app")
                            }
                        }
                    } label: {
                        Label(env.translated("خيارات", "More"), systemImage: "ellipsis.circle")
                    }
                    .buttonStyle(.bordered)
                }
            } else if let raw = row.stream.externalUrl, let url = AddonAPI.webURL(raw, secure: true) {
                Link(env.translated("فتح في المصدر", "Open at source"), destination: url)
                    .buttonStyle(.bordered)
            } else if row.stream.infoHash != nil {
                Text(env.translated("تورنت فقط · يحتاج وسيط بث", "Torrent only · Requires a streaming bridge"))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(env.translated("صيغة المصدر غير مدعومة", "Unsupported source type")).font(.caption)
            }
        }
        .padding(.vertical, 6)
    }

    @MainActor private func fetchSources() async {
        rows = []
        sortedRows = []
        rawSubtitles = []
        subtitleOptions = []
        subtitleChoice = .auto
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
                    rebuildSortedRows()
                case let .subtitles(values):
                    rawSubtitles += values
                    subtitleOptions = AddonSubtitle.buildOptions(from: rawSubtitles)
                case .failed:
                    failures += 1
                }
            }
        }
    }
}

private struct SubtitleSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let options: [CinemaSubtitleOption]
    @Binding var selection: AddonSourcesView.SubtitleChoice
    let isArabic: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        selection = .auto
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isArabic ? "تلقائي (ذكي)" : "Auto (smart)")
                                    .font(.headline)
                                Text(isArabic
                                     ? "يشغّل SubDL للمصادر الأصلية ويوقفه للمصادر العربية المدمجة لمنع تداخل الترجمة."
                                     : "Enables SubDL on clean sources and skips it on hardsubbed Arabic sources.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selection == .auto {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Button {
                        selection = .off
                        dismiss()
                    } label: {
                        HStack {
                            Text(isArabic ? "بدون ترجمة (إيقاف)" : "Off (no subtitles)")
                                .font(.headline)
                            Spacer()
                            if selection == .off {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                if options.isEmpty {
                    Section {
                        Text(isArabic ? "لا توجد ترجمات متاحة من الإضافات لهذا العنوان."
                                      : "No add-on subtitles available for this title.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section(isArabic ? "الترجمات المتاحة (\(options.count))" : "Available tracks (\(options.count))") {
                        ForEach(options) { option in
                            Button {
                                selection = .track(option)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(option.label)
                                        .font(.body)
                                    Spacer()
                                    if selection == .track(option) {
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(isArabic ? "اختيار الترجمة" : "Choose subtitles")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isArabic ? "إغلاق" : "Close") { dismiss() }
                }
            }
        }
    }
}


private struct DownloadSourceButton: View {
    @ObservedObject var downloads: CinemaDownloadManager
    let url: URL
    let isArabic: Bool
    let onStart: () -> Void

    var body: some View {
        let matching = downloads.tasks.first(where: { $0.sourceURL == url })
        if let task = matching, task.status.isActive {
            HStack(spacing: 6) {
                switch task.status {
                case .fetchingSubtitle:
                    ProgressView().controlSize(.small)
                    Text(isArabic ? "ترجمة…" : "Subs…").font(.caption)
                case let .downloading(progress, _, _):
                    ProgressView(value: progress)
                        .frame(width: 58)
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                default:
                    EmptyView()
                }
                Button {
                    downloads.cancel(id: task.id)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Button(action: onStart) {
                    Label(isArabic ? "تنزيل + ترجمة" : "Download + Sub", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.bordered)

                if let task = matching {
                    switch task.status {
                    case .completed:
                        Text(isArabic ? "تم الحفظ بالمكتبة" : "Saved to Library")
                            .font(.caption2).foregroundStyle(.green)
                    case let .failed(msg):
                        Text(msg)
                            .font(.caption2).foregroundStyle(.red)
                            .lineLimit(2)
                    default:
                        EmptyView()
                    }
                }
            }
        }
    }
}

private struct AddonSafariPlayer: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
