import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SessionDetailScreen extends StatefulWidget {
  final Map<String, dynamic> session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  String? _photoPath;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }

  Future<void> _loadPhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final patientId = widget.session['patientId']?.toString() ?? '';
    if (patientId.isNotEmpty) {
      final path = prefs.getString('photo_$patientId');
      if (path != null && path.isNotEmpty && mounted) {
        setState(() => _photoPath = path);
      }
    }
  }

  String _formatDateTime(String? dateString) {
    if (dateString == null || dateString.isEmpty) return 'Unknown';
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('d MMM yyyy, h:mm a').format(date.toLocal());
    } catch (_) {
      return dateString;
    }
  }

  String _getStatus() {
    final uploadedChunks =
        widget.session['uploadedChunks'] ??
        widget.session['chunksUploaded'] ??
        0;
    final totalChunks =
        widget.session['totalChunks'] ??
        widget.session['totalChunksClient'] ??
        0;
    final isLast =
        widget.session['isLast'] == true || widget.session['is_last'] == true;

    if (totalChunks > 0) {
      if (uploadedChunks >= totalChunks && isLast) return 'Completed';
      if (uploadedChunks > 0 && uploadedChunks < totalChunks)
        return 'Uploading';
    }

    final status =
        widget.session['status']?.toString().toLowerCase() ?? 'unknown';
    switch (status) {
      case 'recording':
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
      case 'paused':
        return 'Paused';
      case 'processing':
        return 'Processing';
      default:
        return 'Completed';
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Recording':
        return Colors.red;
      case 'Uploading':
        return Colors.orange;
      case 'Completed':
        return Colors.green;
      case 'Failed':
        return Colors.red.shade700;
      case 'Paused':
        return Colors.grey;
      case 'Processing':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  String _calculateDuration() {
    final startStr =
        widget.session['startTime']?.toString() ??
        widget.session['createdAt']?.toString();
    final endStr = widget.session['endTime']?.toString();

    if (startStr == null) return 'Unknown';

    try {
      final start = DateTime.parse(startStr);
      final end = endStr != null ? DateTime.parse(endStr) : DateTime.now();
      final diff = end.difference(start);

      final hours = diff.inHours;
      final minutes = diff.inMinutes % 60;
      final seconds = diff.inSeconds % 60;

      if (hours > 0) {
        return '${hours}h ${minutes}m ${seconds}s';
      } else if (minutes > 0) {
        return '${minutes}m ${seconds}s';
      } else {
        return '${seconds}s';
      }
    } catch (_) {
      return 'Unknown';
    }
  }

  void _shareSession(BuildContext context) {
    HapticFeedback.lightImpact();

    final patientName = widget.session['patientName']?.toString() ?? 'Patient';
    final startTime =
        widget.session['startTime']?.toString() ??
        widget.session['createdAt']?.toString();
    final sessionId =
        widget.session['sessionId']?.toString() ??
        widget.session['id']?.toString() ??
        '';
    final date = _formatDateTime(startTime);

    final summary =
        '''
Visit summary for $patientName
Date: $date

Status: ${_getStatus()}
Duration: ${_calculateDuration()}

Session ID: $sessionId
''';

    Share.share(summary, subject: 'Visit summary - $patientName');
  }

  Widget _buildPatientAvatar(String name, ThemeData theme) {
    if (_photoPath != null && _photoPath!.isNotEmpty) {
      final file = File(_photoPath!);
      if (file.existsSync()) {
        return CircleAvatar(radius: 24, backgroundImage: FileImage(file));
      }
    }

    return CircleAvatar(
      radius: 24,
      backgroundColor: theme.colorScheme.primaryContainer,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Extract data
    final patientName = widget.session['patientName']?.toString() ?? 'Patient';
    final startTime =
        widget.session['startTime']?.toString() ??
        widget.session['createdAt']?.toString();
    final endTime = widget.session['endTime']?.toString();
    final status = _getStatus();
    final statusColor = _getStatusColor(status);

    // Chunk info
    final uploadedChunks =
        widget.session['uploadedChunks'] ??
        widget.session['chunksUploaded'] ??
        0;
    final totalChunks =
        widget.session['totalChunks'] ??
        widget.session['totalChunksClient'] ??
        0;
    final queuedChunks =
        widget.session['queuedChunks'] ?? widget.session['pendingChunks'] ?? 0;
    final hasUnsentChunks =
        queuedChunks > 0 || (totalChunks > 0 && uploadedChunks < totalChunks);

    return Scaffold(
      appBar: AppBar(title: const Text('Session Details'), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header - Patient name and visit date
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _buildPatientAvatar(patientName, theme),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                patientName,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _formatDateTime(startTime),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Status chip
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusColor.withOpacity(0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            status == 'Completed'
                                ? Icons.check_circle
                                : status == 'Uploading'
                                ? Icons.cloud_upload
                                : status == 'Failed'
                                ? Icons.error
                                : status == 'Paused'
                                ? Icons.pause_circle
                                : status == 'Processing'
                                ? Icons.hourglass_empty
                                : Icons.fiber_manual_record,
                            size: 16,
                            color: statusColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            status,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Timing section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Timing',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildInfoRow(
                      context,
                      'Start time',
                      _formatDateTime(startTime),
                    ),
                    if (endTime != null) ...[
                      const SizedBox(height: 8),
                      _buildInfoRow(
                        context,
                        'End time',
                        _formatDateTime(endTime),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _buildInfoRow(context, 'Duration', _calculateDuration()),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Streaming info section
            if (totalChunks > 0 || queuedChunks > 0) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Streaming Info',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (totalChunks > 0)
                        _buildInfoRow(
                          context,
                          'Chunks uploaded',
                          '$uploadedChunks / $totalChunks',
                        ),
                      if (queuedChunks > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.cloud_off,
                              size: 16,
                              color: Colors.orange.shade700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Queued chunks: $queuedChunks',
                              style: TextStyle(color: Colors.orange.shade700),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Actions section
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Actions',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Share summary button
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _shareSession(context),
                        icon: const Icon(Icons.share),
                        label: const Text('Share Summary'),
                      ),
                    ),

                    // Retry upload button
                    if (status == 'Failed' || hasUnsentChunks) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Retrying upload...'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry Upload'),
                        ),
                      ),
                    ],

                    // View transcript button
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Transcript not yet available'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.description),
                        label: const Text('View Transcript'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
