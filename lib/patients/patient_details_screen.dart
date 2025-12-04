import 'package:ai_scribe_copilot/localization/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../services/backend_api_service.dart';
import '../bloc/recording_bloc.dart';
import '../bloc/recording_event.dart';

class PatientDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> patient;
  const PatientDetailsScreen({super.key, required this.patient});

  @override
  State<PatientDetailsScreen> createState() => _PatientDetailsScreenState();
}

class _PatientDetailsScreenState extends State<PatientDetailsScreen> {
  List<dynamic> _sessions = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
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
    context.read<RecordingBloc>().add(
      StartRecording(
        patientId: id,
        patientName: name,
        templateId: 'new_patient_visit',
      ),
    );
    Navigator.of(context).pushNamed(
      '/record',
      arguments: {
        'patientName': name,
        'patientId': id,
        'templateId': 'new_patient_visit',
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    final name = widget.patient['name']?.toString() ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(l.t('patientDetails')), centerTitle: true),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(title: Text(name, style: const TextStyle(fontSize: 20))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _startRecording,
                child: Text(l.t('start Recording')),
              ),
            ),
          ),
          const Padding(padding: EdgeInsets.all(16), child: Text('Sessions')),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.separated(
                    itemBuilder: (_, i) {
                      final s = _sessions[i];
                      final sid =
                          s['sessionId']?.toString() ??
                          s['id']?.toString() ??
                          '';
                      final ts = s['createdAt']?.toString() ?? '';
                      return ListTile(
                        title: Text(sid),
                        subtitle: Text(ts),
                        onTap: () => Navigator.of(
                          context,
                        ).pushNamed('/session-details', arguments: s),
                      );
                    },
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1),
                    itemCount: _sessions.length,
                  ),
          ),
        ],
      ),
    );
  }
}
