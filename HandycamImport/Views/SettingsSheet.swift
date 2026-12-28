import SwiftUI

struct SettingsSheet: View {
    @Bindable var viewModel: ImportViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirm = false
    @State private var cacheCleared = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(L10n.tr("settings.deinterlace"), isOn: $viewModel.settings.deinterlace)
                    Toggle(L10n.tr("settings.aspect"), isOn: $viewModel.settings.fixAnamorphicAspect)

                    Picker(L10n.tr("settings.quality"), selection: $viewModel.settings.quality) {
                        ForEach(VideoQualityPreset.allCases) { preset in
                            Text(preset.localizedTitle).tag(preset)
                        }
                    }
                } header: {
                    Text(L10n.tr("settings.section.video"))
                } footer: {
                    Text(L10n.tr("settings.video_footer", viewModel.settings.quality.descriptionText))
                }

                Section {
                    Toggle(L10n.tr("settings.save_album"), isOn: $viewModel.settings.saveToHandycamAlbum)
                    if viewModel.settings.saveToHandycamAlbum {
                        HStack {
                            Text(L10n.tr("settings.album_name"))
                            Spacer()
                            TextField("Handycam", text: $viewModel.settings.albumName)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(L10n.tr("settings.section.photos"))
                } footer: {
                    Text(L10n.tr("settings.photos_footer"))
                }

                Section {
                    Button {
                        Task {
                            await MediaEngine.shared.clearPreviewCache()
                            cacheCleared = true
                        }
                    } label: {
                        HStack {
                            Label(L10n.tr("settings.clear_cache"), systemImage: "trash")
                            Spacer()
                            if cacheCleared {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.green)
                            }
                        }
                    }

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label(L10n.tr("settings.reset_history"), systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text(L10n.tr("settings.section.storage"))
                } footer: {
                    Text(L10n.tr("settings.storage_footer"))
                }

                Section(L10n.tr("settings.section.formats")) {
                    LabeledContent(L10n.tr("settings.legacy_videos"), value: "MPG, MPEG, MOD, TOD, MTS, M2TS, AVI, DV, VOB")
                    LabeledContent(L10n.tr("settings.native_videos"), value: "MP4, MOV, M4V")
                    LabeledContent(L10n.tr("settings.photos"), value: "JPG, HEIC, PNG, TIFF")
                    LabeledContent(L10n.tr("settings.ios_output"), value: "H.264 (VideoToolbox) + AAC")
                }
            }
            .navigationTitle(L10n.tr("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("settings.done")) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                L10n.tr("settings.reset_confirm"),
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button(L10n.tr("settings.reset_action"), role: .destructive) {
                    viewModel.resetImportHistory()
                }
                Button(L10n.tr("toolbar.cancel"), role: .cancel) {}
            }
        }
    }
}
