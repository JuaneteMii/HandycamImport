import SwiftUI
import AVKit

struct MediaPreviewSheet: View {
    let item: MediaItem
    let isImported: Bool
    let onImport: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var photoImage: UIImage?
    @State private var zoomScale: CGFloat = 1.0
    @State private var player: AVPlayer?
    @State private var isPreparingVideo = false
    @State private var previewProgress: Double = 0
    @State private var previewError: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                switch item.kind {
                case .photo:
                    photoPreviewContent
                case .video:
                    videoPreviewContent
                }

                // Floating Liquid Glass bottom bar
                VStack {
                    Spacer()
                    bottomMetadataDock
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(formattedFullDate(item.creationDate))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(item.fileName)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .handycamGlassCapsule()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                    }
                    .handycamGlassButton()
                    .tint(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: item.id) {
            if item.kind == .photo {
                await loadFullPhoto()
            } else {
                await loadVideoPlayer()
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    @ViewBuilder
    private var photoPreviewContent: some View {
        if let photoImage {
            Image(uiImage: photoImage)
                .resizable()
                .scaledToFit()
                .scaleEffect(zoomScale)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            zoomScale = min(max(value.magnification, 1.0), 4.0)
                        }
                        .onEnded { _ in
                            if zoomScale < 1.1 {
                                withAnimation(.spring) { zoomScale = 1.0 }
                            }
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring) {
                        zoomScale = zoomScale > 1.2 ? 1.0 : 2.5
                    }
                }
        } else {
            ProgressView(L10n.tr("preview.loading_photo"))
                .tint(.white)
                .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private var videoPreviewContent: some View {
        if let player {
            VideoPlayer(player: player)
                .ignoresSafeArea(edges: .horizontal)
                .padding(.bottom, 96)
        } else if let previewError {
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.yellow)
                Text(L10n.tr("preview.error_title"))
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(previewError)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        } else {
            VStack(spacing: 16) {
                ProgressView(value: previewProgress > 0 ? previewProgress : nil)
                    .progressViewStyle(.linear)
                    .frame(width: 200)
                    .tint(.white)

                VStack(spacing: 4) {
                    Text(item.needsConversion ? L10n.tr("preview.preparing_legacy", item.formatBadge) : L10n.tr("preview.loading_video"))
                        .font(.headline)
                        .foregroundStyle(.white)
                    if item.needsConversion {
                        Text(L10n.tr("preview.hw_subtitle"))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .padding(24)
            .handycamGlassCard(cornerRadius: 24)
            .padding(.horizontal, 28)
        }
    }

    private var bottomMetadataDock: some View {
        HandycamGlassContainer(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.formatBadge)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.18), in: Capsule())

                        if let res = item.resolution {
                            Text(res)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if let codec = item.videoCodec {
                            Text(codec)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    Text([item.formattedDuration, item.formattedSize].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                }

                Spacer()

                if isImported {
                    Label(L10n.tr("preview.imported"), systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .handycamGlassCapsule()
                } else {
                    Button {
                        dismiss()
                        onImport()
                    } label: {
                        Label(L10n.tr("preview.import"), systemImage: "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                    }
                    .handycamProminentGlassButton()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .handycamGlassCard(cornerRadius: 24)
        }
    }

    private func loadFullPhoto() async {
        let url = item.url
        let loaded = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil as UIImage? }
            return UIImage(data: data)
        }.value
        photoImage = loaded
    }

    private func loadVideoPlayer() async {
        isPreparingVideo = true
        previewError = nil
        do {
            let playableURL = try await MediaEngine.shared.preparePreviewURL(for: item) { prog in
                Task { @MainActor in
                    previewProgress = prog
                }
            }
            let avPlayer = AVPlayer(url: playableURL)
            player = avPlayer
            isPreparingVideo = false
            avPlayer.play()
        } catch {
            isPreparingVideo = false
            previewError = error.localizedDescription
        }
    }

    private func formattedFullDate(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale.current
        df.dateStyle = .medium
        df.timeStyle = .short
        return df.string(from: date)
    }
}
