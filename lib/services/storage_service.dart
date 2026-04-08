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
    final ref = _storage
        .ref()
        .child(AppConstants.screenshotsPath)
        .child('$reviewId.jpg');
    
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

  // Delete file
  Future<void> deleteFile(String url) async {
    try {
      await _storage.refFromURL(url).delete();
    } catch (_) {
      // File might not exist
    }
  }
}
