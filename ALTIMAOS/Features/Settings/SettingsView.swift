import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject var env: AppEnvironment
    @AppStorage("cockpit.showAudio") private var showAudio = true
    @AppStorage("cockpit.controlsOnRight") private var controlsOnRight = false
    @State private var zyrynURL = ""
    @State private var showResetConfirm = false
    @State private var invalidURL = false

    public var body: some View {
        let p = env.palette

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CockpitHeading(title: env.translated("الإعدادات", "Settings"), detail: nil,
                               icon: "gearshape", palette: p)
                group(env.translated("الشاشة واللغة", "Display and language")) {
                    Picker(env.translated("اللغة", "Language"), selection: $env.language) {
                        ForEach(AppLanguage.allCases) { Text($0.displayName).tag($0) }
                    }
                    Picker(env.translated("الإضاءة", "Appearance"), selection: $env.appearanceMode) {
                        Text(env.translated("نهاري", "Day")).tag(AltimaAppearanceMode.day)
                        Text(env.translated("ليلي", "Night")).tag(AltimaAppearanceMode.night)
                        Text(env.translated("تلقائي", "Auto")).tag(AltimaAppearanceMode.scheduled)
                    }
                    Picker(env.translated("لون التمييز", "Accent color"), selection: $env.accentPreset) {
                        Text(env.translated("أحمر", "Red")).tag(AltimaAccentPreset.nismoCrimson)
                        Text(env.translated("كهرماني", "Amber")).tag(AltimaAccentPreset.signalAmber)
                        Text(env.translated("فضي", "Silver")).tag(AltimaAccentPreset.porscheSilver)
                    }
                    Toggle(env.translated("عرض الصوت بجانب الخريطة", "Show audio beside map"), isOn: $showAudio)
                    Toggle(env.translated("وضع أزرار القيادة على اليمين", "Driving controls on the right"), isOn: $controlsOnRight)
                    LabeledContent(env.translated("تعتيم إضافي", "Extra dimming")) {
                        Slider(value: $env.dimLevel, in: 0...0.65)
                            .frame(maxWidth: 220)
                            .accessibilityLabel(env.translated("تعتيم إضافي", "Extra dimming"))
                    }
                }

                group(env.translated("السينما", "Cinema")) {
                    DisclosureGroup(env.translated("اختصار Zyryn", "Zyryn shortcut")) {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField(env.translated("رابط فتح التطبيق", "App launch URL"), text: $zyrynURL)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .padding(12).background(p.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                            HStack {
                                Button(env.translated("حفظ الاختصار", "Save shortcut")) { saveZyrynURL(zyrynURL) }
                                Button("Zyryn") { saveZyrynURL("zyryn://") }
                                Button("Shortcuts") { saveZyrynURL("shortcuts://run-shortcut?name=Open%20Zyryn") }
                            }
                            .buttonStyle(CockpitButtonStyle(palette: p))
                            if invalidURL {
                                Text(env.translated("أدخل رابطاً صالحاً لفتح Zyryn.", "Enter a supported Zyryn launch URL."))
                                    .foregroundStyle(.orange)
                            }
                        }
                        .padding(.top, 12)
                    }
                    Button(env.translated("استعادة اختصارات التطبيقات", "Restore app shortcuts")) {
                        env.library.resetShortcutsToDefaults()
                        loadZyrynURL()
                    }
                }

                group(env.translated("الدعم", "Support")) {
                    Button(env.translated("اختبار الريموت وأزرار لوحة المفاتيح", "Test remotes and keyboard shortcuts")) {
                        env.activeSection = .remote
                    }
                    Button(env.translated("التشخيص والمحاكاة", "Diagnostics and simulation")) {
                        env.activeSection = .diagnostics
                    }
                    DisclosureGroup(env.translated("تشغيل التطبيق عند التوصيل بالشاحن", "Launch when connected to charger")) {
                        Text(env.translated("في تطبيق الاختصارات، اربط تشغيل ALTIMA OS بحدث توصيل الشاحن.", "In Shortcuts, create a Charger automation that opens ALTIMA OS."))
                            .font(.subheadline).foregroundStyle(p.secondaryText).padding(.vertical, 8)
                    }
                    Text(env.l10n.mountSafetyNote).font(.footnote).foregroundStyle(p.secondaryText)
                    Button(env.translated("إعادة ضبط بيانات التطبيق", "Reset app data"), role: .destructive) {
                        showResetConfirm = true
                    }
                }
            }
            .tint(p.accent)
            .frame(maxWidth: 820)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear { loadZyrynURL() }
        .alert(env.translated("إعادة ضبط البيانات؟", "Reset app data?"), isPresented: $showResetConfirm) {
            Button(env.translated("إلغاء", "Cancel"), role: .cancel) {}
            Button(env.translated("إعادة ضبط", "Reset"), role: .destructive) {
                env.resetAllData()
                showAudio = true
                controlsOnRight = false
                loadZyrynURL()
            }
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let builtContent = content()
        return OEMCard(palette: env.palette, padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                builtContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func loadZyrynURL() {
        zyrynURL = env.library.shortcuts.first(where: { $0.name.lowercased() == "zyryn" })?.primaryURL ?? "zyryn://"
    }

    private func saveZyrynURL(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              ["zyryn", "shortcuts", "https"].contains(scheme),
              scheme != "https" || url.host?.lowercased() == "apps.apple.com",
              let index = env.library.shortcuts.firstIndex(where: { $0.name.lowercased() == "zyryn" }) else {
            invalidURL = true
            return
        }
        env.library.shortcuts[index].primaryURL = trimmed
        zyrynURL = trimmed
        invalidURL = false
    }
}
