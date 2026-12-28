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
                    Toggle("Desentrelazar vídeos (yadif)", isOn: $viewModel.settings.deinterlace)
                    Toggle("Corregir proporción 16:9 / 4:3", isOn: $viewModel.settings.fixAnamorphicAspect)

                    Picker("Calidad de conversión", selection: $viewModel.settings.quality) {
                        ForEach(VideoQualityPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                } header: {
                    Text("Conversión de vídeo Handycam")
                } footer: {
                    Text("\(viewModel.settings.quality.descriptionText). El desentrelazado y la corrección de aspecto son recomendables para cámaras Sony DCR-SX / SR en MPEG-2 (576i/480i).")
                }

                Section {
                    Toggle("Guardar en un álbum de Fotos", isOn: $viewModel.settings.saveToHandycamAlbum)
                    if viewModel.settings.saveToHandycamAlbum {
                        HStack {
                            Text("Nombre del álbum")
                            Spacer()
                            TextField("Handycam", text: $viewModel.settings.albumName)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("App Fotos")
                } footer: {
                    Text("Todos los vídeos y fotos conservan su fecha original de grabación al importarse.")
                }

                Section {
                    Button {
                        Task {
                            await MediaEngine.shared.clearPreviewCache()
                            cacheCleared = true
                        }
                    } label: {
                        HStack {
                            Label("Limpiar caché de vistas previas", systemImage: "trash")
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
                        Label("Restablecer historial de importados", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Almacenamiento e historial")
                } footer: {
                    Text("Restablecer el historial solo quita las marcas verdes de «Importado»; no borra nada de Fotos ni de tu cámara.")
                }

                Section("Formatos compatibles") {
                    LabeledContent("Vídeos antiguos", value: "MPG, MPEG, MOD, TOD, MTS, M2TS, AVI, DV, VOB")
                    LabeledContent("Vídeos nativos", value: "MP4, MOV, M4V")
                    LabeledContent("Fotos", value: "JPG, HEIC, PNG, TIFF")
                    LabeledContent("Salida iOS", value: "H.264 (VideoToolbox) + AAC")
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                "¿Restablecer marcas de importados?",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("Restablecer", role: .destructive) {
                    viewModel.resetImportHistory()
                }
                Button("Cancelar", role: .cancel) {}
            }
        }
    }
}
