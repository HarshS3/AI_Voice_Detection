# Quick Reference Guide

## 🚀 3-Step Setup

### 1. Configure API (< 2 minutes)
```dart
// File: lib/config/app_config.dart
static const String apiBaseUrl = 'http://YOUR_IP:5000';
```

### 2. Install & Build (< 5 minutes)
```bash
flutter pub get
flutter build apk --release
```

### 3. Test (< 3 minutes)
- Install APK on device
- Grant permissions
- Use manual recording to test

---

## 📡 API Requirements

Your API must respond to `POST /analyze`:

**Input:** Audio file (M4A, 44.1kHz)  
**Output:**
```json
{
  "result": "AI" | "Human",
  "confidence": 0.95
}
```

---

## 🔧 Common Commands

```bash
# Install dependencies
flutter pub get

# Run on connected device
flutter run

# Build release APK
flutter build apk --release

# Clean build
flutter clean && flutter pub get

# Check connected devices
flutter devices

# View logs
flutter logs
```

---

## 📱 Finding Your IP Address

**Windows:**
```bash
ipconfig
# Look for IPv4 Address
```

**Mac/Linux:**
```bash
ifconfig
# or
ip addr show
```

**Android Emulator:**
```bash
# Use this in app_config:
http://10.0.2.2:5000
```

---

## 🧪 Testing Workflow

### Without Phone Call (Manual Mode)
1. Open app
2. Tap "Start Recording"
3. Speak or play audio
4. Tap "Stop Recording"
5. View results

### With Phone Call (Auto Mode)
1. Open app
2. Make or receive call
3. App auto-starts recording
4. View real-time results
5. Ends when call ends

---

## 🔥 Quick Fixes

### "Permission denied"
```bash
# Go to: Settings > Apps > AI Voice Detector > Permissions
# Enable: Phone, Microphone, Storage
```

### "Unable to connect to API"
```bash
# Check:
1. Server is running
2. IP address is correct
3. Same WiFi network
4. Firewall allows port 5000
```

### "Build failed"
```bash
flutter clean
flutter pub get
flutter build apk
```

### APK won't install
```bash
# Enable: Settings > Security > Install from Unknown Sources
```

---

## 📊 App Behavior

| Event | Action |
|-------|--------|
| App Launch | Request permissions |
| Call Starts | Auto-start recording |
| Every 5s | Send audio to API |
| API Response | Update UI with result |
| Call Ends | Stop recording |
| Manual Start | Test without call |

---

## 🎤 Audio Specs

- **Format:** M4A (AAC-LC)
- **Sample Rate:** 44100 Hz
- **Bit Rate:** 128 kbps
- **Channels:** Mono
- **Max Duration:** Unlimited (sent every 5s)

---

## 🌐 Deployment Checklist

- [ ] API server is publicly accessible
- [ ] HTTPS enabled (for production)
- [ ] API key authentication (optional)
- [ ] Error handling tested
- [ ] Load testing done
- [ ] Logging enabled

---

## 📝 File Locations

| File | Purpose |
|------|---------|
| `lib/config/app_config.dart` | API endpoint & settings |
| `lib/services/api_service.dart` | API calls |
| `lib/services/call_detection_service.dart` | Call & recording logic |
| `lib/main.dart` | UI |
| `android/app/src/main/AndroidManifest.xml` | Permissions |

---

## 🐛 Debug Mode

Run with logs:
```bash
flutter run --verbose
```

View system logs:
```bash
adb logcat | grep flutter
```

---

## 💡 Performance Tips

1. **Reduce API calls:** Increase interval in config
2. **Smaller files:** Reduce bit rate
3. **Faster response:** Deploy API nearby
4. **Cache results:** Add local caching
5. **Background mode:** Implement foreground service

---

## 📞 Support Scenarios

| Issue | Solution |
|-------|----------|
| No call detection | Grant phone permission |
| No recording | Grant microphone permission |
| No results | Check API endpoint |
| Slow analysis | Optimize ML model |
| Crashes | Check logs, update dependencies |

---

## 🎯 Demo Script (2 minutes)

**[30s] Introduction**
"We built an app that detects AI voices in real-time during phone calls."

**[60s] Demo**
1. Show app interface
2. Start manual recording
3. Play AI voice sample
4. Show "AI detected" result with confidence
5. Play human voice
6. Show "Human detected" result

**[30s] Impact**
"This can prevent deepfake scams, protect customer service, and enhance security."

---

## 🔗 Important Links

- Flutter Docs: https://docs.flutter.dev
- Provider: https://pub.dev/packages/provider
- Permission Handler: https://pub.dev/packages/permission_handler
- Phone State: https://pub.dev/packages/phone_state
- Record: https://pub.dev/packages/record

---

## ⚡ One-Line Commands

```bash
# Complete setup
flutter pub get && flutter build apk --release

# Install on device
flutter install

# Run and see logs
flutter run --verbose

# Package info
flutter doctor -v
```

---

**Need more help?** Check:
- [SETUP_GUIDE.md](SETUP_GUIDE.md) - Detailed setup
- [API_INTEGRATION.md](API_INTEGRATION.md) - API details  
- [HACKATHON_CHECKLIST.md](HACKATHON_CHECKLIST.md) - Pre-demo checklist

**Ready to go? Just update the API endpoint and run!** 🚀
