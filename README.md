# Handycam Import for iOS

Import videos and photos from vintage USB camcorders (such as **Sony Handycam DCR-SX30E**, DCR-SR, HDR-CX, JVC Everio, Panasonic, Canon, and SD cards) directly to your iPhone or iPad Photos library — with automatic hardware-accelerated video conversion and native **iOS 26 Liquid Glass** design.

> **Español:** App nativa de iOS para importar vídeos y fotos desde videocámaras antiguas por USB (como la Sony Handycam DCR-SX30E), convirtiendo automáticamente formatos antiguos (`.MPG`, `.MOD`, `.MTS`, `.AVI`, etc.) a H.264 + AAC compatible con la app **Fotos** de iOS, conservando las fechas originales y con diseño nativo Liquid Glass.

## Features
- **Legacy Camcorder Format Support:** Converts `.MPG` / `.MPEG` (MPEG-2 + AC-3), `.MOD`, `.TOD`, `.MTS` / `.M2TS` (AVCHD), `.AVI`, `.DV`, and `.VOB` into iOS-compatible `.mp4` using **FFmpegKit** + Apple **VideoToolbox** hardware H.264 encoding and AAC audio.
- **Deinterlacing & Aspect Ratio Fix:** Optional `yadif` deinterlacing and automatic anamorphic 16:9 / 4:3 DAR correction for interlaced 576i/480i footage.
- **Original Recording Dates Preserved:** Reads EXIF dates for photos, `.MOI` sidecars, and filesystem timestamps, grouping everything by day just like Apple's native Photos Import screen and saving each asset with its original `creationDate`.
- **Full-Screen Previews & Cached Thumbnails:** Preview photos with pinch-to-zoom and watch legacy `.MPG`/`.MTS` clips with audio before importing.
- **Native Apple Liquid Glass UI:** Built with SwiftUI using iOS 26 `glassEffect`, `GlassEffectContainer`, and layered Icon Composer (`AppIcon.icon`), with clean `.ultraThinMaterial` fallback for iOS 17–18.
- **Sideloading Friendly:** Works with Signulous, SideStore, AltStore, Sideloadly, TrollStore, and Xcode.

## Installation
1. Download `HandycamImport-v1.0.7.ipa` from the **[Releases](../../releases)** page.
2. Install it on your iPhone/iPad using **Signulous**, **SideStore**, **AltStore**, **Sideloadly**, or **TrollStore**.
3. Connect your Handycam via USB-C or Lightning-to-USB adapter, put the camera in **USB Connect** mode, and import your clips!

## Building from Source
Requires **Xcode 26+** and **XcodeGen** (`brew install xcodegen`):

```bash
git clone https://github.com/JuaneteMii/HandycamImport.git
cd HandycamImport
xcodegen generate
open HandycamImport.xcodeproj
```

Select your Apple ID in **Signing & Capabilities** and run on your iOS device.

## License
MIT License — see [LICENSE](LICENSE).
