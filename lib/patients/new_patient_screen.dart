import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';
import '../services/backend_api_service.dart';

class NewPatientScreen extends StatefulWidget {
  final String userId;
  const NewPatientScreen({super.key, required this.userId});

  @override
  State<NewPatientScreen> createState() => _NewPatientScreenState();
}

class _NewPatientScreenState extends State<NewPatientScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _userIdCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _userIdCtrl.text = widget.userId;
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final userId = widget.userId;
    if (name.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = context.read<BackendApiService>();
      final effectiveUserId = userId.isNotEmpty ? userId : widget.userId;
      final created = await api.addPatientExt(
        name: name,
        userId: effectiveUserId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final msg = e.response?.data?.toString() ?? e.message ?? 'Network error';
      setState(() => _error = 'Failed to save patient (${status ?? ''})\n$msg');
    } catch (e) {
      setState(() => _error = 'Failed to save patient');
    } finally {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New patient')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            // TextField(
            //   controller: _userIdCtrl,
            //   readOnly: true,
            //   decoration: const InputDecoration(labelText: 'User ID'),
            // ),
            const SizedBox(height: 12),
            const Spacer(),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const CircularProgressIndicator()
                    : const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
