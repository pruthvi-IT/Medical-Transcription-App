// lib/task_handler.dart
// Fixed version - No Hive in background isolate to avoid timeout

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

// 🚨 1. The top-level function required by flutter_foreground_task
@pragma('vm:entry-point')
void startCallback() {
  debugPrint('Task: startCallback invoked');
  FlutterForegroundTask.setTaskHandler(AudioTaskHandler());
}

// 🚨 2. The Task Handler class running in the background isolate
class AudioTaskHandler extends TaskHandler {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _chunkTimer;
  Timer? _durationTimer;
  Timer? _amplitudeTimer;

  String? _sessionId;
  String? _patientName;
  int _chunkNumber = 0;
  int _elapsedSeconds = 0;
  bool _isRecording = false;
  String? _currentChunkPath;

  static const int _chunkDurationSeconds = 10;
  static const int _sampleRate = 16000;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('Task: onStart at $timestamp');

    // Get data passed from main isolate
    _sessionId = await FlutterForegroundTask.getData<String>(key: 'sessionId');
    _patientName = await FlutterForegroundTask.getData<String>(
      key: 'patientName',
    );

    debugPrint('Task: sessionId=$_sessionId patientName=$_patientName');

    if (_sessionId == null) {
      debugPrint('Task: ERROR - No session ID');
      return;
    }

    // Check permissions
    if (!await _recorder.hasPermission()) {
      debugPrint('Task: ERROR - No microphone permission');
      await FlutterForegroundTask.saveData(
        key: 'error',
        value: 'No microphone permission',
      );
      return;
    }

    // Start recording immediately
    await _startRecording();

    debugPrint('Task: onStart completed successfully');
  }

  Future<void> _startRecording() async {
    if (_isRecording) return;

    try {
      _isRecording = true;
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
        _updateState();
      });

      // Timer for amplitude monitoring
      _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 200), (
        _,
      ) async {
        if (_isRecording) {
          final amp = await _recorder.getAmplitude();
          final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
          await FlutterForegroundTask.saveData(
            key: 'micLevel',
            value: normalized,
          );
        }
      });

      _updateState();
      debugPrint('Task: Recording started');
    } catch (e, stack) {
      debugPrint('Task: ERROR starting recording: $e\n$stack');
      _isRecording = false;
      await FlutterForegroundTask.saveData(
        key: 'error',
        value: 'Failed to start recording: $e',
      );
    }
  }

  Future<void> _startNewChunk() async {
    _chunkNumber++;
    final tempDir = await getTemporaryDirectory();
    _currentChunkPath = '${tempDir.path}/${_sessionId}_chunk_$_chunkNumber.wav';

    debugPrint('Task: Starting chunk $_chunkNumber at $_currentChunkPath');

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
    if (!_isRecording || _currentChunkPath == null) return;

    try {
      final completedPath = await _recorder.stop();
      debugPrint('Task: Chunk $_chunkNumber completed: $completedPath');

      if (completedPath != null) {
        await _saveChunkInfo(completedPath, false);
      }

      await _startNewChunk();
    } catch (e) {
      debugPrint('Task: ERROR handling chunk: $e');
    }
  }

  Future<void> _saveChunkInfo(String filePath, bool isLast) async {
    final chunkInfo = '$_sessionId|$_chunkNumber|$filePath|$isLast';
    final existing =
        await FlutterForegroundTask.getData<String>(key: 'pendingChunks') ?? '';
    final updated = existing.isEmpty ? chunkInfo : '$existing;$chunkInfo';

    await FlutterForegroundTask.saveData(key: 'pendingChunks', value: updated);
    await FlutterForegroundTask.saveData(
      key: 'chunkCount',
      value: _chunkNumber,
    );

    debugPrint('Task: Saved chunk info for upload: $chunkInfo');
  }

  void _updateState() {
    FlutterForegroundTask.saveData(
      key: 'elapsedSeconds',
      value: _elapsedSeconds,
    );
    FlutterForegroundTask.saveData(key: 'chunkCount', value: _chunkNumber);
    FlutterForegroundTask.saveData(key: 'isRecording', value: _isRecording);

    FlutterForegroundTask.updateService(
      notificationTitle: 'Recording',
      notificationText:
          '${_patientName ?? 'Patient'} · ${_formatTime(_elapsedSeconds)}',
    );
  }

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void onReceiveData(Object data) {
    debugPrint('Task: onReceiveData: $data');
    if (data is String) {
      switch (data) {
        case 'PAUSE':
          _pauseRecording();
          break;
        case 'RESUME':
          _resumeRecording();
          break;
        case 'STOP':
          _stopRecording();
          break;
      }
    }
  }

  void _pauseRecording() async {
    if (!_isRecording) return;
    _isRecording = false;
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    _amplitudeTimer?.cancel();
    await _recorder.stop();
    await FlutterForegroundTask.saveData(key: 'isPaused', value: true);
    debugPrint('Task: Recording paused');
  }

  void _resumeRecording() async {
    if (_isRecording || _sessionId == null) return;
    _isRecording = true;

    await _startNewChunk();

    _chunkTimer = Timer.periodic(
      const Duration(seconds: _chunkDurationSeconds),
      (_) => _handleChunkComplete(),
    );

    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsedSeconds++;
      _updateState();
    });

    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 200), (
      _,
    ) async {
      if (_isRecording) {
        final amp = await _recorder.getAmplitude();
        final normalized = ((amp.current + 60) / 60).clamp(0.0, 1.0);
        await FlutterForegroundTask.saveData(
          key: 'micLevel',
          value: normalized,
        );
      }
    });

    await FlutterForegroundTask.saveData(key: 'isPaused', value: false);
    debugPrint('Task: Recording resumed');
  }

  Future<void> _stopRecording() async {
    debugPrint('Task: Stopping recording');
    _isRecording = false;
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    _amplitudeTimer?.cancel();

    final finalPath = await _recorder.stop();
    if (finalPath != null && _sessionId != null) {
      await _saveChunkInfo(finalPath, true);
    }

    await FlutterForegroundTask.saveData(key: 'isStopped', value: true);
    await FlutterForegroundTask.stopService();
    debugPrint('Task: Recording stopped');
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {
    // No-op - we use our own timers
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool willRestart) async {
    debugPrint('Task: onDestroy');
    _chunkTimer?.cancel();
    _durationTimer?.cancel();
    _amplitudeTimer?.cancel();
    if (_isRecording) {
      await _recorder.stop();
    }
  }
}
