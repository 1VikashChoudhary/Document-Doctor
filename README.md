<div align="center">

  <img src="asset/icon.png" alt="Document Doctor Icon" width="124" height="124" style="border-radius: 26px; box-shadow: 0 10px 28px rgba(0,0,0,0.18);" />

  # Document Doctor
  ### Commercial-Grade AI Document Scanner, PDF Toolkit & Biometric Image Studio

  [![Flutter Version](https://img.shields.io/badge/Flutter-3.44.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
  [![Dart Version](https://img.shields.io/badge/Dart-3.12.0-0175C2?logo=dart&logoColor=white)](https://dart.dev)
  [![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS-4CAF50)](https://flutter.dev/multi-platform)
  [![Architecture](https://img.shields.io/badge/Architecture-Clean%20%2B%20Riverpod%203.x-FF6F00)](#architecture)
  [![Security](https://img.shields.io/badge/Security-100%25%20Offline%20%26%20Private-2E7D32)](#security--privacy)
  [![Tests](https://img.shields.io/badge/Tests-106%20Passing-brightgreen)](test/)
  [![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

  <p align="center">
    A high-performance, studio-grade desktop and mobile application for <b>real-time AI document edge scanning</b>, <b>strict target file-size PDF engineering</b>, <b>biometric passport/ID photo generation</b>, <b>digital signatures</b>, and a comprehensive <b>15+ PDF manipulation suite</b> — 100% offline with zero cloud telemetry.
  </p>

</div>

---

## 📸 Application Preview
<img width="365" height="812" alt="Screenshot_20261103-070704_Document Doctor" src="https://github.com/user-attachments/assets/00da2260-8615-4fa9-98e7-afa487cf1c6d" />
<img width="365" height="812" alt="Screenshot_20261103-070657_Document Doctor" src="https://github.com/user-attachments/assets/6b9a7a08-9cce-4867-b643-5f17bfffc827" />
<img width="365" height="812" alt="Screenshot_20261103-070711_Document Doctor" src="https://github.com/user-attachments/assets/9a519ffb-160b-495a-88e3-2e4c5aa8485f" />
<img width="365" height="812" alt="Screenshot_20261103-070723_Document Doctor" src="https://github.com/user-attachments/assets/a061bd07-9056-432a-abe4-8cfe0f206c42" />
<img width="365" height="812" alt="Screenshot_20261103-070716_Document Doctor" src="https://github.com/user-attachments/assets/f35d8c55-c42c-4470-ab62-46b33ccdef65" />
<img width="365" height="812" alt="Screenshot_20261103-070730_Document Doctor" src="https://github.com/user-attachments/assets/7ddbebbc-086c-44a7-9918-c177c103af8b" />
<img width="365" height="812" alt="Screenshot_20261103-070741_Document Doctor" src="https://github.com/user-attachments/assets/1592e58e-de9b-49be-a67d-9644ad77302f" />
<img width="365" height="812" alt="Screenshot_20261103-070809_Document Doctor" src="https://github.com/user-attachments/assets/63375652-5ea5-4e29-ba3a-882ad45b52cc" />
<img width="365" height="812" alt="Screenshot_20261103-070756_Document Doctor" src="https://github.com/user-attachments/assets/5c6163d8-b381-4fea-a62b-6c886a0a08ec" />


<img width="1266" height="793" alt="Document Doctor Studio Overview" src="https://github.com/user-attachments/assets/0dadf2a0-5619-459f-8859-d9fa67ff971f" />
<img width="1266" height="793" alt="Document Scanner & Deskew" src="https://github.com/user-attachments/assets/12f267aa-0792-414c-8eb1-7a19555fb46c" />
<img width="1266" height="793" alt="Target File Size PDF Optimizer" src="https://github.com/user-attachments/assets/7772e1b0-46a9-4995-bbfa-e1afbcb1e9e4" />
<img width="1266" height="793" alt="Biometric Passport Photo Studio" src="https://github.com/user-attachments/assets/85e7b701-96af-4fe2-a296-8ea96a4e24ec" />
<img width="1266" height="793" alt="Screenshot 2026-11-03 071335" src="https://github.com/user-attachments/assets/84844be2-d796-4472-9cf6-91730ab09135" />
<img width="1266" height="793" alt="Screenshot 2026-11-03 071316" src="https://github.com/user-attachments/assets/bc1228c9-1289-4244-b16a-525a129a8e28" />

<img width="1266" height="793" alt="Screenshot 2026-11-03 071308" src="https://github.com/user-attachments/assets/35569c04-d1e6-410a-b56a-f0e5f7e8d9a3" />

<img width="1266" height="793" alt="Document Doctor Studio Overview" src="https://github.com/user-attachments/assets/6af77a2f-575b-4d2d-8cc2-cc7856e34916" />
<img width="1266" height="793" alt="Document Scanner & Deskew" src="https://github.com/user-attachments/assets/5ad515f3-6f59-43f2-b309-dea76eb99bf5" />
<img width="1266" height="793" alt="Target File Size PDF Optimizer" src="https://github.com/user-attachments/assets/32e82b69-be15-4196-b893-6881c703a91c" />
<img width="1266" height="793" alt="Biometric Passport Photo Studio" src="https://github.com/user-attachments/assets/2e11db77-5851-459e-a82e-7e8963ce4a4f" />
<img width="1266" height="793" alt="Batch Image Converter" src="https://github.com/user-attachments/assets/67baf350-85d8-42d3-b813-770f22224e43" />
<img width="1266" height="793" alt="Image Resizer & Compressor" src="https://github.com/user-attachments/assets/5aa429cd-90a6-4f82-b697-99ab4bec8865" />
<img width="1266" height="793" alt="15+ PDF Tools & History" src="https://github.com/user-attachments/assets/4d3b3241-51c1-4d0b-8b3f-c95d1577b472" />

---

## 🌟 Core Modules & Capabilities

```mermaid
graph TD
    Input[Input Images / Documents / Camera] --> Engine[Background Isolate Processing Engine]
    Engine --> Mod1[AI Smart Document Scanner & Deskew Studio]
    Engine --> Mod2[Image to PDF + Target-Size Optimizer]
    Engine --> Mod3[Biometric Passport & ID Photo Studio]
    Engine --> Mod4[Batch Image Converter & Resizer]
    Engine --> Mod5[Digital Signature & Bates Numbering]
    Engine --> Mod6[15+ Offline PDF Tools Suite]
    Mod1 --> Out[Verified Local Output Files]
    Mod2 --> Out
    Mod3 --> Out
    Mod4 --> Out
    Mod5 --> Out
    Mod6 --> Out
```

### 1. 📷 AI Smart Camera Scanner & Perspective Deskew Studio
- **Full Sensor Native FOV (Zero Cropping)**: Queries native `ResolutionPreset.max` on physical 4:3 sensors (12MP+ full resolution), providing 33% wider horizontal FOV without 16:9 video letterboxing.
- **Dedicated Uncropped Studio Viewfinder**: 100% visible sensor stage between Top Glass HUD and Bottom Camera Dock with optical zoom controls (`0.6×` ultra-wide, `1×`, `1.5×`, `2×`, multi-back-camera switching, and smooth pinch-to-zoom).
- **Sub-Pixel Edge Detection & Close-Up Snapping**:
  - Background isolate Hough Transform edge detector running at 30+ FPS (`12–14 ms/frame`).
  - Boundary-clamped exterior contrast verification allowing documents held close (`95%+` frame fill) to detect and auto-capture without requiring wide desk margins.
  - 60 FPS smoothed quad overlay with steady-hand countdown arc and automatic hands-free shutter capture.
  - Multi-page continuous batch scanning with intelligent page-flip scene guard.
- **Precision Interactive Quad Crop Canvas**: 4 corner handles + 4 midpoint edge handles + realtime 2× precision loupe with crosshair reticle.
- **Catmull-Rom Bicubic Homography Warp**: Closed-form $3\times3$ projective matrix mapping with sub-pixel bicubic resampling up to 4800px.
- **Studio Document Mastering Filters**:
  - **Magic Color**: Continuous $C^1$ whitening curve with zero banding, uneven shadow removal, lamp cast neutralization, and ink deepening.
  - **Color Pro**: Illumination leveling that preserves authentic pastel tints for ID cards, driver licenses, and certificates.
  - **B&W Clean**: High-contrast shadow-free laser monochrome for contracts and invoices.
  - **Grayscale**: Illumination-balanced smooth photographic tonal reproduction.
  - **Edge-Gated Micro-Sharpening**: Enhances fine 7pt–10pt typography without amplifying paper grain or introducing halos.

---

### 2. ⚡ Strict Target File-Size PDF Optimizer
Unlike generic PDF tools that guess compression quality, **Document Doctor guarantees strict adherence to your maximum file size budget**:

* **Mathematical Binary Search Convergence**: Runs in dedicated background Dart isolates (`compute(...)`). It iteratively computes the optimal image downscaling factor ($0.2\times$ to $1.0\times$) and JPEG encoding quality ($15\%$ to $92\%$).
* **Disk-Verified Measurement**: Flushes and measures the actual serialized PDF byte stream on disk. It **never** reports success based on memory estimations.
* **Non-Inflation Protection**: If input images are already below the target size budget, the optimizer preserves original fidelity without unnecessary re-compression or file inflation.
* **Detailed Metric Audit**: Reports initial total size, final disk size, byte reduction percentage, and processing duration.

---

### 3. 📄 Image to PDF Studio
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

### 4. 🛂 Biometric Passport & ID Photo Studio
- **Global Biometric Sizing Presets**:
  - United States / US Visa (`2 × 2 in` / `51 × 51 mm`)
  - India Passport / PAN / OCI (`35 × 45 mm` & `35 × 35 mm`)
  - UK, Europe & Schengen (`35 × 45 mm`)
  - Canada, Australia, Japan, China, Singapore, and custom millimeter dimensions.
- **Print Sheet Compositing**: Tile multiple passport photos onto standard photographic paper formats (`4 × 6 in`, `5 × 7 in`, `A4`, `US Letter`) with cutting guides.
- **High-Resolution DPI Control**: Native export at 300 DPI or 600 DPI for lab-quality photo prints.
- **Background Toning**: Clean white, light off-white, light blue, and custom background options.

---

### 5. ✍️ Digital Signature & Bates Numbering Studio
- **Smooth Vector Signature Canvas**: Ultra-low-latency Bezier curve smoothing for authentic handwritten signatures.
- **Transparent PNG Export**: Save transparent signature stamps for re-use across contracts and forms.
- **Sequential Bates Numbering**: Legal-grade Bates stamping with customizable prefix, suffix, zero-padding digits, and position anchors.

---

### 6. 🔄 Batch Image Format Converter & Precision Resizer
- **Cross-Format Conversion**: Seamlessly convert between **JPG, JPEG, PNG, WEBP, BMP, TIFF, and GIF**.
- **Format-Specific Knobs**:
  - **JPEG**: Adjustable quality slider (10–100%) and automatic alpha channel background flattening.
  - **PNG**: Compression levels (0–9) and transparency preservation.
  - **WEBP**: Switchable Lossy vs. Lossless encoding modes with quality adjustments.
  - **TIFF & BMP**: True 24-bit/32-bit bitmap encoding.
- **Precision Sizing Modes**: Exact pixels, percentage scaling (10% to 500%), longest/shortest side bounds, or target Megapixels.
- **Algorithms**: Catmull-Rom Bicubic, Lanczos, Bilinear, and Nearest Neighbor.

---

### 7. 🗜️ Image Compressor
- **Strict Size Guarantee**: Compress single images or batch folders to meet an exact target size (KB or MB).
- **Quality Mode**: Direct fine-grained compression slider with optional downscale factor.
- **Privacy & Stripping**: Automatically strips heavy EXIF, geolocation, and camera metadata tags for smaller file size and enhanced privacy.

---

### 8. 🛠️ 15+ PDF Tools Suite
A comprehensive toolkit for managing and editing existing PDF documents:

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
| **Bates Numbering** | Sequentially stamp legal Bates identifiers across pages |

---

### 9. 📜 Persistent Audit History
- Every conversion, scan, resize, compression, and PDF tool operation is automatically recorded locally to an offline JSON database.
- One-click actions to open output files, reveal enclosing folders in Explorer / Finder, or trigger the native system share sheet.
- Search and filter history entries by category (All, PDF, Image, Scan, Passport).
- Export formatted audit logs as plain text.

---

## 🏛️ Architecture & Clean Design

Document Doctor follows **Clean Architecture** with a feature-first modular folder layout:

```
lib/
├── core/
│   ├── constants/            # App constants, formats, presets
│   ├── errors/               # Typed failure domain models
│   ├── localization/         # AppLocalizations & multi-language support
│   ├── models/               # Shared domain models (AppImageFile)
│   ├── services/             # FileService, HapticService, PrintService
│   ├── theme/                # Obsidian Studio Dark & Light palettes
│   └── utils/                # ImageUtils, FileUtils, FormatConverters
└── features/
    ├── batch_engine/         # Multi-task queue & concurrent processor
    ├── common/               # Reusable widgets (AppCard, DropTargetZone, MetricBadge)
    ├── dashboard/            # Hero launch bar, quick actions, statistics
    ├── document_scanner/     # Smart camera isolate, edge detector, deskew & filters
    ├── history/              # Persistent JSON history database & search
    ├── image_compressor/     # Target-size & quality image compression
    ├── image_converter/      # Multi-format image transcoder
    ├── image_resizer/        # Lanczos/Bicubic dimension transformation
    ├── image_to_pdf/         # Multi-page PDF studio & iterative optimizer
    ├── image_tools/          # Digital signatures, image toolkit host
    ├── passport_photo/       # Biometric passport/ID cropping & print sheet generator
    ├── pdf_tools/            # 15+ PDF operations (merge, split, watermark, Bates, encrypt)
    └── settings/             # ThemeMode, export compression, paper size defaults
```

### Key Technical Pillars
* **State Management**: Modern Riverpod 2.x/3.x using `Notifier` and `NotifierProvider`.
* **Asynchronous Isolation**: Heavy image decoding, bicubic perspective warping, and PDF serialization are dispatched to background worker isolates using Flutter `compute(...)` and dedicated long-lived `Isolate.spawn(...)`, keeping the UI buttery-smooth at 60/120 FPS.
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

All 106 automated tests execute locally with 0 failures:
- `test/commercial_scanner_suite_test.dart`: Validates auto-detection, Magic Color continuous tone curve, Grayscale leveling, Color Pro pastel preservation, and 340px responsive mobile layout.
- `test/document_edge_detector_test.dart`: Verifies near-border frame-filling edge detection, RANSAC line refitting, and real-time execution speeds ($<15\text{ ms/frame}$).
- `test/pdf_optimizer_test.dart`: Validates iterative target-size convergence and strict byte limits.
- `test/converter_test.dart`: Verifies lossy/lossless conversions across PNG, JPG, WEBP, BMP, TIFF, GIF.
- `test/resizer_test.dart`: Verifies exact pixel dimensions, aspect ratio locking, and post-sharpening.
- `test/compressor_test.dart`: Verifies iterative target file size compression.
- `test/passport_photo_widget_test.dart`: Validates biometric sizing, DPI calculations, and tiled print sheet compositing.
- `test/document_scanner_and_bates_test.dart`: Verifies perspective warp, deskewing, and sequential Bates numbering.
- `test/pdf_tools_test.dart`: Verifies PDF merging, page numbering, watermarking, encryption, decryption, and metadata inspection.
- `test/premium_ui_and_bugfixes_test.dart`: Validates Obsidian Studio responsive layout, dark theme OLED contrast, and brand consistency.

---

## 🔒 Security & Privacy

* **Local-Only Processing**: Images and documents never leave your device.
* **Permissions**: Strictly requests local storage read/write and camera permissions where required.
* **Temporary Files**: Output staging and isolate scratch files are created in platform-sanctioned cache directories and cleaned up immediately upon completion.

---

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
