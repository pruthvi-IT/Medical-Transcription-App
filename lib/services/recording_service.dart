// lib/services/recording_service.dart
import 'dart:async';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../data/model/audio_chunk.dart';
import 'uploader_service.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class RecordingService {
  final UploaderService uploaderService;
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _chunkTimer;
  String? _currentSessionId;
  String? _patientName;
  int _currentChunkNumber = 0;
  bool _isRecording = false;

  // Constants provided earlier
  static const int _chunkDurationSeconds = 10;
  static const AudioEncoder _audioEncoder = AudioEncoder.wav;
  static const int _sampleRate = 16000;

  RecordingService({required this.uploaderService});

  int _elapsedSeconds = 0;
  Timer? _durationTimer;

  // --- CORE LIFECYCLE ---

  Future<void> startRecording(String sessionId, {String? patientName}) async {
    debugPrint(
      'Service: startRecording sessionId=$sessionId patientName=$patientName',
    );
    if (_isRecording) return;

    try {
      _isRecording = true;
      _currentSessionId = sessionId;
      _patientName = patientName;
      _elapsedSeconds = 0;

      // Check permissions again just in case
      if (!await _recorder.hasPermission()) {
        debugPrint('Service: ERROR - No permission to record');
        _isRecording = false;
        return;
      }

      // Start the chunking timer
      _chunkTimer = Timer.periodic(
        const Duration(seconds: _chunkDurationSeconds),
        _handleChunkTimer,
      );

      // Start the duration timer (updates every second)
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _elapsedSeconds++;
        _sendStateUpdateToUI();
      });

      // Start the first chunk immediately
      await _startNewChunk();

      // Start mic level monitoring (Optional but required for visualization)
      _startAmplitudeMonitoring();
      _sendStateUpdateToUI(isPaused: false, isStopped: false);
    } catch (e, stack) {
      debugPrint('Service: ERROR starting recording: $e\n$stack');
      _isRecording = false;
    }
  }

  // Logic executed every 10 seconds to close the current file and start the next
  void _handleChunkTimer(Timer timer) async {
    if (!_isRecording || _currentSessionId == null) return;

    try {
      final String? oldPath = await _recorder.stop();
      if (oldPath != null) {
        debugPrint(
          'Service: chunk complete seq=$_currentChunkNumber path=$oldPath',
        );
        // 1. Enqueue the completed chunk
        final newChunk = AudioChunk(
          sessionId: _currentSessionId!,
          sequenceNumber: _currentChunkNumber,
          filePath: oldPath,
          createdAt: DateTime.now().toUtc(),
          isLast: false,
          totalChunksClient: 0,
        );
        await uploaderService.enqueueChunk(newChunk);

        // 2. Send chunk count update back to UI
        _sendStateUpdateToUI(chunkCount: _currentChunkNumber);
      }

      // 3. Start the next chunk
      await _startNewChunk();
    } catch (e) {
      debugPrint('Service: ERROR in chunk timer: $e');
    }
  }

  // --- CONTROL METHODS (Called by AudioTaskHandler) ---

  Future<void> _startNewChunk() async {
    try {
      _currentChunkNumber++;
      final tempDir = await getTemporaryDirectory();
      final chunkPath =
          '${tempDir.path}/${_currentSessionId}_$_currentChunkNumber.wav';
      debugPrint(
        'Service: start new chunk seq=$_currentChunkNumber path=$chunkPath',
      );

      await _recorder.start(
        const RecordConfig(
          encoder: _audioEncoder,
          numChannels: 1,
          sampleRate: _sampleRate,
        ),
        path: chunkPath,
      );
    } catch (e) {
      debugPrint('Service: ERROR starting new chunk: $e');
      // If we can't start a chunk, we should probably stop recording or retry
    }
  }

  void pauseRecording() async {
    debugPrint('Service: pause');
    if (!_isRecording) return;
    _isRecording = false;
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    // Stop the recorder to cleanly pause the stream
    await _recorder.stop();
    _sendStateUpdateToUI(isPaused: true);
  }

  void resumeRecording() async {
    debugPrint('Service: resume');
    if (_currentSessionId == null || _isRecording) return;
    _isRecording = true;

    // Restart the chunking loop
    _chunkTimer = Timer.periodic(
      const Duration(seconds: _chunkDurationSeconds),
      _handleChunkTimer,
    );

    // Restart duration timer
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _elapsedSeconds++;
      _sendStateUpdateToUI();
    });

    // Start the next chunk in the sequence
    await _startNewChunk();
    _sendStateUpdateToUI(isPaused: false);
    _startAmplitudeMonitoring();
  }

  Future<void> stopRecording() async {
    debugPrint('Service: stop');
    _isRecording = false;
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    final String? finalPath = await _recorder.stop();

    if (finalPath != null && _currentSessionId != null) {
      // Enqueue the final (potentially partial) chunk
      final newChunk = AudioChunk(
        sessionId: _currentSessionId!,
        sequenceNumber: _currentChunkNumber,
        filePath: finalPath,
        createdAt: DateTime.now().toUtc(),
        isLast: true,
        totalChunksClient: _currentChunkNumber,
      );
      await uploaderService.enqueueChunk(newChunk);
    }
    _currentSessionId = null;
    _currentChunkNumber = 0;
    _elapsedSeconds = 0;
    // Send final stop signal to UI
    _sendStateUpdateToUI(isStopped: true);

    // Stop the native foreground service
    await FlutterForegroundTask.stopService();
  }

  // --- COMMUNICATION BACK TO UI ---

  void _startAmplitudeMonitoring() {
    // We send amplitude every 200ms for smooth visualization
    Timer.periodic(const Duration(milliseconds: 200), (timer) async {
      if (_isRecording) {
        final amplitude = await _recorder.getAmplitude();
        _sendStateUpdateToUI(micLevel: amplitude.current);
      } else {
        timer.cancel(); // Stop monitoring when paused/stopped
      }
    });
  }

  void _sendStateUpdateToUI({
    int? chunkCount,
    double? micLevel,
    bool isPaused = false,
    bool isStopped = false,
  }) {
    final cc = chunkCount ?? _currentChunkNumber;
    FlutterForegroundTask.saveData(key: 'chunkCount', value: cc);
    FlutterForegroundTask.saveData(
      key: 'elapsedSeconds',
      value: _elapsedSeconds,
    );
    FlutterForegroundTask.saveData(key: 'micLevel', value: micLevel ?? 0.0);
    FlutterForegroundTask.saveData(
      key: 'unsentCount',
      value: uploaderService.chunkBox.length,
    );
    FlutterForegroundTask.saveData(key: 'isPaused', value: isPaused);
    FlutterForegroundTask.saveData(key: 'isStopped', value: isStopped);
    FlutterForegroundTask.updateService(
      notificationTitle: 'Recording',
      notificationText: '${_patientName ?? ''} · $_elapsedSeconds s',
    );
  }
}
