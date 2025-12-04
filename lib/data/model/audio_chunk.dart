import 'package:hive/hive.dart';

part 'audio_chunk.g.dart'; // This file will be generated

@HiveType(typeId: 0)
class AudioChunk extends HiveObject {
  @HiveField(0)
  String sessionId; // Links chunks to a recording session

  @HiveField(1)
  int sequenceNumber; // CRITICAL: Ensures chunks are uploaded in order

  @HiveField(2)
  String filePath; // Local path to the audio chunk file (e.g., in temp directory)

  @HiveField(3)
  DateTime createdAt; // Timestamp for tracking/logging

  @HiveField(4)
  int retryCount; // Helps prevent infinite retries

  @HiveField(5)
  bool isUploading;
  @HiveField(6)
  String gcsPath; // Path in GCS after upload
  @HiveField(7)
  String publicUrl; // Public URL for accessing the audio chunk
  @HiveField(8)
  bool isLast;
  @HiveField(9)
  int totalChunksClient;

  AudioChunk({
    required this.sessionId,
    required this.sequenceNumber,
    required this.filePath,
    required this.createdAt,
    this.retryCount = 0,
    this.isUploading = false,
    this.gcsPath = '',
    this.publicUrl = '',
    this.isLast = false,
    this.totalChunksClient = 0,
  }); // Flag to prevent multiple concurrent uploads of the same chunk
}
