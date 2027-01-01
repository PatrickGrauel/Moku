import SwiftUI
import ThorCore

enum SettingsTab: String, CaseIterable {
    case allowed, look, general
    var name: String { rawValue.capitalized }
    var symbol: String {
        switch self { case .allowed: "checkmark.shield"; case .look: "paintpalette"; case .general: "slider.horizontal.3" }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State var tab = SettingsTab.allowed
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Settings").font(.heading(21))
                Spacer()
                Button("Done", action: close).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.indigoInk)
            }
            tabs
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch tab {
                    case .allowed: AllowedSettings(model: model)
                    case .look: LookSettings(settings: $model.settings)
                    case .general: GeneralSettings(model: model)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
            }
            .id(tab) // each tab starts at its top
            .frame(height: 430)
            .padding(.horizontal, -18)
        }
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases, id: \.self) { t in
                Button { tab = t } label: {
                    Label(t.name, systemImage: t.symbol)
                        .fontWeight(tab == t ? .semibold : .regular)
                        .foregroundStyle(tab == t ? Color.white : .primary)
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(tab == t ? Color.indigoFill : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }
}

// MARK: - Building blocks

/// A titled card. The hint says what the group is for.
private struct SettingsGroup<Content: View>: View {
    let title: String
    var hint: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                if let hint { Text(hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.08)))
        }
    }
}

private struct RowDivider: View {
    var body: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).padding(.leading, 12) }
}

private struct SwitchRow: View {
    let title: String
    var hint: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let hint { Text(hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).controlSize(.small).tint(.focusFill)
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

private struct ItemRow<Icon: View>: View {
    let name: String
    let remove: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 22, height: 22).accessibilityHidden(true)
            Text(name).lineLimit(1).truncationMode(.middle).help(name)
            Spacer(minLength: 4)
            IconButton(symbol: "xmark", label: "Remove \(name)", action: remove)
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 5)
        RowDivider()
    }
}

private struct AppIcon: View {
    let id: String
    var body: some View {
        if let icon = InstalledApps.icon(id) { Image(nsImage: icon).resizable() }
        else { Image(systemName: "app.dashed").foregroundStyle(.secondary) }
    }
}

/// The last row of a list: type, then press Return or Add.
private struct AddRow: View {
    let prompt: String
    @Binding var text: String
    let canAdd: Bool
    let add: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(Color.indigoInk).frame(width: 22).accessibilityHidden(true)
            TextField(prompt, text: $text).textFieldStyle(.plain).onSubmit { if canAdd { add() } }
            if canAdd { Button("Add", action: add).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.indigoInk) }
        }
        .padding(.horizontal, 12).frame(minHeight: 38)
    }
}

private struct Problem: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.bottom, 10)
    }
}

// MARK: - Allowed

private struct AllowedSettings: View {
    @ObservedObject var model: AppModel
    @State private var link = ""
    @State private var title = ""
    @State private var site = ""

    private var zenIsAllowed: Bool { model.settings.allowed.contains { TabReader.browsers.contains($0.id) } }

    var body: some View {
        SettingsGroup(title: "Apps", hint: "Everything else is hidden during a session.") {
            ForEach(model.settings.allowed) { a in
                ItemRow(name: a.name) { model.settings.allowed.removeAll { $0.id == a.id } } icon: { AppIcon(id: a.id) }
            }
            AppPicker(settings: $model.settings)
        }
        SettingsGroup(title: "Websites", hint: zenIsAllowed
                      ? "Zen is in your apps, so every website is allowed. Remove it there to use this list."
                      : "Open in the Zen browser. Other browsers are hidden unless you add them as an app.") {
            ForEach(model.settings.sites, id: \.self) { s in
                ItemRow(name: s) { model.settings.sites.removeAll { $0 == s } } icon: { Image(systemName: "globe").foregroundStyle(.secondary) }
            }
            AddRow(prompt: "Add a website, e.g. wikipedia.org", text: $site, canAdd: Sites.canAllow(site), add: addSite)
            if let host = Sites.host(from: site), !Sites.canAllow(host) { Problem(text: "Add YouTube as single videos below.") }
        }
        SettingsGroup(title: "Study videos", hint: "Single YouTube videos, without the rest of YouTube.") {
            ForEach(model.settings.videos) { v in
                ItemRow(name: v.title) { model.settings.videos.removeAll { $0.id == v.id } } icon: { Image(systemName: "play.rectangle").foregroundStyle(.secondary) }
            }
            let isVideo = StudyVideo.videoID(from: link) != nil
            AddRow(prompt: "Paste a YouTube link", text: $link, canAdd: isVideo, add: addVideo)
            if isVideo {
                TextField("Name (optional)", text: $title).field().onSubmit(addVideo).padding([.horizontal, .bottom], 12)
            } else if !link.isEmpty { Problem(text: "This isn't the link of a single YouTube video.") }
        }
    }

