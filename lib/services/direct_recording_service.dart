// lib/services/direct_recording_service.dart
// Simple foreground-only recording service that bypasses background service issues

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

/// Callback for state updates
typedef RecordingStateCallback =
    void Function({
      required int elapsedSeconds,
      required double micLevel,
      required int chunkCount,
      required bool isRecording,
      required bool isPaused,
    });

/// Callback for completed chunks
typedef ChunkCompletedCallback =
    void Function(String filePath, int chunkNumber, bool isLast);

class DirectRecordingService {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _chunkTimer;
  Timer? _durationTimer;
  Timer? _amplitudeTimer;

  String? _sessionId;
  String? _patientName;
  int _chunkNumber = 0;
  int _elapsedSeconds = 0;
  bool _isRecording = false;
  bool _isPaused = false;
  String? _currentChunkPath;

  RecordingStateCallback? onStateUpdate;
  ChunkCompletedCallback? onChunkCompleted;

  static const int _chunkDurationSeconds = 10;
  static const int _sampleRate = 16000;

  bool get isRecording => _isRecording;
  bool get isPaused => _isPaused;
  int get elapsedSeconds => _elapsedSeconds;
  int get chunkCount => _chunkNumber;

  Future<bool> startRecording({
    required String sessionId,
    String? patientName,
  }) async {
    debugPrint('DirectRecording: startRecording sessionId=$sessionId');

    if (_isRecording) {
      debugPrint('DirectRecording: Already recording');
      return false;
    }

    _sessionId = sessionId;
    _patientName = patientName;

    // Check permissions
    if (!await _recorder.hasPermission()) {
      debugPrint('DirectRecording: No microphone permission');
      return false;
    }

    try {
      _isRecording = true;
      _isPaused = false;
      _elapsedSeconds = 0;
      _chunkNumber = 0;

      // Start the first chunk
      await _startNewChunk();

      // Timer for chunking every 10 seconds
      _chunkTimer = Timer.periodic(
        const Duration(seconds: _chunkDurationSeconds),
        (_) => _handleChunkComplete(),
      );

      // Timer for duration updates every second
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        _elapsedSeconds++;
        _notifyStateUpdate();
      });

      // Timer for amplitude monitoring every 200ms
      _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 200), (
        _,
      ) async {
        if (_isRecording && !_isPaused) {
          try {
            final amp = await _recorder.getAmplitude();
            // Normalize amplitude to 0-1 range
            final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
            onStateUpdate?.call(
              elapsedSeconds: _elapsedSeconds,
              micLevel: normalized,
              chunkCount: _chunkNumber,
              isRecording: _isRecording,
              isPaused: _isPaused,
            );
          } catch (e) {
            debugPrint('DirectRecording: Error getting amplitude: $e');
          }
        }
      });

      _notifyStateUpdate();
      debugPrint('DirectRecording: Recording started successfully');
      return true;
    } catch (e, stack) {
      debugPrint('DirectRecording: ERROR starting recording: $e\n$stack');
      _isRecording = false;
      return false;
    }
  }

  Future<void> _startNewChunk() async {
    _chunkNumber++;
    final tempDir = await getTemporaryDirectory();
    _currentChunkPath = '${tempDir.path}/${_sessionId}_chunk_$_chunkNumber.wav';

    debugPrint(
      'DirectRecording: Starting chunk $_chunkNumber at $_currentChunkPath',
    );

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        numChannels: 1,
        sampleRate: _sampleRate,
      ),
      path: _currentChunkPath!,
    );
  }

  Future<void> _handleChunkComplete() async {
    if (!_isRecording || _isPaused || _currentChunkPath == null) return;

    try {
      final completedPath = await _recorder.stop();
      debugPrint(
        'DirectRecording: Chunk $_chunkNumber completed: $completedPath',
      );

      if (completedPath != null) {
        onChunkCompleted?.call(completedPath, _chunkNumber, false);
      }

      await _startNewChunk();
    } catch (e) {
      debugPrint('DirectRecording: ERROR handling chunk: $e');
    }
  }

  Future<void> pauseRecording() async {
    if (!_isRecording || _isPaused) return;

    debugPrint('DirectRecording: Pausing');
    _isPaused = true;
    _chunkTimer?.cancel();
    _durationTimer?.cancel();

    // Save current chunk
    try {
      final path = await _recorder.stop();
      if (path != null) {
        onChunkCompleted?.call(path, _chunkNumber, false);
      }
    } catch (e) {
      debugPrint('DirectRecording: Error stopping on pause: $e');
    }

    _notifyStateUpdate();
    debugPrint('DirectRecording: Paused');
  }

  Future<void> resumeRecording() async {
    if (!_isRecording || !_isPaused || _sessionId == null) return;

    debugPrint('DirectRecording: Resuming');
    _isPaused = false;

    await _startNewChunk();

    _chunkTimer = Timer.periodic(
      const Duration(seconds: _chunkDurationSeconds),
      (_) => _handleChunkComplete(),
    );

    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds++;
      _notifyStateUpdate();
    });

    _notifyStateUpdate();
    debugPrint('DirectRecording: Resumed');
  }

  Future<void> stopRecording() async {
    debugPrint('DirectRecording: Stopping');

    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    _amplitudeTimer?.cancel();
    _chunkTimer = null;
    _durationTimer = null;
    _amplitudeTimer = null;

    if (_isRecording) {
      try {
        final finalPath = await _recorder.stop();
        if (finalPath != null && _sessionId != null) {
          onChunkCompleted?.call(finalPath, _chunkNumber, true);
        }
      } catch (e) {
        debugPrint('DirectRecording: Error stopping recorder: $e');
      }
    }

    _isRecording = false;
    _isPaused = false;
    _sessionId = null;
    _currentChunkPath = null;

    debugPrint('DirectRecording: Stopped');
  }

  void _notifyStateUpdate() {
    onStateUpdate?.call(
      elapsedSeconds: _elapsedSeconds,
      micLevel: 0.0, // Will be updated by amplitude timer
      chunkCount: _chunkNumber,
      isRecording: _isRecording,
      isPaused: _isPaused,
    );
  }

  void dispose() {
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    _amplitudeTimer?.cancel();
    _recorder.dispose();
  }
}
