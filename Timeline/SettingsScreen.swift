import AudioToolbox
import AVFoundation
import SwiftUI

// MARK: - Settings model

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.stars.fill"
        }
    }

    /// `nil` follows the device setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum SettingsKey {
    static let appearance = "appearance"
    /// Gap between the ruled lines behind the handwriting canvases, in points.
    static let ruledLineSpacing = "ruledLineSpacing"
    /// The palette of the stripe on task cards (`CardPalette`).
    static let cardPalette = "cardPalette"
    /// Earlier on/off switch for pastel stripes; read once to pick the starting palette.
    static let pastelAccents = "pastelAccents"
    /// Offer handwriting input at all. When off, New Task is keyboard-only.
    static let handwritingEnabled = "handwritingEnabled"
    /// Only Apple Pencil draws on the canvas; fingers scroll.
    static let pencilOnly = "pencilOnly"
    /// "Refine Handwriting" in notes: turn handwritten lines into neat text.
    static let refineHandwriting = "refineHandwriting"
    /// The wand in the note canvas toolbar: handwriting turns into text after a pause.
    static let autoRefine = "autoRefine"
    /// Scan a Microsoft Teams calendar (camera or photo) to add meetings.
    static let calendarScan = "calendarScan"
    /// Notes start in keyboard mode instead of the canvas (default on iPhone).
    static let noteKeyboard = "noteKeyboard"
    /// Apps Script web app URL for Google Sheet sync (the token lives in the Keychain).
    static let syncURL = "syncURL"
}

extension CardPalette {
    /// The palette before one was chosen: Pastel for anyone who had the old pastel switch on.
    static var saved: CardPalette {
        UserDefaults.standard.bool(forKey: SettingsKey.pastelAccents) ? .pastel : .category
    }
}

// MARK: - Screen

