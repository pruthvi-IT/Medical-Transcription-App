// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'audio_chunk.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class AudioChunkAdapter extends TypeAdapter<AudioChunk> {
  @override
  final int typeId = 0;

  @override
  AudioChunk read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return AudioChunk(
      sessionId: fields[0] as String,
      sequenceNumber: fields[1] as int,
      filePath: fields[2] as String,
      createdAt: fields[3] as DateTime,
      retryCount: fields[4] as int,
      isUploading: fields[5] as bool,
      gcsPath: fields[6] as String,
      publicUrl: fields[7] as String,
      isLast: (fields[8] as bool?) ?? false,
      totalChunksClient: (fields[9] as int?) ?? 0,
    );
  }

  @override
  void write(BinaryWriter writer, AudioChunk obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.sessionId)
      ..writeByte(1)
      ..write(obj.sequenceNumber)
      ..writeByte(2)
      ..write(obj.filePath)
      ..writeByte(3)
      ..write(obj.createdAt)
      ..writeByte(4)
      ..write(obj.retryCount)
      ..writeByte(5)
      ..write(obj.isUploading)
      ..writeByte(6)
      ..write(obj.gcsPath)
      ..writeByte(7)
      ..write(obj.publicUrl)
      ..writeByte(8)
      ..write(obj.isLast)
      ..writeByte(9)
      ..write(obj.totalChunksClient);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AudioChunkAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
