import SwiftUI

struct LibraryView: View {
    var clips: [Clip] = []
    var reveal: (Clip) -> Void = { _ in }
    var play: (Clip) -> Void = { _ in }
    var export: (Clip, ClipExportPreset) -> Void = { _, _ in }
    var share: (Clip) -> Void = { _ in }
    var delete: (Clip) -> Void = { _ in }
    var edit: (Clip) -> Void = { _ in }
    var toggleStar: (Clip) -> Void = { _ in }
    var updateMetadata: (Clip, String?, [String]) -> Void = { _, _, _ in }
    var isBusy = false

    @State private var search = ""
    @State private var selectedGame: String?
    @State private var starredOnly = false
    @State private var dateFilter = LibraryDateFilter.all
    @State private var metadataClip: Clip?

    private var filteredClips: [Clip] {
        ClipLibraryQuery.filter(
            clips,
            search: search,
            filter: ClipLibraryFilter(
                gameName: selectedGame,
                starredOnly: starredOnly,
                dateInterval: dateFilter.interval
            )
        )
    }

    private var gameNames: [String] {
        Array(Set(clips.map(\.gameName))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Library")
                        .font(CapType.title)
                        .foregroundStyle(CyberTheme.text)
                    Spacer()
                    Text("\(clips.count) saved")
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.muted)
                }

                HStack(spacing: 10) {
                    TextField("Search clips", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Search clips")

                    Menu {
                        Toggle("Starred only", isOn: $starredOnly)
                        Picker("Game", selection: $selectedGame) {
                            Text("All games").tag(nil as String?)
                            ForEach(gameNames, id: \.self) { game in
                                Text(game).tag(Optional(game))
                            }
                        }
                        Picker("Date", selection: $dateFilter) {
                            ForEach(LibraryDateFilter.allCases) { filter in
                                Text(filter.rawValue).tag(filter)
                            }
                        }
                        Divider()
                        Button("Clear filters") {
                            selectedGame = nil
                            starredOnly = false
                            dateFilter = .all
                        }
                    } label: {
                        Label("Filter", systemImage: "line.3.horizontal.decrease")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                if clips.isEmpty {
                    Text("Start capture, then press your save hotkey to keep the last few seconds.")
                        .font(CapType.body)
                        .foregroundStyle(CyberTheme.muted)
                        .padding(.top, 24)
                } else if filteredClips.isEmpty {
                    Text("No clips match. Try another search or clear the filters.")
                        .font(CapType.body)
                        .foregroundStyle(CyberTheme.muted)
                        .padding(.top, 24)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 14)], spacing: 14) {
                        ForEach(filteredClips) { clip in
                            LibraryClipRow(
                                clip: clip,
                                reveal: reveal,
                                play: play,
                                export: export,
                                share: share,
                                delete: delete,
                                edit: edit,
                                toggleStar: toggleStar,
                                editMetadata: { metadataClip = $0 }
                            )
                            .disabled(isBusy)
                        }
                    }
                }
            }
            .padding(24)
        }
        .sheet(item: $metadataClip) { clip in
            ClipMetadataEditor(clip: clip) { title, tags in
                updateMetadata(clip, title, tags)
            }
        }
    }
}