struct SettingsScreen: View {
    /// Shown as a sheet on iPhone (with a close button), inline in the iPad workspace.
    var showsClose = false

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system
    @AppStorage(SettingsKey.handwritingEnabled) private var handwritingEnabled = true
    @AppStorage(SettingsKey.pencilOnly) private var pencilOnly = false
    @AppStorage(SettingsKey.refineHandwriting) private var refineHandwriting = true
    @AppStorage(SettingsKey.calendarScan) private var calendarScan = true
    @AppStorage(SettingsKey.cardPalette) private var cardPalette: CardPalette = CardPalette.saved
    @AppStorage(ReminderSound.key, store: ReminderSound.defaults) private var reminderSound: ReminderSound = .standard
    @State private var soundPlayer = SoundPreview()

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                appearanceCard
                pencilCard
                remindersCard
                notesCard
                SyncCard()
                aboutCard
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Theme.canvas.ignoresSafeArea())
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings").font(Theme.display(30, 700)).foregroundStyle(Theme.textPrimary)
                Text("Make Timeline yours").font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if showsClose {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
        }
        .padding(.top, 16)
    }

    // MARK: Appearance

    private var appearanceCard: some View {
        SettingsCard(title: "Appearance", symbol: "paintpalette.fill", tint: Theme.violetSoft) {
            HStack(spacing: 12) {
                ForEach(AppearanceMode.allCases) { mode in
                    AppearanceTile(mode: mode, selected: appearance == mode) {
                        withAnimation(.snappy) { appearance = mode }
                    }
                }
            }
            Text(appearance == .system
                 ? "Matches your device. Switches automatically with iOS Dark Mode."
                 : "Always use the \(appearance.label.lowercased()) theme.")
                .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
            Divider().overlay(Theme.hairline)
            VStack(alignment: .leading, spacing: 4) {
                Text("Card colors").font(Theme.body(15, 650)).foregroundStyle(Theme.textPrimary)
                Text(cardPalette.detail + (cardPalette == .category ? "" : " Each task keeps its color."))
                    .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(CardPalette.allCases) { palette in
                    PaletteTile(palette: palette, selected: cardPalette == palette) {
                        withAnimation(.snappy) { cardPalette = palette }
                    }
                }
            }
        }
    }

    // MARK: Apple Pencil

    private var pencilCard: some View {
        SettingsCard(title: isPad ? "Apple Pencil & Scribble" : "Handwriting",
                     symbol: "applepencil.and.scribble", tint: Theme.cyanSoft) {
            SettingsToggle(isOn: $handwritingEnabled,
                           title: isPad ? "Handwriting input" : "Handwrite option",
                           detail: handwritingEnabled
                               ? "New Task opens on the \(isPad ? "scribble" : "handwriting") canvas. Write things like “Design review tomorrow 3pm 1h #work !” and the fields fill in for you."
                               : "New Task opens with the keyboard. Turn on the \(isPad ? "Apple Pencil" : "Handwrite") switch there to write instead.")
            if handwritingEnabled && isPad {
                Divider().overlay(Theme.hairline)
                SettingsToggle(isOn: $pencilOnly,
                               title: "Draw with Apple Pencil only",
                               detail: "Fingers won’t leave ink on the canvas. Double-tap Apple Pencil to switch to the eraser.")
            }
        }
    }

    // MARK: Reminders

    private var remindersCard: some View {
        SettingsCard(title: "Reminder Sound", symbol: "speaker.wave.2.fill", tint: Theme.amber) {
            VStack(spacing: 0) {
                ForEach(Array(ReminderSound.allCases.enumerated()), id: \.element) { i, sound in
                    if i > 0 { Divider().overlay(Theme.hairline) }
                    soundRow(sound)
                }
            }
            Text("Plays when a task's reminder arrives. Tap a sound to choose it, or ▶︎ to listen. The ring/silent switch and Focus still apply.")
                .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
        }
        .onChange(of: reminderSound) {
            // Reminders already waiting get the new sound too.
            Task { await TaskReminders.reschedule() }
        }
        .onDisappear { soundPlayer.stop() }
    }

    private func soundRow(_ sound: ReminderSound) -> some View {
        let selected = reminderSound == sound
        let playing = soundPlayer.playing == sound
        return HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) { reminderSound = sound }
                soundPlayer.play(sound)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: sound.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(selected ? Theme.onViolet : Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(selected ? Theme.violetSoft : Theme.surface2))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sound.label).font(Theme.body(15, 650)).foregroundStyle(Theme.textPrimary)
                        Text(sound.detail).font(Theme.body(12)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    if selected {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.violetSoft)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            Button {
                playing ? soundPlayer.stop() : soundPlayer.play(sound)
            } label: {
                Image(systemName: playing ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.violetSoft)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.violet.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playing ? "Stop \(sound.label)" : "Play \(sound.label)")
        }
        .padding(.vertical, 8)
    }

    // MARK: Notes & scanning

    private var notesCard: some View {
        SettingsCard(title: "Notes & Scanning", symbol: "wand.and.stars", tint: Theme.violetSoft) {
            SettingsToggle(isOn: $refineHandwriting,
                           title: "Refine handwriting",
                           detail: "In Notes, turn handwritten lines into neat handwriting-style text, in the same place and color. Switch it on or off with the wand in the canvas toolbar; you can undo it right after.")
            Divider().overlay(Theme.hairline)
            SettingsToggle(isOn: $calendarScan,
                           title: "Scan Teams calendar",
                           detail: "Add meetings by photographing your Microsoft Teams calendar or choosing a screenshot. Text is read on this device.")
        }
    }

    // MARK: About

    private var aboutCard: some View {
        SettingsCard(title: "About", symbol: "info.circle.fill", tint: Theme.emeraldSoft) {
            HStack {
                Text("Version").font(Theme.body(15, 600)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(versionString).font(Theme.body(15)).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var versionString: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}

// MARK: - Pieces

private struct SettingsCard<Content: View>: View {
    var title: String
    var symbol: String
    var tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title).font(Theme.display(17, 600)).foregroundStyle(Theme.textPrimary)
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.cardShadow, radius: 14, y: 6)
    }
}

private struct SettingsToggle: View {
    @Binding var isOn: Bool
    var title: String
    var detail: String

