import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:audio_session/audio_session.dart';
import '../bloc/recording_bloc.dart';
import '../bloc/recording_state.dart';
import '../bloc/recording_event.dart';

class RecordingScreen extends StatefulWidget {
  final String patientName;
  final String patientId;
  final String templateId;
  const RecordingScreen({
    super.key,
    required this.patientName,
    required this.patientId,
    required this.templateId,
  });

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen>
    with SingleTickerProviderStateMixin {
  double _gain = 1.0;
  String _audioRoute = 'Built-in Mic';
  StreamSubscription? _routeSubscription;
  late AnimationController _pulseController;

  // Audio level history for waveform (growable list)
  final List<double> _levelHistory = List.generate(
    30,
    (_) => 0.0,
    growable: true,
  );

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _setupAudioRouteListener();
    _loadGainSetting();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _routeSubscription?.cancel();
    super.dispose();
  }

  void _setupAudioRouteListener() async {
    try {
      final session = await AudioSession.instance;

      // Get initial route
      final devices = await session.getDevices();
      _updateAudioRoute(devices);

      // Listen for route changes
      _routeSubscription = session.devicesChangedEventStream.listen((event) {
        _updateAudioRoute(event.devicesAdded);
        if (event.devicesAdded.isNotEmpty || event.devicesRemoved.isNotEmpty) {
          _showRouteChangeNotification(event);
        }
      });
    } catch (e) {
      debugPrint('Audio route setup error: $e');
    }
  }

  void _updateAudioRoute(Set<AudioDevice> devices) {
    String route = 'Built-in Mic';
    for (final device in devices) {
      if (device.type == AudioDeviceType.bluetoothA2dp ||
          device.type == AudioDeviceType.bluetoothSco) {
        route = 'Bluetooth: ${device.name}';
        break;
      } else if (device.type == AudioDeviceType.wiredHeadphones ||
          device.type == AudioDeviceType.wiredHeadset) {
        route = 'Wired Headset';
        break;
      }
    }
    if (mounted) setState(() => _audioRoute = route);
  }

