import SwiftUI
import UniformTypeIdentifiers

public struct ParkedCinemaView: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var showingImporter = false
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
                HStack(spacing: 8) {
                    tabPill(env.language == .arabic ? "YouTube داخلي" : "In-App YouTube", index: 0, icon: "play.rectangle.fill", palette: palette)
                    tabPill(l10n.appsAndPlatforms, index: 1, icon: "square.grid.2x2.fill", palette: palette)
                    tabPill(l10n.localLibrary, index: 2, icon: "internaldrive.fill", palette: palette)
                    tabPill(l10n.splitMode, index: 3, icon: "rectangle.split.2x1.fill", palette: palette)
                    Spacer()
                    Button {
                        env.parkedConfirmed = false
                    } label: {
                        Text(env.language == .arabic ? "قفل" : "Lock")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }
                }

                switch env.preferredCinemaTab {
                case 0: inAppYouTubeAndQueueTab(palette: palette)
                case 1: appsTab(palette: palette)
                case 2: libraryTab(palette: palette, l10n: l10n)
                default: splitTab(palette: palette)
                }
            }
            .padding(16)
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .audio, .plainText],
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

    private func parkedSafetyGate(palette: AltimaPalette, l10n: L10n) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "parkingsign.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.orange)
            Text(l10n.parkedConfirmTitle)
                .font(.system(size: 26, weight: .black))
                .foregroundStyle(palette.primaryText)
            Text(l10n.parkedOnlyWarning)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
            Text(l10n.mountSafetyNote)
                .font(.system(size: 13))
                .foregroundStyle(.orange)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 560)
            Button {
                env.parkedConfirmed = true
            } label: {
                Text(l10n.parkedConfirmButton)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(palette.accent))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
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
        let zyrynShortcut = env.library.shortcuts.first(where: { $0.name.lowercased() == "zyryn" })
        let otherShortcuts = env.library.shortcuts.filter {
            ($0.category == "cinema" || $0.category == "web") && $0.name.lowercased() != "zyryn"
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Featured Pinned #1 Banner: Zyryn
                Button {
                    env.openExternalURL(
                        primary: zyrynShortcut?.primaryURL ?? "zyryn://",
                        fallback: zyrynShortcut?.fallbackURL ?? "https://apps.apple.com/app/id6789322932"
                    )
                } label: {
                    OEMCard(palette: palette, padding: 18) {
                        HStack(spacing: 16) {
                            Image(systemName: "play.tv.fill")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 68, height: 68)
                                .background(RoundedRectangle(cornerRadius: 16).fill(palette.accent))
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 8) {
                                    Text("Zyryn")
                                        .font(.system(size: 22, weight: .black))
                                        .foregroundStyle(palette.primaryText)
                                    Text("PINNED #1")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(palette.accent)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(palette.accent.opacity(0.16)))
                                }
                                Text(env.language == .arabic
                                     ? "تشغيل مباشر عبر zyryn:// مع بديل App Store التلقائي — أو اختصار Shortcuts بلمسة واحدة من الإعدادات."
                                     : "Direct launch via zyryn:// with automatic App Store fallback (or 1-tap Shortcuts preset in Settings).")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            Spacer()
                            Label(env.language == .arabic ? "تشغيل" : "Open", systemImage: "arrow.up.right.circle.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(palette.accent))
                        }
                    }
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
        let videos = env.library.items.filter { $0.kind == .video }
        return VStack(spacing: 14) {
            // Wi-Fi Drop Bar (Windows PC -> iPad)
            OEMCard(palette: palette, padding: 14) {
                HStack(spacing: 16) {
                    Image(systemName: "wifi.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(env.wifiDrop.isRunning ? .green : palette.secondaryText)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.wifiDrop)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                        if env.wifiDrop.isRunning {
                            let ip = env.network.primaryIPv4 ?? "<iPad-IP>"
                            Text("http://\(ip):\(env.wifiDrop.port)   ·   PIN: \(env.wifiDrop.sessionPIN)")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(.green)
                        } else {
                            Text(env.language == .arabic
                                 ? "ارفع أفلام MP4/MOV وترجمات SRT مباشرة من متصفح Windows بدون كيبل."
                                 : "Upload MP4/MOV & Arabic SRT files directly from your Windows browser.")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.secondaryText)
                        }
                    }
                    Spacer()
                    Button { showingImporter = true } label: {
                        Label("Files / USB", systemImage: "folder.badge.plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.primaryText)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                    }
                    Button { env.wifiDrop.toggle() } label: {
                        Text(env.wifiDrop.isRunning ? "Stop" : "Start Drop")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(env.wifiDrop.isRunning ? Color.orange : palette.accent))
                    }
                }
            }

            if videos.isEmpty {
                OEMCard(palette: palette) {
                    VStack(spacing: 10) {
                        Image(systemName: "film")
                            .font(.system(size: 36))
                            .foregroundStyle(palette.secondaryText)
                        Text(env.language == .arabic
                             ? "المكتبة فارغة — استخدم Wi-Fi Drop أو Files لاستيراد MP4 / MOV / M4V + SRT."
                             : "Library is empty — use Wi-Fi Drop or Files to import MP4 / MOV / M4V + SRT.")
                            .font(.system(size: 14))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(videos) { item in
                            OEMCard(palette: palette, padding: 14, cornerRadius: 14) {
                                HStack(spacing: 14) {
                                    Image(systemName: item.isSeries ? "tv.fill" : "film.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 48, height: 48)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.displayTitle)
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundStyle(palette.primaryText)
                                        HStack(spacing: 10) {
                                            Text(String(format: "%.1f MB", Double(item.fileSizeBytes) / (1024 * 1024)))
                                            if item.subtitleFilename != nil {
                                                Text("SRT ✓").foregroundStyle(.green)
                                            }
                                            if item.resumePositionSeconds > 5 {
                                                Text("Resume \(formatTime(item.resumePositionSeconds))").foregroundStyle(palette.accent)
                                            }
                                        }
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.secondaryText)
                                    }
                                    Spacer()
                                    Button {
                                        env.library.deleteItem(item)
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(palette.secondaryText)
                                            .frame(width: 44, height: 44)
                                    }
                                    Button {
                                        env.activeVideoItem = item
                                    } label: {
                                        Label("Play", systemImage: "play.fill")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 18)
                                            .padding(.vertical, 12)
                                            .background(RoundedRectangle(cornerRadius: 12).fill(palette.accent))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func inAppYouTubeAndQueueTab(palette: AltimaPalette) -> some View {
        HStack(spacing: 12) {
            InAppTheaterWebView(browser: env.inAppBrowser)

            if !env.inAppBrowser.isExpandedFullScreen {
                VStack(alignment: .leading, spacing: 10) {
                    Text(env.language == .arabic ? "قائمة الانتظار" : "Watch Queue")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                    ScrollView {
                        VStack(spacing: 8) {
                            if env.library.watchQueue.isEmpty {
                                Text(env.language == .arabic
                                     ? "أرسل روابط يوتيوب أو ويب من تطبيق ALTIMA Link على الآيفون وستظهر هنا."
                                     : "Cast YouTube or web links from ALTIMA Link on iPhone to play here.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.secondaryText)
                            }
                            ForEach(env.library.watchQueue) { q in
                                Button {
                                    env.inAppBrowser.load(urlString: q.urlString)
                                } label: {
                                    OEMCard(palette: palette, padding: 10, cornerRadius: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(q.title)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(palette.primaryText)
                                                .lineLimit(1)
                                            Text(q.platform)
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(palette.accent)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !env.library.watchQueue.isEmpty {
                        Button("Clear Queue") { env.library.watchQueue.removeAll() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                }
                .frame(width: 210)
            }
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
