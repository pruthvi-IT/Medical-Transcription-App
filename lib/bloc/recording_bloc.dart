// lib/bloc/recording_bloc.dart

import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:audio_session/audio_session.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import '../services/uploader_service.dart';
import '../services/backend_api_service.dart';
import 'recording_event.dart';
import 'recording_state.dart';
import '../task_handler.dart';

class RecordingBloc extends Bloc<RecordingEvent, RecordingState> {
  final UploaderService uploaderService;
  final BackendApiService apiService;
  Timer? _pollTimer;

  static const String _currentUserId = 'android_user_123';

  RecordingBloc({required this.uploaderService, required this.apiService})
    : super(RecordingInitial()) {
    _setupAudioInterruptionListener();
    _setupNetworkListener();
    _checkAndRecoverSession();
    _initForegroundTaskListener();
    _startForegroundPolling();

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

      // Microphone permission: rely on start() to prompt if needed

      // Ensure Android notification permission for foreground service
      if (!kIsWeb && Platform.isAndroid) {
        final noti = await FlutterForegroundTask.checkNotificationPermission();
        if (noti != NotificationPermission.granted) {
          await FlutterForegroundTask.requestNotificationPermission();
        }
        if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
          await FlutterForegroundTask.requestIgnoreBatteryOptimization();
        }
      }