  void _showRouteChangeNotification(AudioDevicesChangedEvent event) {
    if (!mounted) return;

    String message = '';
    if (event.devicesAdded.isNotEmpty) {
      final device = event.devicesAdded.first;
      message = 'Connected: ${device.name}';
    } else if (event.devicesRemoved.isNotEmpty) {
      message = 'Disconnected audio device';
    }

    if (message.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.headset, color: Colors.white),
              const SizedBox(width: 8),
              Text(message),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _loadGainSetting() async {
    // Could load from SharedPreferences
    setState(() => _gain = 1.0);
  }

  Future<void> _setGain(double value) async {
    setState(() => _gain = value);

    // Send to native platform
    try {
      const channel = MethodChannel('audio_gain');
      await channel.invokeMethod('setInputGain', {'gain': value});
    } catch (e) {
      debugPrint('Gain control error: $e');
    }
  }

  void _updateLevelHistory(double level) {
    _levelHistory.removeAt(0);
    _levelHistory.add(level);
  }

  String _formatHHMMSS(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(h)}:${two(m)}:${two(s)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: BlocBuilder<RecordingBloc, RecordingState>(
          builder: (context, state) {
            int duration = 0;
            double micLevel = 0.0;
            int unsent = 0;
            bool isRecording = false;
            bool isPaused = false;
            String statusText = 'Ready to record';
            int chunkCount = 0;

            if (state is RecordingInProgress) {
              duration = state.duration;
              chunkCount = state.chunkCount;
              micLevel = state.micLevel;
              unsent = state.unsentChunkCount;
              isRecording = true;
              statusText = 'Recording';
              _updateLevelHistory(micLevel);
            } else if (state is RecordingPaused) {
              duration = state.duration;
              unsent = state.unsentChunkCount;
              isPaused = true;
              statusText = 'Paused';
            }

            return Column(
              children: [
                const Spacer(),

                // Patient name
                Text(
                  widget.patientName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),

                // Timer
                Text(
                  _formatHHMMSS(duration),
                  style: TextStyle(
                    fontSize: 56,
                    fontWeight: FontWeight.w300,
                    color: isRecording ? Colors.redAccent : Colors.white70,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 8),

                // Status text
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isRecording)
                      AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, child) => Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.red.withOpacity(
                              0.5 + _pulseController.value * 0.5,
                            ),
                          ),
                        ),
                      ),
                    if (isRecording) const SizedBox(width: 8),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: isRecording ? Colors.redAccent : Colors.white60,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 32),

                // Waveform visualization
                Container(
                  height: 100,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  child: CustomPaint(
                    size: const Size(double.infinity, 100),
                    painter: WaveformPainter(
                      levels: _levelHistory,
                      color: isRecording ? Colors.redAccent : Colors.white30,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Mic level indicator
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Level',
                            style: TextStyle(color: Colors.white60),
                          ),
                          Text(
                            '${(micLevel * 100).toInt()}%',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: micLevel.clamp(0.0, 1.0),
                          backgroundColor: Colors.white12,
                          valueColor: AlwaysStoppedAnimation(
                            micLevel > 0.8
                                ? Colors.red
                                : micLevel > 0.5
                                ? Colors.orange
                                : Colors.green,
                          ),
                          minHeight: 8,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Gain control
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.volume_up,
                                color: Colors.white60,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Mic Gain',
                                style: TextStyle(color: Colors.white60),
                              ),
                            ],
                          ),
                          Text(
                            '${(_gain * 100).toInt()}%',
                            style: const TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                      Slider(
                        value: _gain,
                        min: 0.0,
                        max: 2.0,
                        divisions: 20,
                        activeColor: theme.colorScheme.primary,
                        inactiveColor: Colors.white24,
                        onChanged: _setGain,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Recording button
                GestureDetector(
                  onTap: () {
                    // Haptic feedback on key action
                    HapticFeedback.mediumImpact();

                    final bloc = context.read<RecordingBloc>();
                    final state = bloc.state;
                    if (state is RecordingInProgress ||
                        state is RecordingPaused) {
                      bloc.add(TogglePauseResume());
                    } else {
                      // Heavy haptic for recording start
                      HapticFeedback.heavyImpact();
                      bloc.add(
                        StartRecording(
                          patientId: widget.patientId,
                          patientName: widget.patientName,
                          templateId: widget.templateId,
                        ),
                      );
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: isRecording ? 80 : 88,
                    height: isRecording ? 80 : 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isRecording
                          ? Colors.red
                          : isPaused
                          ? Colors.orange
                          : theme.colorScheme.primary,
                      boxShadow: [
                        BoxShadow(
                          color:
                              (isRecording
                                      ? Colors.red
                                      : theme.colorScheme.primary)
                                  .withOpacity(0.4),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: Icon(
                      isRecording
                          ? Icons.pause
                          : isPaused
                          ? Icons.play_arrow
                          : Icons.mic,
                      size: 40,
                      color: Colors.white,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Upload status
                if (isRecording || isPaused) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (unsent > 0)
                        Chip(
                          avatar: const Icon(
                            Icons.cloud_off,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: Text(
                            '$unsent queued',
                            style: const TextStyle(color: Colors.white),
                          ),
                          backgroundColor: Colors.orange.shade700,
                        )
                      else
                        Row(
                          children: [
                            Icon(
                              Icons.cloud_done,
                              size: 16,
                              color: Colors.green.shade400,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Synced',
                              style: TextStyle(color: Colors.green.shade400),
                            ),
                          ],
                        ),
                      const SizedBox(width: 16),
                      Text(
                        '$chunkCount chunks',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                ],

                const Spacer(),

                // End session button
                if (isRecording || isPaused)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          // Heavy haptic for session end
                          HapticFeedback.heavyImpact();
                          context.read<RecordingBloc>().add(StopRecording());
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.stop),
                        label: const Text('End Session'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// Waveform painter for audio visualization
class WaveformPainter extends CustomPainter {
  final List<double> levels;
  final Color color;

  WaveformPainter({required this.levels, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final barWidth = size.width / levels.length;
    final centerY = size.height / 2;

    for (int i = 0; i < levels.length; i++) {
      final level = levels[i].clamp(0.0, 1.0);
      final barHeight = math.max(4.0, level * size.height * 0.8);

      final x = i * barWidth + barWidth / 2;

      canvas.drawLine(
        Offset(x, centerY - barHeight / 2),
        Offset(x, centerY + barHeight / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(WaveformPainter oldDelegate) {
    return levels != oldDelegate.levels || color != oldDelegate.color;
  }
}