    private func addSite() {
        guard Sites.canAllow(site), let host = Sites.host(from: site) else { return }
        if !model.settings.sites.contains(host) { model.settings.sites.append(host) }
        site = ""
    }

    private func addVideo() {
        guard let id = StudyVideo.videoID(from: link) else { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        model.settings.videos.removeAll { $0.id == id }
        model.settings.videos.append(StudyVideo(id: id, title: name.isEmpty ? "Study video" : name))
        link = ""; title = ""
    }
}

/// Suggests the open apps first; typing searches everything installed.
private struct AppPicker: View {
    @Binding var settings: ThorCore.Settings
    @State private var isOpen = false
    @State private var search = ""
    @State private var installed: [AllowedApp] = []
    @State private var running: [AllowedApp] = []
    @FocusState private var isSearching: Bool

    private var matches: [AllowedApp] {
        let text = search.trimmingCharacters(in: .whitespaces)
        let known = Set(installed.map(\.id))
        let pool = text.isEmpty ? running : (installed + running.filter { !known.contains($0.id) }).filter { $0.name.localizedCaseInsensitiveContains(text) }
        return Array(pool.filter { !settings.allows($0.id) }.prefix(6))
    }

    var body: some View {
        if isOpen {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).frame(width: 22).accessibilityHidden(true)
                TextField("Search your apps", text: $search).textFieldStyle(.plain).focused($isSearching)
                    .onSubmit { if !search.isEmpty, let first = matches.first { add(first) } }
                Button("Close") { isOpen = false; search = "" }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).frame(minHeight: 38)
            .task {
                isSearching = true
                running = InstalledApps.open()
                installed = await Task.detached { InstalledApps.all() }.value
            }
            if search.isEmpty && !matches.isEmpty {
                Text("Open now").font(.callout).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.bottom, 2)
            }
            ForEach(matches) { a in SuggestionRow(app: a) { add(a) } }
            if matches.isEmpty && !search.isEmpty { Problem(text: "No app to add with this name.") }
            Color.clear.frame(height: 4)
        } else {
            Button { isOpen = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus").frame(width: 22)
                    Text("Add an app")
                    Spacer()
                }
                .foregroundStyle(Color.indigoInk)
                .padding(.horizontal, 12).frame(minHeight: 38).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func add(_ app: AllowedApp) {
        if !settings.allows(app.id) { settings.allowed.append(app) }
        search = ""
    }
}

private struct SuggestionRow: View {
    let app: AllowedApp
    let add: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: add) {
            HStack(spacing: 10) {
                AppIcon(id: app.id).frame(width: 22, height: 22)
                Text(app.name).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "plus.circle.fill").foregroundStyle(Color.indigoInk)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.horizontal, 4)
        .accessibilityLabel("Add \(app.name)")
        .onHover { hovering = $0 }
    }
}

// MARK: - Look

private struct LookSettings: View {
    @Binding var settings: ThorCore.Settings

    var body: some View {
        SettingsGroup(title: "Theme", hint: "Auto and Glass follow your Mac's light or dark mode.") {
            HStack(spacing: 8) {
                ForEach(Theme.allCases, id: \.self) { t in
                    Choice(name: t.name, isSelected: settings.theme == t) { settings.theme = t } picture: { ThemePicture(theme: t) }
                }
            }
            .padding(12)
        }
        SettingsGroup(title: "Menu bar icon", hint: "Auto turns black or white to suit your menu bar.") {
            HStack(spacing: 8) {
                ForEach(IconColor.allCases, id: \.self) { c in
                    Choice(name: c.name, isSelected: settings.iconColor == c) { settings.iconColor = c } picture: { IconPicture(color: c) }
                }
            }
            .padding(12)
        }
        SettingsGroup(title: "Menu bar timer") {
            SwitchRow(title: "Always show the red box",
                      hint: "When off, it only flashes at checkpoints and in the last minute.", isOn: $settings.alwaysBoxed)
        }
    }
}

