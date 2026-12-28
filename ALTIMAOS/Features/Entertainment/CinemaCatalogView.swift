import SwiftUI
import UniformTypeIdentifiers

struct CinemaCatalogView: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var token = KeychainHelper.read(account: CatalogAPI.tmdbAccount) ?? ""
    @State private var omdbKey = KeychainHelper.read(account: CatalogAPI.omdbAccount) ?? ""
    @State private var editingKeys = false
    @State private var importingSetup = false
    @State private var setupStatus: String?
    @State private var searchText = ""
    @State private var mediaFilter: CatalogMediaKind?
    @State private var showingProviderCatalogs = false
    @State private var query = ""
    @State private var entries: [CatalogTitle] = []
    @State private var lastPage = 0
    @State private var totalPages = 0
    @State private var loading = false
    @State private var error: String?
    @State private var selectedTitle: CatalogTitle?
    @State private var pendingPlayback: LocalMediaItem?
    @State private var selectedResume: CinemaContinueItem?
    @State private var refresh = 0

    private var languageCode: String { env.language == .arabic ? "ar-AE" : "en-US" }
    private var api: CatalogAPI { CatalogAPI(token: token, omdbKey: omdbKey, language: languageCode) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(env.translated("أفلام ومسلسلات", "Movies & series"))
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { showingProviderCatalogs = true } label: {
                    Label(env.translated("كتالوجات الإضافات", "Add-on catalogs"), systemImage: "square.grid.2x2")
                }
                if token.isEmpty {
                    Button { editingKeys = true } label: {
                        Label(env.translated("مفاتيح الخدمات", "API keys"), systemImage: "key")
                    }
                } else {
                    Menu {
                        Button { importingSetup = true } label: {
                            Label(env.translated("استيراد التجهيز الكامل", "Import setup file"), systemImage: "square.and.arrow.down")
                        }
                        Button { editingKeys = true } label: {
                            Label(env.translated("تعديل مفاتيح الخدمات", "Edit API keys"), systemImage: "key")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                    }
                    .accessibilityLabel(env.translated("خيارات الكتالوج", "Catalog options"))
                }
            }

            if let setupStatus {
                Text(setupStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            continueWatching
            if token.isEmpty {
                ContentUnavailableView {
                    Label(env.translated("اربط TMDB للبدء", "Connect TMDB to get started"), systemImage: "film")
                } description: {
                    Text(env.translated("استورد ملف التجهيز الكامل (TMDB + OMDb + الإضافات) بضغطة واحدة أو أدخل المفاتيح يدوياً.",
                                        "Import your complete setup file (TMDB + OMDb + add-ons) in one tap, or enter keys manually."))
                } actions: {
                    VStack(spacing: 10) {
                        Button { importingSetup = true } label: {
                            Label(env.translated("استيراد التجهيز الكامل (ملف واحد)", "Import Complete Setup (1 File)"), systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.borderedProminent)
                        Button(env.translated("إدخال المفاتيح يدوياً", "Enter keys manually")) { editingKeys = true }
                            .buttonStyle(.bordered)
                    }
                }
            } else {
                searchBar
                Picker(env.translated("نوع المحتوى", "Media type"), selection: $mediaFilter) {
                    Text(env.translated("الكل", "All")).tag(nil as CatalogMediaKind?)
                    Text(env.translated("أفلام", "Movies")).tag(Optional(CatalogMediaKind.movie))
                    Text(env.translated("مسلسلات", "Series")).tag(Optional(CatalogMediaKind.tv))
                }
                .pickerStyle(.segmented)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if !entries.isEmpty {
                            Text(query.isEmpty ? env.translated("الرائج هذا الأسبوع", "Trending this week")
                                 : env.translated("نتائج البحث", "Search results"))
                                .font(.headline)
                            posterGrid
                        }

                        if loading {
                            ProgressView().frame(maxWidth: .infinity).padding()
                        } else if let error {
                            VStack(spacing: 10) {
                                Text(error).multilineTextAlignment(.center)
                                Button(env.translated("إعادة المحاولة", "Try again")) {
                                    Task { await loadPage(lastPage + 1) }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        } else if entries.isEmpty && lastPage > 0 {
                            Text(env.translated("ما لقينا أفلام أو مسلسلات بهذا البحث.",
                                                "No movies or series matched that search."))
                                .foregroundStyle(.secondary)
                        }

                        if !loading && error == nil && lastPage > 0 && lastPage < totalPages {
                            Button(env.translated("عرض المزيد", "Load more")) {
                                Task { await loadPage(lastPage + 1) }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text(env.translated("مصادر البيانات", "Credits")).font(.caption.weight(.semibold))
                            if let url = URL(string: "https://www.themoviedb.org") {
                                Link(destination: url) {
                                    Image("TMDBAttribution").resizable().scaledToFit()
                                        .frame(width: 80, height: 20)
                                        .accessibilityLabel("TMDB")
                                }
                            }
                            Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
        .task(id: searchText) {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if query != term { query = term }
        }
        .task(id: RequestKey(query: query, language: languageCode, refresh: refresh, kind: mediaFilter)) {
            entries = []
            lastPage = 0
            totalPages = 0
            error = nil
            if !token.isEmpty { await loadPage(1, reset: true) }
            else { activeLoad = nil; loading = false }
        }
        .sheet(isPresented: $showingProviderCatalogs, onDismiss: {
            if let pendingPlayback { env.playAddonItem(pendingPlayback) }
            pendingPlayback = nil
        }) {
            NavigationStack {
                CinemaAddonCatalogsView(store: env.cinemaAddons, watch: env.cinemaWatch, live: false) { item in
                    pendingPlayback = item
                    showingProviderCatalogs = false
                }
                .toolbar {
                    Button(env.translated("تم", "Done")) { showingProviderCatalogs = false }
                }
            }
        }
        .sheet(isPresented: $editingKeys) {
            CatalogCredentialsSheet(token: token, omdbKey: omdbKey) { token, key in
                self.token = token
                omdbKey = key
                refresh += 1
            }
        }
        .sheet(item: $selectedResume, onDismiss: {
            if let pendingPlayback { env.playAddonItem(pendingPlayback) }
            pendingPlayback = nil
        }) { recent in
            NavigationStack {
                AddonSourcesView(title: recent.source.title, mediaType: recent.source.type,
                                 videoID: recent.source.videoID, store: env.cinemaAddons,
                                 preferredAddon: recent.source.addonID, resumePosition: recent.position) { item in
                    pendingPlayback = item
                    selectedResume = nil
                }
                .toolbar { Button(env.translated("تم", "Done")) { selectedResume = nil } }
            }
        }
        .onAppear {
            syncCredentialsFromKeychain()
        }
        .onChange(of: env.catalogCredentialsVersion) { _, _ in
            syncCredentialsFromKeychain()
            refresh += 1
        }
        .fileImporter(isPresented: $importingSetup, allowedContentTypes: [.json, .plainText, .text, .utf8PlainText, .data]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let rawData = try? Data(contentsOf: url), rawData.count <= 512_000,
                  let bundle = CinemaSetupImporter.parse(data: rawData) else {
                setupStatus = env.translated("تعذّر قراءة ملف التجهيز. تأكد إنه JSON أو قائمة روابط manifest.json صالحة.",
                                             "Could not parse setup file. Make sure it is valid setup JSON or a list of manifest.json URLs.")
                return
            }
            let outcome = env.applyCinemaSetup(bundle)
            syncCredentialsFromKeychain()
            refresh += 1
            let addonCount = bundle.addons?.count ?? 0
            var parts: [String] = []
            if outcome.savedTMDB { parts.append("TMDB") }
            if outcome.savedOMDb { parts.append("OMDb") }
            if addonCount > 0 { parts.append("\(addonCount) " + env.translated("إضافات", "add-ons")) }
            setupStatus = env.translated("تم التجهيز: ", "Setup imported: ") + parts.joined(separator: " + ")
            if !outcome.addonsToRefresh.isEmpty {
                Task {
                    await withTaskGroup(of: (CinemaAddon, AddonManifest?).self) { group in
                        for record in outcome.addonsToRefresh {
                            group.addTask { (record, try? await AddonAPI.manifest(at: record.manifestURL)) }
                        }
                        for await (record, manifest) in group {
                            if let manifest { env.cinemaAddons.applyManifest(manifest, to: record) }
                        }
                    }
                }
            }
        }
        .sheet(item: $selectedTitle, onDismiss: {
            if let pendingPlayback { env.playAddonItem(pendingPlayback) }
            pendingPlayback = nil
        }) { title in
            CinemaCatalogDetails(title: title, api: api) { pendingPlayback = $0 }
        }
    }

    private struct RequestKey: Equatable {
        let query: String
        let language: String
        let refresh: Int
        let kind: CatalogMediaKind?
    }

    private var continueWatching: some View {
        let resume = env.cinemaWatch.recent
        return Group {
            if !resume.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(env.translated("كمّل المشاهدة", "Continue watching")).font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(resume) { item in
                                Button {
                                    selectedResume = item
                                } label: {
                                    Label(item.source.title, systemImage: "play.circle")
                                        .lineLimit(1)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack {
            TextField(env.translated("ابحث بكلمة أو باسم الفيلم أو المسلسل", "Enter a keyword or title"), text: $searchText)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.search)
                .onSubmit { submitSearch() }
            Button(env.translated("بحث", "Search")) { submitSearch() }
            if !query.isEmpty || !searchText.isEmpty {
                Button(env.translated("مسح", "Clear")) {
                    searchText = ""
                    submitSearch()
                }
            }
        }
    }

    private var posterGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125, maximum: 180), spacing: 16)], spacing: 18) {
            ForEach(entries) { title in
                Button {
                    selectedTitle = title
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        CatalogPoster(url: title.posterURL)
                        Text(title.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text([title.mediaType == .movie ? env.translated("فيلم", "Movie")
                              : env.translated("مسلسل", "Series"), title.year].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func syncCredentialsFromKeychain() {
        token = KeychainHelper.read(account: CatalogAPI.tmdbAccount) ?? ""
        omdbKey = KeychainHelper.read(account: CatalogAPI.omdbAccount) ?? ""
    }

    private func submitSearch() {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query == term { refresh += 1 } else { query = term }
    }

    @State private var activeLoad: UUID?

    @MainActor private func loadPage(_ page: Int, reset: Bool = false) async {
        guard reset || !loading else { return }
        let loadID = UUID()
        activeLoad = loadID
        let search = query
        let kind = mediaFilter
        error = nil
        loading = true
        defer {
            if activeLoad == loadID { loading = false }
        }

        do {
            let response = try await api.titles(query: search, page: page, kind: kind)
            guard !Task.isCancelled, activeLoad == loadID else { return }
            var known = Set(entries.map(\.id))
            entries += response.titles.filter { known.insert($0.id).inserted }
            lastPage = response.page
            totalPages = min(response.totalPages, 500)
        } catch {
            guard !Task.isCancelled, activeLoad == loadID else { return }
            self.error = catalogError(error, env: env)
        }
    }
}

private struct CatalogPoster: View {
    let url: URL?

    var body: some View {
        Color.secondary.opacity(0.12)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if url != nil && phase.error == nil {
                        ProgressView()
                    } else {
                        Image(systemName: "film").font(.title).foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

private struct CatalogCredentialsSheet: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State var token: String
    @State var omdbKey: String
    @State private var saveFailed = false
    let onSave: (String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("TMDB") {
                    SecureField(env.translated("رمز القراءة API Read Access Token", "API Read Access Token"), text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("OMDb") {
                    SecureField(env.translated("مفتاح واحد اختياري", "One optional API key"), text: $omdbKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if saveFailed {
                    Text(env.translated("تعذّر الحفظ في Keychain. جرّب مرة ثانية.",
                                        "Keychain couldn’t save the configuration. Try again."))
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(env.translated("مفاتيح الخدمات", "API keys"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(env.translated("إلغاء", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(env.translated("حفظ", "Save")) {
                        let tmdb = token.trimmingCharacters(in: .whitespacesAndNewlines)
                        let omdb = omdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard KeychainHelper.save(tmdb, account: CatalogAPI.tmdbAccount),
                              KeychainHelper.save(omdb, account: CatalogAPI.omdbAccount) else {
                            saveFailed = true
                            return
                        }
                        onSave(tmdb, omdb)
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct EpisodeSourceRequest: Hashable {
    let title: String
    let type: String
    let videoID: String
}

private struct EpisodeRowView: View, Equatable {
    let episode: CatalogEpisode
    let request: EpisodeSourceRequest?
    let isArabic: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(episode.number). \(episode.name)")
                        .font(.headline)
                    if let overview = episode.overview, !overview.isEmpty {
                        Text(overview)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
                if let request {
                    NavigationLink(value: request) {
                        Label(isArabic ? "المصادر" : "Sources", systemImage: "play.rectangle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            Divider()
        }
        .padding(.vertical, 2)
    }
}

private struct CinemaCatalogDetails: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let title: CatalogTitle
    let api: CatalogAPI
    let onPlay: (LocalMediaItem) -> Void

    @State private var details: CatalogDetails?
    @State private var rating: CatalogRating?
    @State private var ratingUnavailable = false
    @State private var detailError: String?
    @State private var season: Int?
    @State private var episodes: [CatalogEpisode] = []
    @State private var episodeError: String?
    @State private var episodeLoading = false
    @State private var reload = 0

    var body: some View {
        let isArabic = env.language == .arabic
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 16) {
                        CatalogPoster(url: title.posterURL).frame(width: 108)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(title.name).font(.title2.bold())
                            if let year = title.year { Text(year).foregroundStyle(.secondary) }
                            if let overview = [details?.overview, title.overview].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
                                Text(overview).font(.callout)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    if let detailError {
                        Text(detailError).foregroundStyle(.secondary)
                        Button(isArabic ? "إعادة المحاولة" : "Try again") { reload += 1 }
                    } else if details == nil {
                        ProgressView()
                    }

                    if let imdbID = details?.externalIDs?.imdbID {
                        Text("IMDb · \(imdbID)").font(.caption).foregroundStyle(.secondary)
                        if title.mediaType == .movie {
                            NavigationLink(value: EpisodeSourceRequest(title: title.name, type: "movie", videoID: imdbID)) {
                                Label(isArabic ? "عرض المصادر" : "Show sources", systemImage: "play.rectangle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }

                    if let rating {
                        ForEach(rating.ratings ?? []) { value in
                            LabeledContent(value.source, value: value.value)
                        }
                        if (rating.ratings ?? []).isEmpty, let value = rating.imdbRating, value != "N/A" {
                            LabeledContent("IMDb", value: value)
                        }
                        Text("OMDb").font(.caption).foregroundStyle(.secondary)
                    } else if ratingUnavailable {
                        Text(isArabic ? "تقييمات OMDb غير متاحة لهذا العنوان حالياً."
                                      : "OMDb ratings are currently unavailable for this title.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    if let seasons = details?.seasons, !seasons.isEmpty {
                        HStack {
                            Text(isArabic ? "الموسم" : "Season")
                                .font(.headline)
                            Spacer()
                            Picker(isArabic ? "الموسم" : "Season", selection: $season) {
                                ForEach(seasons) { item in Text(item.name).tag(Optional(item.number)) }
                            }
                            .pickerStyle(.menu)
                        }
                        .padding(.vertical, 4)

                        if episodeLoading { ProgressView() }
                        if let episodeError { Text(episodeError).foregroundStyle(.secondary) }
                        let imdbID = details?.externalIDs?.imdbID
                        ForEach(episodes) { episode in
                            let req = (season != nil && imdbID != nil)
                                ? EpisodeSourceRequest(title: episode.name, type: "series", videoID: "\(imdbID!):\(season!):\(episode.number)")
                                : nil
                            EpisodeRowView(episode: episode, request: req, isArabic: isArabic)
                                .equatable()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .navigationDestination(for: EpisodeSourceRequest.self) { req in
                AddonSourcesView(title: req.title, mediaType: req.type, videoID: req.videoID, store: env.cinemaAddons) { item in
                    onPlay(item)
                    dismiss()
                }
            }
            .toolbar { Button(isArabic ? "تم" : "Done") { dismiss() } }
            .task(id: reload) {
                detailError = nil
                do {
                    let data = try await api.details(for: title)
                    guard !Task.isCancelled else { return }
                    details = data
                    season = data.seasons?.first(where: { $0.number > 0 })?.number ?? data.seasons?.first?.number
                    if !api.omdbKey.isEmpty, let id = data.externalIDs?.imdbID {
                        do {
                            let value = try await api.rating(imdbID: id)
                            if !Task.isCancelled { rating = value }
                        } catch {
                            if !Task.isCancelled { ratingUnavailable = true }
                        }
                    }
                } catch {
                    if !Task.isCancelled { detailError = catalogError(error, env: env) }
                }
            }
            .task(id: season) {
                episodes = []
                episodeError = nil
                guard let season else { return }
                episodeLoading = true
                defer { if !Task.isCancelled { episodeLoading = false } }
                do {
                    let values = try await api.episodes(for: title, season: season)
                    if !Task.isCancelled { episodes = values }
                } catch {
                    if !Task.isCancelled { episodeError = catalogError(error, env: env) }
                }
            }
        }
    }
}

@MainActor
private func catalogError(_ error: Error, env: AppEnvironment) -> String {
    switch error as? CatalogAPI.Failure {
    case .invalidCredentials:
        return env.translated("الخدمة رفضت المفتاح. راجع مفاتيح الخدمات.", "The service rejected the key. Check API keys.")
    case .rateLimited:
        return env.translated("وصلت لحد الطلبات. جرّب بعد قليل.", "Request limit reached. Try again later.")
    default:
        return env.translated("تعذّر تحميل البيانات. تحقق من الإنترنت وحاول مرة ثانية.",
                              "Couldn’t load data. Check your connection and try again.")
    }
}
