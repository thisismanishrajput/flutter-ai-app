import 'package:google_ml_kit/google_ml_kit.dart';

abstract class FaceDetectionRepository {
  Future<List<Face>> detectFaces(InputImage image);
}
