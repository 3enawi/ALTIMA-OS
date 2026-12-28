import SwiftUI
import UniformTypeIdentifiers

public struct ParkedCinemaView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var showingImporter = false
    @State private var librarySearch = ""
    @State private var videoToDelete: LocalMediaItem?
    @State private var showingAddShortcut = false
    @State private var newShortcutName = ""
    @State private var newShortcutURL = ""

    public var body: some View {
        let palette = env.palette
        let l10n = env.l10n

        if !env.parkedConfirmed {
            parkedSafetyGate(palette: palette, l10n: l10n)
        } else {
            VStack(spacing: 12) {
                if !env.inAppBrowser.isExpandedFullScreen || env.preferredCinemaTab != 0 {
                    HStack(spacing: 12) {
                        Text(env.translated("السينما", "Cinema")).font(.title2.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Button {
                            env.parkedConfirmed = false
                            env.wifiDrop.stop()
                        } label: {
                            Label(env.translated("قفل السينما", "Lock cinema"), systemImage: "lock")
                        }
                        .buttonStyle(CockpitButtonStyle(palette: palette))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            tabPill(env.translated("أفلام ومسلسلات", "Movies & series"), index: 4, icon: "film.stack", palette: palette)
                            tabPill(env.translated("اللايف", "Live TV"), index: 6, icon: "dot.radiowaves.left.and.right", palette: palette)
                            tabPill(env.translated("الإضافات", "Add-ons"), index: 5, icon: "puzzlepiece.extension", palette: palette)
                            tabPill(l10n.localLibrary, index: 2, icon: "film", palette: palette)
                            tabPill(env.translated("المشاهدة عبر الويب", "Watch online"), index: 0, icon: "play.rectangle", palette: palette)
                            tabPill(l10n.appsAndPlatforms, index: 1, icon: "square.grid.2x2", palette: palette)
                            tabPill(l10n.splitMode, index: 3, icon: "rectangle.split.2x1", palette: palette)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }

                switch env.preferredCinemaTab {
                case 0: inAppYouTubeAndQueueTab(palette: palette)
                case 1: appsTab(palette: palette)
                case 2: libraryTab(palette: palette, l10n: l10n)
                case 4: CinemaCatalogView()
                case 5: CinemaAddonsView(store: env.cinemaAddons)
                case 6: CinemaAddonCatalogsView(store: env.cinemaAddons, watch: env.cinemaWatch, live: true)
                default: splitTab(palette: palette)
                }
            }
            .padding(env.inAppBrowser.isExpandedFullScreen && env.preferredCinemaTab == 0 ? 0 : 16)
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: importTypes,
                allowsMultipleSelection: true
            ) { result in
                if case let .success(urls) = result {
                    for url in urls { env.library.importFile(from: url) }
                }
            }
            .sheet(isPresented: $showingAddShortcut) {
                addShortcutSheet(palette: palette)
            }
        }
    }

    private var importTypes: [UTType] {
        let types: [UTType] = [.movie, .mpeg4Movie, .quickTimeMovie, .audio, .plainText]
        #if canImport(VLCKit)
        return types + ["mkv", "avi", "webm"].compactMap { UTType(filenameExtension: $0, conformingTo: .movie) }
        #else
        return types
        #endif
    }

    private func parkedSafetyGate(palette: AltimaPalette, l10n: L10n) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CockpitHeading(title: env.translated("سينما الوقوف", "Parked cinema"),
                               detail: env.translated("مكتبتك وروابط المشاهدة وتطبيقاتك", "Your library, viewing links and apps"),
                               icon: "film.stack", palette: palette)
                OEMCard(palette: palette, padding: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        Label(l10n.parkedConfirmTitle, systemImage: "parkingsign.circle")
                            .font(.title2.weight(.semibold))
                        Text(l10n.parkedOnlyWarning).foregroundStyle(palette.secondaryText)
                        Text(l10n.mountSafetyNote).foregroundStyle(palette.secondaryText).font(.footnote)
                        Button(l10n.parkedConfirmButton) { env.parkedConfirmed = true }
                            .buttonStyle(CockpitButtonStyle(palette: palette, primary: true))
                            .disabled(env.cinemaMotionDetected)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: 690)
            .padding(25)
            .frame(maxWidth: .infinity)
        }
    }

    private func tabPill(_ title: String, index: Int, icon: String, palette: AltimaPalette) -> some View {
        let active = env.preferredCinemaTab == index
        return Button { env.preferredCinemaTab = index } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(active ? .white : palette.secondaryText)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(active ? palette.accent : palette.surface)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.border, lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    private func appsTab(palette: AltimaPalette) -> some View {
        let otherShortcuts = env.library.shortcuts.filter {
            ($0.category == "cinema" || $0.category == "web") && $0.name.lowercased() != "zyryn"
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button { env.openZyryn() } label: {
                    HStack(spacing: 18) {
                        Image(systemName: "play.tv.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Zyryn").font(.title2.weight(.semibold))
                            Text(env.translated("يفتح التطبيق على الآيباد", "Opens Zyryn on this iPad"))
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .padding(22)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
                    ForEach(otherShortcuts) { sc in
                        Button {
                            if sc.name.lowercased() == "youtube" {
                                env.inAppBrowser.load(urlString: "https://m.youtube.com")
                                env.preferredCinemaTab = 0
                            } else if sc.name.lowercased() == "safari" {
                                env.inAppBrowser.load(urlString: "https://www.google.com")
                                env.preferredCinemaTab = 0
                            } else if sc.name.lowercased() == "shahid" {
                                env.inAppBrowser.load(urlString: "https://shahid.mbc.net")
                                env.preferredCinemaTab = 0
                            } else {
                                env.openExternalURL(primary: sc.primaryURL, fallback: sc.fallbackURL)
                            }
                        } label: {
                            OEMCard(palette: palette) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Image(systemName: sc.iconName)
                                            .font(.system(size: 28))
                                            .foregroundStyle(palette.primaryText)
                                        Spacer()
                                        if let badge = sc.badge {
                                            Text(badge)
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(palette.accent)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(Capsule().fill(palette.accent.opacity(0.15)))
                                        }
                                    }
                                    Text(sc.name)
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundStyle(palette.primaryText)
                                    Text(
                                        ["youtube", "safari", "shahid"].contains(sc.name.lowercased())
                                            ? (env.language == .arabic ? "يعمل داخل ALTIMA OS" : "Plays Inside ALTIMA OS")
                                            : (env.language == .arabic ? "تطبيق مستقل (خارجي)" : "External App (iPadOS Sandbox)")
                                    )
                                        .font(.system(size: 11))
                                        .foregroundStyle(["youtube", "safari", "shahid"].contains(sc.name.lowercased()) ? .green : palette.secondaryText)
                                }
                                .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Button { showingAddShortcut = true } label: {
                        OEMCard(palette: palette) {
                            VStack(spacing: 8) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundStyle(palette.secondaryText)
                                Text(env.language == .arabic ? "إضافة اختصار" : "Add Shortcut")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            .frame(maxWidth: .infinity, minHeight: 92)
                        }
                    }
                    .buttonStyle(.plain)
                }

                OEMCard(palette: palette, padding: 14) {
                    Text(env.language == .arabic
                         ? "ملاحظة: ALTIMA OS يدعم iPadOS Split View و Picture-in-Picture لتشغيل الخرائط بجانب YouTube أو Zyryn أو Netflix دون تجاوز حماية DRM."
                         : "Note: ALTIMA OS supports iPadOS Split View & Picture-in-Picture so you can run Maps alongside YouTube, Zyryn, or Netflix while respecting DRM.")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondaryText)
                }
            }
        }
    }

    private func libraryTab(palette: AltimaPalette, l10n: L10n) -> some View {
        let allVideos = env.library.items.filter { $0.kind == .video }
        let videos = allVideos.filter { librarySearch.isEmpty || $0.displayTitle.localizedCaseInsensitiveContains(librarySearch) }
        let recent = allVideos.first(where: { $0.filename == env.library.lastWatchedFilename && $0.resumePositionSeconds > 5 })
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let recent {
                    Button {
                        env.activeVideoItem = recent
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "play.circle.fill").font(.system(size: 48)).foregroundStyle(palette.accent)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(env.translated("تابع المشاهدة", "Continue watching")).font(.subheadline)
                                    .foregroundStyle(palette.secondaryText)
                                Text(recent.displayTitle).font(.title3.weight(.semibold)).lineLimit(1)
                                Text(formatTime(recent.resumePositionSeconds)).monospacedDigit()
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(20)
                        .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 10) {
                    TextField(env.translated("ابحث في الأفلام والمسلسلات", "Search films and shows"), text: $librarySearch)
                        .padding(13).background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
                    Button { showingImporter = true } label: {
                        Label(env.translated("استيراد", "Import"), systemImage: "plus")
                    }
                    .buttonStyle(CockpitButtonStyle(palette: palette, primary: allVideos.isEmpty))
                }

                ActiveDownloadsSection(downloads: env.downloads, isArabic: env.language == .arabic, palette: palette)

                if videos.isEmpty {
                    Text(librarySearch.isEmpty ? env.translated("استورد فيلم أو حلقة من الملفات، أو أرسل رابط فيديو من الآيفون.", "Import a film or episode from Files, or send a video link from your iPhone.")
                        : env.translated("ما في نتائج لهذا البحث.", "No videos match your search."))
                        .foregroundStyle(palette.secondaryText)
                        .padding(.vertical, 16)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 14)], spacing: 14) {
                    ForEach(videos) { video in
                        Button { env.activeVideoItem = video } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: video.isSeries ? "tv" : "film")
                                    .font(.system(size: 26)).foregroundStyle(palette.accent)
                                    .frame(maxWidth: .infinity, minHeight: 80)
                                    .background(palette.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                                Text(video.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(2)
                                HStack(spacing: 6) {
                                    if video.subtitleFilename != nil {
                                        Text(env.translated("مترجم (SRT)", "Subtitled"))
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.green.opacity(0.2)))
                                            .foregroundStyle(.green)
                                    }
                                    if video.fileSizeBytes > 0 {
                                        Text(ByteCountFormatter.string(fromByteCount: video.fileSizeBytes, countStyle: .file))
                                            .font(.caption2)
                                            .foregroundStyle(palette.secondaryText)
                                    }
                                }
                                if video.resumePositionSeconds > 5 {
                                    Text(formatTime(video.resumePositionSeconds)).font(.caption.monospacedDigit()).foregroundStyle(palette.secondaryText)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) { videoToDelete = video } label: {
                                Label(env.translated("حذف الملف", "Delete file"), systemImage: "trash")
                            }
                        }
                    }
                }

                DisclosureGroup(l10n.wifiDrop) {
                    VStack(alignment: .leading, spacing: 12) {
                        if env.wifiDrop.isRunning, let ip = env.network.primaryIPv4 {
                            Text("http://\(ip):\(env.wifiDrop.port) · PIN \(env.wifiDrop.sessionPIN)")
                                .textSelection(.enabled).font(.footnote.monospaced())
                        } else {
                            Text(env.translated("انقل الفيديو والترجمة من متصفح الكمبيوتر عبر الشبكة المحلية.", "Transfer video and subtitles from your computer over the local network."))
                                .foregroundStyle(palette.secondaryText)
                        }
                        Button(env.wifiDrop.isRunning ? env.translated("إيقاف النقل", "Stop transfer") : env.translated("بدء النقل", "Start transfer")) {
                            env.wifiDrop.toggle()
                        }
                        .buttonStyle(CockpitButtonStyle(palette: palette))
                    }
                    .padding(.top, 10)
                }
                .padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .alert(env.translated("حذف الفيديو؟", "Delete this video?"), isPresented: Binding(
            get: { videoToDelete != nil }, set: { if !$0 { videoToDelete = nil } }
        ), presenting: videoToDelete) { video in
            Button(env.translated("حذف", "Delete"), role: .destructive) { env.library.deleteItem(video) }
            Button(env.translated("إلغاء", "Cancel"), role: .cancel) {}
        } message: { video in
            Text(video.displayTitle)
        }
    }

    private func inAppYouTubeAndQueueTab(palette: AltimaPalette) -> some View {
        VStack(spacing: 4) {
            if !env.inAppBrowser.isExpandedFullScreen && !env.library.watchQueue.isEmpty {
                Menu {
                    ForEach(env.library.watchQueue) { item in
                        Button(item.title) { env.playCinemaLink(item) }
                    }
                } label: {
                    Label(env.language == .arabic ? "قائمة الانتظار" : "Watch Queue", systemImage: "list.bullet")
                        .frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            InAppTheaterWebView(browser: env.inAppBrowser)
        }
    }

    private func splitTab(palette: AltimaPalette) -> some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                DarkMapKitView(
                    locationEngine: env.location,
                    coordinate: env.location.currentCoordinate,
                    headingDegrees: env.location.headingDegrees,
                    destination: env.selectedDestination,
                    route: nil,
                    followUser: true,
                    isNavigating3D: false,
                    mapStyle: .darkOEM,
                    isInteractive: true
                )
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(palette.border, lineWidth: 1))

                HStack(spacing: 8) {
                    Circle().fill(env.location.source == .unavailable ? Color.orange : Color.green).frame(width: 8, height: 8)
                    Text("\(Int(env.location.currentSpeedKMH.rounded())) \(env.l10n.kmhUnit)")
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(10)
            }

            InAppTheaterWebView(browser: env.inAppBrowser, showExternalButton: false)
        }
    }

    private func addShortcutSheet(palette: AltimaPalette) -> some View {
        NavigationStack {
            Form {
                TextField("Name (e.g. Shahid / My Site)", text: $newShortcutName)
                TextField("URL or Scheme (https://...)", text: $newShortcutURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            }
            .navigationTitle("Add Shortcut")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingAddShortcut = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let name = newShortcutName.trimmingCharacters(in: .whitespaces)
                        let url = newShortcutURL.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty, URL(string: url) != nil else { return }
                        env.library.shortcuts.append(
                            EntertainmentShortcut(name: name, category: "cinema", primaryURL: url, fallbackURL: url, iconName: "play.circle.fill")
                        )
                        newShortcutName = ""
                        newShortcutURL = ""
                        showingAddShortcut = false
                    }
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct ActiveDownloadsSection: View {
    @ObservedObject var downloads: CinemaDownloadManager
    let isArabic: Bool
    let palette: AltimaPalette

    var body: some View {
        if !downloads.tasks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(isArabic ? "التنزيلات" : "Downloads")
                    .font(.headline)
                ForEach(downloads.tasks) { task in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            switch task.status {
                            case .fetchingSubtitle:
                                Text(isArabic ? "جاري جلب الترجمة الإجبارية…" : "Fetching required subtitle…")
                                    .font(.caption).foregroundStyle(palette.secondaryText)
                            case let .downloading(progress, written, total):
                                ProgressView(value: progress)
                                    .tint(palette.accent)
                                Text(total > 0
                                     ? String(format: "%.1f / %.1f MB (%d%%)", written, total, Int((progress * 100).rounded()))
                                     : String(format: "%.1f MB", written))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(palette.secondaryText)
                            case let .completed(_, hasSRT):
                                Text(hasSRT
                                     ? (isArabic ? "اكتمل مع الترجمة" : "Completed with subtitles")
                                     : (isArabic ? "اكتمل التنزيل" : "Completed"))
                                    .font(.caption).foregroundStyle(.green)
                            case let .failed(reason):
                                Text(reason).font(.caption).foregroundStyle(.red).lineLimit(2)
                            case .cancelled:
                                Text(isArabic ? "تم الإلغاء" : "Cancelled")
                                    .font(.caption).foregroundStyle(palette.secondaryText)
                            }
                        }
                        Spacer()
                        if task.status.isActive {
                            Button(isArabic ? "إلغاء" : "Cancel") {
                                downloads.cancel(id: task.id)
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button {
                                downloads.dismissFinished(id: task.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(palette.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}
