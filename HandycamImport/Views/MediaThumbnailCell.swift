import SwiftUI

struct MediaThumbnailCell: View {
    let item: MediaItem
    let isImported: Bool
    let isSelected: Bool
    let isSelecting: Bool

    @State private var thumbnail: UIImage?
    @State private var didAttemptLoad = false

    var body: some View {
        // Using Color.aspectRatio(1) as the sizing root and placing the scaledToFill Image
        // inside `.overlay` guarantees every grid cell stays strictly 1:1 square regardless
        // of the video/photo's aspect ratio (16:9, 4:3, vertical, etc.).
        Color(.secondarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity.animation(.easeInOut(duration: 0.2)))
                } else {
                    VStack(spacing: 4) {
                        Image(systemName: item.kind == .video ? "video.fill" : "photo")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        if !didAttemptLoad {
                            ProgressView()
                                .controlSize(.mini)
                        }
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if item.kind == .video {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.68)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 36)
                }
            }
            .overlay {
                VStack {
                    HStack {
                        if isImported {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white, .green)
                                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        }
                        Spacer()
                        if isSelecting {
                            selectionIndicator
                        }
                    }
                    .padding(6)

                    Spacer()

                    if item.kind == .video {
                        HStack(alignment: .bottom, spacing: 4) {
                            if item.needsConversion {
                                Text(item.formatBadge)
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(.black.opacity(0.45), in: Capsule())
                            }
                            Spacer()
                            if let duration = item.formattedDuration {
                                Text(duration)
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 5)
                    }
                }
            }
            .overlay {
                if isSelected {
                    Color.accentColor.opacity(0.22)
                        .overlay(
                            Rectangle()
                                .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        )
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .task(id: item.id) {
                guard thumbnail == nil else { return }
                let loaded = await MediaEngine.shared.thumbnail(for: item)
                didAttemptLoad = true
                withAnimation(.easeInOut(duration: 0.2)) {
                    thumbnail = loaded
                }
            }
    }

    @ViewBuilder
    private var selectionIndicator: some View {
        if isSelected {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white, Color.accentColor)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        } else {
            Circle()
                .strokeBorder(.white, lineWidth: 1.8)
                .background(Circle().fill(.black.opacity(0.22)))
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        }
    }
}
