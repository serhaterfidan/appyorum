import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

class StorageService {
  final ImagePicker _picker = ImagePicker();

  static const String _imgbbApiUrl = 'https://api.imgbb.com/1/upload';
  static const String _imgbbApiKey = 'af1b9729c8a85d5ea9ce8c3b6fb4e7d8';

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

  // Upload screenshot to ImgBB
  Future<String> uploadScreenshot(String reviewId, XFile file) async {
    try {
      final bytes = await file.readAsBytes();
      debugPrint('Uploading screenshot for review: $reviewId (${bytes.length} bytes)');

      final base64Image = base64Encode(bytes);

      final uri = Uri.parse('$_imgbbApiUrl?key=$_imgbbApiKey');

      final response = await http.post(
        uri,
        body: {
          'image': base64Image,
          'name': '${reviewId}_${DateTime.now().millisecondsSinceEpoch}',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final url = data['data']['url'] as String;
          debugPrint('Screenshot uploaded to ImgBB: $url');
          return url;
        } else {
          throw Exception('ImgBB API returned success: false');
        }
      } else {
        debugPrint('ImgBB API Error ${response.statusCode}: ${response.body}');
        throw Exception('Resim yükleme başarısız: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Screenshot upload error: $e');
      rethrow;
    }
  }

  // Delete file - ImgBB free tier doesn't support deletion via API
  // Images are hosted permanently
  Future<void> deleteFile(String url) async {
    // ImgBB free API does not support deletion
    debugPrint('ImgBB delete not supported, skipping: $url');
  }
}
