import 'dart:io';
import 'package:ai_scribe_copilot/localization/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/backend_api_service.dart';

class PatientDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> patient;
  const PatientDetailsScreen({super.key, required this.patient});

  @override
  State<PatientDetailsScreen> createState() => _PatientDetailsScreenState();
}

class _PatientDetailsScreenState extends State<PatientDetailsScreen> {
  List<dynamic> _sessions = const [];
  bool _loading = true;
  String? _photoPath;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
    _fetch();
  }

  Future<void> _loadPhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final patientId =
        widget.patient['id']?.toString() ??
        widget.patient['_id']?.toString() ??
        '';
    final path = prefs.getString('photo_$patientId');
    if (path != null && path.isNotEmpty && mounted) {
      setState(() => _photoPath = path);
    }
  }

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final api = context.read<BackendApiService>();
      final id =
          widget.patient['id']?.toString() ??
          widget.patient['_id']?.toString() ??
          '';
      final list = await api.fetchSessionsByPatient(id);
      setState(() {
        _sessions = list;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  void _startRecording() {
    final id =
        widget.patient['id']?.toString() ??
        widget.patient['_id']?.toString() ??
        'unknown';
    final name = widget.patient['name']?.toString() ?? 'Unknown';

    // Navigate to recording screen - recording starts when user presses mic button there
    Navigator.of(context).pushNamed(
      '/record',
      arguments: {
        'patientName': name,
        'patientId': id,
        'templateId': 'new_patient_visit',
      },
    );
  }

  String _formatSessionDate(dynamic session) {
    final dateString =
        session['startTime']?.toString() ??
        session['createdAt']?.toString() ??
        session['created_at']?.toString();

    if (dateString == null || dateString.isEmpty) {
      return 'Visit';
    }

    try {
      final date = DateTime.parse(dateString);
      final formatter = DateFormat('d MMM yyyy, h:mm a');
      return 'Visit on ${formatter.format(date.toLocal())}';
    } catch (_) {
      return 'Visit';
    }
  }

  String _getSessionStatus(dynamic session) {
    // First check actual completion status based on chunk data
    final uploadedChunks =
        session['uploadedChunks'] ?? session['chunksUploaded'] ?? 0;
    final totalChunks =
        session['totalChunks'] ?? session['totalChunksClient'] ?? 0;
    final isLast = session['isLast'] == true || session['is_last'] == true;

    // If we have chunk data, determine status from it
    if (totalChunks > 0) {
      if (uploadedChunks >= totalChunks && isLast) {
        return 'Completed';
      } else if (uploadedChunks > 0 && uploadedChunks < totalChunks) {
        return 'Uploading';
      }
    }

    // Fall back to stored status
    final status = session['status']?.toString().toLowerCase() ?? 'unknown';

    switch (status) {
      case 'recording':
        // If status is still 'recording' but session exists in history,
        // it's likely completed or interrupted
        return 'Completed';
      case 'uploading':
        return 'Uploading';
      case 'completed':
      case 'complete':
      case 'done':
        return 'Completed';
      case 'failed':
      case 'error':
        return 'Failed';
      case 'recovered':
        return 'Recovered';
      case 'processing':
        return 'Processing';
      case 'pending':
        return 'Pending';
      default:
        return 'Completed';
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'recording':
        return Colors.red;
      case 'uploading':
        return Colors.orange;
      case 'completed':
        return Colors.green;
      case 'failed':
        return Colors.red.shade700;
      case 'processing':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'recording':
        return Icons.fiber_manual_record;
      case 'uploading':
        return Icons.cloud_upload;
      case 'completed':
        return Icons.check_circle;
      case 'failed':
        return Icons.error;
      case 'processing':
        return Icons.hourglass_empty;
      default:
        return Icons.check_circle;
    }
  }

  String _getUploadProgress(dynamic session) {
    final uploaded =
        session['uploadedChunks'] ?? session['chunksUploaded'] ?? 0;
    final total = session['totalChunks'] ?? session['totalChunksClient'] ?? 0;

    if (total > 0) {
      return 'Uploaded $uploaded / $total chunks';
    }
    return '';
  }

  String _getQueuedInfo(dynamic session) {
    final queued = session['queuedChunks'] ?? session['pendingChunks'] ?? 0;
    if (queued > 0) {
      return 'Queued: $queued';
    }
    return '';
  }

  Widget _buildPatientAvatar(String name, ThemeData theme) {
    // Check if photo exists
    if (_photoPath != null && _photoPath!.isNotEmpty) {
      final file = File(_photoPath!);
      if (file.existsSync()) {
        return CircleAvatar(radius: 28, backgroundImage: FileImage(file));
      }
    }

    // Fallback to initial
    return CircleAvatar(
      radius: 28,
      backgroundColor: theme.colorScheme.primaryContainer,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = widget.patient['name']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(l.t('patientDetails')), centerTitle: true),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Patient name header
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _buildPatientAvatar(name, theme),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Start recording button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _startRecording,
                icon: const Icon(Icons.mic),
                label: Text(l.t('start Session')),
              ),
            ),
          ),

          // Sessions header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Sessions',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          // Sessions list
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _sessions.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.medical_services_outlined,
                          size: 64,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No sessions yet',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap the button above to start recording',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: _sessions.length,
                    itemBuilder: (_, i) {
                      final session = _sessions[i];
                      final title = _formatSessionDate(session);
                      final status = _getSessionStatus(session);
                      final statusColor = _getStatusColor(status);
                      final statusIcon = _getStatusIcon(status);
                      final uploadProgress = _getUploadProgress(session);
                      final queuedInfo = _getQueuedInfo(session);

                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(
                            context,
                          ).pushNamed('/session-details', arguments: session),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Title - Visit date/time
                                Text(
                                  title,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Status row
                                Row(
                                  children: [
                                    Icon(
                                      statusIcon,
                                      size: 16,
                                      color: statusColor,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      status,
                                      style: TextStyle(
                                        color: statusColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),

                                // Upload progress (if available)
                                if (uploadProgress.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    uploadProgress,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],

                                // Queued info (if offline chunks pending)
                                if (queuedInfo.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.cloud_off,
                                        size: 14,
                                        color: Colors.orange.shade700,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        queuedInfo,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.orange.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
