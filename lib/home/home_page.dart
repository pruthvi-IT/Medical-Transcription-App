import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../controllers/settings_controller.dart';
import '../localization/app_localizations.dart';
import '../bloc/recording_bloc.dart';
import '../bloc/recording_state.dart';
import '../bloc/recording_event.dart';
import '../settings/settings_page.dart';
import '../services/backend_api_service.dart';

class HomePage extends StatefulWidget {
  final SettingsController settings;
  const HomePage({super.key, required this.settings});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;
  String _patientName = 'Amelia Harper';
  String _patientId = 'patient_001';
  final String _templateId = 'new_patient_visit';
  final String _userId = 'android_user_123';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final titles = ['Record', 'Patients', l.t('settingsTitle')];
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), title: Text(titles[_index])),
      body: IndexedStack(
        index: _index,
        children: [
          _RecordTab(
            patientName: _patientName,
            patientId: _patientId,
            templateId: _templateId,
          ),
          _PatientsTab(
            userId: _userId,
            onSelect: (id, name) {
              setState(() {
                _patientId = id;
                _patientName = name;
              });
            },
          ),
          SettingsPage(controller: widget.settings),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.mic), label: 'Record'),
          NavigationDestination(icon: Icon(Icons.people), label: 'Patients'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

class _RecordTab extends StatelessWidget {
  final String patientName;
  final String patientId;
  final String templateId;
  const _RecordTab({
    required this.patientName,
    required this.patientId,
    required this.templateId,
  });

  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RecordingBloc, RecordingState>(
      builder: (context, state) {
        int chunkCount = 0;
        int unsent = 0;
        bool isRecording = false;
        bool isPaused = false;
        if (state is RecordingInProgress) {
          chunkCount = state.chunkCount;
          unsent = state.unsentChunkCount;
          isRecording = true;
        } else if (state is RecordingPaused) {
          unsent = state.unsentChunkCount;
          isPaused = true;
        }
        final seconds = chunkCount * 10;
        final hours = seconds ~/ 3600;
        final minutes = (seconds % 3600) ~/ 60;
        final secs = seconds % 60;

        Color btnColor;
        String btnLabel;
        IconData btnIcon;
        if (isRecording) {
          btnColor = Colors.red;
          btnLabel = 'Pause';
          btnIcon = Icons.pause;
        } else if (isPaused) {
          btnColor = Colors.orange;
          btnLabel = 'Resume';
          btnIcon = Icons.play_arrow;
        } else {
          btnColor = Colors.blue;
          btnLabel = 'Start';
          btnIcon = Icons.mic;
        }

        Widget timeTile(String value, String label) {
          return Column(
            children: [
              Container(
                width: 90,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 24,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(color: Colors.white70)),
            ],
          );
        }

        return Container(
          color: const Color(0xFF111316),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'Patient: $patientName',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  timeTile(_two(hours), 'Hours'),
                  timeTile(_two(minutes), 'Minutes'),
                  timeTile(_two(secs), 'Seconds'),
                ],
              ),
              const SizedBox(height: 24),
              Center(
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (isRecording || isPaused) {
                      context.read<RecordingBloc>().add(TogglePauseResume());
                    } else {
                      context.read<RecordingBloc>().add(
                        StartRecording(
                          patientId: patientId,
                          patientName: patientName,
                          templateId: templateId,
                        ),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: btnColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  icon: Icon(btnIcon, color: Colors.white),
                  label: Text(
                    btnLabel,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Queued: $unsent',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(width: 8),
                  const Text('·', style: TextStyle(color: Colors.white38)),
                  const SizedBox(width: 8),
                  const Icon(Icons.cloud_off, color: Colors.white70),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PatientsTab extends StatefulWidget {
  final String userId;
  final void Function(String id, String name) onSelect;
  const _PatientsTab({required this.userId, required this.onSelect});
  @override
  State<_PatientsTab> createState() => _PatientsTabState();
}

class _PatientsTabState extends State<_PatientsTab> {
  List<Map<String, dynamic>> _patients = const [];
  bool _loading = true;
  String? _error;
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchPatients();
  }

  Future<void> _fetchPatients() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<BackendApiService>();
      final list = await api.getPatients(userId: widget.userId);
      setState(() {
        _patients = list
            .map<Map<String, dynamic>>(
              (e) => {
                'id': e['id']?.toString() ?? e['_id']?.toString() ?? 'unknown',
                'name': e['name']?.toString() ?? 'Unknown',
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

  Future<void> _addPatient() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    try {
      final api = context.read<BackendApiService>();
      await api.addPatientExt(name: name, userId: widget.userId);
      _nameCtrl.clear();
      await _fetchPatients();
    } catch (_) {}
  }

  Future<void> _showSessions(String patientId) async {
    try {
      final api = context.read<BackendApiService>();
      final sessions = await api.fetchSessionsByPatient(patientId);
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF1A1C1F),
        builder: (_) => ListView.builder(
          itemCount: sessions.length,
          itemBuilder: (_, i) {
            final s = sessions[i];
            final sid =
                s['sessionId']?.toString() ?? s['id']?.toString() ?? 'unknown';
            final ts = s['createdAt']?.toString() ?? '';
            return ListTile(
              title: Text(sid, style: const TextStyle(color: Colors.white)),
              subtitle: Text(ts, style: const TextStyle(color: Colors.white54)),
            );
          },
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF111316),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'Add patient name',
                      hintStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF1A1C1F),
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _addPatient,
                  child: const Text('Add'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemBuilder: (context, i) {
                      final p = _patients[i];
                      return ListTile(
                        leading: const Icon(
                          Icons.person,
                          color: Colors.white70,
                        ),
                        title: Text(
                          p['name']!,
                          style: const TextStyle(color: Colors.white),
                        ),
                        subtitle: Text(
                          p['id']!,
                          style: const TextStyle(color: Colors.white54),
                        ),
                        onTap: () => widget.onSelect(p['id']!, p['name']!),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.history,
                            color: Colors.white70,
                          ),
                          onPressed: () => _showSessions(p['id']!),
                        ),
                      );
                    },
                    separatorBuilder: (context, index) =>
                        const Divider(color: Colors.white12),
                    itemCount: _patients.length,
                  ),
          ),
        ],
      ),
    );
  }
}
