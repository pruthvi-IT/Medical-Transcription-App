// lib/bloc/recording_bloc.dart
// Updated with background recording support using foreground service notification

import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:audio_session/audio_session.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import '../services/uploader_service.dart';
import '../services/backend_api_service.dart';
import '../services/direct_recording_service.dart';
import 'recording_event.dart';
import 'recording_state.dart';
import '../data/model/audio_chunk.dart';

// Minimal task handler for foreground service (just keeps the process alive)
@pragma('vm:entry-point')
void startCallback() {
  debugPrint('ForegroundTask: startCallback invoked');
  FlutterForegroundTask.setTaskHandler(MinimalTaskHandler());
}

class MinimalTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    debugPrint('ForegroundTask: onStart - keeping app alive');
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {
    // No-op - we just need the service to keep the app alive
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool willRestart) async {
    debugPrint('ForegroundTask: onDestroy');
  }
}

class RecordingBloc extends Bloc<RecordingEvent, RecordingState> {
  final UploaderService uploaderService;
  final BackendApiService apiService;

  // Use DirectRecordingService for actual recording
  final DirectRecordingService _recordingService = DirectRecordingService();
  String? _currentSessionId;
  String? _currentPatientName;

  static const String _currentUserId = 'android_user_123';

  RecordingBloc({required this.uploaderService, required this.apiService})
    : super(RecordingInitial()) {
    _setupAudioInterruptionListener();
    _setupNetworkListener();
    _setupRecordingCallbacks();

    on<StartRecording>(_onStartRecording);
    on<StopRecording>(_onStopRecording);
    on<TogglePauseResume>(_onTogglePauseResume);

    on<PauseRecordingSystem>(_onPauseSystem);
    on<ResumeRecordingSystem>(_onResumeSystem);
    on<NetworkRestored>(
      (event, emit) => uploaderService.startBackgroundUploads(),
    );

    on<ServiceStateUpdate>(_onServiceStateUpdate);
    on<RecoverSession>(_onRecoverSession);
    on<RecordingFailed>((event, emit) {
      debugPrint('Bloc: RecordingFailed: ${event.errorMessage}');
      emit(RecordingError(event.errorMessage));
    });
  }

  void _setupRecordingCallbacks() {
    // Set up state update callback
    _recordingService.onStateUpdate =
        ({
          required int elapsedSeconds,
          required double micLevel,
          required int chunkCount,
          required bool isRecording,
          required bool isPaused,
        }) {
          add(
            ServiceStateUpdate(
              duration: elapsedSeconds,
              micLevel: micLevel,
              chunkCount: chunkCount,
            ),
          );

          // Update foreground notification with current time
          if (!kIsWeb && isRecording && !isPaused) {
            final mins = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
            final secs = (elapsedSeconds % 60).toString().padLeft(2, '0');
            FlutterForegroundTask.updateService(
              notificationTitle: 'Recording in progress',
              notificationText:
                  '${_currentPatientName ?? 'Patient'} · $mins:$secs',
            );
          }
        };

    // Set up chunk completed callback - queue to Hive for persistence
    _recordingService.onChunkCompleted = (filePath, chunkNumber, isLast) {
      _queueAndUploadChunk(filePath, chunkNumber, isLast);
    };
  }

  Future<void> _queueAndUploadChunk(
    String filePath,
    int chunkNumber,
    bool isLast,
  ) async {
    if (_currentSessionId == null) return;

    debugPrint(
      'Bloc: Queueing chunk $chunkNumber from $filePath isLast=$isLast',
    );

    // 1. Queue to Hive for persistence (survives app restart)
    final chunk = AudioChunk(
      sessionId: _currentSessionId!,
      sequenceNumber: chunkNumber,
      filePath: filePath,
      isLast: isLast,
      totalChunksClient: chunkNumber,
      createdAt: DateTime.now(),
    );

    await uploaderService.enqueueChunk(chunk);
    debugPrint('Bloc: Chunk $chunkNumber queued to Hive');
  }

  // --- A. HANDLERS FOR USER ACTIONS ---

  Future<void> _onStartRecording(
    StartRecording event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint(
      'Bloc: StartRecording patientId=${event.patientId} templateId=${event.templateId}',
    );
    if (state is RecordingInProgress || state is RecordingPaused) return;

    try {
      final String startTimeISO8601 = DateTime.now().toUtc().toIso8601String();

      final newSessionId = await apiService.startSession(
        patientId: event.patientId,
        patientName: event.patientName,
        templateId: event.templateId,
        userId: _currentUserId,
        status: 'recording',
        startTimeISO8601: startTimeISO8601,
      );
      debugPrint('Bloc: upload-session created id=$newSessionId');

      _currentSessionId = newSessionId;
      _currentPatientName = event.patientName;

      // Start foreground service to keep app alive in background
      if (!kIsWeb) {
        debugPrint('Bloc: Checking notification permission');

        // Check and request notification permission
        final notifPerm =
            await FlutterForegroundTask.checkNotificationPermission();
        debugPrint('Bloc: Notification permission: $notifPerm');

        if (notifPerm != NotificationPermission.granted) {
          debugPrint('Bloc: Requesting notification permission');
          await FlutterForegroundTask.requestNotificationPermission();
        }

        // Check battery optimization
        final batteryOpt =
            await FlutterForegroundTask.isIgnoringBatteryOptimizations;
        debugPrint('Bloc: Battery optimization ignored: $batteryOpt');

        if (!batteryOpt) {
          await FlutterForegroundTask.requestIgnoreBatteryOptimization();
        }

        debugPrint(
          'Bloc: Starting foreground service for background recording',
        );
        final serviceResult = await FlutterForegroundTask.startService(
          notificationTitle: 'Recording in progress',
          notificationText: '${event.patientName} · Starting...',
          callback: startCallback,
        );
        debugPrint('Bloc: Foreground service result: $serviceResult');
      }

      // Start recording directly
      debugPrint('Bloc: Starting direct recording');
      final success = await _recordingService.startRecording(
        sessionId: newSessionId,
        patientName: event.patientName,
      );

      if (!success) {
        debugPrint('Bloc: Failed to start recording');
        await FlutterForegroundTask.stopService();
        emit(
          RecordingError(
            'Failed to start recording - check microphone permission',
          ),
        );
        return;
      }

      debugPrint('Bloc: emit RecordingInProgress');
      emit(RecordingInProgress(sessionId: newSessionId));
    } catch (e) {
      debugPrint('Bloc: Failed to start session error=$e');
      await FlutterForegroundTask.stopService();
      emit(RecordingError('Failed to start session: ${e.toString()}'));
    }
  }

