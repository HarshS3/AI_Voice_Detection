# AI Voice Detector - Android App

An Android application that detects AI-generated voices in real-time during phone calls using machine learning.

## Features

- 🎯 **Real-time Call Detection**: Automatically detects when a phone call starts
- 🎤 **Live Audio Recording**: Records call audio during active calls
- 🤖 **AI Voice Analysis**: Analyzes voice in real-time using your ML model API
- 📊 **Confidence Scoring**: Shows confidence percentage for detection results
- 🔄 **Periodic Analysis**: Analyzes voice every 5 seconds during calls
- 🧪 **Manual Testing**: Test recording and analysis without making actual calls

## Prerequisites

- Flutter SDK (3.10.8 or higher)
- Android Studio or VS Code
- Android device or emulator (API level 23+)
- Your ML model API endpoint

## Setup Instructions

### 1. Clone and Install Dependencies

```bash
cd ai_voice_detector
flutter pub get
```

### 2. Configure Your API Endpoint

Open `lib/config/app_config.dart` and update the API endpoint:

```dart
static const String apiBaseUrl = 'https://your-api-domain.com/api';
// or for local testing:
// static const String apiBaseUrl = 'http://192.168.1.100:5000';
```

### 3. Update Application ID (Optional)

In `android/app/build.gradle.kts`, change the application ID:

```kotlin
applicationId = "com.yourcompany.ai_voice_detector"
```

### 4. API Requirements

Your ML model API should support the following endpoints:

#### POST `/analyze`
- **Content-Type**: `multipart/form-data`
- **Body**: Audio file (field name: `audio`)
- **Response**:
```json
{
  "result": "AI" | "Human",
  "confidence": 0.95
}
```

#### POST `/analyze-realtime` (Optional)
- **Content-Type**: `application/octet-stream`
- **Body**: Raw audio data bytes
- **Response**: Same as above

### 5. Build and Run

```bash
# For debug build
flutter run

# For release build
flutter build apk --release
```

## Permissions Required

The app requires the following Android permissions:

- `READ_PHONE_STATE` - Detect incoming/outgoing calls
- `READ_CALL_LOG` - Access call information
- `RECORD_AUDIO` - Record call audio
- `INTERNET` - Send data to ML API
- `WRITE_EXTERNAL_STORAGE` - Save recorded audio temporarily
- `READ_EXTERNAL_STORAGE` - Access saved recordings

All permissions are requested at runtime on first launch.

## Usage

### Automatic Detection
1. Launch the app
2. Grant all required permissions
3. Make or receive a phone call
4. The app will automatically start recording and analyzing
5. View real-time results on the screen

### Manual Testing
1. Tap "Start Recording" button
2. Speak or play audio
3. Tap "Stop Recording"
4. View analysis results

## Project Structure

```
lib/
├── config/
│   └── app_config.dart          # Configuration settings
├── services/
│   ├── api_service.dart         # API communication
│   └── call_detection_service.dart  # Call handling & recording
└── main.dart                     # Main UI and app entry

android/
└── app/
    └── src/
        └── main/
            └── AndroidManifest.xml  # Android permissions
```

## Troubleshooting

### App doesn't detect calls
- Ensure all permissions are granted
- Check if phone_state plugin is compatible with your device
- Some devices require special battery optimization settings

### API not responding
- Verify your API endpoint is correct and accessible
- Check network connectivity
- For local testing, ensure your device and server are on the same network
- Use `adb reverse tcp:5000 tcp:5000` for emulator local testing

### Recording fails
- Grant microphone permission
- Check available storage space
- Some Android versions have restrictions on call recording

### Build errors
```bash
# Clean build
flutter clean
flutter pub get
flutter build apk
```

## Testing with Local API

If testing with a local server:

1. Find your computer's IP address:
   ```bash
   # Windows
   ipconfig
   
   # Mac/Linux
   ifconfig
   ```

2. Update `app_config.dart`:
   ```dart
   static const String apiBaseUrl = 'http://YOUR_IP:PORT';
   ```

3. For Android emulator:
   ```bash
   adb reverse tcp:5000 tcp:5000
   # Then use: http://localhost:5000
   ```

## Deployment

### Generate Release APK
```bash
flutter build apk --release
```
APK location: `build/app/outputs/flutter-apk/app-release.apk`

### Generate App Bundle (for Play Store)
```bash
flutter build appbundle --release
```
Bundle location: `build/app/outputs/bundle/release/app-release.aab`

## Performance Tips

- Adjust `analysisIntervalSeconds` in `app_config.dart` to reduce API calls
- Consider implementing local caching of results
- Optimize audio quality vs file size in recording settings

## Legal Considerations

⚠️ **Important**: Call recording laws vary by jurisdiction:
- Inform users about call recording
- Get consent from all parties if required
- Display recording indicator during calls
- Check local laws before deployment

## License

MIT License - see LICENSE file for details

## Support

For issues and questions:
- Create an issue on GitHub
- Check existing issues for solutions

## Hackathon Notes

Key features for demo:
- Live detection during actual calls
- Visual confidence indicator
- Manual testing mode for quick demos
- Clear UI showing AI vs Human detection

Good luck with your hackathon! 🚀
