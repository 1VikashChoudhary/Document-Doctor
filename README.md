<div align="center">

  <img src="asset/icon.png" alt="Document Doctor Icon" width="120" height="120" style="border-radius: 24px; box-shadow: 0 8px 24px rgba(0,0,0,0.12);" />

  # Document Doctor
  ### Offline AI Document Scanner, PDF Repair & Batch Image Studio

  [![Flutter Version](https://img.shields.io/badge/Flutter-3.44.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
  [![Dart Version](https://img.shields.io/badge/Dart-3.12.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
  [![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS-4CAF50)](https://flutter.dev/multi-platform)
  [![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20Riverpod%202.x-FF6F00)](#architecture)
  [![Offline First](https://img.shields.io/badge/Security-100%25%20Offline%20%26%20Private-2E7D32)](#security--privacy)
  [![Tests](https://img.shields.io/badge/Tests-100%20Passing-brightgreen)](test/)

  <p align="center">
    A high-performance, production-ready desktop and mobile suite for converting images to PDF with <b>strict target file-size optimization</b>, batch format conversion, Lanczos/Bicubic resizing, compression, and comprehensive PDF manipulation.
  </p>

</div>

---

## 📸 Application Preview

<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/6af77a2f-575b-4d2d-8cc2-cc7856e34916" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/5ad515f3-6f59-43f2-b309-dea76eb99bf5" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/32e82b69-be15-4196-b893-6881c703a91c" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/2e11db77-5851-459e-a82e-7e8963ce4a4f" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/67baf350-85d8-42d3-b813-770f22224e43" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/5aa429cd-90a6-4f82-b697-99ab4bec8865" />
<img width="1266" height="793" alt="image" src="https://github.com/user-attachments/assets/4d3b3241-51c1-4d0b-8b3f-c95d1577b472" />


---

## 🌟 Core Modules & Capabilities

```mermaid
graph LR
    Input[Input Images / Documents] --> Engine[Isolate Processing Engine]
    Engine --> Mod1[Image to PDF + Target-Size Optimizer]
    Engine --> Mod2[Batch Format Converter]
    Engine --> Mod3[High-Fidelity Resizer]
    Engine --> Mod4[Iterative Compressor]
    Engine --> Mod5[PDF Tools Suite]
    Mod1 --> Out[Verified Local Output Files]
    Mod2 --> Out
    Mod3 --> Out
    Mod4 --> Out
    Mod5 --> Out
```

### 1. 📄 Image to PDF Studio
- **Multi-File & Folder Ingestion**: Select dozens of files simultaneously, drop folders, or drag-and-drop on desktop.
- **Page Layout Customization**:
  - **Standard Paper Formats**: A4, A3, A5, US Letter, Legal, or Fit to Image Dimensions.
  - **Orientation Modes**: Portrait, Landscape, Automatic (intelligently matches each page's aspect ratio).
  - **Margins**: None (0 pt), Small (12 pt), Normal (24 pt), Large (36 pt).
  - **Images Per Page**: 1, 2, 4 (2×2 grid), or 6 (2×3 grid).
  - **Fitting**: Contain (preserve aspect ratio), Cover (fill page bounds), or Stretch.
- **Page Management**: Interactive drag-and-drop page reordering, per-page 90°/180°/270° rotation, and instant high-res inspector.
- **Document Metadata**: Add Title, Author, Subject, and Keywords. Optional running page numbers and grayscale conversions.
- **Live Preview & Direct Sharing**: Built-in PDF reader with native print, export, and system share sheet integration.

---

### 2. ⚡ Strict Target File-Size PDF Optimizer
Unlike generic PDF tools that guess compression quality, **Document Doctor guarantees strict adherence to your maximum file size budget**:

* **Mathematical Binary Search Convergence**: Runs in dedicated background Dart isolates (`compute(...)`). It iteratively computes the optimal image downscaling factor ($0.2\times$ to $1.0\times$) and JPEG encoding quality ($15\%$ to $92\%$).
* **Disk-Verified Measurement**: Flushes and measures the actual serialized PDF byte stream on disk. It **never** reports success based on memory estimations.
* **Non-Inflation Protection**: If input images are already below the target size budget, the optimizer preserves original fidelity without unnecessary re-compression or file inflation.
* **Detailed Metric Audit**: Reports initial total size, final disk size, byte reduction percentage, and processing duration.

---

### 3. 🔄 Batch Image Format Converter
- **Cross-Format Conversion**: Seamlessly convert between **JPG, JPEG, PNG, WEBP, BMP, TIFF, and GIF**.
- **Format-Specific Knobs**:
  - **JPEG**: Adjustable quality slider (10–100%) and automatic alpha channel background flattening.
  - **PNG**: Compression levels (0–9) and transparency preservation.
  - **WEBP**: Switchable Lossy vs. Lossless encoding modes with quality adjustments.
  - **TIFF & BMP**: True 24-bit/32-bit bitmap encoding.
- **Batch Processing**: Configurable naming prefixes, suffixes, and automatic collision protection.

---

### 4. 📐 High-Precision Image Resizer
- **Sizing Modes**:
  - Exact Width & Height in pixels
  - Percentage scaling (10% to 500%)
  - Longest side / Shortest side bounding
  - Target Megapixels limit
- **Standard Presets**:
  - Desktop / Web: 720p HD, 1080p Full HD, 4K UHD, 64×64, 128×128, 256×256, 512×512, 1024×1024
  - Social & Document: Instagram Square (1080×1080), Story (1080×1920), Portrait (1080×1350), Passport Photo, ID Photo
- **Resampling Algorithms**: Lanczos (high fidelity), Bicubic interpolation, Bilinear, Nearest Neighbor.
- **Edge Sharpening**: Post-downscale unsharp mask filter to restore crisp text and edge definition.
- **Aspect Ratio Locking**: Proportional auto-calculation when either width or height changes.

---

### 5. 🗜️ Image Compressor
- **Strict Size Guarantee**: Compress single images or batch folders to meet an exact target size (KB or MB).
- **Quality Mode**: Direct fine-grained compression slider with optional downscale factor.
- **Privacy & Stripping**: Automatically strips heavy EXIF, geolocation, and camera metadata tags for smaller file size and enhanced privacy.

---

### 6. 🛠️ PDF Tools Suite
A comprehensive toolkit for managing existing PDF documents:

| Tool | Capability |
| :--- | :--- |
| **Merge PDFs** | Combine multiple arbitrary PDF files into a single unified document |
| **Split PDF** | Extract every page into standalone single-page PDF files |
| **Extract Pages** | Export specific page selections or ranges (e.g. `1, 3, 5-8`) |
| **Rotate Pages** | Rotate all or specific document pages (90°, 180°, 270°) |
| **Remove Pages** | Delete unneeded pages while preserving document integrity |
| **Add Page Numbers** | Stamp dynamic footer page numbering with configurable positioning |
| **Watermark** | Overlay diagonal text watermarks with customizable opacity |
| **Password Protect** | Encrypt PDFs with standard user password protection |
| **Decrypt PDF** | Remove password restrictions from authorized documents |
| **Inspect Metadata** | View document title, author, producer, page count, and byte size |

---

### 7. 📜 Persistent Audit History
- Every conversion, resize, compression, and PDF tool operation is automatically recorded locally to an offline JSON database.
- One-click actions to open output files, reveal enclosing folders in Explorer / Finder, or trigger the native system share sheet.
- Export formatted audit logs as plain text.

---

## 🏛️ Architecture & Clean Design

Document Doctor follows **Clean Architecture** with a feature-first modular folder layout:

```
lib/
├── core/
│   ├── constants/       # App constants, formats, presets
│   ├── errors/          # Typed failure domain models
│   ├── models/          # Shared domain models (AppImageFile)
│   ├── services/        # FileService (file_picker, path_provider, share_plus)
│   ├── theme/           # Premium dark & light theme palettes
│   └── utils/           # ImageUtils, FileUtils, FormatConverters
└── features/
    ├── batch_engine/    # Multi-task queue & concurrent processor
    ├── common/          # Reusable widgets (AppCard, DropTargetZone, MetricBadge, AppScaffold)
    ├── dashboard/       # Executive summary, quick actions, statistics
    ├── history/         # Persistent JSON history database & viewer
    ├── image_compressor/# Target-size & quality image compression
    ├── image_converter/ # Multi-format image transcoder
    ├── image_resizer/   # Lanczos/Bicubic dimension transformation
    ├── image_to_pdf/    # Multi-page PDF studio & iterative optimizer
    ├── pdf_tools/       # Merge, split, watermark, encrypt, numbering
    └── settings/        # ThemeMode, default directories, preferences
```

### Key Technical Pillars
* **State Management**: Modern Riverpod 2.x using `Notifier` and `NotifierProvider`.
* **Asynchronous Isolation**: Heavy image decoding, bicubic scaling, and PDF serialization are dispatched to background worker isolates using Flutter `compute(...)`, ensuring the UI never stutters or drops frames.
* **100% Offline-First**: Zero telemetry, zero analytics, zero external network calls. All data stays strictly on your physical machine.

---

## 📦 Build & Installation

### Prerequisites
* Flutter SDK `^3.24.0` (Dart `^3.5.0`)
* Desktop development toolchains:
  * **Windows**: Visual Studio 2022 (Desktop development with C++)
  * **macOS**: Xcode & Command Line Tools
  * **Linux**: `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`
  * **Android**: Android Studio & Android SDK 34+

```bash
# Clone the repository
git clone https://github.com/1VikashChoudhary/Document-Doctor.git
cd Document-Doctor

# Install dependencies
flutter pub get
```

### Windows Desktop Release
```bash
flutter build windows --release
```
The compiled native executable will be generated at:
`build/windows/x64/runner/Release/DocumentDoctor.exe`

### Android Release APK
```bash
flutter build apk --release
```
Output APK:
`build/app/outputs/flutter-apk/DocumentDoctor-release.apk` (and `app-release.apk`)

### Android App Bundle (AAB for Google Play)
```bash
flutter build appbundle --release
```
Output AAB:
`build/app/outputs/bundle/release/DocumentDoctor-release.aab` (and `app-release.aab`)

### Linux Desktop Release
```bash
flutter build linux --release
```

### macOS Desktop Release
```bash
flutter build macos --release
```

---

## 🧪 Automated Test Verification

Run the comprehensive test suite:

```bash
flutter test
```

All 9 test suites execute locally with 0 failures:
- `test/pdf_optimizer_test.dart`: Validates iterative target-size convergence and strict byte limits.
- `test/converter_test.dart`: Verifies lossy/lossless conversions across PNG, JPG, WEBP, BMP, TIFF, GIF.
- `test/resizer_test.dart`: Verifies exact pixel dimensions, aspect ratio locking, and post-sharpening.
- `test/compressor_test.dart`: Verifies iterative target file size compression.
- `test/pdf_tools_test.dart`: Verifies PDF merging, page numbering, watermarking, encryption, decryption, and metadata inspection.
- `test/formats_test.dart`: Verifies multi-format image decoding and encoding.
- `test/smoke_test.dart`: Smoke tests for PDF and image engine integrations.
- `test/widget_test.dart`: UI rendering and dashboard component verification.

---

## 🔒 Security & Privacy

* **Local-Only Processing**: Images and documents never leave your device.
* **Permissions**: Strictly requests local storage read/write permissions where required.
* **Temporary Files**: Output staging and isolate scratch files are created in platform-sanctioned cache directories and cleaned up immediately upon completion.

---

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
