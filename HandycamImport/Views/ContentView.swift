import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var viewModel = ImportViewModel()
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var gridColumns: [GridItem] {
        let count = sizeClass == .regular ? 5 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 2), count: count)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if !viewModel.hasActiveSource {
                    welcomeEmptyState
                } else {
                    cameraLibraryView
                }

                if viewModel.isImporting {
                    importProgressOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .navigationTitle(viewModel.hasActiveSource ? viewModel.volumeName : L10n.tr("app.title"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if viewModel.hasActiveSource {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            withAnimation(.snappy) {
                                viewModel.settings.sortNewestFirst.toggle()
                            }
                        } label: {
                            Image(systemName: viewModel.settings.sortNewestFirst ? "arrow.down.circle" : "arrow.up.circle")
                        }
                        .accessibilityLabel(L10n.tr("toolbar.sort_accessibility"))

                        Button(viewModel.isSelecting ? L10n.tr("toolbar.cancel") : L10n.tr("toolbar.select")) {
                            viewModel.toggleSelectionMode()
                        }
                        .fontWeight(viewModel.isSelecting ? .semibold : .regular)

                        Menu {
                            Button {
                                viewModel.openFolderPicker()
                            } label: {
                                Label(L10n.tr("menu.change_folder"), systemImage: "externaldrive.badge.plus")
                            }

                            Button {
                                viewModel.openLocalDocumentsFolder()
                            } label: {
                                Label(L10n.tr("menu.local_folder"), systemImage: "iphone.and.arrow.forward")
                            }

                            Button {
                                viewModel.openFilePicker()
                            } label: {
                                Label(L10n.tr("menu.pick_files"), systemImage: "doc.badge.plus")
                            }

                            Button {
                                Task { await viewModel.rescanCurrentFolder() }
                            } label: {
                                Label(L10n.tr("menu.rescan"), systemImage: "arrow.clockwise")
                            }

                            Button {
                                viewModel.showSettings = true
                            } label: {
                                Label(L10n.tr("menu.settings"), systemImage: "slider.horizontal.3")
                            }

                            Divider()

                            Button(role: .destructive) {
                                withAnimation { viewModel.disconnectFolder() }
                            } label: {
                                Label(L10n.tr("menu.disconnect"), systemImage: "eject")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            viewModel.showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                    }
                }
            }
        }
        .onOpenURL { url in
            viewModel.handleIncomingURL(url)
        }
        .alert(L10n.tr("error.open_title"), isPresented: Binding(
            get: { viewModel.pickerErrorMessage != nil },
            set: { if !$0 { viewModel.pickerErrorMessage = nil } }
        )) {
            Button(L10n.tr("alert.ok"), role: .cancel) {}
        } message: {
            Text(viewModel.pickerErrorMessage ?? "")
        }
        .sheet(isPresented: $viewModel.showSettings) {
            SettingsSheet(viewModel: viewModel)
        }
        .fullScreenCover(item: $viewModel.previewItem) { item in
            MediaPreviewSheet(
                item: item,
                isImported: viewModel.importedIDs.contains(item.id),
                onImport: {
                    viewModel.importSingleItem(item)
                }
            )
        }
        .alert(item: $viewModel.importSummary) { summary in
            let title = summary.failedCount == 0
                ? L10n.tr("alert.done.title")
                : L10n.tr("alert.warn.title")
            var msg = summary.importedCount == 1
                ? L10n.tr("alert.saved.one")
                : L10n.tr("alert.saved.many", summary.importedCount)
            if summary.failedCount > 0 {
                msg += "\n\n" + L10n.tr("alert.failed.count", summary.failedCount)
                if let err = summary.lastError {
                    msg += "\n\(err)"
                }
            }
            return Alert(
                title: Text(title),
                message: Text(msg),
                dismissButton: .default(Text(L10n.tr("alert.ok")))
            )
        }
    }

    // MARK: - Welcome / Connect Camera State

    private var welcomeEmptyState: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Interactive 3D Sony Handycam DCR-SX30 (drag to spin, tap 3x for retro REC easter egg!)
                InteractiveHandycamHero()

                VStack(spacing: 8) {
                    Text(L10n.tr("welcome.title"))
                        .font(.title2.weight(.bold))

                    Text(L10n.tr("welcome.subtitle"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                }

                // Steps Card
                VStack(alignment: .leading, spacing: 14) {
                    stepRow(
                        icon: "cable.connector",
                        title: L10n.tr("step1.title"),
                        subtitle: L10n.tr("step1.subtitle")
                    )
                    Divider()
                    stepRow(
                        icon: "folder.badge.plus",
                        title: L10n.tr("step2.title"),
                        subtitle: L10n.tr("step2.subtitle")
                    )
                    Divider()
                    stepRow(
                        icon: "sparkles.tv",
                        title: L10n.tr("step3.title"),
                        subtitle: L10n.tr("step3.subtitle")
                    )
                }
                .padding(18)
                .handycamGlassCard(cornerRadius: 24)
                .padding(.horizontal, 20)

                // CTA Buttons
                HandycamGlassContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        Button {
                            viewModel.openFilePicker()
                        } label: {
                            Label(L10n.tr("btn.pick_multiple"), systemImage: "photo.on.rectangle.angled")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .handycamProminentGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openSingleFilePicker()
                        } label: {
                            Label(L10n.tr("btn.pick_single"), systemImage: "hand.tap.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .handycamGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openFolderPicker()
                        } label: {
                            Label(L10n.tr("btn.pick_folder"), systemImage: "externaldrive.connected.to.line.below")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .handycamGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openLocalDocumentsFolder()
                        } label: {
                            Label(L10n.tr("btn.open_local"), systemImage: "folder.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .handycamGlassButton()
                        .controlSize(.large)

                        if viewModel.hasSavedBookmark {
                            Button {
                                viewModel.reconnectLastFolder()
                            } label: {
                                Label(L10n.tr("btn.reconnect"), systemImage: "arrow.clockwise")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .handycamGlassButton()
                            .controlSize(.large)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 32)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
    }

    private func stepRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Connected Camera Library View

    private var cameraLibraryView: some View {
        ScrollView {
            VStack(spacing: 12) {
                headerControls

                if viewModel.isScanning {
                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.large)
                        Text(L10n.tr("status.scanning"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                } else if let error = viewModel.scanError {
                    ContentUnavailableView(
                        L10n.tr("error.scan_title"),
                        systemImage: "exclamationmark.triangle",
                        description: Text(error)
                    )
                    .padding(.top, 40)
                } else if viewModel.daySections.isEmpty {
                    ContentUnavailableView(
                        viewModel.items.isEmpty ? L10n.tr("empty.no_files.title") : L10n.tr("empty.no_filter.title"),
                        systemImage: "photo.on.rectangle.angled",
                        description: Text(
                            viewModel.items.isEmpty
                            ? L10n.tr("empty.no_files.desc")
                            : L10n.tr("empty.no_filter.desc")
                        )
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(alignment: .leading, spacing: 20, pinnedViews: []) {
                        ForEach(viewModel.daySections) { section in
                            daySectionView(section)
                        }
                    }
                }
            }
            .padding(.bottom, 110)
        }
        .refreshable {
            await viewModel.rescanCurrentFolder()
        }
        .safeAreaInset(edge: .bottom) {
            if !viewModel.items.isEmpty && !viewModel.isImporting {
                floatingImportDock
            }
        }
    }

    private var headerControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "externaldrive.fill.badge.checkmark")
                    .foregroundStyle(Color.accentColor)
                Text(viewModel.cameraHint ?? L10n.tr("status.usb_connected"))
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(L10n.tr("status.counts", viewModel.videoCount, viewModel.photoCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .handycamGlassCapsule()
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HandycamGlassContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(MediaFilter.allCases) { filter in
                            let isActive = viewModel.activeFilter == filter
                            Button {
                                withAnimation(.snappy) {
                                    viewModel.activeFilter = filter
                                }
                            } label: {
                                Label(filter.localizedTitle, systemImage: filter.systemImage)
                                    .font(.subheadline.weight(isActive ? .semibold : .medium))
                                    .foregroundStyle(isActive ? Color.white : Color.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        if isActive {
                                            Capsule().fill(Color.accentColor)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .handycamGlassCapsule(interactive: true)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func daySectionView(_ section: MediaDaySection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(section.title)
                        .font(.title3.weight(.bold))
                    Text(section.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    viewModel.toggleDaySelection(section)
                } label: {
                    Text(viewModel.isDayFullySelected(section) ? L10n.tr("day.deselect") : L10n.tr("day.select"))
                        .font(.subheadline.weight(.medium))
                }
            }
            .padding(.horizontal, 16)

            LazyVGrid(columns: gridColumns, spacing: 2) {
                ForEach(section.items) { item in
                    let isImported = viewModel.importedIDs.contains(item.id)
                    let isSelected = viewModel.selectedIDs.contains(item.id)

                    MediaThumbnailCell(
                        item: item,
                        isImported: isImported,
                        isSelected: isSelected,
                        isSelecting: viewModel.isSelecting
                    )
                    .onTapGesture {
                        if viewModel.isSelecting {
                            viewModel.toggleSelection(for: item)
                        } else {
                            viewModel.previewItem = item
                        }
                    }
                    .contextMenu {
                        Button {
                            viewModel.previewItem = item
                        } label: {
                            Label(L10n.tr("context.preview"), systemImage: "eye")
                        }

                        Button {
                            viewModel.importSingleItem(item)
                        } label: {
                            Label(L10n.tr("context.import_photos"), systemImage: "square.and.arrow.down")
                        }

                        Button {
                            if !viewModel.isSelecting {
                                viewModel.isSelecting = true
                            }
                            viewModel.toggleSelection(for: item)
                        } label: {
                            Label(
                                isSelected ? L10n.tr("context.remove_selection") : L10n.tr("context.select"),
                                systemImage: isSelected ? "checkmark.circle.badge.xmark" : "checkmark.circle"
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Floating Liquid Glass Bottom Import Dock

    private var floatingImportDock: some View {
        HandycamGlassContainer(spacing: 10) {
            HStack(spacing: 12) {
                if viewModel.isSelecting {
                    Button {
                        if viewModel.selectedIDs.count == viewModel.filteredItems.count {
                            viewModel.clearSelection()
                        } else {
                            viewModel.selectAllVisible()
                        }
                    } label: {
                        Text(viewModel.selectedIDs.count == viewModel.filteredItems.count ? L10n.tr("dock.none") : L10n.tr("dock.all"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .handycamGlassButton()

                    Spacer()

                    Button {
                        viewModel.importSelected()
                    } label: {
                        Label(
                            viewModel.selectedIDs.isEmpty
                                ? L10n.tr("dock.select_items")
                                : L10n.tr("dock.import_count", viewModel.selectedIDs.count),
                            systemImage: "square.and.arrow.down.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .handycamProminentGlassButton()
                    .disabled(viewModel.selectedIDs.isEmpty)
                } else {
                    let newCount = viewModel.unimportedItems.count
                    VStack(alignment: .leading, spacing: 2) {
                        Text(newCount == 0 ? L10n.tr("dock.all_imported") : L10n.tr("dock.new_count", newCount))
                            .font(.subheadline.weight(.semibold))
                        Text(
                            viewModel.settings.saveToHandycamAlbum
                                ? L10n.tr("dock.album_format", viewModel.settings.albumName)
                                : L10n.tr("dock.main_library")
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        viewModel.importAllUnimported()
                    } label: {
                        Label(
                            newCount > 0 ? L10n.tr("dock.import_new") : L10n.tr("dock.up_to_date"),
                            systemImage: newCount > 0 ? "square.and.arrow.down.fill" : "checkmark.circle.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .handycamProminentGlassButton()
                    .disabled(newCount == 0)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .handycamGlassCard(cornerRadius: 28)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }

    // MARK: - Floating Liquid Glass Import Progress Overlay

    private var importProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                HStack {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("progress.importing", viewModel.importCurrentIndex, viewModel.importTotalCount))
                            .font(.headline)
                        Text(viewModel.importCurrentFileName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: viewModel.importOverallProgress)
                        .progressViewStyle(.linear)
                        .tint(Color.accentColor)

                    HStack {
                        Text(viewModel.importPhaseText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int((viewModel.importOverallProgress * 100).rounded()))%")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                    }
                }

                Button(role: .cancel) {
                    viewModel.cancelImport()
                } label: {
                    Text(L10n.tr("progress.cancel"))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .handycamGlassButton()
            }
            .padding(22)
            .handycamGlassCard(cornerRadius: 28)
            .padding(.horizontal, 28)
        }
    }
}
