# Image to PDF Pro - Architecture & System Design

## 1. Clean Architecture Overview

Image to PDF Pro is engineered following Clean Architecture principles, ensuring strict separation of concerns, high testability, and cross-platform portability across Android, Windows, macOS, and Linux.

```
lib/
├── core/
│   ├── constants/            # App constants, formats, dimension presets, presets
│   ├── theme/                # Light/Dark Theme, color palettes, custom CardThemeData
│   ├── utils/                # File utils, formatting, image metadata utilities
│   ├── services/             # Native file dialogs, directory resolution, permissions
│   └── models/               # Core data models (AppImageFile)
│
├── features/
│   ├── common/widgets/       # Reusable UI (AppScaffold, AppCard, DropTargetZone, MetricBadge)
│   ├── dashboard/            # Overview dashboard, quick cards, storage diagnostics
│   ├── image_to_pdf/         # Primary converter, PDF configuration, target size optimizer
│   ├── image_converter/      # Format conversion engine (JPG, PNG, WEBP, BMP, TIFF, GIF)
│   ├── image_resizer/        # High-res image resizer, presets, Lanczos/Bicubic filters
│   ├── image_compressor/     # Target size & quality-based image compressor
│   ├── pdf_tools/            # PDF utilities: merge, split, extract, watermark, protect
│   ├── batch_engine/         # Unified processing queue with status & progress tracking
│   ├── history/              # Local persistent audit history & reporting
│   └── settings/             # Theme selector, default folders, cache cleanup
│
└── main.dart                 # Application entry point with ProviderScope
```

---

## 2. Isolate-Based Parallel Processing

Image decoding, format conversion, and PDF rendering are CPU-intensive operations that would freeze the UI thread if executed synchronously.

- All heavy operations run in dedicated background isolates using Flutter's `compute(...)` mechanism.
- The UI layer dispatches immutable parameter objects (e.g. `PdfCreationParams`, `SingleConvertParams`, `ResizeParams`) and receives structured result objects (`PdfOptimizationResult`, `ConvertResult`, `ResizeResult`).
- Thumbnails are generated during initial inspection at a capped maximum resolution ($180\times 180$) to guarantee low memory usage even when importing hundreds of high-resolution images.

---

## 3. Intelligent PDF Target File-Size Optimizer

### Algorithm Specification
When a user sets a strict target output size $T$ (e.g. 5 MB) for an arbitrary set of input images:

1. **Inspection**:
   The engine reads file headers, dimensions, and total input bytes $B_{in}$.

2. **Feasibility Check**:
   If $B_{in} \le T$, the engine first generates the PDF in Best Quality mode ($92\%$ quality, scale $1.0$). If the resulting PDF size $\le T$, it immediately delivers the document with full visual quality.

3. **Iterative Binary Search Refinement**:
   If $B_{in} > T$, the engine defines a continuous parameter space $P \in [0.0, 1.0]$ mapped to:
   - Scale factor: $S = 0.20 + 0.80 \times P$
   - JPEG Quality: $Q = \text{round}(18 + 72 \times P)$
   
   In each iteration:
   - Images are downscaled by $S$ and re-encoded with quality $Q$.
   - A candidate PDF document is built and serialized.
   - The actual candidate byte size $L$ is measured.
   - If $L \le T$: The candidate meets the target limit. It is recorded as the best candidate, and the algorithm tests the upper interval $[P, P_{high}]$ to maximize visual quality.
   - If $L > T$: The candidate exceeds the target. The search moves to the lower interval $[P_{low}, P]$.
   - Terminates when the candidate is within $10\%$ below the target limit or when the parameter search interval collapses ($\Delta P < 0.08$).

4. **Hard Maximum Guarantee & Fallback**:
   - The final file size is verified after writing to physical disk.
   - If even the minimum viable parameters ($S=0.18, Q=15$, grayscale) exceed $T$ (e.g., 50 large images into 100 KB), the engine writes the smallest achievable file and explicitly reports `targetAchieved: false` with the exact limitation details.

---

## 4. Storage & Platform Integration

- **Android**: Supports Android scoped storage and photo media permissions (`READ_MEDIA_IMAGES` on Android 13+, `READ_EXTERNAL_STORAGE` on older versions).
- **Windows / macOS / Linux**: Uses native OS file dialogs and sandboxes with full user permission.
- **Drag & Drop**: Native drag-and-drop integrated on desktop via `desktop_drop`.
- **Zero Cloud Leakage**: All processing is strictly local and offline.
