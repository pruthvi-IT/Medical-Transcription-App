import 'package:hive/hive.dart';
import 'dart:io';
import '../data/model/audio_chunk.dart';
import 'backend_api_service.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class UploaderService {
  final BackendApiService api;
  final Box<AudioChunk> chunkBox;
  String? getLastActiveSessionId() {
    if (chunkBox.isEmpty) return null;
    return chunkBox.values
        .where((chunk) => !chunk.isUploading)
        .map((chunk) => chunk.sessionId)
        .firstOrNull;
  }

  // Constants to be used in the notify call
  static const String _selectedTemplateId = 'new_patient_visit';

  UploaderService({required this.api, required this.chunkBox});

  // CRITICAL: Initiates the persistent, ordered upload of unsent chunks.
  void startBackgroundUploads() async {
    debugPrint('Uploader: startBackgroundUploads');
    // 1. Retrieve all unsent chunks, sorted by sequence number
    final chunksToUpload = chunkBox.values.toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    for (final chunk in chunksToUpload) {
      if (chunk.retryCount < 5 && !chunk.isUploading) {
        try {
          debugPrint(
            'Uploader: processing seq=${chunk.sequenceNumber} session=${chunk.sessionId}',
          );
          // A. Lock chunk state
          chunk.isUploading = true;
          await chunk.save();
          await FlutterForegroundTask.saveData(
            key: 'uploadingSeq',
            value: chunk.sequenceNumber,
          );

          // B. Get Presigned URL and other required paths
          // NOTE: This call will return { "url", "gcsPath", "publicUrl" }
          final Map<String, String> urlData = await api.getPresignedUrlData(
            chunk.sessionId,
            chunk.sequenceNumber,
          );

          final String presignedUrl = urlData['url']!;
          final String gcsPath = urlData['gcsPath']!;
          final String publicUrl = urlData['publicUrl']!;
          debugPrint('Uploader: presigned ok seq=${chunk.sequenceNumber}');

          // C. Update chunk model with paths received from the backend
          chunk.gcsPath = gcsPath;
          chunk.publicUrl = publicUrl;
          await chunk.save();

          // D. Direct Binary Upload (PUT)
          debugPrint('Uploader: uploading seq=${chunk.sequenceNumber}');
          await api.uploadChunk(presignedUrl, chunk.filePath);

          // E. Notify Backend to trigger transcription pipeline
          debugPrint('Uploader: notifying backend seq=${chunk.sequenceNumber}');
          await api.notifyChunkUploaded(
            sessionId: chunk.sessionId,
            gcsPath: gcsPath,
            chunkNumber: chunk.sequenceNumber,
            publicUrl: publicUrl,
            selectedTemplateId: _selectedTemplateId,
            isLast: chunk.isLast,
            totalChunksClient: chunk.totalChunksClient,
            // isLast & totalChunksClient will be set correctly by the final
            // StopRecording event (handled in the Bloc/RecordingService).
          );

          // SUCCESS: Clean up local data
          await File(chunk.filePath).delete();
          await chunk.delete();
          await FlutterForegroundTask.saveData(
            key: 'lastUploadedSeq',
            value: chunk.sequenceNumber,
          );
          debugPrint('Uploader: completed seq=${chunk.sequenceNumber}');
        } catch (e) {
          // FAILURE: Network error or API failure. Update state and retry count.
          chunk.isUploading = false;
          chunk.retryCount = chunk.retryCount + 1;
          await chunk.save();
          debugPrint('Uploader: error seq=${chunk.sequenceNumber} error=$e');

          // If a chunk fails persistently, the application logic (Bloc) should
          // be notified to alert the user.
        }
      }
    }
  }

  // Called by the RecordingService when a new audio chunk file is saved.
  Future<void> enqueueChunk(AudioChunk chunk) async {
    debugPrint(
      'Uploader: enqueue seq=${chunk.sequenceNumber} session=${chunk.sessionId}',
    );
    await chunkBox.add(chunk);
    // Attempt immediate upload to maintain real-time streaming requirement
    startBackgroundUploads();
  }

  // Method for the Bloc to check if a session is active and has unsent data
  bool hasPendingChunks(String? sessionId) {
    if (sessionId == null) return false;
    return chunkBox.values.any((chunk) => chunk.sessionId == sessionId);
  }
}
