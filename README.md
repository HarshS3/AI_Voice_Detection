# AI Voice Detector - Real-time Call Analysis App

An Android Flutter app built for detecting AI-generated voices during phone calls in real-time. Perfect for hackathons and showcasing ML integration in mobile apps!

## 🎯 What It Does

- **Automatic Call Detection**: Detects when a phone call starts automatically
- **Real-time Voice Analysis**: Records and analyzes voice every 5 seconds during calls
- **AI Detection**: Uses your ML model API to classify voices as AI or Human
- **Visual Feedback**: Clean UI showing detection results with confidence scores
- **Manual Testing Mode**: Test the app without making actual calls

## 🚀 Quick Start

### 1. Setup API Endpoint

Edit [`lib/config/app_config.dart`](lib/config/app_config.dart):
```dart
static const String apiBaseUrl = 'YOUR_API_ENDPOINT';
```

### 2. Install Dependencies
```bash
flutter pub get
```

### 3. Run the App
```bash
flutter run
```

## 📱 How It Works

1. **Call Detection**: When a call starts, the app automatically begins recording
2. **Audio Recording**: Captures call audio in M4A format (44.1kHz, 128kbps)
3. **Periodic Analysis**: Sends audio to your API every 5 seconds
4. **Result Display**: Shows "AI" or "Human" with confidence percentage
5. **Continuous Monitoring**: Keeps analyzing until the call ends

## 📚 Documentation

- **[SETUP_GUIDE.md](SETUP_GUIDE.md)** - Complete setup and installation instructions
- **[API_INTEGRATION.md](API_INTEGRATION.md)** - How to integrate your ML model API
- **[api_examples/example_api_server.py](api_examples/example_api_server.py)** - Sample Flask API server

## 🔧 Key Features

- ✅ Provider state management for reactive UI
- ✅ Permission handling (phone, microphone, storage)
- ✅ Error handling and user feedback
- ✅ Manual recording mode for demos
- ✅ Confidence score visualization
- ✅ Clean Material Design UI

## 📦 Tech Stack

- **Flutter** - Cross-platform mobile framework
- **phone_state** - Call detection
- **record** - Audio recording
- **http** - API communication
- **provider** - State management

## ⚠️ Important Notes

1. **Permissions**: The app requires phone, microphone, and storage permissions
2. **API Endpoint**: Must be configured before running
3. **Call Recording**: Check local laws about call recording
4. **Android 6+**: Requires API level 23 or higher

## 🧪 Testing

### Test Without Calls
Use the manual recording buttons in the app to test without making actual calls.

### Test API Locally
```bash
# Run example server
python api_examples/example_api_server.py

# Update config to use local IP
# lib/config/app_config.dart: 'http://192.168.1.XXX:5000'
```

## 📱 Building for Release

```bash
# Generate release APK
flutter build apk --release

# APK location
build/app/outputs/flutter-apk/app-release.apk
```

## 🎓 Hackathon Tips

- Use manual recording mode for quick demos
- Show the confidence percentage animation
- Demonstrate both AI and Human voice detection
- Have backup recorded results if API fails
- Test on a real device for best results

## 🤝 Project Structure

```
lib/
├── config/
│   └── app_config.dart          # App configuration
├── services/
│   ├── api_service.dart         # ML API integration
│   └── call_detection_service.dart  # Call & recording logic
└── main.dart                     # UI and main app

android/
└── app/
    └── src/main/AndroidManifest.xml  # Permissions
```

## 🐛 Troubleshooting

**App doesn't detect calls?**
- Grant all permissions in Android settings
- Check phone state permission specifically

**API errors?**
- Verify endpoint is accessible
- Check network connectivity
- Review API response format

**Recording fails?**
- Grant microphone permission
- Check device storage space

See [SETUP_GUIDE.md](SETUP_GUIDE.md#troubleshooting) for more details.

## 📄 License

This project is provided as-is for educational and hackathon purposes.

## 🙏 Acknowledgments

Built with Flutter and powered by your ML model!

---

**Need help?** Check the documentation files or create an issue.

**Good luck with your hackathon!** 🎉 🚀

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
