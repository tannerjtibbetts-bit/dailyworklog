// The computer version's camera: a window showing the computer's camera (a laptop's built-in one or a
// plugged-in webcam) with "Take photo" and "Cancel". Phones use their own camera app instead (image_picker).
import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';

class DesktopCamera {
  DesktopCamera._();

  /// Opens the camera window. Returns the photo's file path, or null if cancelled or there's no camera
  /// (then says so: [noCamera] is shown).
  static Future<String?> take(BuildContext context) async {
    List<CameraDescription> cams;
    try {
      cams = await CameraPlatform.instance.availableCameras();
    } catch (_) {
      cams = const [];
    }
    if (!context.mounted) return null;
    if (cams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(noCamera)));
      return null;
    }
    return Navigator.of(context).push<String>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => _CameraScreen(cams)),
    );
  }

  static const noCamera = 'No camera found on this computer. Use "Choose from gallery" to pick a picture file.';
}

class _CameraScreen extends StatefulWidget {
  final List<CameraDescription> cams;
  const _CameraScreen(this.cams);

  @override
  State<_CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<_CameraScreen> {
  int _which = 0;
  int? _id;
  String? _problem;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    await _close();
    setState(() {
      _problem = null;
      _id = null;
    });
    int? id;
    try {
      id = await CameraPlatform.instance.createCameraWithSettings(
        widget.cams[_which],
        const MediaSettings(resolutionPreset: ResolutionPreset.veryHigh, enableAudio: false),
      );
      await CameraPlatform.instance.initializeCamera(id);
      if (!mounted) {
        await CameraPlatform.instance.dispose(id);
        return;
      }
      setState(() => _id = id);
    } catch (_) {
      if (id != null) {
        try {
          await CameraPlatform.instance.dispose(id);
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _problem =
            "Couldn't start the camera. Check no other program is using it, and that camera access is allowed "
            'for Daily Work Flow in your computer\'s privacy settings.');
      }
    }
  }

  Future<void> _close() async {
    final id = _id;
    _id = null;
    if (id == null) return;
    try {
      await CameraPlatform.instance.dispose(id);
    } catch (_) {}
  }

  @override
  void dispose() {
    unawaited(_close());
    super.dispose();
  }

  Future<void> _snap() async {
    final id = _id;
    if (id == null || _busy) return;
    setState(() => _busy = true);
    try {
      final f = await CameraPlatform.instance.takePicture(id);
      await _close();
      if (mounted) Navigator.of(context).pop(f.path);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("Couldn't take the photo. Please try again.")));
      }
    }
  }

  static String _name(CameraDescription c) {
    final i = c.name.lastIndexOf(' (');
    return i > 0 ? c.name.substring(0, i) : c.name;
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Take photo'),
        actions: [
          if (widget.cams.length > 1)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: DropdownButton<int>(
                value: _which,
                underline: const SizedBox(),
                items: [
                  for (var i = 0; i < widget.cams.length; i++)
                    DropdownMenuItem(value: i, child: Text(_name(widget.cams[i]))),
                ],
                onChanged: (v) {
                  if (v == null || v == _which) return;
                  setState(() => _which = v);
                  _open();
                },
              ),
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Center(
            child: _problem != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_problem!,
                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
                  )
                : id == null
                ? const CircularProgressIndicator()
                : CameraPlatform.instance.buildPreview(id),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 16),
            FilledButton.icon(
              onPressed: id == null || _busy ? null : _snap,
              icon: const Icon(Icons.photo_camera),
              label: const Text('Take photo'),
            ),
          ]),
        ),
      ]),
    );
  }
}
