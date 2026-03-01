import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';

class ApiService {
  static String get baseUrl => AppConfig.apiBaseUrl;

  String _audioFormatFromPath(String path) {
    final lower = path.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot == -1 || dot == lower.length - 1) return AppConfig.audioFormat;
    final ext = lower.substring(dot + 1);
    // Common formats the backend might support
    const allowed = {'mp3', 'wav', 'm4a', 'aac', 'flac', 'ogg', 'opus'};
    return allowed.contains(ext) ? ext : AppConfig.audioFormat;
  }

  String _toHex32(int value) {
    final v = value & 0xFFFFFFFF;
    return v.toRadixString(16).padLeft(8, '0');
  }

  // Non-cryptographic fingerprint (safe for debugging; does not reveal the secret)
  String _fnv1a32Hex(String input) {
    const int fnvPrime = 0x01000193;
    int hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * fnvPrime) & 0xFFFFFFFF;
    }
    return _toHex32(hash);
  }

  Map<String, dynamic> _keyDebugInfo(String apiKey) {
    final trimmed = apiKey.trim();
    final hasWhitespace = trimmed.contains(RegExp(r'\s'));
    final hasNonAscii = trimmed.runes.any((r) => r > 0x7F);
    final last4 = trimmed.isEmpty
        ? ''
        : trimmed.substring(max(0, trimmed.length - 4), trimmed.length);
    return {
      'apiKeyLength': trimmed.length,
      'apiKeyLast4': last4,
      'apiKeyFingerprint': _fnv1a32Hex(trimmed),
      'apiKeyHasWhitespace': hasWhitespace,
      'apiKeyHasNonAscii': hasNonAscii,
      'authLooksLikeHfToken': trimmed.startsWith('hf_'),
    };
  }

  Map<String, String> _buildHeaders() {
    final apiKey = AppConfig.apiKey.trim();
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };

    if (apiKey.isNotEmpty) {
      // Primary auth for your Space API (per docs)
      headers['x-api-key'] = apiKey;

      // Some HF deployments expect Bearer tokens; safe to include when key looks like an HF token.
      if (apiKey.startsWith('hf_')) {
        headers['Authorization'] = 'Bearer $apiKey';
      }
    }

    if (kDebugMode) {
      debugPrint(
        '[ApiService] Using apiBaseUrl=$baseUrl, endpoint=${AppConfig.analyzeVoiceEndpoint}, '
        'apiKeyPresent=${apiKey.isNotEmpty}, looksLikeHfToken=${apiKey.startsWith('hf_')}',
      );
    }

    return headers;
  }
  
  /// Analyzes audio file and returns whether voice is AI or Human
  /// Returns a map with 'result' and 'confidence'
  /// Includes retry logic for transient network errors (DNS, socket)
  Future<Map<String, dynamic>> analyzeVoice(String audioFilePath) async {
    try {
      final file = File(audioFilePath);
      if (!await file.exists()) {
        throw Exception('Audio file not found');
      }

      // Read audio file as bytes
      final audioBytes = await file.readAsBytes();
      
      // Convert to base64
      final audioBase64 = base64Encode(audioBytes);
      
      // Create JSON request body
      final audioFormat = _audioFormatFromPath(audioFilePath);
      final requestBody = {
        'language': AppConfig.defaultLanguage,
        'audioFormat': audioFormat,
        'audioBase64': audioBase64,
        'threshold': AppConfig.detectionThreshold,
      };
      
      // Send POST request with retry for transient network errors
      final requestUrl = '$baseUrl${AppConfig.analyzeVoiceEndpoint}';
      final keyInfo = _keyDebugInfo(AppConfig.apiKey);
      final encodedBody = json.encode(requestBody);

      http.Response? response;
      String? lastError;
      const maxRetries = 3;
      for (int attempt = 0; attempt < maxRetries; attempt++) {
        try {
          if (attempt > 0) {
            // Exponential backoff: 2s, 4s
            final delay = Duration(seconds: 2 * attempt);
            if (kDebugMode) debugPrint('[ApiService] Retry #$attempt after ${delay.inSeconds}s');
            await Future.delayed(delay);
          }
          response = await http.post(
            Uri.parse(requestUrl),
            headers: _buildHeaders(),
            body: encodedBody,
          );
          break; // success, exit retry loop
        } on SocketException catch (e) {
          lastError = 'SocketException: $e';
          if (kDebugMode) debugPrint('[ApiService] Attempt ${attempt + 1}/$maxRetries failed: $lastError');
        } on http.ClientException catch (e) {
          lastError = 'ClientException: $e';
          if (kDebugMode) debugPrint('[ApiService] Attempt ${attempt + 1}/$maxRetries failed: $lastError');
        }
      }

      if (response == null) {
        return {
          'result': 'Error',
          'confidence': 0.0,
          'success': false,
          'error': 'Network error after $maxRetries retries: $lastError',
          'httpStatus': null,
          'responseBody': null,
          'requestUrl': requestUrl,
          'audioFormatSent': audioFormat,
          ...keyInfo,
        };
      }

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        // Parse response
        String result = 'Unknown';
        if (data['classification'] == 'AI_GENERATED') {
          result = 'AI';
        } else if (data['classification'] == 'HUMAN') {
          result = 'Human';
        }
        
        return {
          'result': result,
          'confidence': data['confidenceScore'] ?? 0.0,
          'success': true,
          'explanation': data['explanation'] ?? '',
          'httpStatus': response.statusCode,
          'responseBody': response.body,
          'requestUrl': requestUrl,
          'audioFormatSent': audioFormat,
          ...keyInfo,
        };
      } else {
        return {
          'result': 'Error',
          'confidence': 0.0,
          'success': false,
          'error': 'Server error: ${response.statusCode} - ${response.body}',
          'httpStatus': response.statusCode,
          'responseBody': response.body,
          'requestUrl': requestUrl,
          'audioFormatSent': audioFormat,
          ...keyInfo,
        };
      }
    } catch (e) {
      return {
        'result': 'Error',
        'confidence': 0.0,
        'success': false,
        'error': e.toString(),
        'httpStatus': null,
        'responseBody': null,
        'requestUrl': null,
        'audioFormatSent': null,
        ..._keyDebugInfo(AppConfig.apiKey),
      };
    }
  }

  /// Streams audio chunks for real-time analysis (using base64)
  Future<Map<String, dynamic>> analyzeVoiceRealtime(List<int> audioData) async {
    try {
      // Convert to base64
      final audioBase64 = base64Encode(audioData);
      
      // Create JSON request body
      final requestBody = {
        'language': AppConfig.defaultLanguage,
        'audioFormat': AppConfig.audioFormat,
        'audioBase64': audioBase64,
        'threshold': AppConfig.detectionThreshold,
      };
      
      final requestUrl = '$baseUrl${AppConfig.analyzeRealtimeEndpoint}';
      final keyInfo = _keyDebugInfo(AppConfig.apiKey);
      final response = await http.post(
        Uri.parse(requestUrl),
        headers: _buildHeaders(),
        body: json.encode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        String result = 'Unknown';
        if (data['classification'] == 'AI_GENERATED') {
          result = 'AI';
        } else if (data['classification'] == 'HUMAN') {
          result = 'Human';
        }
        
        return {
          'result': result,
          'confidence': data['confidenceScore'] ?? 0.0,
          'success': true,
          'httpStatus': response.statusCode,
          'responseBody': response.body,
          'requestUrl': requestUrl,
          ...keyInfo,
        };
      } else {
        return {
          'result': 'Error',
          'confidence': 0.0,
          'success': false,
          'httpStatus': response.statusCode,
          'responseBody': response.body,
          'requestUrl': requestUrl,
          ...keyInfo,
        };
      }
    } catch (e) {
      return {
        'result': 'Error',
        'confidence': 0.0,
        'success': false,
        'error': e.toString(),
        'httpStatus': null,
        'responseBody': null,
        'requestUrl': null,
        ..._keyDebugInfo(AppConfig.apiKey),
      };
    }
  }
}