    var body: some View {
        Toggle(isOn: $isOn.animation(.snappy)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.body(15, 650)).foregroundStyle(Theme.textPrimary)
                Text(detail).font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Theme.violet)
    }
}

/// A card-color choice: its stripes side by side, and its name.
private struct PaletteTile: View {
    var palette: CardPalette
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    if palette == .gradient {
                        ForEach(0..<CardPalette.gradients.count, id: \.self) { i in
                            let pair = CardPalette.gradients[i]
                            Capsule().fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .top, endPoint: .bottom))
                                .frame(width: 5, height: 26)
                        }
                    } else {
                        ForEach(0..<min(palette.colors.count, 8), id: \.self) { i in
                            Capsule().fill(palette.colors[i]).frame(width: 5, height: 26)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface2))
                Text(palette.label)
                    .font(Theme.body(12, 700))
                    .foregroundStyle(selected ? Theme.violetSoft : Theme.textSecondary)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Theme.violet : Theme.hairline, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(palette.label) card colors")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A small live preview of the theme, rendered in that theme regardless of the current one.
private struct AppearanceTile: View {
    var mode: AppearanceMode
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                preview
                    .frame(height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selected ? Theme.violet : Theme.hairline, lineWidth: selected ? 2 : 1))
                HStack(spacing: 5) {
                    Image(systemName: selected ? "checkmark.circle.fill" : mode.symbol)
                        .foregroundStyle(selected ? Theme.violet : Theme.textSecondary)
                    Text(mode.label)
                        .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                }
                .font(Theme.body(13, 700))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("\(mode.label) appearance")
    }

    @ViewBuilder private var preview: some View {
        switch mode {
        case .light: MiniTimeline().environment(\.colorScheme, .light)
        case .dark: MiniTimeline().environment(\.colorScheme, .dark)
        case .system:
            HStack(spacing: 0) {
                MiniTimeline().environment(\.colorScheme, .light)
                MiniTimeline().environment(\.colorScheme, .dark)
            }
        }
    }
}

private struct MiniTimeline: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule().fill(Theme.textPrimary.opacity(0.85)).frame(width: 30, height: 5)
            bar(Theme.violet, 0.9)
            bar(Theme.cyan, 0.7)
            bar(Theme.emerald, 0.55)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.canvas)
    }

    private func bar(_ color: Color, _ width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Capsule().fill(color).frame(width: 3)
            Spacer(minLength: 0)
        }
        .frame(height: 14)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.hairline))
        .padding(.trailing, (1 - width) * 50)
    }
}

// MARK: - Google Sheet sync

private struct SyncCard: View {
    @Environment(TaskStore.self) private var store
    @State private var url = UserDefaults.standard.string(forKey: SettingsKey.syncURL) ?? ""
    @State private var token = Keychain.get(Keychain.syncTokenKey) ?? ""
    @State private var connecting = false
    @State private var error: String?
    @State private var sheetTaskCount: Int?
    @State private var confirmDisconnect = false