      // LAUNCH NATIVE FOREGROUND TASK (mobile only)
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        await FlutterForegroundTask.saveData(
          key: 'sessionId',
          value: newSessionId,
        );
        await FlutterForegroundTask.saveData(
          key: 'patientName',
          value: event.patientName,
        );
        await FlutterForegroundTask.saveData(key: 'isStopped', value: false);
        await FlutterForegroundTask.saveData(key: 'isPaused', value: false);
        await FlutterForegroundTask.saveData(key: 'chunkCount', value: 0);
        await FlutterForegroundTask.saveData(key: 'uploadingSeq', value: 0);
        await FlutterForegroundTask.saveData(key: 'lastUploadedSeq', value: 0);
        debugPrint('Bloc: starting foreground service');
        await FlutterForegroundTask.startService(
          notificationTitle: 'Medical Transcription',
          notificationText:
              'Recording ${event.patientName} · Session $newSessionId',
          callback: startCallback,
        );
      }
      debugPrint('Bloc: emit RecordingInProgress');
      emit(RecordingInProgress(sessionId: newSessionId));
    } catch (e) {
      debugPrint('Bloc: Failed to start session error=$e');
      emit(RecordingError('Failed to start session: ${e.toString()}'));
    }
  }

  Future<void> _onStopRecording(
    StopRecording event,
    Emitter<RecordingState> emit,
  ) async {
    debugPrint('Bloc: StopRecording');
    if (!(state is RecordingInProgress || state is RecordingPaused)) return;

    // Send STOP command to the background service
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      FlutterForegroundTask.sendDataToTask('STOP');
    }

    // Allow service to clean up before transitioning state
    await Future.delayed(const Duration(seconds: 1));
    debugPrint('Bloc: emit RecordingStopped');
    emit(RecordingStopped());
  }

  void _onTogglePauseResume(
    TogglePauseResume event,
    Emitter<RecordingState> emit,
  ) {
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
      emit(
        RecordingInProgress(
          sessionId: (state as RecordingInProgress).sessionId,
          chunkCount: event.chunkCount,
          micLevel: event.micLevel,
          unsentChunkCount: event.unsentChunkCount,
          uploadingSeq: event.uploadingSeq,
          lastUploadedSeq: event.lastUploadedSeq,
        ),
      );
    } else if (state is RecordingPaused) {
      emit(
        RecordingPaused(
          sessionId: (state as RecordingPaused).sessionId,

          unsentChunkCount: event.unsentChunkCount,
          uploadingSeq: event.uploadingSeq,
          lastUploadedSeq: event.lastUploadedSeq,
        ),
      );
    }
  }

  // --- C. INTERRUPTIONS & RECOVERY ---

  void _checkAndRecoverSession() async {
    // Uses the corrected method on UploaderService
    final lastSessionId = uploaderService.getLastActiveSessionId();
    add(RecoverSession(lastSessionId));
  }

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
  ) {
    debugPrint('Bloc: PauseRecordingSystem');
    if (state is RecordingInProgress) {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        FlutterForegroundTask.sendDataToTask('PAUSE');
      }
      final currentSessionId = (state as RecordingInProgress).sessionId;
      emit(
        RecordingPaused(
          sessionId: currentSessionId,
          message: 'System Paused (Call/Siri).',
        ),
      );
    }
  }

  void _onResumeSystem(
    ResumeRecordingSystem event,
    Emitter<RecordingState> emit,
  ) {
    debugPrint('Bloc: ResumeRecordingSystem');
    if (state is RecordingPaused) {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        FlutterForegroundTask.sendDataToTask('RESUME');
      }
      final currentSessionId = (state as RecordingPaused).sessionId;
      emit(RecordingInProgress(sessionId: currentSessionId));
    }
  }

  // --- D. LISTENERS SETUP ---

  void _setupAudioInterruptionListener() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.mixWithOthers,
          avAudioSessionMode: AVAudioSessionMode.measurement,
        ),
      );
      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          add(PauseRecordingSystem());
        } else {
          add(ResumeRecordingSystem());
        }
      });
    }
  }

  void _setupNetworkListener() {
    Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      if (results.contains(ConnectivityResult.none)) {
        // no-op: network lost is handled implicitly by pausing uploads
      } else {
        add(NetworkRestored());
      }
    });
  }

  void _initForegroundTaskListener() {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      FlutterForegroundTask.addTaskDataCallback((data) async {
        final cc =
            await FlutterForegroundTask.getData<int>(key: 'chunkCount') ?? 0;
        final ml =
            await FlutterForegroundTask.getData<double>(key: 'micLevel') ?? 0.0;
        final uc =
            await FlutterForegroundTask.getData<int>(key: 'unsentCount') ?? 0;
        final up =
            await FlutterForegroundTask.getData<int>(key: 'uploadingSeq') ?? 0;
        final lu =
            await FlutterForegroundTask.getData<int>(key: 'lastUploadedSeq') ??
            0;
        final stopped =
            await FlutterForegroundTask.getData<bool>(key: 'isStopped') ??
            false;
        debugPrint(
          'Bloc: Service update chunkCount=$cc micLevel=$ml unsent=$uc uploadingSeq=$up lastUploadedSeq=$lu stopped=$stopped',
        );
        add(
          ServiceStateUpdate(
            chunkCount: cc,
            micLevel: ml,
            unsentChunkCount: uc,
            uploadingSeq: up,
            lastUploadedSeq: lu,
          ),
        );
        if (stopped) {
          debugPrint('Bloc: Service stopped signal');
          add(StopRecording());
        }
      });
    }
  }

  void _startForegroundPolling() {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
        final cc =
            await FlutterForegroundTask.getData<int>(key: 'chunkCount') ?? 0;
        final ml =
            await FlutterForegroundTask.getData<double>(key: 'micLevel') ?? 0.0;
        final uc =
            await FlutterForegroundTask.getData<int>(key: 'unsentCount') ?? 0;
        final up =
            await FlutterForegroundTask.getData<int>(key: 'uploadingSeq') ?? 0;
        final lu =
            await FlutterForegroundTask.getData<int>(key: 'lastUploadedSeq') ??
            0;
        final stopped =
            await FlutterForegroundTask.getData<bool>(key: 'isStopped') ??
            false;
        add(
          ServiceStateUpdate(
            chunkCount: cc,
            micLevel: ml,
            unsentChunkCount: uc,
            uploadingSeq: up,
            lastUploadedSeq: lu,
          ),
        );
        if (stopped) {
          add(StopRecording());
        }
      });
    }
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    return super.close();
  }
}