  Future<void> _onStopRecording(
    StopRecording event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint('Bloc: StopRecording');
    if (!(state is RecordingInProgress || state is RecordingPaused)) return;

    await _recordingService.stopRecording();

    // Stop foreground service
    if (!kIsWeb) {
      await FlutterForegroundTask.stopService();
    }

    _currentSessionId = null;
    _currentPatientName = null;

    debugPrint('Bloc: emit RecordingStopped');
    emit(RecordingStopped());
  }

  void _onTogglePauseResume(
    TogglePauseResume event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint('Bloc: TogglePauseResume');

    if (state is RecordingInProgress) {
      add(PauseRecordingSystem());
    } else if (state is RecordingPaused) {
      add(ResumeRecordingSystem());
    }
  }

  // --- B. HANDLERS FOR SYSTEM/BACKGROUND UPDATES ---

  void _onServiceStateUpdate(
    ServiceStateUpdate event,
    Emitter<RecordingState> emit,
  ) {
    if (state is RecordingInProgress) {
      final currentState = state as RecordingInProgress;
      emit(
        RecordingInProgress(
          sessionId: currentState.sessionId,
          chunkCount: event.chunkCount,
          micLevel: event.micLevel,
          duration: event.duration,
          unsentChunkCount: event.unsentChunkCount,
          uploadingSeq: event.uploadingSeq,
          lastUploadedSeq: event.lastUploadedSeq,
        ),
      );
    } else if (state is RecordingPaused) {
      emit(
        RecordingPaused(
          sessionId: (state as RecordingPaused).sessionId,
          duration: event.duration,
          unsentChunkCount: event.unsentChunkCount,
          uploadingSeq: event.uploadingSeq,
          lastUploadedSeq: event.lastUploadedSeq,
        ),
      );
    }
  }

  // --- C. INTERRUPTIONS & RECOVERY ---

  void _onRecoverSession(RecoverSession event, Emitter<RecordingState> emit) {
    final id = event.sessionId;
    if (id != null) {
      emit(
        RecordingPaused(sessionId: id, message: 'Recovered active session.'),
      );
      uploaderService.startBackgroundUploads();
    } else {
      emit(RecordingReady());
    }
  }

  void _onPauseSystem(
    PauseRecordingSystem event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint('Bloc: PauseRecordingSystem');
    if (state is RecordingInProgress) {
      await _recordingService.pauseRecording();

      // Update notification
      if (!kIsWeb) {
        FlutterForegroundTask.updateService(
          notificationTitle: 'Recording paused',
          notificationText: _currentPatientName ?? 'Patient',
        );
      }

      emit(
        RecordingPaused(
          sessionId: (state as RecordingInProgress).sessionId,
          duration: _recordingService.elapsedSeconds,
        ),
      );
    }
  }

  void _onResumeSystem(
    ResumeRecordingSystem event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint('Bloc: ResumeRecordingSystem');
    if (state is RecordingPaused) {
      await _recordingService.resumeRecording();

      // Update notification
      if (!kIsWeb) {
        FlutterForegroundTask.updateService(
          notificationTitle: 'Recording in progress',
          notificationText: '${_currentPatientName ?? 'Patient'} · Resuming...',
        );
      }

      emit(
        RecordingInProgress(
          sessionId: (state as RecordingPaused).sessionId,
          duration: _recordingService.elapsedSeconds,
        ),
      );
    }
  }

  // --- D. AUDIO INTERRUPTION HANDLING ---

  void _setupAudioInterruptionListener() async {
    if (kIsWeb) return;
    final session = await AudioSession.instance;
    session.interruptionEventStream.listen((event) {
      debugPrint(
        'Bloc: Audio interruption: ${event.type} begin=${event.begin}',
      );
      if (event.begin) {
        add(PauseRecordingSystem());
      } else {
        add(ResumeRecordingSystem());
      }
    });
  }

  // --- E. NETWORK CONNECTIVITY HANDLING ---

  void _setupNetworkListener() {
    Connectivity().onConnectivityChanged.listen((result) {
      final isConnected = result.any((r) => r != ConnectivityResult.none);
      if (isConnected && state is! RecordingInitial) {
        add(NetworkRestored());
      }
    });
  }

  @override
  Future<void> close() {
    _recordingService.dispose();
    FlutterForegroundTask.stopService();
    return super.close();
  }
}
