import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../core/app_strings.dart';
import '../core/app_theme.dart';

/// In-app Flutter camera screen for "Scan Label (Camera)" with:
/// - Explicit top & bottom Back buttons (never relies on OS gesture back)
/// - Built-in photo review + optional Crop + immediate "Scan Label" confirmation
class LabelCameraScreen extends StatefulWidget {
  final String cropTitle;
  final Color toolbarColor;

  const LabelCameraScreen({
    super.key,
    required this.cropTitle,
    required this.toolbarColor,
  });

  @override
  State<LabelCameraScreen> createState() => _LabelCameraScreenState();
}

class _LabelCameraScreenState extends State<LabelCameraScreen> {
  CameraController? _camController;
  bool _initializing = true;
  bool _capturing = false;
  String? _errorText;
  String? _capturedPath;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializing = true;
      _errorText = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializing = false;
          _errorText = 'No camera found.';
        });
        return;
      }
      final selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.high, // 1280x720 (16:9 native HD webcam match)
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camController = controller;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _errorText = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _camController?.dispose();
    super.dispose();
  }

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop<String?>(null);
    }
  }

  Future<void> _capture() async {
    final ctrl = _camController;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final shot = await ctrl.takePicture();
      if (!mounted) return;
      setState(() {
        _capturedPath = shot.path;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _cropCaptured() async {
    final path = _capturedPath;
    if (path == null) return;
    final cropped = await ImageCropper().cropImage(
      sourcePath: path,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 98,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: widget.cropTitle,
          toolbarColor: widget.toolbarColor,
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: false,
          hideBottomControls: false,
        ),
      ],
    );
    if (!mounted || cropped == null) return;
    setState(() {
      _capturedPath = cropped.path;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final ctrl = _camController;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: s.backButton,
          onPressed: _goBack,
        ),
        title: Text(s.scanCameraButton),
      ),
      body: _capturedPath != null
          ? _buildCapturedReview(context, s)
          : Stack(
              fit: StackFit.expand,
              children: [
                if (_initializing)
                  const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                else if (_errorText != null ||
                    ctrl == null ||
                    !ctrl.value.isInitialized)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _errorText ?? 'Camera unavailable',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  )
                else
                  Center(
                    child: CameraPreview(ctrl),
                  ),

                // Ingredient label guide box
                IgnorePointer(
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      height: 210,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2.8,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),

                // Bottom hint + Back & Capture buttons
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            s.labelCameraHint,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: _goBack,
                              style: OutlinedButton.styleFrom(
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.92),
                                foregroundColor: Colors.black87,
                                side: BorderSide.none,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 19,
                              ),
                              label: Text(
                                s.backButton,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: (_initializing || _capturing)
                                    ? null
                                    : _capture,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.accentColor(context),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                                icon: _capturing
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.camera_alt_rounded),
                                label: Text(
                                  s.capturePhotoBtn,
                                  style: const TextStyle(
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
              ],
            ),
    );
  }

  Widget _buildCapturedReview(BuildContext context, AppStrings s) {
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(
                  File(_capturedPath!),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            color: Colors.black87,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _goBack,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.90),
                        foregroundColor: Colors.black87,
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: Text(
                        s.backButton,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _capturedPath = null),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(s.retakePhotoBtn),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _cropCaptured,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(Icons.crop_rounded, size: 18),
                      label: Text(s.cropPhotoBtn),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop<String?>(_capturedPath);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentColor(context),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: Text(
                      s.usePhotoBtn,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// In-app wrapper screen for "From Gallery" with explicit top & bottom Back buttons
/// so users on gesture-navigation emulators/phones always have a visible Back exit.
class GalleryScanScreen extends StatefulWidget {
  final ImagePicker picker;
  final String cropTitle;
  final Color toolbarColor;

  const GalleryScanScreen({
    super.key,
    required this.picker,
    required this.cropTitle,
    required this.toolbarColor,
  });

  @override
  State<GalleryScanScreen> createState() => _GalleryScanScreenState();
}

class _GalleryScanScreenState extends State<GalleryScanScreen> {
  String? _selectedPath;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pickFromGallery());
  }

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop<String?>(null);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final XFile? picked = await widget.picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100,
      );
      if (!mounted) return;
      if (picked != null) {
        setState(() => _selectedPath = picked.path);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _cropSelected() async {
    final path = _selectedPath;
    if (path == null) return;
    final cropped = await ImageCropper().cropImage(
      sourcePath: path,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 98,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: widget.cropTitle,
          toolbarColor: widget.toolbarColor,
          toolbarWidgetColor: Colors.white,
          lockAspectRatio: false,
          hideBottomControls: false,
        ),
      ],
    );
    if (!mounted || cropped == null) return;
    setState(() => _selectedPath = cropped.path);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      backgroundColor: AppTheme.canvasBg(context),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppTheme.appBarGrad(context)),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: s.backButton,
          onPressed: _goBack,
        ),
        title: Text(s.scanGalleryButton),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _selectedPath != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.file(
                          File(_selectedPath!),
                          fit: BoxFit.contain,
                        ),
                      )
                    : Center(
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AppTheme.cardBg(context),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppTheme.borderColor(context),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                size: 48,
                                color: AppTheme.accentColor(context),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.galleryEmptyHint,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: AppTheme.textMuted(context),
                                    ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _picking ? null : _pickFromGallery,
                                icon: const Icon(Icons.folder_open_rounded),
                                label: Text(s.chooseGalleryBtn),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: AppTheme.cardBg(context),
                border: Border(
                  top: BorderSide(color: AppTheme.borderColor(context)),
                ),
              ),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _goBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(
                      s.backButton,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (_selectedPath != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _cropSelected,
                      icon: const Icon(Icons.crop_rounded, size: 18),
                      label: Text(s.cropPhotoBtn),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop<String?>(_selectedPath);
                        },
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          s.usePhotoBtn,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _picking ? null : _pickFromGallery,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text(s.chooseGalleryBtn),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
