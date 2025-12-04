import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

class SessionDetailScreen extends StatelessWidget {
  final Map<String, dynamic> session;
  const SessionDetailScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final id = session['sessionId']?.toString() ?? session['id']?.toString() ?? '';
    final status = session['status']?.toString() ?? 'unknown';
    final created = session['createdAt']?.toString() ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Session details')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ID: $id'),
            const SizedBox(height: 8),
            Text('Status: $status'),
            const SizedBox(height: 8),
            Text('Created: $created'),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Share.share('Session $id\nStatus: $status\nCreated: $created'),
                child: const Text('Share summary'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
