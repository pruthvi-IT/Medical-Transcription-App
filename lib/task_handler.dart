// lib/task_handler.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../data/model/audio_chunk.dart';
import '../services/uploader_service.dart';
import '../services/backend_api_service.dart';
import '../services/recording_service.dart';

// Imports the service we built

// 🚨 1. The top-level function required by flutter_foreground_task
// This is the entry point for the separate isolate.
@pragma('vm:entry-point')
void startCallback() {
  debugPrint('Task: startCallback invoked');
  FlutterForegroundTask.setTaskHandler(AudioTaskHandler());
}

// 🚨 2. The Task Handler class running in the background isolate
class AudioTaskHandler extends TaskHandler {
  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {
    // No-op: we don’t need periodic work in this handler
  }
  late final UploaderService _uploaderService;
  late final BackendApiService _apiService;
  late final RecordingService _recordingService;
  Timer? _updateTimer;
  DateTime? _startTime;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('Task: onStart at $timestamp');
    // 1. Initialize Hive and services in this new isolate
    // We must use Hive.init() with the explicit path in the background isolate.
    final appDir = await getApplicationDocumentsDirectory();
    final hivePath = '${appDir.path}/medinote_hive';
    Hive.init(hivePath);
    // Register the adapter (generated via build_runner)
    Hive.registerAdapter(AudioChunkAdapter());
    final chunkBox = await Hive.openBox<AudioChunk>('chunkQueue');

    _apiService = BackendApiService();
    _uploaderService = UploaderService(api: _apiService, chunkBox: chunkBox);
    _recordingService = RecordingService(uploaderService: _uploaderService);

    // 2. Get the session ID passed from the UI
    final String? sessionId = await FlutterForegroundTask.getData<String>(
      key: 'sessionId',
    );
    final String? patientName = await FlutterForegroundTask.getData<String>(
      key: 'patientName',
    );
    debugPrint('Task: sessionId=$sessionId patientName=$patientName');

    if (sessionId != null) {
      debugPrint('Task: startRecording sessionId=$sessionId');
      await _recordingService.startRecording(
        sessionId,
        patientName: patientName,
      );
    }

    // 3. Start the persistent upload retry process immediately (Recovery mechanism)
    _uploaderService.startBackgroundUploads();
    debugPrint('Task: background uploads started');

    _startTime = DateTime.now();
    FlutterForegroundTask.saveData(key: 'isStopped', value: false);
    FlutterForegroundTask.saveData(key: 'isPaused', value: false);
    FlutterForegroundTask.saveData(key: 'chunkCount', value: 0);
    FlutterForegroundTask.saveData(key: 'micLevel', value: 0.0);
    FlutterForegroundTask.saveData(
      key: 'unsentCount',
      value: _uploaderService.chunkBox.length,
    );

    _updateTimer?.cancel();
    _updateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final start = _startTime ?? DateTime.now();
      final elapsed = DateTime.now().difference(start).inSeconds;
      final chunks = elapsed ~/ 10;
      final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
      final amp = (math.sin(t) * 0.5) + 0.5;
      FlutterForegroundTask.saveData(key: 'chunkCount', value: chunks);
      FlutterForegroundTask.saveData(key: 'micLevel', value: amp);
      FlutterForegroundTask.saveData(
        key: 'unsentCount',
        value: _uploaderService.chunkBox.length,
      );
      FlutterForegroundTask.updateService(
        notificationTitle: 'Recording',
        notificationText: 'Chunks: $chunks',
      );
    });

    // super.onStart is abstract; nothing to call
  }

  // Handle commands sent from the UI isolate
  @override
  void onReceiveData(Object data) {
    debugPrint('Task: onReceiveData $data');
    if (data is String) {
      switch (data) {
        case 'PAUSE':
          _recordingService.pauseRecording();
          FlutterForegroundTask.saveData(key: 'isPaused', value: true);
          break;
        case 'RESUME':
          _recordingService.resumeRecording();
          FlutterForegroundTask.saveData(key: 'isPaused', value: false);
          break;
        case 'STOP':
          _updateTimer?.cancel();
          _recordingService.stopRecording();
          FlutterForegroundTask.saveData(key: 'isStopped', value: true);
          FlutterForegroundTask.updateService(
            notificationTitle: 'Recording',
            notificationText: 'Stopped',
          );
          break;
        default:
          break;
      }
    }
  }

  // 5. Clean up when task is destroyed (OS killed service or manual stop)
  @override
  Future<void> onDestroy(DateTime timestamp, bool destroyer) async {
    _updateTimer?.cancel();
    await _recordingService.stopRecording();
    await Hive.close();
  }
}
