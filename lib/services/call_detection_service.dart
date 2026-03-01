import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:phone_state/phone_state.dart';
import 'package:record_mp3_plus/record_mp3_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:file_picker/file_picker.dart';
import 'api_service.dart';
import '../config/app_config.dart';

class CallDetectionService extends ChangeNotifier {
  final ApiService _apiService = ApiService();
  
  PhoneState _currentState = PhoneState.nothing();
  String _analysisResult = 'Waiting for call...';
  double _confidence = 0.0;
  bool _isRecording = false;
  bool _isCallRecording = false;  // true when recording was triggered by a phone call
  String? _currentRecordingPath;
  Timer? _analysisTimer;
  bool _isRotatingChunk = false;
  Completer<void>? _rotationCompleter;

  // Debug/diagnostics state
  bool _permissionsGranted = false;
  PermissionStatus? _phonePermission;
  PermissionStatus? _microphonePermission;
  int? _lastApiStatusCode;
  String? _lastApiResponseBody;
  String? _lastApiError;
  DateTime? _lastApiCallAt;
  String? _lastRequestUrl;
  String? _lastAudioFormatSent;
  int? _apiKeyLength;
  String? _apiKeyLast4;
  String? _apiKeyFingerprint;
  bool? _apiKeyHasWhitespace;
  bool? _apiKeyHasNonAscii;
  bool? _authLooksLikeHfToken;
  
  // New: Analysis history for continuous logging
  final List<String> _analysisLog = [];
  int _eventSeq = 0;
  int _analysisSeq = 0;

  // New: last-chunk + request timing stats (for Debug UI)
  String? _lastChunkSource; // 'mic' | 'browse'
  String? _lastChunkPath;
  int? _lastChunkBytes;
  int? _lastChunkIndex;
  int? _lastChunkTotal;
  int? _lastChunkOffsetSeconds;
  int? _lastRequestDurationMs;

  // Browse chunking session control
  int _browseSessionId = 0;

  // Timeline results for UI display
  final List<TimelineEntry> _timelineResults = [];
  DateTime? _recordingStartTime;
  int _chunkCounter = 0;

  // Track whether we were recording before going to background
  bool _wasRecordingBeforePause = false;

  // Getters
  PhoneState get currentState => _currentState;
  String get analysisResult => _analysisResult;
  double get confidence => _confidence;
  bool get isRecording => _isRecording;
  bool get isCallRecording => _isCallRecording;
  bool get isBrowsing => _browseSessionId > 0 && !_isRecording;
  
  List<String> get analysisLog => List.unmodifiable(_analysisLog);
  int get analyzedChunksCount => _analysisSeq;
  List<TimelineEntry> get timelineResults => List.unmodifiable(_timelineResults);

  String? get lastChunkSource => _lastChunkSource;
  String? get lastChunkPath => _lastChunkPath;
  int? get lastChunkBytes => _lastChunkBytes;
  int? get lastChunkIndex => _lastChunkIndex;
  int? get lastChunkTotal => _lastChunkTotal;
  int? get lastChunkOffsetSeconds => _lastChunkOffsetSeconds;
  int? get lastRequestDurationMs => _lastRequestDurationMs;

  void onAppLifecycleChanged(String state) {
    _logEvent('Lifecycle: $state');
    if (state == 'paused' || state == 'inactive') {
      _wasRecordingBeforePause = _isRecording;
    }
    notifyListeners();
  }

  void clearTimeline() {
    _timelineResults.clear();
    _chunkCounter = 0;
    notifyListeners();
  }

  bool get permissionsGranted => _permissionsGranted;
  PermissionStatus? get phonePermission => _phonePermission;
  PermissionStatus? get microphonePermission => _microphonePermission;
  int? get lastApiStatusCode => _lastApiStatusCode;
  String? get lastApiResponseBody => _lastApiResponseBody;
  String? get lastApiError => _lastApiError;
  DateTime? get lastApiCallAt => _lastApiCallAt;
  String? get currentRecordingPath => _currentRecordingPath;
  String? get lastRequestUrl => _lastRequestUrl;
  String? get lastAudioFormatSent => _lastAudioFormatSent;
  int? get apiKeyLength => _apiKeyLength;
  String? get apiKeyLast4 => _apiKeyLast4;
  String? get apiKeyFingerprint => _apiKeyFingerprint;
  bool? get apiKeyHasWhitespace => _apiKeyHasWhitespace;
  bool? get apiKeyHasNonAscii => _apiKeyHasNonAscii;
  bool? get authLooksLikeHfToken => _authLooksLikeHfToken;

