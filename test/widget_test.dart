// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'dart:io';

import 'package:ai_scribe_copilot/data/model/audio_chunk.dart' as model;

void main() {
  test('AudioChunk adapter persists gcsPath and publicUrl', () async {
    final tempDir = await Directory.systemTemp.createTemp('hive_test');
    Hive.init(tempDir.path);
    Hive.registerAdapter(model.AudioChunkAdapter());

    final box = await Hive.openBox<model.AudioChunk>('chunkQueue');
    final chunk = model.AudioChunk(
      sessionId: 's1',
      sequenceNumber: 1,
      filePath: '/tmp/file.wav',
      createdAt: DateTime.utc(2025, 1, 1),
      gcsPath: 'gcs://bucket/path/file.wav',
      publicUrl: 'https://storage.public/url/file.wav',
    );

    await box.add(chunk);
    final readBack = box.getAt(0)!;

    expect(readBack.gcsPath, 'gcs://bucket/path/file.wav');
    expect(readBack.publicUrl, 'https://storage.public/url/file.wav');

    await box.clear();
    await box.close();
    await tempDir.delete(recursive: true);
  });
}
