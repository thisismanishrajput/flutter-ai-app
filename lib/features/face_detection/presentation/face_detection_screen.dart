import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_ml_kit/google_ml_kit.dart';
import 'dart:io';
import '../../../core/permissions/camera_permission.dart';
import '../data/face_detector_service.dart';
import 'face_painter.dart';

class FaceDetectionScreen extends StatefulWidget {
  const FaceDetectionScreen({super.key});

  @override
  State<FaceDetectionScreen> createState() => _FaceDetectionScreenState();
}

class _FaceDetectionScreenState extends State<FaceDetectionScreen> {
  CameraController? _cameraController;
  final FaceDetectorService _service = FaceDetectorService();
  List<Face> _faces = [];
  bool _isDetecting = false;
  bool _isCameraInitialized = false;
  List<CameraDescription> _cameras = [];
  int _currentCameraIndex = 0;
  String _detectionInfo = 'No faces detected';

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final granted = await CameraPermission.request();
    if (!granted) {
      setState(() {
        _detectionInfo = 'Camera permission denied';
      });
      return;
    }

    try {
      _cameras = await availableCameras();
      await _setupCamera(_currentCameraIndex);
    } catch (e) {
      setState(() {
        _detectionInfo = 'Error initializing camera: $e';
      });
    }
  }

  Future<void> _setupCamera(int cameraIndex) async {
    if (_cameraController != null) {
      await _cameraController!.dispose();
    }

    final camera = _cameras[cameraIndex];
    _cameraController = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    try {
      await _cameraController!.initialize();
      await _cameraController!.startImageStream(_processCameraImage);

      setState(() {
        _isCameraInitialized = true;
        _detectionInfo = 'Detecting faces...';
      });
    } catch (e) {
      setState(() {
        _detectionInfo = 'Error starting camera: $e';
      });
    }
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2) return;

    setState(() {
      _isCameraInitialized = false;
    });

    _currentCameraIndex = (_currentCameraIndex + 1) % _cameras.length;
    await _setupCamera(_currentCameraIndex);
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isDetecting) return;
    _isDetecting = true;

    try {
      final inputImage = _convertCameraImage(image);
      if (inputImage != null) {
        final faces = await _service.detectFaces(inputImage);

        if (mounted) {
          setState(() {
            _faces = faces;
            _detectionInfo = faces.isEmpty
                ? 'No faces detected'
                : '${faces.length} face${faces.length > 1 ? 's' : ''} detected';
          });
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error processing image: $e');
      }
    } finally {
      _isDetecting = false;
    }
  }

  InputImage? _convertCameraImage(CameraImage image) {
    try {
      final camera = _cameras[_currentCameraIndex];
      final sensorOrientation = camera.sensorOrientation;

      InputImageRotation? rotation;
      if (Platform.isIOS) {
        rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
      } else if (Platform.isAndroid) {
        var rotationCompensation = sensorOrientation;
        final orientations = {
          DeviceOrientation.portraitUp: 0,
          DeviceOrientation.landscapeLeft: 90,
          DeviceOrientation.portraitDown: 180,
          DeviceOrientation.landscapeRight: 270,
        };

        rotationCompensation =
            (sensorOrientation - (orientations[_cameraController!.value.deviceOrientation] ?? 0) + 360) % 360;

        rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
      }

      rotation ??= InputImageRotation.rotation0deg;

      final format = Platform.isAndroid
          ? InputImageFormat.nv21
          : InputImageFormat.bgra8888;

      final WriteBuffer allBytes = WriteBuffer();
      for (final plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: format,
          bytesPerRow: image.planes[0].bytesPerRow,
        ),
      );
    } catch (e) {
      if (kDebugMode) {
        print('Error converting image: $e');
      }
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Face Detection'),
        backgroundColor: Colors.black87,
        elevation: 0,
      ),
      body: !_isCameraInitialized
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 20),
            Text(
              _detectionInfo,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      )
          : Stack(
        fit: StackFit.expand,
        children: [
          // Camera Preview
          CameraPreview(_cameraController!),

          // Face Detection Overlay
          CustomPaint(
            painter: FacePainter(
              _faces,
              Size(
                _cameraController!.value.previewSize!.height,
                _cameraController!.value.previewSize!.width,
              ),
            ),
          ),

          // Detection Info
          Positioned(
            top: 20,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 12,
              ),
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _faces.isNotEmpty
                        ? Icons.face
                        : Icons.face_outlined,
                    color: _faces.isNotEmpty
                        ? Colors.greenAccent
                        : Colors.white70,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _detectionInfo,
                    style: TextStyle(
                      color: _faces.isNotEmpty
                          ? Colors.greenAccent
                          : Colors.white70,
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Camera Flip Button
          if (_cameras.length > 1)
            Positioned(
              bottom: 30,
              right: 20,
              child: FloatingActionButton(
                onPressed: _flipCamera,
                backgroundColor: Colors.white,
                child: const Icon(
                  Icons.flip_camera_ios,
                  color: Colors.black87,
                  size: 28,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _cameraController?.stopImageStream();
    _cameraController?.dispose();
    _service.dispose();
    super.dispose();
  }
}