private struct Choice<Picture: View>: View {
    let name: String, isSelected: Bool
    let select: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                picture.frame(maxWidth: .infinity).frame(height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.primary.opacity(0.18)))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isSelected ? Color.indigoInk : .clear, lineWidth: 2))
                Text(name).font(.callout).fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The left half in one colour, the right half in another.
private struct Halves: View {
    let left: Color, right: Color
    var body: some View { HStack(spacing: 0) { left; right } }
}

/// A tiny popover: a heading, a line of text and the main button.
private struct ThemePicture: View {
    let theme: Theme
    private static let paper = Color(red: 0.973, green: 0.961, blue: 0.933), night = Color(red: 0.086, green: 0.098, blue: 0.129)

    var body: some View {
        ZStack {
            switch theme {
            case .auto: Halves(left: Self.paper, right: Self.night)
            case .white: Color.white
            case .black: Color.black
            case .glass: LinearGradient(colors: [.skyTop, .skyMiddle, .skyBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(ink).frame(width: 22, height: 4)
                Capsule().fill(ink.opacity(0.5)).frame(height: 3)
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.27, green: 0.40, blue: 0.60)).frame(height: 8)
            }
            .padding(8)
            .background(theme == .glass ? Color.white.opacity(0.35) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .padding(theme == .glass ? 3 : 0)
        }
    }

    private var ink: Color {
        switch theme { case .black: .white; case .auto: .gray; case .white, .glass: Color(white: 0.2) }
    }
}

/// The icon on a menu bar it reads well on.
private struct IconPicture: View {
    let color: IconColor
    private static let light = Color(white: 0.93), dark = Color(white: 0.17)

    var body: some View {
        ZStack {
            switch color {
            case .auto: Halves(left: Self.light, right: Self.dark)
            case .black: Self.light
            case .white, .red, .yellow: Self.dark
            }
            if let c = color.nsColor { KiMark(extra: 4).fill(Color(nsColor: c)).frame(width: 20, height: 20) }
            else { KiMark(extra: 4).fill(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .white, location: 0.5)], startPoint: .leading, endPoint: .trailing)).frame(width: 20, height: 20) }
        }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var model: AppModel
    @State private var isDeleting = false

    var body: some View {
        SettingsGroup(title: "Exam") {
            SwitchRow(title: "Count down to an exam", hint: "Shows the days left next to your tree.", isOn: Binding(
                get: { model.settings.examDate != nil },
                set: { model.settings.examDate = $0 ? Date().addingTimeInterval(30 * 86400) : nil }))
            if let d = model.settings.examDate {
                RowDivider()
                DatePicker(selection: Binding(get: { d }, set: { model.settings.examDate = $0 }), displayedComponents: .date) {
                    Text("Exam date").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }
        }
        SettingsGroup(title: "Timeline") {
            SwitchRow(title: "Record apps between sessions",
                      hint: "App names only. They stay on this Mac and are deleted after 30 days.", isOn: $model.settings.recordsApps)
            if !model.activity.spans.isEmpty {
                RowDivider()
                deleteRow
            }
        }
        Button { NSApp.terminate(nil) } label: { Label("Quit Moku", systemImage: "power") }.buttonStyle(SoftButton())
    }

    /// Asks in place: a separate dialog would close the popover.
    private var deleteRow: some View {
        HStack(spacing: 14) {
            if isDeleting {
                Text("Delete all recorded apps?")
                Spacer(minLength: 0)
                Button("Cancel") { isDeleting = false }.foregroundStyle(.secondary)
                Button("Delete") { model.clearActivity(); isDeleting = false }.fontWeight(.semibold).foregroundStyle(.red)
            } else {
                Button("Delete recorded apps…") { isDeleting = true }.foregroundStyle(Color.indigoInk)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12).frame(minHeight: 38)
    }
}
