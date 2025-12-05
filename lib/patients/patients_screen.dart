import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/backend_api_service.dart';
import '../localization/app_localizations.dart';

class PatientsScreen extends StatefulWidget {
  final String userId;
  const PatientsScreen({super.key, required this.userId});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  List<Map<String, dynamic>> _patients = const [];
  bool _loading = true;
  String? _error;
  late String _activeUserId;
  Map<String, String> _photoCache = {};

  @override
  void initState() {
    super.initState();
    _activeUserId = widget.userId;
    _loadPhotoPaths();
    _fetch();
  }

  Future<void> _loadPhotoPaths() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('photo_'));
    final cache = <String, String>{};
    for (final key in keys) {
      final patientId = key.replaceFirst('photo_', '');
      final path = prefs.getString(key);
      if (path != null && path.isNotEmpty) {
        cache[patientId] = path;
      }
    }
    setState(() => _photoCache = cache);
  }

  Future<void> _savePhotoPath(String patientId, String photoPath) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('photo_$patientId', photoPath);
    setState(() => _photoCache[patientId] = photoPath);
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<BackendApiService>();
      final list = await api.getPatients(userId: _activeUserId);
      setState(() {
        _patients = list
            .map<Map<String, dynamic>>(
              (e) => {
                'id': e['id']?.toString() ?? e['_id']?.toString() ?? 'unknown',
                'name': e['name']?.toString() ?? 'Unknown',
                'userId': e['userId']?.toString() ?? _activeUserId,
              },
            )
            .toList();
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to load patients';
        _loading = false;
      });
    }
  }

  void _openNewPatient() async {
    final result = await Navigator.of(context).pushNamed('/new-patient');
    if (result is Map<String, dynamic>) {
      final idStr =
          result['id']?.toString() ?? result['_id']?.toString() ?? 'unknown';
      final nameStr = result['name']?.toString() ?? 'Unknown';
      final userIdStr = result['userId']?.toString() ?? _activeUserId;
      final photoPath = result['photoPath']?.toString();

      if (photoPath != null && photoPath.isNotEmpty) {
        await _savePhotoPath(idStr, photoPath);
      }

      setState(() {
        _patients = [
          {'id': idStr, 'name': nameStr, 'userId': userIdStr},
          ..._patients,
        ];
      });
    }
  }

  void _openDetails(Map<String, dynamic> p) {
    Navigator.of(context).pushNamed('/patient-details', arguments: p);
  }

  Widget _buildPatientAvatar(
    Map<String, dynamic> patient, {
    double radius = 28,
  }) {
    final name = patient['name']?.toString() ?? '';
    final patientId = patient['id']?.toString() ?? '';
    final photoPath = _photoCache[patientId];
    final theme = Theme.of(context);

    if (photoPath != null && photoPath.isNotEmpty) {
      final file = File(photoPath);
      if (file.existsSync()) {
        return CircleAvatar(radius: radius, backgroundImage: FileImage(file));
      }
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: theme.colorScheme.primaryContainer,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.8,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(
          l.t('Patients'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
        centerTitle: true,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _buildErrorState()
          : _patients.isEmpty
          ? _buildEmptyState(l)
          : _buildPatientsList(l, theme),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewPatient,
        icon: const Icon(Icons.person_add),
        label: Text(l.t('new Patient')),
        elevation: 4,
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 64, color: Colors.red.shade300),
          const SizedBox(height: 16),
          Text(
            _error!,
            style: TextStyle(color: Colors.red.shade700, fontSize: 16),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _fetch,
            icon: const Icon(Icons.refresh),
            label: const Text('Try Again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppLocalizations l) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.people_outline,
                size: 64,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No patients yet',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add your first patient to start recording medical visits',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _openNewPatient,
              icon: const Icon(Icons.person_add),
              label: Text(l.t('new Patient')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPatientsList(AppLocalizations l, ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        itemCount: _patients.length,
        itemBuilder: (context, i) {
          final p = _patients[i];
          final name = p['name']?.toString() ?? 'Unknown';

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: theme.colorScheme.outline.withOpacity(0.2),
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _openDetails(p),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      // Patient avatar
                      _buildPatientAvatar(p),
                      const SizedBox(width: 16),

                      // Patient info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.touch_app,
                                  size: 14,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Tap to view sessions',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Actions
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Record button
                          IconButton(
                            icon: Icon(
                              Icons.mic,
                              color: theme.colorScheme.primary,
                            ),
                            tooltip: 'Start Recording',
                            onPressed: () => _openDetails(p),
                          ),
                          // Delete button
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              color: theme.colorScheme.error,
                            ),
                            tooltip: 'Delete',
                            onPressed: () => _confirmDelete(p, l),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    Map<String, dynamic> p,
    AppLocalizations l,
  ) async {
    final api = context.read<BackendApiService>();
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber, color: theme.colorScheme.error),
            const SizedBox(width: 8),
            Text(l.t('Delete patient')),
          ],
        ),
        content: Text(
          'Are you sure you want to delete "${p['name']}"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.t('No')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
            ),
            child: Text(l.t('Delete')),
          ),
        ],
      ),
    );

    if (ok == true) {
      if (!context.mounted) return;
      try {
        await api.deletePatient(patientId: p['id']?.toString() ?? '');
        if (!context.mounted) return;
        setState(() {
          _patients = _patients.where((e) => e['id'] != p['id']).toList();
        });
        messenger.showSnackBar(
          SnackBar(
            content: Text('${p['name']} deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } catch (_) {
        if (!context.mounted) return;
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Failed to delete'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
