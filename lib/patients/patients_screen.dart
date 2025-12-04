import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

  @override
  void initState() {
    super.initState();
    _activeUserId = widget.userId;
    _fetch();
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
      setState(() {
        _patients = [
          {'id': idStr, 'name': nameStr, 'userId': userIdStr},
          ..._patients,
        ];
      });
    }
    await _fetch();
  }

  void _openDetails(Map<String, dynamic> p) {
    Navigator.of(context).pushNamed('/patient-details', arguments: p);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('Patients')),
        actions: [
          IconButton(
            icon: Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            )
          : _patients.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No patients found'),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _fetch,
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            )
          : ListView.separated(
              itemBuilder: (context, i) {
                final p = _patients[i];
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(
                      p['name'] ?? '',
                      style: const TextStyle(fontSize: 16),
                      selectionColor: Colors.transparent,
                    ),
                    onTap: () => _openDetails(p),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () async {
                        final api = context.read<BackendApiService>();
                        final messenger = ScaffoldMessenger.of(context);
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(l.t('Delete patient')),
                            content: Text(l.t('confirm Delete')),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: Text(l.t('No')),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: Text(l.t('Delete')),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          if (!context.mounted) return;
                          try {
                            await api.deletePatient(
                              patientId: p['id']?.toString() ?? '',
                            );
                            if (!context.mounted) return;
                            setState(() {
                              _patients = _patients
                                  .where((e) => e['id'] != p['id'])
                                  .toList();
                            });
                          } catch (_) {
                            if (!context.mounted) return;
                            messenger.showSnackBar(
                              const SnackBar(content: Text('Failed to delete')),
                            );
                          }
                        }
                      },
                    ),
                  ),
                );
              },
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemCount: _patients.length,
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewPatient,
        label: Text(l.t('new Patient')),
        icon: const Icon(Icons.add),
      ),
    );
  }
}
