import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/recording_bloc.dart';
import '../bloc/recording_state.dart';
import '../bloc/recording_event.dart';

class RecordingScreen extends StatelessWidget {
  final String patientName;
  final String patientId;
  final String templateId;
  const RecordingScreen({
    super.key,
    required this.patientName,
    required this.patientId,
    required this.templateId,
  });

  String _formatHHMMSS(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(h)}:${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: BlocBuilder<RecordingBloc, RecordingState>(
          builder: (context, state) {
            int chunkCount = 0;
            double micLevel = 0.0;
            int unsent = 0;
            bool isRecording = false;
            bool isPaused = false;
            String statusText = 'Ready';
            int uploading = 0;
            int lastUploaded = 0;
            if (state is RecordingInProgress) {
              chunkCount = state.chunkCount;
              micLevel = state.micLevel;
              unsent = state.unsentChunkCount;
              isRecording = true;
              statusText = 'Recording…';
              uploading = state.uploadingSeq;
              lastUploaded = state.lastUploadedSeq;
            } else if (state is RecordingPaused) {
              unsent = state.unsentChunkCount;
              isPaused = true;
              statusText = 'Paused';
              uploading = state.uploadingSeq;
              lastUploaded = state.lastUploadedSeq;
            }
            final seconds = chunkCount * 10;
            IconData icon;
            Color fabColor;
            if (isRecording) {
              icon = Icons.pause;
              fabColor = Colors.red;
            } else if (isPaused) {
              icon = Icons.play_arrow;
              fabColor = Colors.orange;
            } else {
              icon = Icons.mic;
              fabColor = Colors.blue;
            }
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  patientName,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.displayMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  _formatHHMMSS(seconds),
                  style: Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                Container(
                  height: 80,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: FractionallySizedBox(
                      widthFactor: 1.0,
                      heightFactor: (micLevel.clamp(0.0, 1.0)),
                      child: Container(
                        color: Colors.greenAccent.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 88,
                  height: 88,
                  child: FloatingActionButton(
                    onPressed: () {
                      debugPrint('UI: Mic pressed for $patientName');
                      final bloc = context.read<RecordingBloc>();
                      final state = bloc.state;
                      if (state is RecordingInProgress ||
                          state is RecordingPaused) {
                        debugPrint('UI: Dispatch TogglePauseResume');
                        bloc.add(TogglePauseResume());
                      } else {
                        debugPrint('UI: Dispatch StartRecording');
                        bloc.add(
                          StartRecording(
                            patientId: patientId,
                            patientName: patientName,
                            templateId: templateId,
                          ),
                        );
                      }
                    },
                    backgroundColor: fabColor,
                    child: Icon(icon, size: 36, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 24),
                Text(statusText, style: const TextStyle(color: Colors.white70)),
                if (unsent > 0)
                  Chip(
                    avatar: const Icon(Icons.cloud_off, color: Colors.white),
                    label: Text(
                      'Queued: $unsent',
                      style: const TextStyle(color: Colors.white),
                    ),
                    backgroundColor: Colors.red.shade700,
                  )
                else
                  const Text('Online', style: TextStyle(color: Colors.green)),
                const SizedBox(height: 12),
                Text(
                  'Uploaded ${chunkCount - unsent} chunks',
                  style: const TextStyle(color: Colors.white60),
                ),
                const SizedBox(height: 8),
                Text(
                  'Uploading: ${uploading > 0 ? uploading : '-'}',
                  style: const TextStyle(color: Colors.white60),
                ),
                Text(
                  'Last uploaded: ${lastUploaded > 0 ? lastUploaded : '-'}',
                  style: const TextStyle(color: Colors.white60),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 180,
                  child: ElevatedButton(
                    onPressed: () =>
                        context.read<RecordingBloc>().add(StopRecording()),
                    child: const Text('End session'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }
}