  Future<void> refreshPermissions() async {
    try {
      _phonePermission = await Permission.phone.status;
      _microphonePermission = await Permission.microphone.status;
      _permissionsGranted =
          (_phonePermission?.isGranted ?? false) && (_microphonePermission?.isGranted ?? false);
      notifyListeners();
    } catch (_) {
      // If the platform doesn't support these permissions (e.g., web/desktop), keep state as-is.
    }
  }

  Future<bool> requestPermissions() async {
    final result = await _requestPermissions();
    await refreshPermissions();
    return result;
  }

  /// Initialize the service and start listening to phone state
  Future<void> initialize() async {
    // Request permissions
    await requestPermissions();
    
    // Start listening to phone state changes
    PhoneState.stream.listen((PhoneState state) {
      _handlePhoneStateChange(state);
    });
  }

  /// Request all necessary permissions
  Future<bool> _requestPermissions() async {
    // Only request the permissions we truly need.
    // Note: Storage permission is not required when saving to the app's documents
    // directory, and on newer Android versions it may be denied by design.
    const requiredPermissions = <Permission>[
      Permission.phone,
      Permission.microphone,
    ];

    final statuses = await requiredPermissions.request();

    // The returned map can be incomplete depending on platform/OEM;
    // always re-check via `.status` to get a reliable value.
    _phonePermission = statuses[Permission.phone] ?? await Permission.phone.status;
    _microphonePermission =
      statuses[Permission.microphone] ?? await Permission.microphone.status;

    _permissionsGranted =
      (_phonePermission?.isGranted ?? false) && (_microphonePermission?.isGranted ?? false);

    if (!_permissionsGranted) {
      final anyPermanentlyDenied = requiredPermissions.any(
        (permission) => statuses[permission]?.isPermanentlyDenied ?? false,
      );

      _analysisResult = anyPermanentlyDenied
          ? 'Permissions permanently denied. Enable in Settings.'
          : 'Permissions not granted';
      notifyListeners();
      return false;
    }

    if (_analysisResult.contains('Permissions')) {
      _analysisResult = 'Waiting for call...';
      notifyListeners();
    }
    return true;
  }

  /// Handle phone state changes
  void _handlePhoneStateChange(PhoneState state) async {
    // Ignore NOTHING state if we're actively recording — this happens when
    // the user goes to home screen and back during a call.
    if (state.status == PhoneStateStatus.NOTHING && _isRecording) {
      _logEvent('Ignored PhoneState.NOTHING while recording');
      return;
    }

    _currentState = state;
    
    if (state.status == PhoneStateStatus.CALL_STARTED || 
        state.status == PhoneStateStatus.CALL_INCOMING) {
      // Call started or incoming
      if (!_isRecording) {
        _isCallRecording = true;
        clearTimeline();
        _analysisResult = 'Call detected. Starting analysis...';
        notifyListeners();
        await _startRecording();
      }
    } else if (state.status == PhoneStateStatus.CALL_ENDED) {
      // Call ended
      _isCallRecording = false;
      await _stopRecording();
      _analysisResult = 'Call ended';
      notifyListeners();
    }
  }

  /// Start recording audio
  Future<void> _startRecording() async {
    try {
      var hasMicPermission = await Permission.microphone.isGranted;
      if (!hasMicPermission) {
        final micStatus = await Permission.microphone.request();
        hasMicPermission = micStatus.isGranted;
      }

      if (hasMicPermission) {
        _logEvent('Recording start');
        _recordingStartTime = DateTime.now();
        _chunkCounter = 0;
        await _startNewChunk();

        // Start periodic analysis (every N seconds)
        _startPeriodicAnalysis();
      } else {
        _analysisResult = 'Microphone permission not granted';
        notifyListeners();
      }
    } catch (e) {
      _analysisResult = 'Recording error: $e';
      notifyListeners();
    }
  }

  /// Stop recording audio
  Future<void> _stopRecording() async {
    try {
      _analysisTimer?.cancel();
      _analysisTimer = null;

      // Wait for any in-progress chunk rotation to finish before stopping
      if (_isRotatingChunk && _rotationCompleter != null) {
        _logEvent('Waiting for rotation to finish before stop...');
        try {
          await _rotationCompleter!.future.timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              _logEvent('Rotation wait timed out, proceeding with stop');
            },
          );
        } catch (_) {}
      }
      
