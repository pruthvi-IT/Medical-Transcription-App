// lib/main.dart (Updated)

import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:hive/hive.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'controllers/settings_controller.dart';
import 'settings/settings_page.dart';
import 'localization/app_localizations.dart';
import 'package:flutter/services.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'dart:io' show Directory;
import 'data/model/audio_chunk.dart';
import 'services/backend_api_service.dart';
import 'services/uploader_service.dart';
import 'bloc/recording_bloc.dart';
import 'recording/recording_screen.dart';
import 'patients/patients_screen.dart';
import 'patients/new_patient_screen.dart';
import 'patients/patient_details_screen.dart';
import 'patients/session_detail_screen.dart';
import 'package:record/record.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize Hive on the main thread
  if (!kIsWeb) {
    final appDir = await getApplicationDocumentsDirectory();
    final hivePath = '${appDir.path}/medinote_hive';
    await Directory(hivePath).create(recursive: true);
    Hive.init(hivePath);
    Hive.registerAdapter(AudioChunkAdapter());
    await Hive.openBox<AudioChunk>('chunkQueue');
  }

  // 2. Initialize the foreground task settings (CRITICAL for permissions/notifications)
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'medinote_foreground_v2',
        channelName: 'MediNote Recording Service',
        channelDescription: 'Shows when recording is in progress.',
        channelImportance: NotificationChannelImportance.MAX,
        priority: NotificationPriority.MAX,
        visibility: NotificationVisibility.VISIBILITY_PUBLIC,
        onlyAlertOnce: true,
        enableVibration: true,
        playSound: true,
        showWhen: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          5000,
        ), // Update every 5 seconds
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  final settings = SettingsController();
  await settings.init();
  if (!kIsWeb && Platform.isAndroid) {
    try {
      final rec = AudioRecorder();
      await rec.hasPermission();
      final noti = await FlutterForegroundTask.checkNotificationPermission();
      if (noti != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
    } catch (_) {}
  }
  if (!kIsWeb && Platform.isIOS) {
    try {
      final MethodChannel ch = const MethodChannel('audio_gain');
      await ch.invokeMethod('setInputGain', {'gain': settings.micGain});
    } catch (_) {}
  }
  final api = BackendApiService();
  final chunkBox = Hive.box<AudioChunk>('chunkQueue');
  final uploader = UploaderService(api: api, chunkBox: chunkBox);
  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<BackendApiService>.value(value: api),
        RepositoryProvider<UploaderService>.value(value: uploader),
      ],
      child: BlocProvider(
        create: (_) =>
            RecordingBloc(uploaderService: uploader, apiService: api),
        child: MyApp(settings: settings),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  final SettingsController settings;
  const MyApp({super.key, required this.settings});
  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) {
          return MaterialApp(
            themeMode: settings.themeMode,
            theme: ThemeData(
              colorSchemeSeed: Colors.blue,
              brightness: Brightness.light,
              useMaterial3: true,
            ),
            darkTheme: ThemeData(
              colorSchemeSeed: Colors.blue,
              brightness: Brightness.dark,
              useMaterial3: true,
            ),
            locale: settings.locale,
            supportedLocales: const [Locale('en'), Locale('hi')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              AppLocalizationsDelegate(),
            ],
            routes: {
              '/settings': (_) => SettingsPage(controller: settings),
              '/patients': (_) =>
                  const PatientsScreen(userId: 'android_user_123'),
              '/new-patient': (_) =>
                  const NewPatientScreen(userId: 'android_user_123'),
              '/patient-details': (context) {
                final args = ModalRoute.of(context)?.settings.arguments;
                if (args is Map<String, dynamic>) {
                  return PatientDetailsScreen(patient: args);
                }
                return const PatientsScreen(userId: 'user_123');
              },
              '/record': (context) {
                final args = ModalRoute.of(context)?.settings.arguments;
                final patientName =
                    (args is Map && args['patientName'] is String)
                    ? args['patientName'] as String
                    : 'Patient';
                final patientId = (args is Map && args['patientId'] is String)
                    ? args['patientId'] as String
                    : '';
                final templateId = (args is Map && args['templateId'] is String)
                    ? args['templateId'] as String
                    : 'new_patient_visit';
                return RecordingScreen(
                  patientName: patientName,
                  patientId: patientId,
                  templateId: templateId,
                );
              },
              '/session-details': (context) {
                final args = ModalRoute.of(context)?.settings.arguments;
                return SessionDetailScreen(
                  session: args is Map<String, dynamic> ? args : const {},
                );
              },
            },
            home: const PatientsScreen(userId: 'android_user_123'),
          );
        },
      ),
    );
  }
}
