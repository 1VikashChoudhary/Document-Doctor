import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/services/file_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/models/document_quad_corners.dart';
import '../domain/services/document_edge_detector.dart';
import '../domain/services/document_scanner_service.dart';

/// Returned for each page captured or imported inside [SmartCameraScannerScreen].
class SmartCameraCapturedPage {
  final String imagePath;
  final DocumentQuadCorners corners;
  final int imageWidth;
  final int imageHeight;
  final double confidence;
  final bool wasDetected;
  final DocumentScanFilter suggestedFilter;

  const SmartCameraCapturedPage({
    required this.imagePath,
    required this.corners,
    required this.imageWidth,
    required this.imageHeight,
    this.confidence = 0.0,
    this.wasDetected = false,
    this.suggestedFilter = DocumentScanFilter.magicColor,
  });
}

enum ScannerCapturePreset {
  multiPageDoc('Document', Icons.description_outlined, DocumentScanFilter.magicColor, false),
  receipt('Receipt', Icons.receipt_long_outlined, DocumentScanFilter.blackAndWhite, true),
  idCard('ID / Card', Icons.badge_outlined, DocumentScanFilter.colorPro, true),
  bookNotes('Book / Notes', Icons.menu_book_outlined, DocumentScanFilter.grayscale, false);

  final String label;
  final IconData icon;
  final DocumentScanFilter defaultFilter;
  final bool defaultSinglePage;

  const ScannerCapturePreset(
    this.label,
    this.icon,
    this.defaultFilter,
    this.defaultSinglePage,
  );
}

/// Commercial-grade real-time live document scanner camera with:
/// - 30fps background-isolate boundary detection & 60fps smoothed quad overlay
/// - Hands-free steady-lock countdown & automatic shutter capture (enabled by default)
/// - Multi-page continuous batch scanning with intelligent page-flip guard
/// - Torch/Flash control, tap-to-focus reticle, alignment grid, and gallery import
class SmartCameraScannerScreen extends StatefulWidget {
  final ScannerCapturePreset initialPreset;

  const SmartCameraScannerScreen({
    super.key,
    this.initialPreset = ScannerCapturePreset.multiPageDoc,
  });

  @override
  State<SmartCameraScannerScreen> createState() =>
      _SmartCameraScannerScreenState();
}

