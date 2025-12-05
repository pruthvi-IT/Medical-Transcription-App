// lib/bloc/recording_event.dart

import 'package:equatable/equatable.dart';

// Base Event
abstract class RecordingEvent extends Equatable {
  const RecordingEvent();

  @override
  List<Object> get props => [];
}

// --- USER ACTIONS ---

// 1. User taps START
class StartRecording extends RecordingEvent {
  final String patientId;
  final String patientName;
  final String templateId;

  const StartRecording({
    required this.patientId,
    required this.patientName,
    required this.templateId,
  });

  @override
  List<Object> get props => [patientId, patientName, templateId];
}

// 2. User taps STOP
class StopRecording extends RecordingEvent {}

// 3. User taps manual PAUSE/RESUME button
class TogglePauseResume extends RecordingEvent {}

// --- SYSTEM/SERVICE EVENTS (CRITICAL for Resilience) ---

// 4. System Interruption (Phone Call, Siri) starts. (Test 2)
class PauseRecordingSystem extends RecordingEvent {}

// 5. System Interruption (Phone Call, Siri) ends. (Test 2)
class ResumeRecordingSystem extends RecordingEvent {}

// 6. Network connectivity returns. (Test 3)
class NetworkRestored extends RecordingEvent {}

// 7. Event triggered by the RecordingService (background) to update the UI
class ServiceStateUpdate extends RecordingEvent {
  final int chunkCount;
  final double micLevel;
  final int unsentChunkCount;
  final int uploadingSeq;
  final int lastUploadedSeq;
  final int duration;

  const ServiceStateUpdate({
    this.chunkCount = 0,
    this.micLevel = 0.0,
    this.unsentChunkCount = 0,
    this.uploadingSeq = 0,
    this.lastUploadedSeq = 0,
    this.duration = 0,
  });

  @override
  List<Object> get props => [
    chunkCount,
    micLevel,
    unsentChunkCount,
    uploadingSeq,
    lastUploadedSeq,
    duration,
  ];
}

// 8. Internal event to recover session state at startup
class RecoverSession extends RecordingEvent {
  final String? sessionId;
  const RecoverSession(this.sessionId);

  @override
  List<Object> get props => [sessionId ?? ''];
}

// 9. Recording failed due to an error
class RecordingFailed extends RecordingEvent {
  final String errorMessage;
  const RecordingFailed(this.errorMessage);

  @override
  List<Object> get props => [errorMessage];
}