/// One clip as a card: the thumbnail leads, with its length on the frame and the details underneath.
struct LibraryClipRow: View {
    var clip: Clip
    var reveal: (Clip) -> Void
    var play: (Clip) -> Void
    var export: (Clip, ClipExportPreset) -> Void
    var share: (Clip) -> Void
    var delete: (Clip) -> Void
    var edit: (Clip) -> Void = { _ in }
    var toggleStar: (Clip) -> Void = { _ in }
    var editMetadata: (Clip) -> Void = { _ in }
    @State private var confirmsDelete = false
    @State private var thumbnailImage: NSImage?
    @State private var fileSizeDescription = "Checking size"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rectangle()
                .fill(CyberTheme.panelRaised)
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay { thumbnail }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(CyberTheme.text.opacity(0.07), lineWidth: 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    Text("\(clip.durationSeconds)s")
                        .font(CapType.number(11))
                        .foregroundStyle(CyberTheme.text)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(CyberTheme.void.opacity(0.85)))
                        .padding(6)
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(clip.title ?? clip.sourceAppName ?? clip.gameName)
                    .font(CapType.headline)
                    .foregroundStyle(CyberTheme.text)
                    .lineLimit(1)
                Text(clip.gameName)
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
                    .lineLimit(1)
                Text(Self.dateFormatter.string(from: clip.capturedAt))
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
                HStack(spacing: 8) {
                    Text(fileSizeDescription)
                    Text(clip.presetName)
                }
                .font(CapType.caption)
                .foregroundStyle(CyberTheme.muted)
                if !clip.tags.isEmpty {
                    Text(clip.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(CapType.caption)
                        .foregroundStyle(CyberTheme.red.opacity(0.78))
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                Button { toggleStar(clip) } label: {
                    Image(systemName: clip.isStarred == true ? "star.fill" : "star")
                        .foregroundStyle(CyberTheme.red)
                }
                .buttonStyle(CyberButtonStyle(tone: .ghost))
                .help("Star protects this clip from automatic cleanup")
                .accessibilityLabel(clip.isStarred == true ? "Unstar clip" : "Star clip")

                Button {
                    performPlay()
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(CyberButtonStyle(tone: .secondary))
                .help("Play clip")

                Button {
                    performReveal()
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(CyberButtonStyle(tone: .ghost))
                .help("Reveal in Finder")

                Spacer(minLength: 0)

                Menu {
                    Button("Rename & edit tags…", systemImage: "tag") { editMetadata(clip) }
                    Button("Trim & mix audio…") { edit(clip) }
                    if let logURL = clip.processLogURL {
                        Button("Reveal process log") { NSWorkspace.shared.activateFileViewerSelecting([logURL]) }
                    }
                    Menu("Export clip", systemImage: "square.and.arrow.down") {
                        ForEach(ClipExportPreset.allCases) { preset in
                            Button(preset.displayName) { performExport(preset) }
                        }
                    }
                    Button("Share clip", systemImage: "square.and.arrow.up") { performShare() }
                    Divider()
                    Button("Delete clip", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 24, height: 30)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More clip actions")
                .help("Export, share, or delete clip")
            }
        }
        .padding(12)
        .padding(.top, ThemePreferences.shared.isWorkshop ? 8 : 0)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CyberTheme.panel)
                .overlay(alignment: .top) { WorkshopSnowCap() }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(CyberTheme.text.opacity(0.07), lineWidth: 1)
                )
        )
        .confirmationDialog("Delete this clip?", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive) {
                performDelete()
            }
        }
        .task(id: clip.thumbnailURL) {
            await loadThumbnail()
        }
        .task(id: clip.clipURL) {
            fileSizeDescription = await ClipPreviewLoader.fileSizeDescription(for: clip.clipURL)
        }
    }

    func performPlay() {
        play(clip)
    }

    func performReveal() {
        reveal(clip)
    }

    func performExport(_ preset: ClipExportPreset = .original) {
        export(clip, preset)
    }

    func performShare() {
        share(clip)
    }

    func performDelete() {
        delete(clip)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let image = thumbnailImage {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: "film")
                .font(CapType.title)
                .foregroundStyle(CyberTheme.red.opacity(0.74))
        }
    }

    @MainActor
    private func loadThumbnail() async {
        guard let data = await ClipPreviewLoader.thumbnailData(at: clip.thumbnailURL) else {
            thumbnailImage = nil
            return
        }
        thumbnailImage = NSImage(data: data)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}

private enum LibraryDateFilter: String, CaseIterable, Identifiable {
    case all = "Any date"
    case today = "Today"
    case sevenDays = "Last 7 days"

    var id: Self { self }

    var interval: DateInterval? {
        let now = Date()
        switch self {
        case .all:
            return nil
        case .today:
            return Calendar.current.dateInterval(of: .day, for: now)
        case .sevenDays:
            guard let start = Calendar.current.date(byAdding: .day, value: -7, to: now) else { return nil }
            return DateInterval(start: start, end: now)
        }
    }
}