      if (_isRecording) {
        _logEvent('Recording stop');
        bool stopped = RecordMp3.instance.stop();
        _isRecording = false;
        notifyListeners();
        
        if (stopped && _currentRecordingPath != null) {
          // Give MP3 encoder time to finalize the file
          await Future.delayed(const Duration(milliseconds: 1500));

          final file = File(_currentRecordingPath!);
          if (await file.exists()) {
            final length = await file.length();
            if (length > 5120) {
              // Validate MP3 before sending
              if (await _isValidMp3File(_currentRecordingPath!)) {
                await _analyzeRecording(
                  _currentRecordingPath!,
                  source: 'mic',
                  chunkBytes: length,
                );
              } else {
                _logEvent('Skipped final chunk: invalid MP3');
                _analysisResult = 'Recording invalid, skipped';
              }
            } else {
              _logEvent('Skipped final chunk: too small (${length}B)');
              _analysisResult = 'Recording too short';
              try { await file.delete(); } catch (_) {}
            }
          } else {
            _logEvent('Final recording file missing');
            _analysisResult = 'Recording file not found';
          }
        }
        
        notifyListeners();
      }
    } catch (e) {
      _analysisResult = 'Stop recording error: $e';
      notifyListeners();
    }
  }

  /// Start periodic analysis during the call
  void _startPeriodicAnalysis() {
    _analysisTimer?.cancel();
    _analysisTimer = Timer.periodic(
      Duration(seconds: AppConfig.analysisIntervalSeconds), 
      (timer) async {
      _logEvent('Timer tick (interval=${AppConfig.analysisIntervalSeconds}s)');
      
      if (_isRecording) {
        if (_isRotatingChunk) {
          _logEvent('Timer tick skipped: rotate in progress');
        } else {
          await _rotateChunkAndAnalyze();
        }
      } else {
        // If meant to be recording but flag is off, stop timer
        timer.cancel();
      }
    });
  }

  Future<bool> _startNewChunk() async {
    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    // Use specific subdirectory for recordings to keep things clean
    final recDir = Directory('${directory.path}/recordings');
    if (!await recDir.exists()) {
      await recDir.create(recursive: true);
    }
    
    // Natively record to MP3
    _currentRecordingPath = '${recDir.path}/rec_$timestamp.mp3';

    _logEvent('Chunk started: ${_currentRecordingPath!.split('/').last}');

    bool recorderFailed = false;

    // Start recording
    RecordMp3.instance.start(_currentRecordingPath!, (type) {
      recorderFailed = true;
      _isRecording = false;
      _analysisTimer?.cancel();
      if (kDebugMode) {
        debugPrint("RecordMp3 error: $type");
      }
      _analysisResult = "Recording Error: $type";
      _logEvent('Recorder error callback: $type');
      notifyListeners();
    });

    // Give recorder a moment to initialize and verify it started
    await Future.delayed(const Duration(milliseconds: 300));

    if (recorderFailed) {
      _logEvent('Recorder failed to start');
      _isRecording = false;
      notifyListeners();
      return false;
    }

    _isRecording = true;
    notifyListeners();
    return true;
  }

  Future<void> _rotateChunkAndAnalyze() async {
    if (_isRotatingChunk) return;
    _isRotatingChunk = true;
    _rotationCompleter = Completer<void>();

    try {
      // 1. Stop current chunk
      bool success = RecordMp3.instance.stop();
      _isRecording = false;
      
      final oldPath = _currentRecordingPath;

      if (oldPath != null) {
        _logEvent('Chunk stopped: ${oldPath.split('/').last} (stop=${success})');
      }

      // 2. Wait for MP3 encoder to fully flush the file to disk
      await Future.delayed(const Duration(milliseconds: 1500));

      // 3. Verify the old file is stable (poll size to ensure flush complete)
      int? validatedLength;
      bool isValid = false;
      if (oldPath != null) {
        final file = File(oldPath);
        if (await file.exists()) {
          int size1 = await file.length();
          await Future.delayed(const Duration(milliseconds: 300));
          int size2 = await file.length();
          if (size2 != size1) {
            _logEvent('File still flushing, waiting more...');
            await Future.delayed(const Duration(milliseconds: 700));
          }
          validatedLength = await file.length();
          if (validatedLength > 5120) {
            isValid = await _isValidMp3File(oldPath);
            if (!isValid) {
              _logEvent('Skipped chunk: invalid MP3 structure');
              try { await file.delete(); } catch (_) {}
            }
          } else {
            _logEvent('Skipped tiny chunk: ${validatedLength}B');
            try { await file.delete(); } catch (_) {}
          }
        } else {
          _logEvent('Error: File missing after rotation');
        }
      }

      // 4. Start the next recording chunk BEFORE the API call
      //    The old file is fully flushed and validated above, new chunk writes
      //    to a different file, so there's no conflict.
      final started = await _startNewChunk();
      if (!started) {
        _logEvent('Failed to start new chunk after rotation');
        _analysisTimer?.cancel();
      }

      // 5. Now mark rotation as done so timer ticks aren't blocked
      _isRotatingChunk = false;
      if (!_rotationCompleter!.isCompleted) {
        _rotationCompleter!.complete();
      }

      // 6. Analyze the old chunk (runs while new chunk is recording)
      if (oldPath != null && isValid && validatedLength != null) {
        _logEvent('Sending chunk (mic): ${(validatedLength / 1024).toStringAsFixed(1)}KB');
        await _analyzeRecording(
          oldPath,
          source: 'mic',
          chunkBytes: validatedLength,
        );
      }
    } catch (e) {
      _analysisResult = 'Chunk rotate error: $e';
      _logEvent('Chunk rotate error: $e');
      notifyListeners();
    } finally {
      // Ensure flags are cleared even if we hit the catch block
      _isRotatingChunk = false;
      if (_rotationCompleter != null && !_rotationCompleter!.isCompleted) {
        _rotationCompleter!.complete();
      }
    }
  }

  /// Check if a file has valid MP3 structure (ID3 tag or sync word)
  Future<bool> _isValidMp3File(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return false;
      final length = await file.length();
      if (length < 10) return false;

      final bytes = Uint8List.fromList(
        await file.openRead(0, length < 4096 ? length : 4096).fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        ),
      );

      // Check for ID3v2 tag
      int cursor = _skipId3v2Tag(bytes);

      // Search for a valid MP3 frame sync word
      while (cursor + 4 <= bytes.length) {
        final frame = _parseMp3FrameHeader(bytes, cursor);
        if (frame != null) return true;
        cursor++;
      }
      return false;
    } catch (e) {
      _logEvent('MP3 validation error: $e');
      return false;
    }
  }

  /// Analyze the recorded audio
  Future<void> _analyzeRecording(
    String audioPath, {
    required String source,
    int? chunkIndex,
    int? chunkTotal,
    int? chunkOffsetSeconds,
    int? chunkBytes,
  }) async {
    _analysisSeq++;
    _lastChunkSource = source;
    _lastChunkPath = audioPath;
    _lastChunkBytes = chunkBytes;
    _lastChunkIndex = chunkIndex;
    _lastChunkTotal = chunkTotal;
    _lastChunkOffsetSeconds = chunkOffsetSeconds;

    final chunkLabel = (chunkIndex != null && chunkTotal != null)
        ? ' chunk=${chunkIndex + 1}/$chunkTotal'
        : '';
    final offsetLabel = (chunkOffsetSeconds != null) ? ' offset=${chunkOffsetSeconds}s' : '';
    final sizeLabel = (chunkBytes != null) ? ' size=${(chunkBytes / 1024).toStringAsFixed(1)}KB' : '';

    _analysisResult = 'Analyzing...';
    _logEvent('Analyze start ($source)$chunkLabel$offsetLabel$sizeLabel');
    notifyListeners();

    final startedAt = DateTime.now();
    final result = await _apiService.analyzeVoice(audioPath);
    _lastRequestDurationMs = DateTime.now().difference(startedAt).inMilliseconds;
    
    _lastApiCallAt = DateTime.now();
    _lastApiStatusCode = result['httpStatus'] as int?;
    _lastApiResponseBody = result['responseBody'] as String?;
    _lastApiError = result['error'] as String?;
    _lastRequestUrl = result['requestUrl'] as String?;
    _lastAudioFormatSent = result['audioFormatSent'] as String?;
    _apiKeyLength = result['apiKeyLength'] as int?;
    _apiKeyLast4 = result['apiKeyLast4'] as String?;
    _apiKeyFingerprint = result['apiKeyFingerprint'] as String?;
    _apiKeyHasWhitespace = result['apiKeyHasWhitespace'] as bool?;
    _apiKeyHasNonAscii = result['apiKeyHasNonAscii'] as bool?;
    _authLooksLikeHfToken = result['authLooksLikeHfToken'] as bool?;

    if (result['success'] == true) {
      _analysisResult = result['result'];
      _confidence = result['confidence'] ?? 0.0;
      _logEvent(
        'Analyze ok ($source)$chunkLabel: $_analysisResult '
        '(${(_confidence * 100).toStringAsFixed(1)}%) '
        'http=${_lastApiStatusCode ?? '-'} '
        'ms=${_lastRequestDurationMs ?? '-'}',
      );

      // Add to timeline
      _addTimelineEntry(
        source: source,
        result: _analysisResult,
        confidence: _confidence,
        chunkIndex: chunkIndex,
        chunkOffsetSeconds: chunkOffsetSeconds,
      );
    } else {
      _analysisResult = 'Analysis failed: ${result['error'] ?? 'Unknown error'}';
      _confidence = 0.0;
      _logEvent(
        'Analyze failed ($source)$chunkLabel: '
        'http=${_lastApiStatusCode ?? '-'} '
        'ms=${_lastRequestDurationMs ?? '-'} '
        '${result['error']}',
      );

      // Add error entry to timeline
      _addTimelineEntry(
        source: source,
        result: 'Error',
        confidence: 0.0,
        chunkIndex: chunkIndex,
        chunkOffsetSeconds: chunkOffsetSeconds,
        error: result['error']?.toString(),
      );
    }

    // Clean up analyzed chunk files to prevent storage buildup
    try {
      final f = File(audioPath);
      if (await f.exists()) await f.delete();
    } catch (_) {}
    
    notifyListeners();
  }

  void _addTimelineEntry({
    required String source,
    required String result,
    required double confidence,
    int? chunkIndex,
    int? chunkOffsetSeconds,
    String? error,
  }) {
    final interval = AppConfig.analysisIntervalSeconds;
    int startSec;
    int endSec;

    if (chunkOffsetSeconds != null) {
      // Browse mode — offset is known from chunker
      startSec = chunkOffsetSeconds;
      endSec = chunkOffsetSeconds + interval;
    } else {
      // Mic mode — use chunk counter
      startSec = _chunkCounter * interval;
      endSec = startSec + interval;
      _chunkCounter++;
    }

    _timelineResults.add(TimelineEntry(
      startSec: startSec,
      endSec: endSec,
      result: result,
      confidence: confidence,
      source: source,
      error: error,
    ));
  }
  
  void _logEvent(String message) {
    _eventSeq++;
    final time = DateTime.now().toString().split(' ')[1].substring(0, 8);
    _analysisLog.insert(0, '[$time] e$_eventSeq a$_analysisSeq: $message');
    if (_analysisLog.length > 20) {
      _analysisLog.removeLast();
    }
  }

  int _readU16LE(Uint8List bytes, int offset) {
    return bytes[offset] | (bytes[offset + 1] << 8);
  }

  int _readU32LE(Uint8List bytes, int offset) {
    return bytes[offset] |
        (bytes[offset + 1] << 8) |
        (bytes[offset + 2] << 16) |
        (bytes[offset + 3] << 24);
  }

  Uint8List _u32le(int value) {
    return Uint8List.fromList([
      value & 0xFF,
      (value >> 8) & 0xFF,
      (value >> 16) & 0xFF,
      (value >> 24) & 0xFF,
    ]);
  }

  Uint8List _u16le(int value) {
    return Uint8List.fromList([
      value & 0xFF,
      (value >> 8) & 0xFF,
    ]);
  }

  int _readSynchsafeU32(Uint8List bytes, int offset) {
    // 4 bytes, 7 bits each
    return ((bytes[offset] & 0x7F) << 21) |
        ((bytes[offset + 1] & 0x7F) << 14) |
        ((bytes[offset + 2] & 0x7F) << 7) |
        (bytes[offset + 3] & 0x7F);
  }

  int _skipId3v2Tag(Uint8List bytes) {
    if (bytes.length < 10) return 0;
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      // 'ID3'
      final flags = bytes[5];
      final tagSize = _readSynchsafeU32(bytes, 6);
      final hasFooter = (flags & 0x10) != 0;
      final total = 10 + tagSize + (hasFooter ? 10 : 0);
      return total <= bytes.length ? total : 0;
    }
    return 0;
  }

  ({int frameBytes, int sampleRate, int samplesPerFrame})? _parseMp3FrameHeader(
    Uint8List bytes,
    int offset,
  ) {
    if (offset + 4 > bytes.length) return null;
    final b0 = bytes[offset];
    final b1 = bytes[offset + 1];
    final b2 = bytes[offset + 2];
    final b3 = bytes[offset + 3];

    // Sync 11 bits: 0x7FF
    if (b0 != 0xFF || (b1 & 0xE0) != 0xE0) return null;

    final versionBits = (b1 >> 3) & 0x03; // 00=2.5, 10=2, 11=1
    final layerBits = (b1 >> 1) & 0x03; // 01=III
    final bitrateIndex = (b2 >> 4) & 0x0F;
    final sampleRateIndex = (b2 >> 2) & 0x03;
    final padding = (b2 >> 1) & 0x01;

    if (versionBits == 0x01) return null; // reserved
    if (layerBits != 0x01) return null; // only Layer III supported
    if (bitrateIndex == 0 || bitrateIndex == 0x0F) return null;
    if (sampleRateIndex == 0x03) return null;

    // Sample rates
    int sampleRate;
    if (versionBits == 0x03) {
      // MPEG1
      const rates = [44100, 48000, 32000];
      sampleRate = rates[sampleRateIndex];
    } else if (versionBits == 0x02) {
      // MPEG2
      const rates = [22050, 24000, 16000];
      sampleRate = rates[sampleRateIndex];
    } else {
      // MPEG2.5
      const rates = [11025, 12000, 8000];
      sampleRate = rates[sampleRateIndex];
    }

    // Bitrates for Layer III
    int bitrateKbps;
    if (versionBits == 0x03) {
      // MPEG1 Layer III
      const bitrates = [
        0,
        32,
        40,
        48,
        56,
        64,
        80,
        96,
        112,
        128,
        160,
        192,
        224,
        256,
        320,
        0,
      ];
      bitrateKbps = bitrates[bitrateIndex];
    } else {
      // MPEG2/2.5 Layer III
      const bitrates = [
        0,
        8,
        16,
        24,
        32,
        40,
        48,
        56,
        64,
        80,
        96,
        112,
        128,
        144,
        160,
        0,
      ];
      bitrateKbps = bitrates[bitrateIndex];
    }
    if (bitrateKbps == 0) return null;

    final isMpeg1 = versionBits == 0x03;
    final samplesPerFrame = isMpeg1 ? 1152 : 576;
    final coeff = isMpeg1 ? 144 : 72;
    final frameBytes = ((coeff * bitrateKbps * 1000) ~/ sampleRate) + padding;
    if (frameBytes < 4) return null;

    // Basic sanity: prevent runaway
    if (offset + frameBytes > bytes.length) return null;

    // Also reject obvious invalid emphasis/etc patterns via b3 if needed (keep simple)
    return (frameBytes: frameBytes, sampleRate: sampleRate, samplesPerFrame: samplesPerFrame);
  }

  Future<List<({String path, int offsetSeconds, int bytes})>> _splitMp3IntoChunks(
    String mp3Path, {
    required int chunkSeconds,
  }) async {
    final data = await File(mp3Path).readAsBytes();
    final bytes = Uint8List.fromList(data);
    if (bytes.length < 4) {
      throw Exception('MP3 too small');
    }

    final directory = await getApplicationDocumentsDirectory();
    final outDir = Directory('${directory.path}/mp3_chunks');
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    int cursor = _skipId3v2Tag(bytes);
    // Seek to first valid frame
    ({int frameBytes, int sampleRate, int samplesPerFrame})? first;
    while (cursor + 4 <= bytes.length) {
      first = _parseMp3FrameHeader(bytes, cursor);
      if (first != null) break;
      cursor++;
    }
    if (first == null) {
      throw Exception('No MP3 frames found');
    }

    _logEvent('MP3 info: firstFrameAt=$cursor sr=${first.sampleRate}');

    final outputs = <({String path, int offsetSeconds, int bytes})>[];
    int chunkStart = cursor;
    double chunkAccumSeconds = 0;
    double totalSeconds = 0;
    double chunkOffsetSeconds = 0;
    int chunkIndex = 0;

    while (cursor + 4 <= bytes.length) {
      final info = _parseMp3FrameHeader(bytes, cursor);
      if (info == null) {
        // seek forward to next possible frame
        cursor++;
        continue;
      }

      final frameSeconds = info.samplesPerFrame / info.sampleRate;
      chunkAccumSeconds += frameSeconds;
      totalSeconds += frameSeconds;
      cursor += info.frameBytes;

      if (chunkAccumSeconds >= chunkSeconds) {
        final chunkLen = cursor - chunkStart;
        if (chunkLen > 0) {
          final outPath = '${outDir.path}/chunk_${DateTime.now().millisecondsSinceEpoch}_$chunkIndex.mp3';
          await File(outPath).writeAsBytes(bytes.sublist(chunkStart, cursor), flush: true);
          outputs.add((
            path: outPath,
            offsetSeconds: chunkOffsetSeconds.floor(),
            bytes: chunkLen,
          ));
          chunkIndex++;
        }
        chunkStart = cursor;
        chunkAccumSeconds = 0;
        chunkOffsetSeconds = totalSeconds;
      }
    }

    // Remainder
    if (chunkStart < bytes.length) {
      final chunkLen = bytes.length - chunkStart;
      if (chunkLen > 0) {
        final outPath = '${outDir.path}/chunk_${DateTime.now().millisecondsSinceEpoch}_$chunkIndex.mp3';
        await File(outPath).writeAsBytes(bytes.sublist(chunkStart), flush: true);
        outputs.add((
          path: outPath,
          offsetSeconds: chunkOffsetSeconds.floor(),
          bytes: chunkLen,
        ));
      }
    }

    return outputs;
  }

  Future<List<({String path, int offsetSeconds, int bytes})>> _splitWavIntoChunks(
    String wavPath, {
    required int chunkSeconds,
  }) async {
    final bytes = await File(wavPath).readAsBytes();
    final u8 = Uint8List.fromList(bytes);

    if (u8.length < 44) {
      throw Exception('WAV too small');
    }
    final riff = String.fromCharCodes(u8.sublist(0, 4));
    final wave = String.fromCharCodes(u8.sublist(8, 12));
    if (riff != 'RIFF' || wave != 'WAVE') {
      throw Exception('Not a RIFF/WAVE file');
    }

    int cursor = 12;
    Uint8List? fmtData;
    int? fmtChunkSize;
    int? byteRate;
    int? audioFormat;
    int? bitsPerSample;
    int? channels;
    int? sampleRate;
    int? dataStart;
    int? dataSize;

    while (cursor + 8 <= u8.length) {
      final id = String.fromCharCodes(u8.sublist(cursor, cursor + 4));
      final size = _readU32LE(u8, cursor + 4);
      final dataOffset = cursor + 8;
      final next = dataOffset + size;

      if (next > u8.length) break;

      if (id == 'fmt ') {
        fmtChunkSize = size;
        fmtData = u8.sublist(dataOffset, dataOffset + size);
        if (size >= 16) {
          audioFormat = _readU16LE(u8, dataOffset + 0);
          channels = _readU16LE(u8, dataOffset + 2);
          sampleRate = _readU32LE(u8, dataOffset + 4);
          byteRate = _readU32LE(u8, dataOffset + 8);
          bitsPerSample = _readU16LE(u8, dataOffset + 14);
        }
      } else if (id == 'data') {
        dataStart = dataOffset;
        dataSize = size;
      }

      // chunks are word-aligned
      cursor = next + (size.isOdd ? 1 : 0);
      if (fmtData != null && dataStart != null) break;
    }

    if (fmtData == null || fmtChunkSize == null || dataStart == null || dataSize == null) {
      throw Exception('Invalid WAV: missing fmt/data');
    }
    if (audioFormat != 1) {
      throw Exception('Unsupported WAV encoding (only PCM supported). fmt=$audioFormat');
    }
    if (byteRate == null || byteRate <= 0) {
      throw Exception('Invalid WAV byteRate');
    }

    final bytesPerSecond = byteRate;
    final chunkBytes = bytesPerSecond * chunkSeconds;
    if (chunkBytes <= 0) {
      throw Exception('Invalid chunk size');
    }

    _logEvent(
      'WAV info: sr=$sampleRate ch=$channels bps=$bitsPerSample byteRate=$byteRate data=$dataSize',
    );

    final directory = await getApplicationDocumentsDirectory();
    final outDir = Directory('${directory.path}/wav_chunks');
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    final List<({String path, int offsetSeconds, int bytes})> outputs = [];
    int offset = 0;
    int chunkIndex = 0;
    while (offset < dataSize) {
      final remaining = dataSize - offset;
      final take = remaining >= chunkBytes ? chunkBytes : remaining;

      final dataSlice = u8.sublist(dataStart + offset, dataStart + offset + take);
      final riffSize = 4 + (8 + fmtChunkSize) + (8 + take);
      final builder = BytesBuilder(copy: false);
      builder.add('RIFF'.codeUnits);
      builder.add(_u32le(riffSize));
      builder.add('WAVE'.codeUnits);
      builder.add('fmt '.codeUnits);
      builder.add(_u32le(fmtChunkSize));
      builder.add(fmtData);
      builder.add('data'.codeUnits);
      builder.add(_u32le(take));
      builder.add(dataSlice);

      final outPath = '${outDir.path}/chunk_${DateTime.now().millisecondsSinceEpoch}_$chunkIndex.wav';
      final outFile = File(outPath);
      await outFile.writeAsBytes(builder.takeBytes(), flush: true);

      final offsetSeconds = offset ~/ bytesPerSecond;
      outputs.add((path: outPath, offsetSeconds: offsetSeconds, bytes: take));

      offset += take;
      chunkIndex++;
    }

    return outputs;
  }

  /// Pick a file from storage and analyze it
  Future<void> pickAndAnalyzeFile() async {
    clearTimeline();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        _analysisResult = 'Selected: ${result.files.single.name}';
        _logEvent('Browse selected: ${result.files.single.name}');
        notifyListeners();

        final lower = path.toLowerCase();
        final mySession = ++_browseSessionId;

        if (lower.endsWith('.wav')) {
          _logEvent('Browse mode: WAV chunk analysis (${AppConfig.analysisIntervalSeconds}s chunks)');
          notifyListeners();

          List<({String path, int offsetSeconds, int bytes})> chunks;
          try {
            chunks = await _splitWavIntoChunks(path, chunkSeconds: AppConfig.analysisIntervalSeconds);
          } catch (e) {
            _analysisResult = 'WAV chunking failed: $e';
            _logEvent('WAV chunking failed: $e');
            notifyListeners();
            return;
          }

          _logEvent('WAV chunks created: ${chunks.length}');
          notifyListeners();

          for (int i = 0; i < chunks.length; i++) {
            if (mySession != _browseSessionId) {
              _logEvent('Browse chunk session canceled');
              break;
            }
            final c = chunks[i];
            await _analyzeRecording(
              c.path,
              source: 'browse',
              chunkIndex: i,
              chunkTotal: chunks.length,
              chunkOffsetSeconds: c.offsetSeconds,
              chunkBytes: c.bytes,
            );
            // Small delay to avoid hammering API
            await Future.delayed(const Duration(milliseconds: 250));
          }
        } else if (lower.endsWith('.mp3')) {
          _logEvent('Browse mode: MP3 chunk analysis (${AppConfig.analysisIntervalSeconds}s chunks)');
          notifyListeners();

          List<({String path, int offsetSeconds, int bytes})> chunks;
          try {
            chunks = await _splitMp3IntoChunks(path, chunkSeconds: AppConfig.analysisIntervalSeconds);
          } catch (e) {
            _logEvent('MP3 chunking failed ($e). Falling back to single analysis.');
            final file = File(path);
            final length = await file.length();
            await _analyzeRecording(path, source: 'browse', chunkBytes: length);
            return;
          }

          _logEvent('MP3 chunks created: ${chunks.length}');
          notifyListeners();

          for (int i = 0; i < chunks.length; i++) {
            if (mySession != _browseSessionId) {
              _logEvent('Browse chunk session canceled');
              break;
            }
            final c = chunks[i];
            await _analyzeRecording(
              c.path,
              source: 'browse',
              chunkIndex: i,
              chunkTotal: chunks.length,
              chunkOffsetSeconds: c.offsetSeconds,
              chunkBytes: c.bytes,
            );
            await Future.delayed(const Duration(milliseconds: 250));
          }
        } else {
          _logEvent('Browse mode: analyzed once (no chunking for this format)');
          final file = File(path);
          final length = await file.length();
          await _analyzeRecording(path, source: 'browse', chunkBytes: length);
        }
      } else {
        _analysisResult = 'File selection canceled';
        _logEvent('Browse canceled');
        notifyListeners();
      }
    } catch (e) {
      _analysisResult = 'Error picking file: $e';
      _logEvent('Browse error: $e');
      notifyListeners();
    }
  }

  /// Manual trigger for recording (for testing)
  Future<void> startManualRecording() async {
    _isCallRecording = false;
    clearTimeline();
    _analysisResult = 'Manual recording started...';
    notifyListeners();
    await _startRecording();
  }

  /// Manual stop recording (for testing)
  Future<void> stopManualRecording() async {
    _isCallRecording = false;
    await _stopRecording();
  }

  @override
  void dispose() {
    _analysisTimer?.cancel();
    if (_isRecording) {
      RecordMp3.instance.stop();
    }
    super.dispose();
  }
}

/// A single timeline entry representing one chunk analysis result
class TimelineEntry {
  final int startSec;
  final int endSec;
  final String result;   // 'AI', 'Human', 'Error'
  final double confidence;
  final String source;   // 'mic', 'browse'
  final String? error;

  const TimelineEntry({
    required this.startSec,
    required this.endSec,
    required this.result,
    required this.confidence,
    required this.source,
    this.error,
  });

  bool get isAI => result == 'AI';
  bool get isHuman => result == 'Human';
  bool get isError => result == 'Error';

  String get timeRange => '${startSec}s – ${endSec}s';
  String get shortLabel => isError
      ? '$timeRange: Error'
      : '$timeRange: $result ${(confidence * 100).toStringAsFixed(0)}%';
}