class _SmartCameraScannerScreenState extends State<SmartCameraScannerScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  CameraController? _controller;
  CameraDescription? _activeCamera;
  List<CameraDescription> _backCameras = const [];
  int _activeBackCameraIndex = 0;

  // Optical / multi-lens zoom controls (1.0x sharp main sensor by default)
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;
  double _pinchBaseZoom = 1.0;

  bool _isInitializing = true;
  bool _permissionDenied = false;
  bool _permissionPermanentlyDenied = false;
  String? _cameraError;

  // Controls
  bool _autoCaptureEnabled = true;
  late bool _singlePageMode;
  late ScannerCapturePreset _preset;
  FlashMode _flashMode = FlashMode.off;
  bool _showGrid = false;

  // Background isolate worker
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  ReceivePort? _workerReceivePort;
  bool _workerBusy = false;

  // Live quad tracking & 60fps smoothing
  late final AnimationController _smoothTicker;
  Float64List? _targetQuad; // 8 normalized coords
  Float64List? _displayQuad; // 8 smoothed normalized coords
  int _missedFrames = 0;
  double _lastConfidence = 0.0;
  double _lastMeanLuma = 128.0;

  // Steady-lock auto-capture state machine
  static const int _steadyRequiredMs = 920;
  Float64List? _anchorQuad;
  double _anchorLuma = 128.0;
  DateTime? _steadySince;
  double _lockProgress = 0.0;
  bool _didLockStartHaptic = false;

  // Post-capture scene change guard (prevents duplicate auto-captures of same unmoved page)
  bool _waitingForSceneChange = false;
  Float64List? _lastCapturedQuad;
  double _lastCapturedLuma = 128.0;
  DateTime? _lastCaptureTime;
  int _noDocFramesSinceCapture = 0;

  // Capture & animation states
  bool _isCapturing = false;
  late final AnimationController _shutterFlashController;
  Offset? _focusTapNormalized;
  Timer? _focusHideTimer;

  // Session captured pages
  final List<SmartCameraCapturedPage> _capturedPages = [];
  String _statusMessage = 'Position document inside frame';

  // 2-Sided ID Card Workflow state
  SmartCameraCapturedPage? _idCardFrontPage;
  bool _awaitingFlipConfirmation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _preset = widget.initialPreset;
    _singlePageMode = widget.initialPreset.defaultSinglePage;
    if (widget.initialPreset == ScannerCapturePreset.idCard) {
      _statusMessage = 'Align FRONT of ID Card within frame';
    }

    _shutterFlashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );

    _smoothTicker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_onSmoothTick);
    _smoothTicker.repeat();

    _startWorkerIsolate();
    _initCameraFlow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusHideTimer?.cancel();
    _smoothTicker.dispose();
    _shutterFlashController.dispose();
    _stopWorkerIsolate();
    _disposeCamera();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cam = _controller;
    if (cam == null || !cam.value.isInitialized) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initCameraFlow();
    }
  }

  // ---------------------------------------------------------------------------
  // Persistent Background Isolate for Zero-Jank Real-Time Edge Detection
  // ---------------------------------------------------------------------------

  Future<void> _startWorkerIsolate() async {
    final receivePort = ReceivePort();
    _workerReceivePort = receivePort;
    _workerIsolate = await Isolate.spawn(
      _edgeWorkerEntryPoint,
      receivePort.sendPort,
      debugName: 'SmartScannerEdgeIsolate',
    );

    receivePort.listen((dynamic message) {
      if (message is SendPort) {
        _workerSendPort = message;
      } else if (message is List) {
        _workerBusy = false;
        if (!mounted || _isCapturing) return;
        final quad = DetectedQuad.fromMessage(message[0]);
        final meanLuma = (message[1] as num).toDouble();
        _onDetectionResult(quad, meanLuma);
      }
    });
  }

  void _stopWorkerIsolate() {
    _workerReceivePort?.close();
    _workerReceivePort = null;
    _workerIsolate?.kill(priority: Isolate.immediate);
    _workerIsolate = null;
    _workerSendPort = null;
    _workerBusy = false;
  }

  static void _edgeWorkerEntryPoint(SendPort mainSendPort) {
    final workerPort = ReceivePort();
    mainSendPort.send(workerPort.sendPort);

    workerPort.listen((dynamic msg) {
      if (msg is! List || msg.length < 4) return;
      try {
        final transferable = msg[0] as TransferableTypedData;
        final width = msg[1] as int;
        final height = msg[2] as int;
        final meanLuma = (msg[3] as num).toDouble();
        final bytes = transferable.materialize().asUint8List();

        final detected = DocumentEdgeDetector.detect(
          bytes,
          width,
          height,
          minAreaRatio: 0.08,
        );
        mainSendPort.send([detected?.toMessage(), meanLuma]);
      } catch (_) {
        mainSendPort.send([null, 128.0]);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Camera Setup & Frame Streaming
  // ---------------------------------------------------------------------------

  Future<void> _initCameraFlow() async {
    if (!mounted) return;
    setState(() {
      _isInitializing = true;
      _cameraError = null;
      _permissionDenied = false;
    });

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final status = await Permission.camera.request();
        if (!status.isGranted) {
          if (mounted) {
            setState(() {
              _isInitializing = false;
              _permissionDenied = true;
              _permissionPermanentlyDenied = status.isPermanentlyDenied;
            });
          }
          return;
        }
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _cameraError = 'No camera sensor detected on this device.';
          });
        }
        return;
      }

      final backCams = cameras
          .where((c) => c.lensDirection == CameraLensDirection.back)
          .toList();
      _backCameras = backCams;
      if (_activeBackCameraIndex >= backCams.length) {
        _activeBackCameraIndex = 0;
      }
      final backCam = backCams.isNotEmpty
          ? backCams[_activeBackCameraIndex]
          : cameras.first;
      await _startControllerForCamera(backCam);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Camera initialization failed: $e';
        });
      }
    }
  }

  Future<void> _startControllerForCamera(CameraDescription targetCam) async {
    await _disposeCamera();
    _activeCamera = targetCam;

    // Prefer ResolutionPreset.max FIRST to unlock the full uncropped 4:3 native
    // camera sensor (12MP+, 33% wider horizontal FOV than 16:9 ultraHigh/veryHigh),
    // gracefully falling back if a device cannot stream + capture at max.
    CameraController? initializedController;
    const presets = [
      ResolutionPreset.max,
      ResolutionPreset.ultraHigh,
      ResolutionPreset.veryHigh,
      ResolutionPreset.high,
    ];

    Object? lastErr;
    for (final preset in presets) {
      final candidate = CameraController(
        targetCam,
        preset,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      try {
        await candidate.initialize();
        initializedController = candidate;
        break;
      } catch (e) {
        lastErr = e;
        try {
          await candidate.dispose();
        } catch (_) {}
      }
    }

    if (initializedController == null) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Unable to start camera: $lastErr';
        });
      }
      return;
    }

    try {
      await initializedController.lockCaptureOrientation(
        DeviceOrientation.portraitUp,
      );
    } catch (_) {}
    try {
      await initializedController.setFocusMode(FocusMode.auto);
    } catch (_) {}
    try {
      await initializedController.setExposureMode(ExposureMode.auto);
    } catch (_) {}
    try {
      await initializedController.setFlashMode(_flashMode);
    } catch (_) {}

    double minZ = 1.0;
    double maxZ = 1.0;
    try {
      minZ = (await initializedController.getMinZoomLevel()).clamp(0.4, 1.0);
      maxZ = (await initializedController.getMaxZoomLevel()).clamp(1.0, 6.0);
    } catch (_) {}
    final defaultZoom = 1.0.clamp(minZ, maxZ);
    try {
      await initializedController.setZoomLevel(defaultZoom);
    } catch (_) {}

    _minZoom = minZ;
    _maxZoom = maxZ;
    _currentZoom = defaultZoom;
    _pinchBaseZoom = defaultZoom;
    _controller = initializedController;

    if (initializedController.supportsImageStreaming()) {
      await initializedController.startImageStream(_onCameraImage);
    }

    if (mounted) {
      setState(() {
        _isInitializing = false;
      });
    }
  }

  Future<void> _setZoomLevel(double targetZoom, {bool haptic = false}) async {
    final cam = _controller;
    if (cam == null || !cam.value.isInitialized) return;
    final clamped = targetZoom.clamp(_minZoom, _maxZoom);
    if ((clamped - _currentZoom).abs() < 0.015) return;
    if (haptic) HapticService.selection();
    setState(() {
      _currentZoom = clamped;
    });
    try {
      await cam.setZoomLevel(clamped);
    } catch (_) {}
  }

  Future<void> _switchBackLens() async {
    if (_backCameras.length <= 1 || _isInitializing || _isCapturing) return;
    HapticService.selection();
    _resetSteadyLock();
    _targetQuad = null;
    _displayQuad = null;
    setState(() {
      _isInitializing = true;
      _activeBackCameraIndex =
          (_activeBackCameraIndex + 1) % _backCameras.length;
    });
    try {
      await _startControllerForCamera(_backCameras[_activeBackCameraIndex]);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Unable to switch lens: $e';
        });
      }
    }
  }

  Future<void> _disposeCamera() async {
    final cam = _controller;
    _controller = null;
    if (cam == null) return;
    try {
      if (cam.value.isInitialized && cam.value.isStreamingImages) {
        await cam.stopImageStream();
      }
    } catch (_) {}
    try {
      await cam.dispose();
    } catch (_) {}
  }

  void _onCameraImage(CameraImage image) {
    if (_workerBusy ||
        _isCapturing ||
        _workerSendPort == null ||
        image.planes.isEmpty) {
      return;
    }

    _workerBusy = true;
    try {
      final plane = image.planes.first;
      final cam = _activeCamera;
      final isFront = cam?.lensDirection == CameraLensDirection.front;

      int rotation = cam?.sensorOrientation ?? 90;
      if (Platform.isIOS && image.height >= image.width) {
        // AVFoundation already delivered portrait-oriented buffer
        rotation = 0;
      }

      // Downsample right here to a compact ~360px GrayFrame (< 75 KB) for zero-copy isolate transfer
      final gray = DocumentEdgeDetector.prepareFrame(
        bytes: plane.bytes,
        width: image.width,
        height: image.height,
        rowStride: plane.bytesPerRow,
        pixelStride: plane.bytesPerPixel ?? 1,
        rotation: rotation,
        mirrorHorizontal: isFront,
        targetLongSide: 360,
      );

      _workerSendPort!.send([
        TransferableTypedData.fromList([gray.data]),
        gray.width,
        gray.height,
        gray.meanLuma,
      ]);
    } catch (_) {
      _workerBusy = false;
    }
  }

  // ---------------------------------------------------------------------------
  // 60fps Quad Smoothing & Hands-Free Steady Auto-Capture Engine
  // ---------------------------------------------------------------------------

  void _onSmoothTick() {
    if (!mounted || _targetQuad == null) return;
    final target = _targetQuad!;
    if (_displayQuad == null) {
      setState(() {
        _displayQuad = Float64List.fromList(target);
      });
      return;
    }

    final disp = _displayQuad!;
    double maxDiff = 0;
    for (int i = 0; i < 8; i++) {
      final d = (target[i] - disp[i]).abs();
      if (d > maxDiff) maxDiff = d;
    }
    if (maxDiff < 0.0005) return;

    // Adaptive velocity smoothing: fast catch-up on large sweeps, silky damping when settling
    final alpha = maxDiff > 0.06 ? 0.42 : 0.25;
    for (int i = 0; i < 8; i++) {
      disp[i] = disp[i] + (target[i] - disp[i]) * alpha;
    }
    setState(() {});
  }

  double _maxCornerDistance(Float64List a, Float64List b) {
    double maxD = 0;
    for (int i = 0; i < 4; i++) {
      final dx = a[i * 2] - b[i * 2];
      final dy = a[i * 2 + 1] - b[i * 2 + 1];
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > maxD) maxD = d;
    }
    return maxD;
  }

  void _onDetectionResult(DetectedQuad? quad, double meanLuma) {
    if (_awaitingFlipConfirmation) return;
    _lastMeanLuma = meanLuma;
    final now = DateTime.now();

    // 1. Check post-capture scene-change guard for multi-page batch scanning
    if (_waitingForSceneChange) {
      final sinceLastMs = _lastCaptureTime != null
          ? now.difference(_lastCaptureTime!).inMilliseconds
          : 9999;

      if (quad == null) {
        _noDocFramesSinceCapture++;
      } else {
        _targetQuad = quad.points;
        _missedFrames = 0;
      }

      final movedCorners = (quad != null && _lastCapturedQuad != null)
          ? _maxCornerDistance(quad.points, _lastCapturedQuad!) > 0.065
          : false;
      final changedLuma = (meanLuma - _lastCapturedLuma).abs() > 13.0;

      if (sinceLastMs >= 1150 &&
          (_noDocFramesSinceCapture >= 3 || movedCorners || changedLuma)) {
        _waitingForSceneChange = false;
        _noDocFramesSinceCapture = 0;
        _resetSteadyLock();
      } else {
        if (mounted) {
          setState(() {
            _lockProgress = 0.0;
            _statusMessage = 'Page ${_capturedPages.length} saved • Flip or show next page';
          });
        }
        return;
      }
    }

    // 2. Update target quad with 5-frame grace to eliminate transient flicker
    if (quad == null) {
      _missedFrames++;
      if (_missedFrames >= 5) {
        _targetQuad = null;
        _displayQuad = null;
        _lastConfidence = 0.0;
        _resetSteadyLock();
      } else {
        _lockProgress = math.max(0.0, _lockProgress - 0.12);
      }

      if (mounted) {
        setState(() {
          if (_displayQuad == null) {
            _statusMessage = meanLuma < 42
                ? 'Low light • Tap flash icon for torch'
                : 'Point camera at document';
          }
        });
      }
      return;
    }

    _missedFrames = 0;
    _targetQuad = quad.points;
    _lastConfidence = quad.confidence;

    if (!_autoCaptureEnabled) {
      if (mounted) {
        setState(() {
          _lockProgress = 0.0;
          _statusMessage = 'Edges locked • Tap shutter to capture';
        });
      }
      return;
    }

    // 3. Guidance checks (distance & confidence — supports close-up ~96% frame-filling scans)
    if (quad.area < 0.10) {
      _resetSteadyLock();
      if (mounted) {
        setState(() {
          _statusMessage = 'Move closer to document';
        });
      }
      return;
    }

    final minLockConfidence = quad.area >= 0.55 ? 0.56 : 0.61;
    if (quad.confidence < minLockConfidence) {
      _lockProgress = math.max(0.0, _lockProgress - 0.08);
      if (mounted) {
        setState(() {
          _statusMessage = 'Align all 4 paper edges inside view';
        });
      }
      return;
    }

    // 4. Steady-hand corner & exposure stability verification
    if (_anchorQuad == null) {
      _anchorQuad = Float64List.fromList(quad.points);
      _anchorLuma = meanLuma;
      _steadySince = now;
      _didLockStartHaptic = false;
      if (mounted) {
        setState(() {
          _lockProgress = 0.10;
          _statusMessage = 'Hold steady • Auto-capturing...';
        });
      }
      return;
    }

    final cornerDrift = _maxCornerDistance(quad.points, _anchorQuad!);
    final lumaDrift = (meanLuma - _anchorLuma).abs();

    if (cornerDrift > 0.028 || lumaDrift > 15.0) {
      // Camera still moving — re-anchor smoothly
      _anchorQuad = Float64List.fromList(quad.points);
      _anchorLuma = meanLuma;
      _steadySince = now;
      _didLockStartHaptic = false;
      if (mounted) {
        setState(() {
          _lockProgress = 0.12;
          _statusMessage = 'Hold steady • Locking edges...';
        });
      }
      return;
    }

    // Gently refine anchor toward micro-settled position
    for (int i = 0; i < 8; i++) {
      _anchorQuad![i] = _anchorQuad![i] * 0.82 + quad.points[i] * 0.18;
    }
    _anchorLuma = _anchorLuma * 0.85 + meanLuma * 0.15;

    final elapsedMs = now.difference(_steadySince ?? now).inMilliseconds;
    final progress = (elapsedMs / _steadyRequiredMs).clamp(0.0, 1.0);

    if (progress >= 0.35 && !_didLockStartHaptic) {
      _didLockStartHaptic = true;
      HapticService.selection();
    }

    if (mounted) {
      setState(() {
        _lockProgress = progress;
        _statusMessage = progress >= 0.85
            ? 'Capturing crisp scan...'
            : 'Hold steady • Auto-capturing...';
      });
    }

    if (progress >= 1.0 && !_isCapturing) {
      _capturePhoto(isAutoTriggered: true);
    }
  }

  void _resetSteadyLock() {
    _anchorQuad = null;
    _steadySince = null;
    _lockProgress = 0.0;
    _didLockStartHaptic = false;
  }

  // ---------------------------------------------------------------------------
  // High-Resolution Capture & Edge Verification
  // ---------------------------------------------------------------------------

  Future<void> _capturePhoto({bool isAutoTriggered = false}) async {
    final cam = _controller;
    if (cam == null || !cam.value.isInitialized || _isCapturing) return;

    final liveSnapshot =
        _displayQuad != null ? Float64List.fromList(_displayQuad!) : null;
    final liveConf = _lastConfidence;

    setState(() {
      _isCapturing = true;
      _lockProgress = 1.0;
      _statusMessage = 'Capturing HD document...';
    });

    if (isAutoTriggered) {
      HapticService.success();
    } else {
      HapticService.medium();
    }
    _shutterFlashController.forward(from: 0.0);

    try {
      final XFile shot = await cam.takePicture();
      final docInfo = await DocumentScannerService.autoDetectDocument(shot.path);

      DocumentQuadCorners finalCorners = docInfo.corners;
      double finalConf = docInfo.confidence;
      bool finalDetected = docInfo.wasDetected;

      // If live tracking had a strong lock and still-frame fallback missed (e.g. torch glare), preserve live quad
      if (!docInfo.wasDetected && liveSnapshot != null) {
        final candidate = DocumentQuadCorners(
          topLeft: Offset(liveSnapshot[0], liveSnapshot[1]),
          topRight: Offset(liveSnapshot[2], liveSnapshot[3]),
          bottomRight: Offset(liveSnapshot[4], liveSnapshot[5]),
          bottomLeft: Offset(liveSnapshot[6], liveSnapshot[7]),
        ).clamped();
        if (candidate.isConvex && candidate.normalizedArea >= 0.08) {
          finalCorners = candidate;
          finalConf = liveConf;
          finalDetected = true;
        }
      }

      final capturedPage = SmartCameraCapturedPage(
        imagePath: shot.path,
        corners: finalCorners,
        imageWidth: docInfo.imageWidth,
        imageHeight: docInfo.imageHeight,
        confidence: finalConf,
        wasDetected: finalDetected,
        suggestedFilter: _preset.defaultFilter,
      );

      if (!mounted) return;

      if (_preset == ScannerCapturePreset.idCard) {
        if (_idCardFrontPage == null) {
          _idCardFrontPage = capturedPage;
          _resetSteadyLock();

          setState(() {
            _isCapturing = false;
            _awaitingFlipConfirmation = true;
            _statusMessage = 'Front captured! Turn card over to scan Back';
          });
          return;
        } else {
          final backPage = capturedPage;
          if (!mounted) return;
          HapticService.success();
          // Return both front and back pages to studio for edge inspection/fine-tuning
          Navigator.of(context).pop([_idCardFrontPage!, backPage]);
          return;
        }
      }

      _capturedPages.add(capturedPage);
      _lastCapturedQuad = liveSnapshot;
      _lastCapturedLuma = _lastMeanLuma;
      _lastCaptureTime = DateTime.now();
      _noDocFramesSinceCapture = 0;
      _waitingForSceneChange = true;
      _resetSteadyLock();

      if (_singlePageMode) {
        Navigator.of(context).pop(List<SmartCameraCapturedPage>.from(_capturedPages));
        return;
      }

      setState(() {
        _isCapturing = false;
        _statusMessage =
            'Page ${_capturedPages.length} captured • Ready for next page';
      });
    } catch (e) {
      debugPrint('Smart camera capture error: $e');
      if (mounted) {
        _resetSteadyLock();
        setState(() {
          _isCapturing = false;
          _statusMessage = 'Capture error — tap shutter to retry';
        });
      }
    }
  }

  Future<void> _importFromGallery() async {
    HapticService.selection();
    final paths = await FileService.pickImages();
    if (paths.isEmpty || !mounted) return;

    setState(() {
      _isCapturing = true;
      _statusMessage = 'Detecting paper boundaries...';
    });

    for (final path in paths) {
      final info = await DocumentScannerService.autoDetectDocument(path);
      _capturedPages.add(
        SmartCameraCapturedPage(
          imagePath: path,
          corners: info.corners,
          imageWidth: info.imageWidth,
          imageHeight: info.imageHeight,
          confidence: info.confidence,
          wasDetected: info.wasDetected,
          suggestedFilter: _preset.defaultFilter,
        ),
      );
    }

    if (!mounted) return;
    HapticService.success();
    Navigator.of(context).pop(List<SmartCameraCapturedPage>.from(_capturedPages));
  }

  Future<void> _cycleFlashMode() async {
    final cam = _controller;
    if (cam == null || !cam.value.isInitialized) return;
    HapticService.selection();

    final next = switch (_flashMode) {
      FlashMode.off => FlashMode.torch,
      FlashMode.torch => FlashMode.auto,
      _ => FlashMode.off,
    };

    try {
      await cam.setFlashMode(next);
      if (mounted) setState(() => _flashMode = next);
    } catch (_) {
      try {
        await cam.setFlashMode(FlashMode.off);
        if (mounted) setState(() => _flashMode = FlashMode.off);
      } catch (_) {}
    }
  }

  Future<void> _onTapToFocus(TapUpDetails details, Size previewBoxSize) async {
    final cam = _controller;
    if (cam == null || !cam.value.isInitialized) return;

    final nx = (details.localPosition.dx / previewBoxSize.width).clamp(0.05, 0.95);
    final ny = (details.localPosition.dy / previewBoxSize.height).clamp(0.05, 0.95);
    final pt = Offset(nx, ny);

    HapticService.selection();
    setState(() => _focusTapNormalized = pt);
    _focusHideTimer?.cancel();
    _focusHideTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _focusTapNormalized = null);
    });

    try {
      await cam.setFocusPoint(pt);
      await cam.setExposurePoint(pt);
    } catch (_) {}
  }

  void _finishSession() {
    HapticService.selection();
    Navigator.of(context).pop(List<SmartCameraCapturedPage>.from(_capturedPages));
  }

  // ---------------------------------------------------------------------------
  // UI Construction
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: const Color(0xFF05080F),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF05080F),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Dedicated 3-zone commercial layout:
            // Top HUD + Full Uncropped 4:3 Sensor Viewfinder + Bottom Dock
            Column(
              children: [
                _buildTopHud(context),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: _buildCameraStage(context),
                  ),
                ),
                _buildBottomDock(context),
              ],
            ),

            // Crisp White Shutter Flash Feedback
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _shutterFlashController,
                builder: (context, _) {
                  final v = _shutterFlashController.value;
                  if (v == 0 || v == 1) return const SizedBox.shrink();
                  final opacity = (1.0 - v) * 0.72;
                  return ColoredBox(
                    color: Colors.white.withValues(alpha: opacity),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraStage(BuildContext context) {
    if (_isInitializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 38,
              height: 38,
              child: CircularProgressIndicator(
                strokeWidth: 2.8,
                color: Color(0xFF10B981),
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Starting AI Document Camera...',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    if (_permissionDenied) {
      return _buildPermissionFallback();
    }

    if (_cameraError != null ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return _buildCameraErrorFallback();
    }

    final cam = _controller!;
    // CameraController.value.aspectRatio is landscape (width / height > 1).
    // In portraitUp, portrait aspect ratio is 1 / cam.value.aspectRatio (~0.75 for full 4:3 sensor).
    final rawAspect = cam.value.aspectRatio;
    final portraitAspect = rawAspect > 1.0 ? (1.0 / rawAspect) : rawAspect;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Fit 100% of the native sensor FOV inside the stage (BoxFit.contain semantics)
        // so zero horizontal or vertical cropping occurs and overlay maps 1:1 to takePicture().
        final availW = math.max(1.0, constraints.maxWidth);
        final availH = math.max(1.0, constraints.maxHeight);
        double viewW = availW;
        double viewH = viewW / portraitAspect;
        if (viewH > availH) {
          viewH = availH;
          viewW = viewH * portraitAspect;
        }

        final zoomStrip = _buildZoomControlsBar();

        return Stack(
          alignment: Alignment.center,
          children: [
            // Full uncropped 4:3 optical viewfinder frame
            Container(
              width: viewW,
              height: viewH,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 1.0,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _onTapToFocus(d, Size(viewW, viewH)),
                  onScaleStart: (_) {
                    _pinchBaseZoom = _currentZoom;
                  },
                  onScaleUpdate: (details) {
                    if (details.pointerCount >= 2 ||
                        (details.scale - 1.0).abs() > 0.02) {
                      _setZoomLevel(_pinchBaseZoom * details.scale);
                    }
                  },
                  child: CameraPreview(
                    cam,
                    child: CustomPaint(
                      painter: _LiveScannerHudPainter(
                        quad: _displayQuad,
                        lockProgress: _lockProgress,
                        confidence: _lastConfidence,
                        showGrid: _showGrid,
                        focusPoint: _focusTapNormalized,
                        autoMode: _autoCaptureEnabled,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-anchored Zoom / Wide-Lens Selector + Guidance Status Pill
            Positioned(
              left: 12,
              right: 12,
              bottom: 8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (zoomStrip != null) ...[
                    zoomStrip,
                    const SizedBox(height: 8),
                  ],
                  Center(child: _buildGuidancePill()),
                ],
              ),
            ),

            // 2-Sided ID Card Flip Confirmation Overlay
            if (_awaitingFlipConfirmation) _buildFlipCardConfirmationModal(),
          ],
        );
      },
    );
  }

  Widget _buildFlipCardConfirmationModal() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.85),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.45),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.70),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Front Card Thumbnail with Verified Badge
                  if (_idCardFrontPage != null) ...[
                    Stack(
                      alignment: Alignment.bottomCenter,
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 150,
                          height: 94,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF10B981),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.30),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(_idCardFrontPage!.imagePath),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -11,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Front Captured',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                  ],

                  // Headline & Instructions
                  const Text(
                    'Flip Card to Back Side',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Turn your physical card over so the BACK side faces the camera. When ready, tap below to scan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Primary Action: [ 🔄 Flip Card & Scan Back ]
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        HapticService.selection();
                        setState(() {
                          _awaitingFlipConfirmation = false;
                          _waitingForSceneChange = true;
                          _lastCaptureTime = DateTime.now();
                          _noDocFramesSinceCapture = 0;
                          _resetSteadyLock();
                          _statusMessage = 'Align BACK of ID Card within frame';
                        });
                      },
                      icon: const Icon(
                        Icons.flip_camera_android_rounded,
                        size: 19,
                      ),
                      label: const Text(
                        'Flip Card & Scan Back',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Secondary Actions: [ ↺ Retake Front ] & [ Done (Front Only) ]
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            HapticService.selection();
                            setState(() {
                              _idCardFrontPage = null;
                              _awaitingFlipConfirmation = false;
                              _resetSteadyLock();
                              _statusMessage =
                                  'Align FRONT of ID Card within frame';
                            });
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 15),
                          label: const Text(
                            'Retake Front',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white70,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.20),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            if (_idCardFrontPage != null) {
                              HapticService.selection();
                              Navigator.of(context).pop([_idCardFrontPage!]);
                            }
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF34D399),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Done (Front Only)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatZoomLabel(double z) {
    final rounded10 = (z * 10).round() / 10.0;
    if ((rounded10 - rounded10.roundToDouble()).abs() < 0.05) {
      return '${rounded10.round()}×';
    }
    return '${rounded10.toStringAsFixed(1)}×';
  }

  Widget? _buildZoomControlsBar() {
    final presets = <double>[];
    if (_minZoom < 0.92) {
      presets.add(double.parse(_minZoom.toStringAsFixed(1)));
    }
    presets.add(1.0.clamp(_minZoom, _maxZoom));
    if (_maxZoom >= 1.5) presets.add(1.5);
    if (_maxZoom >= 2.0) presets.add(2.0);

    final showSeparateLensSwitch =
        _minZoom >= 0.95 && _backCameras.length > 1;

    if (presets.length <= 1 && !showSeparateLensSwitch) {
      return null;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final z in presets)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: GestureDetector(
                onTap: () => _setZoomLevel(z, haptic: true),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (_currentZoom - z).abs() < 0.14
                        ? const Color(0xFF10B981).withValues(alpha: 0.28)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: (_currentZoom - z).abs() < 0.14
                          ? const Color(0xFF34D399)
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    _formatZoomLabel(
                      (_currentZoom - z).abs() < 0.14 ? _currentZoom : z,
                    ),
                    style: TextStyle(
                      color: (_currentZoom - z).abs() < 0.14
                          ? const Color(0xFF6EE7B7)
                          : Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          if (showSeparateLensSwitch) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: _switchBackLens,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cameraswitch_outlined,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Lens ${_activeBackCameraIndex + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopHud(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final flashIcon = switch (_flashMode) {
      FlashMode.torch => Icons.flashlight_on_rounded,
      FlashMode.auto => Icons.flash_auto_rounded,
      _ => Icons.flash_off_rounded,
    };
    final flashActive = _flashMode != FlashMode.off;

    return Container(
      padding: EdgeInsets.fromLTRB(12, topPad + 8, 12, 8),
      color: const Color(0xFF05080F),
      child: Row(
        children: [
          // Close Button
          _GlassCircleButton(
            icon: Icons.close_rounded,
            tooltip: 'Close Scanner',
            onTap: () {
              if (_idCardFrontPage != null) {
                Navigator.of(context).pop([_idCardFrontPage!]);
              } else if (_capturedPages.isNotEmpty) {
                _finishSession();
              } else {
                Navigator.of(context).pop(<SmartCameraCapturedPage>[]);
              }
            },
          ),
          const SizedBox(width: 8),

          // Center Mode Pills wrapped in Expanded + FittedBox so narrow 340px screens never overflow
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Auto / Manual Hands-Free Capture Pill Toggle
                    GestureDetector(
                      onTap: () {
                        HapticService.selection();
                        setState(() {
                          _autoCaptureEnabled = !_autoCaptureEnabled;
                          _resetSteadyLock();
                          _statusMessage = _autoCaptureEnabled
                              ? 'Auto-Capture enabled • Point at document'
                              : 'Manual mode • Tap shutter to capture';
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _autoCaptureEnabled
                              ? const Color(0xFF10B981).withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: _autoCaptureEnabled
                                ? const Color(0xFF10B981)
                                : Colors.white.withValues(alpha: 0.24),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _autoCaptureEnabled
                                  ? Icons.hdr_auto_rounded
                                  : Icons.touch_app_rounded,
                              size: 16,
                              color: _autoCaptureEnabled
                                  ? const Color(0xFF34D399)
                                  : Colors.white70,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _autoCaptureEnabled ? 'AUTO-CAPTURE' : 'MANUAL',
                              style: TextStyle(
                                color: _autoCaptureEnabled
                                    ? const Color(0xFF6EE7B7)
                                    : Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: 7),

                    // Batch vs Single Page Toggle Pill
                    GestureDetector(
                      onTap: () {
                        HapticService.selection();
                        setState(() => _singlePageMode = !_singlePageMode);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.20),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _singlePageMode
                                  ? Icons.crop_portrait_rounded
                                  : Icons.dynamic_feed_rounded,
                              size: 15,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _singlePageMode ? '1-PAGE' : 'BATCH',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Grid Toggle
          _GlassCircleButton(
            icon: _showGrid ? Icons.grid_on_rounded : Icons.grid_off_rounded,
            isActive: _showGrid,
            tooltip: 'Alignment Grid',
            onTap: () {
              HapticService.selection();
              setState(() => _showGrid = !_showGrid);
            },
          ),
          const SizedBox(width: 8),

          // Torch / Flash Toggle
          _GlassCircleButton(
            icon: flashIcon,
            isActive: flashActive,
            activeColor: const Color(0xFFFBBF24),
            tooltip: 'Toggle Torch / Flash',
            onTap: _cycleFlashMode,
          ),
        ],
      ),
    );
  }

  Widget _buildGuidancePill() {
    final isLocking = _lockProgress > 0.15;
    final hasEdges = _displayQuad != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: isLocking
            ? const Color(0xFF064E3B).withValues(alpha: 0.90)
            : Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isLocking
              ? const Color(0xFF10B981)
              : (hasEdges
                  ? const Color(0xFF34D399).withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.18)),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLocking)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                value: _lockProgress,
                strokeWidth: 2.3,
                color: const Color(0xFF34D399),
                backgroundColor: Colors.white24,
              ),
            )
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hasEdges ? const Color(0xFF34D399) : Colors.white54,
              ),
            ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              _statusMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomDock(BuildContext context) {
    final botPad = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, botPad + 14),
      color: const Color(0xFF05080F),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 2-Sided ID Card Step 2 Guidance Banner
          if (_preset == ScannerCapturePreset.idCard && _idCardFrontPage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.40),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.20),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: Color(0xFF34D399),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Front Saved',
                            style: TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Flip card to scan Back',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                        foregroundColor: const Color(0xFF38BDF8),
                      ),
                      onPressed: () {
                        HapticService.selection();
                        Navigator.of(context).pop([_idCardFrontPage!]);
                      },
                      child: const Text(
                        'Done (1-Sided)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Workflow Preset Mode Selector Strip
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: ScannerCapturePreset.values.map((p) {
                final selected = _preset == p;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: GestureDetector(
                    onTap: () {
                      HapticService.selection();
                      setState(() {
                        _preset = p;
                        _idCardFrontPage = null;
                        if (_capturedPages.isEmpty) {
                          _singlePageMode = p.defaultSinglePage;
                        }
                        _statusMessage = _preset == ScannerCapturePreset.idCard
                            ? 'Align FRONT of ID Card within frame'
                            : 'Position document inside frame';
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? Colors.white.withValues(alpha: 0.18)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.35)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            p.icon,
                            size: 14,
                            color: selected
                                ? const Color(0xFF34D399)
                                : Colors.white60,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            p.label,
                            style: TextStyle(
                              color: selected ? Colors.white : Colors.white60,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 12),

          // Main Camera Action Row: Gallery | Dual-Ring Auto/Manual Shutter | Page Stack & Done CTA
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Left: Import from Gallery
              SizedBox(
                width: 104,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: (_isCapturing || _awaitingFlipConfirmation)
                          ? null
                          : _importFromGallery,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.photo_library_outlined,
                              color: Colors.white,
                              size: 19,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Gallery',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Center: Pro Dual-Ring Shutter with Live Auto-Capture Progress Arc
              GestureDetector(
                onTap: (_isCapturing || _awaitingFlipConfirmation)
                    ? null
                    : () => _capturePhoto(isAutoTriggered: false),
                child: SizedBox(
                  width: 80,
                  height: 80,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Outer ring + progress arc
                      SizedBox(
                        width: 78,
                        height: 78,
                        child: CircularProgressIndicator(
                          value: _lockProgress > 0.05 ? _lockProgress : 1.0,
                          strokeWidth: _lockProgress > 0.05 ? 4.2 : 2.8,
                          color: _lockProgress > 0.05
                              ? const Color(0xFF10B981)
                              : Colors.white.withValues(alpha: 0.85),
                          backgroundColor: Colors.white24,
                        ),
                      ),
                      // Inner tactile shutter disc
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: _isCapturing ? 54 : 62,
                        height: _isCapturing ? 54 : 62,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _displayQuad != null
                              ? const Color(0xFF10B981)
                              : Colors.white,
                          boxShadow: [
                            if (_displayQuad != null)
                              BoxShadow(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.45),
                                blurRadius: 18,
                              ),
                          ],
                        ),
                        child: Icon(
                          _autoCaptureEnabled && _displayQuad != null
                              ? Icons.document_scanner_rounded
                              : Icons.camera_alt_rounded,
                          color: _displayQuad != null
                              ? Colors.white
                              : const Color(0xFF0F172A),
                          size: 25,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Right: Captured Stack & Done Button
              SizedBox(
                width: 104,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _capturedPages.isEmpty
                      ? const SizedBox.shrink()
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: _finishSession,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF10B981), Color(0xFF059669)],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF10B981)
                                        .withValues(alpha: 0.40),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 34,
                                      height: 34,
                                      child: Image.file(
                                        File(_capturedPages.last.imagePath),
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Done (${_capturedPages.length})',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const Text(
                                        'Review →',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionFallback() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Color(0xFF34D399),
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Camera Access Needed',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Grant camera permission to enable live edge tracking and hands-free automatic document capture.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    if (_permissionPermanentlyDenied) {
                      await openAppSettings();
                    } else {
                      await _initCameraFlow();
                    }
                  },
                  icon: const Icon(Icons.lock_open_rounded, size: 18),
                  label: Text(
                    _permissionPermanentlyDenied
                        ? 'Open App Settings'
                        : 'Grant Camera Permission',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _importFromGallery,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Import from Gallery Instead'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraErrorFallback() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.warningOrange,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              _cameraError ?? 'Camera unavailable',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13.5),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _importFromGallery,
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: const Text('Import Document Images'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool isActive;
  final Color activeColor;

  const _GlassCircleButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.isActive = false,
    this.activeColor = const Color(0xFF34D399),
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive
                ? activeColor.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.12),
            border: Border.all(
              color: isActive
                  ? activeColor
                  : Colors.white.withValues(alpha: 0.20),
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isActive ? activeColor : Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Renders the live 60fps document boundary polygon, corner L-anchors,
/// steady-lock progress reticle, optional rule-of-thirds grid, and focus box.
class _LiveScannerHudPainter extends CustomPainter {
  final Float64List? quad;
  final double lockProgress;
  final double confidence;
  final bool showGrid;
  final Offset? focusPoint;
  final bool autoMode;

  _LiveScannerHudPainter({
    required this.quad,
    required this.lockProgress,
    required this.confidence,
    required this.showGrid,
    required this.focusPoint,
    required this.autoMode,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Optional alignment grid
    if (showGrid) {
      final gridPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..strokeWidth = 0.8;
      canvas.drawLine(
        Offset(size.width / 3, 0),
        Offset(size.width / 3, size.height),
        gridPaint,
      );
      canvas.drawLine(
        Offset(size.width * 2 / 3, 0),
        Offset(size.width * 2 / 3, size.height),
        gridPaint,
      );
      canvas.drawLine(
        Offset(0, size.height / 3),
        Offset(size.width, size.height / 3),
        gridPaint,
      );
      canvas.drawLine(
        Offset(0, size.height * 2 / 3),
        Offset(size.width, size.height * 2 / 3),
        gridPaint,
      );
    }

    // 2. Tap-to-focus reticle
    if (focusPoint != null) {
      final fp = Offset(
        focusPoint!.dx * size.width,
        focusPoint!.dy * size.height,
      );
      final rect = Rect.fromCenter(center: fp, width: 56, height: 56);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        Paint()
          ..color = const Color(0xFFFBBF24)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke,
      );
    }

    // 3. Subtle viewfinder corner brackets when searching for document
    final q = quad;
    if (q == null) {
      _drawSearchingFrameBrackets(canvas, size);
      return;
    }

    // 4. Live Detected Document Polygon
    final p0 = Offset(q[0] * size.width, q[1] * size.height);
    final p1 = Offset(q[2] * size.width, q[3] * size.height);
    final p2 = Offset(q[4] * size.width, q[5] * size.height);
    final p3 = Offset(q[6] * size.width, q[7] * size.height);

    final poly = Path()
      ..moveTo(p0.dx, p0.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..close();

    // Subtle exterior vignette scrim to spotlight the detected paper
    final scrim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      poly,
    );
    canvas.drawPath(
      scrim,
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );

    final isLocked = lockProgress >= 0.40;
    final accent = isLocked
        ? const Color(0xFF10B981) // Emerald lock
        : const Color(0xFF38BDF8); // Electric sky tracking

    // Translucent document surface highlight
    canvas.drawPath(
      poly,
      Paint()
        ..color = accent.withValues(alpha: 0.14 + 0.12 * lockProgress)
        ..style = PaintingStyle.fill,
    );

    // Outer soft neon glow
    canvas.drawPath(
      poly,
      Paint()
        ..color = accent.withValues(alpha: 0.42)
        ..strokeWidth = 7.0
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    // Crisp vector edge stroke
    canvas.drawPath(
      poly,
      Paint()
        ..color = accent
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );

    // Corner precision nodes
    for (final pt in [p0, p1, p2, p3]) {
      canvas.drawCircle(
        pt,
        11.0,
        Paint()..color = accent.withValues(alpha: 0.30),
      );
      canvas.drawCircle(
        pt,
        5.5,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        pt,
        3.2,
        Paint()..color = accent,
      );
    }

    // Center Auto-Capture Progress Ring over document centroid when locking steady
    if (autoMode && lockProgress > 0.12) {
      final center = Offset(
        (p0.dx + p1.dx + p2.dx + p3.dx) * 0.25,
        (p0.dy + p1.dy + p2.dy + p3.dy) * 0.25,
      );
      canvas.drawCircle(
        center,
        28,
        Paint()..color = Colors.black.withValues(alpha: 0.55),
      );
      canvas.drawCircle(
        center,
        24,
        Paint()
          ..color = Colors.white24
          ..strokeWidth = 3.2
          ..style = PaintingStyle.stroke,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 24),
        -math.pi / 2,
        2 * math.pi * lockProgress,
        false,
        Paint()
          ..color = const Color(0xFF34D399)
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _drawSearchingFrameBrackets(Canvas canvas, Size size) {
    // Full-frame commercial viewfinder guide brackets (~90% width x ~88% height)
    // encouraging natural close-up scanning without wasted border margins.
    final marginX = size.width * 0.05;
    final marginTop = size.height * 0.05;
    final marginBot = size.height * 0.10;
    final rect = Rect.fromLTRB(
      marginX,
      marginTop,
      size.width - marginX,
      size.height - marginBot,
    );
    if (rect.width <= 40 || rect.height <= 40) return;

    const len = 26.0;
    const rad = 12.0;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.42)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + len)
        ..lineTo(rect.left, rect.top + rad)
        ..quadraticBezierTo(rect.left, rect.top, rect.left + rad, rect.top)
        ..lineTo(rect.left + len, rect.top),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - len, rect.top)
        ..lineTo(rect.right - rad, rect.top)
        ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + rad)
        ..lineTo(rect.right, rect.top + len),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right, rect.bottom - len)
        ..lineTo(rect.right, rect.bottom - rad)
        ..quadraticBezierTo(
          rect.right,
          rect.bottom,
          rect.right - rad,
          rect.bottom,
        )
        ..lineTo(rect.right - len, rect.bottom),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left + len, rect.bottom)
        ..lineTo(rect.left + rad, rect.bottom)
        ..quadraticBezierTo(
          rect.left,
          rect.bottom,
          rect.left,
          rect.bottom - rad,
        )
        ..lineTo(rect.left, rect.bottom - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _LiveScannerHudPainter oldDelegate) {
    return true;
  }
}
