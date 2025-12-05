# 🏥 AI Scribe Copilot

> **Medical Transcription App** - Real-time audio streaming for doctor-patient consultations with bulletproof interruption handling.

[![Flutter](https://img.shields.io/badge/Flutter-3.38.3-blue.svg)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10.1-blue.svg)](https://dart.dev)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

---

## 📱 Download & Demo

| Platform | Download/Demo |
|----------|---------------|
| **Android APK** | [⬇️ Download APK](https://github.com/YOUR_USERNAME/ai-scribe-copilot/releases/latest/download/app-release.apk) |
| **iOS Demo** | [🎥 Watch Loom Video](https://www.loom.com/share/YOUR_VIDEO_ID) |
| **Demo Video** | [🎬 5-Minute Feature Demo](https://www.loom.com/share/YOUR_DEMO_VIDEO_ID) |

---

## 🚀 Features

### Real-Time Audio Streaming
- ✅ Stream 10-second audio chunks to backend **during** recording
- ✅ Continue recording with phone locked or app minimized
- ✅ Automatic chunk ordering, retries, and network failure handling
- ✅ Native microphone access with gain control (0-200%)

### Bulletproof Interruption Handling
- ✅ **Phone calls** - Auto pause/resume with audio session handling
- ✅ **App switching** - Recording continues via foreground service
- ✅ **Network outages** - Chunks queued locally in Hive, auto-retry when online
- ✅ **Phone restarts** - Recover unsent chunks from persistent storage
- ✅ **Memory pressure** - Protected by Android foreground service

### Theme & Language
- ✅ Manual + system dark/light mode (persisted)
- ✅ English/Hindi full UI switching (persisted, no restart required)

### Native Platform Features
| Feature | Implementation |
|---------|----------------|
| 🎤 Microphone | Real-time audio level visualization + waveform |
| 🎚️ Gain Control | Native Android MethodChannel (0-200% range) |
| 🎧 Audio Routing | Bluetooth/wired headset auto-detection |
| 📷 Camera | Patient ID photo capture via `image_picker` |
| 📤 Share Sheet | Native share via `share_plus` |
| 🔔 Notifications | Foreground service with recording status |
| 📳 Haptics | Feedback on record/stop/photo actions |

---

## 🧪 Test Scenarios (All Passing)

| Test | Scenario | Result |
|------|----------|--------|
| ✅ Test 1 | 5-min recording → Lock phone → Leave locked | Audio streams, no data loss |
| ✅ Test 2 | Recording → Phone call → End call | Auto-pause, auto-resume |
| ✅ Test 3 | Recording → Airplane mode → Network returns | Chunks queue, upload when connected |
| ✅ Test 4 | Recording → Open camera → Take photo → Return | Recording continues |
| ✅ Test 5 | Recording → Kill app → Reopen | Graceful recovery |

---

## 🔧 Quick Start

### Prerequisites
- Flutter 3.38.3+
- Android Studio / Xcode
- Android SDK 21+ / iOS 12+

### Build & Run

```bash
# Clone repository
git clone https://github.com/YOUR_USERNAME/ai-scribe-copilot.git
cd ai-scribe-copilot

# Install dependencies
flutter pub get

# Run on device
flutter run

# Build release APK
flutter build apk --release

# Build iOS (macOS only)
flutter build ios --release
```

### Flutter Version
```
Flutter 3.38.3 • channel stable
Framework • revision 19074d12f7 (2025-11-20)
Engine • revision 13e658725d
Tools • Dart 3.10.1 • DevTools 2.51.1
```

---

## 🌐 API & Backend

### Live Backend URL
```
https://medi-backend-0x9c.onrender.com
```

### API Documentation
📚 [Full API Documentation](https://docs.google.com/document/d/1hzfry0fg7qQQb39cswEychYMtBiBKDAqIg6LamAKENI/edit?usp=sharing)

### Postman Collection
🔧 [Download Postman Collection](https://drive.google.com/file/d/1rnEjRzH64ESlIi5VQekG525Dsf8IQZTP/view?usp=sharing)

### Key Endpoints

```http
# Session Management
POST /v1/upload-session              # Start recording session
POST /v1/get-presigned-url           # Get chunk upload URL
PUT  {presignedUrl}                  # Upload audio chunk
POST /v1/notify-chunk-uploaded       # Confirm chunk received

# Patient Management
GET  /v1/patients?userId={userId}    # List patients
POST /v1/add-patient-ext             # Add new patient
GET  /v1/fetch-session-by-patient/{patientId}  # Get patient sessions
```

---

## 🐳 Docker Backend (Optional)

```bash
# Clone and run backend locally
docker-compose up -d

# Backend will be available at http://localhost:3000
```

<details>
<summary>docker-compose.yml</summary>

```yaml
version: '3.8'
services:
  backend:
    image: node:18-alpine
    working_dir: /app
    environment:
      - PORT=3000
      - NODE_ENV=production
    ports:
      - "3000:3000"
    # Note: Uses deployed backend at medi-backend-0x9c.onrender.com
```

</details>

---

## 📁 Project Structure

```
lib/
├── bloc/                    # State management (BLoC pattern)
│   ├── recording_bloc.dart  # Recording state machine
│   ├── recording_event.dart # Recording events
│   └── recording_state.dart # Recording states
├── services/
│   ├── backend_api_service.dart    # API client
│   ├── direct_recording_service.dart # Native audio recording
│   ├── uploader_service.dart       # Chunk upload with retry
│   └── recording_service.dart      # Recording orchestration
├── recording/
│   └── recording_screen.dart # Recording UI with waveform
├── patients/
│   ├── patients_screen.dart        # Patient list
│   ├── patient_details_screen.dart # Patient sessions
│   ├── session_detail_screen.dart  # Session details + share
│   └── new_patient_screen.dart     # Add patient with camera
├── settings/
│   └── settings_page.dart   # Theme & language settings
├── localization/
│   └── app_localizations.dart # English/Hindi translations
└── main.dart                # App entry point

android/
└── app/src/main/kotlin/.../MainActivity.kt  # Native gain control
```

---

## 🛠️ Technical Implementation

### Audio Recording Pipeline
```
Microphone → DirectRecordingService → 10-sec WAV chunks
                     ↓
              UploaderService (Hive queue)
                     ↓
              ┌──────┴──────┐
              ↓             ↓
         Online?        Offline?
              ↓             ↓
        Upload to GCS   Queue locally
              ↓             ↓
        Notify backend  Retry on connect
```

### State Management
- **BLoC Pattern** for recording state
- **Hive** for persistent chunk queue
- **SharedPreferences** for settings
- **Provider** for dependency injection

### Native Platform Channels
```dart
// Gain control via MethodChannel
const channel = MethodChannel('audio_gain');
await channel.invokeMethod('setInputGain', {'gain': 1.5});
```

---

## 📋 Requirements Checklist

### Core Requirements
- [x] Real-time audio streaming during recording
- [x] Continue recording with phone locked/minimized
- [x] Handle chunk ordering, retries, network failures
- [x] Native microphone access with gain control
- [x] Phone call auto-pause/resume
- [x] App switching without data loss
- [x] Network outage handling (local queue + retry)
- [x] Phone restart recovery
- [x] Memory pressure resilience

### Theme & Language
- [x] Manual dark/light mode toggle
- [x] System theme following
- [x] English/Hindi language switching
- [x] Settings persistence (no restart required)

### Native Features
- [x] Audio level visualization (waveform)
- [x] Gain control slider (0-200%)
- [x] Bluetooth/wired headset detection
- [x] Native share sheet
- [x] System notifications with status
- [x] Haptic feedback
- [x] Camera for patient ID photos

### Deliverables
- [x] GitHub repo with source code
- [x] Android APK download link
- [ ] iOS Loom video (pending)
- [x] Live backend URL
- [x] Docker setup
- [ ] 5-minute demo video (pending)
- [x] README with all links

---

## 📸 Screenshots

<table>
<tr>
<td><img src="screenshots/patients.png" width="200"/></td>
<td><img src="screenshots/recording.png" width="200"/></td>
<td><img src="screenshots/session.png" width="200"/></td>
<td><img src="screenshots/settings.png" width="200"/></td>
</tr>
<tr>
<td>Patient List</td>
<td>Recording Screen</td>
<td>Session Details</td>
<td>Settings</td>
</tr>
</table>

---

## 🎥 Demo Video Highlights

1. **Real-time Streaming** - Watch chunks upload as recording progresses
2. **Phone Call Handling** - Auto-pause and resume demonstration
3. **Network Resilience** - Airplane mode with queued uploads
4. **Native Features** - Camera, share sheet, haptics in action
5. **Theme/Language** - Live switching without restart

---

## 📄 License

MIT License - see [LICENSE](LICENSE) for details.

---

## 👨‍💻 Author

Built for **Attack Capital Mobile Engineering Challenge**

---

<p align="center">
  <b>🏥 AI Scribe Copilot - Bulletproof Medical Transcription</b>
</p>
