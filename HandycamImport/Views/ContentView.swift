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
            .navigationTitle(viewModel.hasActiveSource ? viewModel.volumeName : "Handycam")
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
                        .accessibilityLabel("Cambiar orden por fecha")

                        Button(viewModel.isSelecting ? "Cancelar" : "Seleccionar") {
                            viewModel.toggleSelectionMode()
                        }
                        .fontWeight(viewModel.isSelecting ? .semibold : .regular)

                        Menu {
                            Button {
                                viewModel.openFolderPicker()
                            } label: {
                                Label("Cambiar cámara o carpeta", systemImage: "externaldrive.badge.plus")
                            }

                            Button {
                                viewModel.openLocalDocumentsFolder()
                            } label: {
                                Label("Abrir carpeta «En mi iPhone → Handycam»", systemImage: "iphone.and.arrow.forward")
                            }

                            Button {
                                viewModel.openFilePicker()
                            } label: {
                                Label("Elegir vídeos o fotos sueltos", systemImage: "doc.badge.plus")
                            }

                            Button {
                                Task { await viewModel.rescanCurrentFolder() }
                            } label: {
                                Label("Volver a escanear", systemImage: "arrow.clockwise")
                            }

                            Button {
                                viewModel.showSettings = true
                            } label: {
                                Label("Ajustes de conversión", systemImage: "slider.horizontal.3")
                            }

                            Divider()

                            Button(role: .destructive) {
                                withAnimation { viewModel.disconnectFolder() }
                            } label: {
                                Label("Desconectar cámara", systemImage: "eject")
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
        .alert("No se pudo abrir", isPresented: Binding(
            get: { viewModel.pickerErrorMessage != nil },
            set: { if !$0 { viewModel.pickerErrorMessage = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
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
                ? "Importación completada"
                : "Importación finalizada con avisos"
            var msg = summary.importedCount == 1
                ? "Se ha guardado 1 elemento en tu app Fotos con su fecha original."
                : "Se han guardado \(summary.importedCount) elementos en tu app Fotos con sus fechas originales."
            if summary.failedCount > 0 {
                msg += "\n\nNo se pudieron importar \(summary.failedCount)."
                if let err = summary.lastError {
                    msg += "\n\(err)"
                }
            }
            return Alert(
                title: Text(title),
                message: Text(msg),
                dismissButton: .default(Text("Aceptar"))
            )
        }
    }

    // MARK: - Welcome / Connect Camera State

    private var welcomeEmptyState: some View {
        ScrollView {
            VStack(spacing: 26) {
                // Hero Glass Emblem
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.accentColor.opacity(0.28), Color.indigo.opacity(0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 118, height: 118)
                        .blur(radius: 14)

                    Image(systemName: "video.badge.waveform.fill")
                        .font(.system(size: 52, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 98, height: 98)
                        .handycamGlassCard(cornerRadius: 28)
                }
                .padding(.top, 24)

                VStack(spacing: 8) {
                    Text("Importa tu Handycam")
                        .font(.title2.weight(.bold))

                    Text("Conecta tu videocámara Sony Handycam por USB, explora tus vídeos y fotos por fecha y guárdalos convertidos en la app Fotos.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                }

                // Steps Card
                VStack(alignment: .leading, spacing: 14) {
                    stepRow(
                        icon: "cable.connector",
                        title: "1. Conecta la cámara por USB",
                        subtitle: "Usa un cable USB-C o adaptador Lightning y pon la Handycam en modo «USB Connect»."
                    )
                    Divider()
                    stepRow(
                        icon: "folder.badge.plus",
                        title: "2. Selecciona el volumen de la cámara",
                        subtitle: "En el selector de Archivos, elige tu cámara (por ejemplo «NO NAME») y pulsa Abrir."
                    )
                    Divider()
                    stepRow(
                        icon: "sparkles.tv",
                        title: "3. Conversión automática a iOS",
                        subtitle: "Convierte MPEG-2 (.MPG), .MOD y AVCHD (.MTS) a H.264 desentrelazado conservando cada fecha."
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
                            Label("Elegir varios vídeos y fotos", systemImage: "photo.on.rectangle.angled")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .handycamProminentGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openSingleFilePicker()
                        } label: {
                            Label("Tocar un archivo (sin botón Abrir)", systemImage: "hand.tap.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .handycamGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openFolderPicker()
                        } label: {
                            Label("Abrir carpeta USB completa", systemImage: "externaldrive.connected.to.line.below")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .handycamGlassButton()
                        .controlSize(.large)

                        Button {
                            viewModel.openLocalDocumentsFolder()
                        } label: {
                            Label("Leer carpeta «En mi iPhone → Handycam»", systemImage: "folder.fill")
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
                                Label("Reconectar última cámara", systemImage: "arrow.clockwise")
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
        .background(
            LinearGradient(
                colors: [Color.accentColor.opacity(0.08), Color(.systemBackground), Color(.systemBackground)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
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
                // Camera summary & filter pills
                headerControls

                if viewModel.isScanning {
                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.large)
                        Text("Buscando vídeos y fotos en la cámara…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                } else if let error = viewModel.scanError {
                    ContentUnavailableView(
                        "Error al leer la cámara",
                        systemImage: "exclamationmark.triangle",
                        description: Text(error)
                    )
                    .padding(.top, 40)
                } else if viewModel.daySections.isEmpty {
                    ContentUnavailableView(
                        viewModel.items.isEmpty ? "No se encontraron archivos" : "Sin resultados en este filtro",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text(
                            viewModel.items.isEmpty
                            ? "Asegúrate de seleccionar la raíz de tu cámara USB (donde están MP_ROOT o DCIM)."
                            : "Prueba a cambiar el filtro superior a «Todos»."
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
            // Status summary pill
            HStack(spacing: 8) {
                Image(systemName: "externaldrive.fill.badge.checkmark")
                    .foregroundStyle(Color.accentColor)
                Text(viewModel.cameraHint ?? "Volumen USB conectado")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("\(viewModel.videoCount) vídeos · \(viewModel.photoCount) fotos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .handycamGlassCapsule()
            .padding(.horizontal, 16)

            // Liquid Glass Filter Bar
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
                                Label(filter.rawValue, systemImage: filter.systemImage)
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
                    Text(viewModel.isDayFullySelected(section) ? "Deseleccionar" : "Seleccionar")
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
                            Label("Vista previa", systemImage: "eye")
                        }

                        Button {
                            viewModel.importSingleItem(item)
                        } label: {
                            Label("Importar a Fotos", systemImage: "square.and.arrow.down")
                        }

                        Button {
                            if !viewModel.isSelecting {
                                viewModel.isSelecting = true
                            }
                            viewModel.toggleSelection(for: item)
                        } label: {
                            Label(
                                isSelected ? "Quitar de selección" : "Seleccionar",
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
                        Text(viewModel.selectedIDs.count == viewModel.filteredItems.count ? "Ninguno" : "Todos")
                            .font(.subheadline.weight(.semibold))
                    }
                    .handycamGlassButton()

                    Spacer()

                    Button {
                        viewModel.importSelected()
                    } label: {
                        Label(
                            viewModel.selectedIDs.isEmpty
                                ? "Selecciona elementos"
                                : "Importar (\(viewModel.selectedIDs.count))",
                            systemImage: "square.and.arrow.down.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .handycamProminentGlassButton()
                    .disabled(viewModel.selectedIDs.isEmpty)
                } else {
                    let newCount = viewModel.unimportedItems.count
                    VStack(alignment: .leading, spacing: 2) {
                        Text(newCount == 0 ? "Todo importado" : "\(newCount) nuevos por importar")
                            .font(.subheadline.weight(.semibold))
                        Text(viewModel.settings.saveToHandycamAlbum ? "Álbum «\(viewModel.settings.albumName)»" : "Fototeca principal")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        viewModel.importAllUnimported()
                    } label: {
                        Label(
                            newCount > 0 ? "Importar nuevos" : "Al día",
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
                        Text("Importando \(viewModel.importCurrentIndex) de \(viewModel.importTotalCount)")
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
                    Text("Cancelar importación")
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
