import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../core/constants.dart';

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  // Pick image from gallery
  Future<XFile?> pickImage() async {
    return await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
  }

  // Pick image from camera
  Future<XFile?> takePhoto() async {
    return await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
  }

  // Upload avatar
  Future<String> uploadAvatar(String userId, XFile file) async {
    final ref = _storage
        .ref()
        .child(AppConstants.avatarsPath)
        .child('$userId.jpg');
    
    if (kIsWeb) {
      await ref.putData(
        await file.readAsBytes(),
        SettableMetadata(contentType: 'image/jpeg'),
      );
    } else {
      await ref.putFile(
        File(file.path),
        SettableMetadata(contentType: 'image/jpeg'),
      );
    }

    return await ref.getDownloadURL();
  }

  // Upload screenshot
  Future<String> uploadScreenshot(String reviewId, XFile file) async {
    try {
      final fileName = '${reviewId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ref = _storage
          .ref()
          .child(AppConstants.screenshotsPath)
          .child(fileName);
      
      debugPrint('Uploading screenshot for review: $reviewId');
      
      if (kIsWeb) {
        final bytes = await file.readAsBytes();
        debugPrint('Screenshot bytes length: ${bytes.length}');
        await ref.putData(
          bytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
      } else {
        await ref.putFile(
          File(file.path),
          SettableMetadata(contentType: 'image/jpeg'),
        );
      }

      final downloadUrl = await ref.getDownloadURL();
      debugPrint('Screenshot uploaded successfully: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('Screenshot upload error: $e');
      rethrow;
    }
  }

  // Delete file
  Future<void> deleteFile(String url) async {
    try {
      await _storage.refFromURL(url).delete();
    } catch (_) {
      // File might not exist
    }
  }
}
