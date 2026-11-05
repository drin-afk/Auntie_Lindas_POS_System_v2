import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Service responsible for capturing and uploading product photos,
/// automatically resizing them to HD quality (1024x1024 max, 92% quality)
/// and persisting them into the application documents directory.
class ProductPhotoService {
  ProductPhotoService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Picks an image from the device photo gallery, automatically resizing to HD.
  Future<String?> pickFromGallery() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 92,
      );
      if (picked == null) return null;
      return await _persistImage(picked.path);
    } catch (e) {
      debugPrint('Error picking image from gallery: $e');
      return null;
    }
  }

  /// Takes a photo using the device camera, automatically resizing to HD.
  Future<String?> pickFromCamera() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 92,
      );
      if (picked == null) return null;
      return await _persistImage(picked.path);
    } catch (e) {
      debugPrint('Error capturing photo with camera: $e');
      return null;
    }
  }

  /// Persists the image file into `<app_documents>/product_photos/` so it remains
  /// available across app sessions and cache clears.
  Future<String> _persistImage(String originalPath) async {
    try {
      final sourceFile = File(originalPath);
      if (!sourceFile.existsSync()) return originalPath;

      final docsDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory('${docsDir.path}${Platform.pathSeparator}product_photos');
      if (!photosDir.existsSync()) {
        await photosDir.create(recursive: true);
      }

      final ext = originalPath.contains('.')
          ? originalPath.split('.').last.toLowerCase()
          : 'jpg';
      final fileName =
          'prod_${DateTime.now().millisecondsSinceEpoch}_${originalPath.hashCode.abs() % 10000}.$ext';
      final targetPath = '${photosDir.path}${Platform.pathSeparator}$fileName';

      final savedFile = await sourceFile.copy(targetPath);
      return savedFile.path;
    } catch (e) {
      // In test environments or platforms where path_provider is not available,
      // fallback to the original file path.
      debugPrint('Could not persist image to documents dir, using original path: $e');
      return originalPath;
    }
  }
}