    var body: some View {
        SettingsCard(title: "Google Sheet sync", symbol: "arrow.triangle.2.circlepath", tint: Theme.emeraldSoft) {
            if store.isSyncConfigured {
                connected
            } else {
                setup
            }
        }
        .confirmationDialog("This sheet already has \(sheetTaskCount ?? 0) tasks",
                            isPresented: Binding(get: { sheetTaskCount != nil }, set: { if !$0 { sheetTaskCount = nil } }),
                            titleVisibility: .visible) {
            Button("Use the sheet’s tasks and notes here") { finishConnect(replaceLocal: true) }
            Button("Merge with this device’s tasks and notes") { finishConnect(replaceLocal: false) }
            Button("Cancel", role: .cancel) { cancelConnect() }
        } message: {
            Text("Choose “Use the sheet’s” when this device only has sample tasks. It replaces this device’s tasks and notes.")
        }
        .confirmationDialog("Stop syncing this device?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) {
                store.disconnectSync()
                token = ""
            }
        } message: {
            Text("Tasks and notes stay on this device and in the sheet.")
        }
    }

    // MARK: Connected

    private var connected: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                statusIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle).font(Theme.body(15, 650)).foregroundStyle(Theme.textPrimary)
                    Text(statusDetail).font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                Button {
                    Task { await store.sync() }
                } label: {
                    Label("Sync now", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.violet)
                .disabled(store.syncStatus == .syncing)
                Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                    .buttonStyle(.bordered)
            }
            .font(Theme.body(14, 700))
        }
    }

    @ViewBuilder private var statusIcon: some View {
        switch store.syncStatus {
        case .syncing: ProgressView().frame(width: 22)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.amber)
        default: Image(systemName: "checkmark.icloud.fill").foregroundStyle(Theme.emeraldSoft)
        }
    }

    private var statusTitle: String {
        switch store.syncStatus {
        case .syncing: "Syncing…"
        case .failed: "Couldn’t sync"
        default: "Connected"
        }
    }

    private var statusDetail: String {
        if case .failed(let message) = store.syncStatus {
            return "\(message) Changes are kept on this device and sent next time."
        }
        guard let last = store.lastSyncAt else { return "Not synced yet." }
        return "Last synced \(last.formatted(.relative(presentation: .named)))."
    }

    // MARK: Setup

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Keep tasks and notes in step across your iPhone, iPad and a browser through a Google Sheet you own. Free, with no account other than Google. Setup steps are in AppsScript/Code.gs.")
                .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            field("Web app URL (…/exec)", text: $url, secure: false)
            field("Secret token", text: $token, secure: true)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.body(13, 600)).foregroundStyle(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await connect() }
            } label: {
                HStack(spacing: 8) {
                    if connecting { ProgressView().tint(.white) }
                    Text(connecting ? "Connecting…" : "Connect")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.violet)
            .font(Theme.body(15, 700))
            .disabled(connecting || url.trimmingCharacters(in: .whitespaces).isEmpty || token.isEmpty)
        }
    }

    private func field(_ title: String, text: Binding<String>, secure: Bool) -> some View {
        Group {
            if secure { SecureField(title, text: text) } else { TextField(title, text: text) }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(secure ? .default : .URL)
        .font(Theme.body(15))
        .padding(.horizontal, 14).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface2))
    }

    private func connect() async {
        error = nil
        connecting = true
        defer { connecting = false }
        let trimmed = url.trimmingCharacters(in: .whitespaces)
        guard let endpoint = URL(string: trimmed), endpoint.scheme == "https" else {
            error = "The URL should start with https:// and end in /exec."
            return
        }
        do {
            let count = try await SyncService(endpoint: endpoint, token: token).ping()
            if count > 0 {
                sheetTaskCount = count
            } else {
                saveCredentials()
                await store.connectSync(replaceLocal: false)
            }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Saved only once the user has chosen how to combine tasks, so no sync can run before that.
    private func saveCredentials() {
        UserDefaults.standard.set(url.trimmingCharacters(in: .whitespaces), forKey: SettingsKey.syncURL)
        Keychain.set(token, for: Keychain.syncTokenKey)
    }

    private func finishConnect(replaceLocal: Bool) {
        sheetTaskCount = nil
        saveCredentials()
        Task { await store.connectSync(replaceLocal: replaceLocal) }
    }

    private func cancelConnect() {
        sheetTaskCount = nil
    }
}

/// Plays a reminder sound in Settings so it can be heard before choosing it.
@Observable final class SoundPreview: NSObject, AVAudioPlayerDelegate {
    private(set) var playing: ReminderSound?
    @ObservationIgnored private var player: AVAudioPlayer?

    func play(_ sound: ReminderSound) {
        stop()
        guard let name = sound.fileName,
              let url = Bundle.main.url(forResource: name, withExtension: nil) else {
            // The iOS default tone isn't available as a file; play the classic tri-tone.
            AudioServicesPlaySystemSound(1007)
            return
        }
        // Plays even with the silent switch on, so the preview is always heard.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        if player?.play() == true { playing = sound }
    }

    func stop() {
        player?.stop()
        player = nil
        playing = nil
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.player === player { self.stop() }
        }
    }
}
