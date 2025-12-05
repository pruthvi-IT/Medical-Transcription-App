// lib/bloc/recording_state.dart

import 'package:equatable/equatable.dart';

// Base State for all Recording States
abstract class RecordingState extends Equatable {
  const RecordingState();

  @override
  List<Object?> get props => [];
}

// 1. Initial State (App Startup)
class RecordingInitial extends RecordingState {}

// 2. Ready State (Waiting for user action)
class RecordingReady extends RecordingState {}

// 3. Recording Active (Phone locked, app minimized, streaming)
class RecordingInProgress extends RecordingState {
  final String sessionId;
  final int chunkCount;
  final double micLevel;
  final int unsentChunkCount; // For showing queue size (Test 3 visibility)
  final int uploadingSeq;
  final int lastUploadedSeq;
  final int duration;

  const RecordingInProgress({
    required this.sessionId,
    this.chunkCount = 0,
    this.micLevel = 0.0,
    this.unsentChunkCount = 0,
    this.uploadingSeq = 0,
    this.lastUploadedSeq = 0,
    this.duration = 0,
  });

  @override
  List<Object?> get props => [
    sessionId,
    chunkCount,
    micLevel,
    unsentChunkCount,
    uploadingSeq,
    lastUploadedSeq,
    duration,
  ];
}

// 4. Recording Paused (System interruption, manual pause, or app restart recovery)
class RecordingPaused extends RecordingState {
  final String sessionId;
  final String message;
  final int unsentChunkCount;
  final int uploadingSeq;
  final int lastUploadedSeq;
  final int duration;

  const RecordingPaused({
    required this.sessionId,
    this.message = 'Paused.',
    this.unsentChunkCount = 0,
    this.uploadingSeq = 0,
    this.lastUploadedSeq = 0,
    this.duration = 0,
  });

  @override
  List<Object?> get props => [
    sessionId,
    message,
    unsentChunkCount,
    uploadingSeq,
    lastUploadedSeq,
    duration,
  ];
}

// 5. Finished/Idle State
class RecordingStopped extends RecordingState {}

// 6. Error State (e.g., failed to start session, permission denied)
class RecordingError extends RecordingState {
  final String message;

  const RecordingError(this.message);

  @override
  List<Object?> get props => [message];
}
