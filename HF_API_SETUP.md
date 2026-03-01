# Hugging Face API Setup Guide

Your app is now configured to work with your Deepfake Audio Detector API on Hugging Face!

## 🔑 API Configuration

### 1. Get Your API Key

Your API requires an API key in the header. To get it:

1. Go to your Hugging Face Space settings
2. Generate an API key or token
3. Copy the key

### 2. Update Config File

Open [`lib/config/app_config.dart`](lib/config/app_config.dart) and update:

```dart
static const String apiKey = 'megaknight';  // Replace with your actual key
```

**The API endpoint is already configured:**
```dart
static const String apiBaseUrl = 'https://nikhilsol9876-deepfake-audio-detector.hf.space';
```

### 3. Build and Run

```bash
flutter pub get
flutter run
```

## 📡 API Details

### Endpoint Being Used
**POST** `/api/voice-detection`

### Request Format
```json
{
  "language": "English",
  "audioFormat": "mp3",
  "audioBase64": "base64_encoded_audio_string",
  "threshold": 0.5
}
```

### Response Format
```json
{
  "status": "success",
  "language": "English",
  "classification": "AI_GENERATED",  // or "HUMAN"
  "confidenceScore": 0.95,
  "explanation": "Detailed explanation..."
}
```

### Headers
- `Content-Type: application/json`
- `x-api-key: YOUR_API_KEY`

## ⚙️ Configuration Options

In [`lib/config/app_config.dart`](lib/config/app_config.dart), you can customize:

### Language Support
```dart
static const String defaultLanguage = 'English';
```

Supported languages:
- English
- Tamil
- Hindi
- Malayalam
- Telugu

### Detection Threshold
```dart
static const double detectionThreshold = 0.5;  // 0.0 to 1.0
```
Lower = more sensitive to AI detection

### Analysis Interval
```dart
static const int analysisIntervalSeconds = 5;
```
How often to analyze during calls (in seconds)

## 🎯 How It Works

1. **Call Detection**: App detects phone call starting
2. **Audio Recording**: Records call audio in M4A format
3. **Base64 Encoding**: Converts audio to base64 string
4. **API Request**: Sends to your Hugging Face API with:
   - Base64 encoded audio
   - Language (English by default)
   - Format (mp3)
   - Detection threshold
5. **Response Parsing**: 
   - `AI_GENERATED` → Shows "AI" in red
   - `HUMAN` → Shows "Human" in green
   - Displays confidence percentage

## 🧪 Testing

### Test Without API Key (Will Fail)
If you don't have an API key yet, the app will show error messages. This is expected.

### Test With Manual Recording
1. Open app
2. Tap "Start Recording"
3. Speak for a few seconds
4. Tap "Stop Recording"
5. Wait for API response

### Test With Real Call
1. Open app
2. Make or receive a phone call
3. App automatically analyzes every 5 seconds
4. View real-time results

## ⚠️ Important Notes

### Audio Format
- **App records in**: M4A/AAC format
- **API expects**: MP3 (specified in request)
- The API should handle the conversion, but if you get errors, you may need to add audio conversion

### File Size Limits
- Recording every 5 seconds keeps files manageable
- Base64 encoding increases size by ~33%
- Hugging Face might have size limits

### Rate Limiting
- Your Hugging Face Space may have rate limits
- Consider increasing `analysisIntervalSeconds` if hitting limits

## 🐛 Troubleshooting

### "Unauthorized" or 401 Error
- ❌ API key is missing or incorrect
- ✅ Update `apiKey` in `app_config.dart`

### "Validation Error" or 422 Error
- ❌ Audio format or request body incorrect
- ✅ Check the audio file is valid
- ✅ Ensure proper base64 encoding

### Connection Timeout
- ❌ Hugging Face Space might be sleeping (cold start)
- ✅ First request may take 30-60 seconds
- ✅ Subsequent requests will be faster

### "Audio format not supported"
- ❌ M4A might not be supported directly
- ✅ You may need to convert M4A to MP3
- ✅ Consider using `record_mp3` plugin instead

## 🔄 Audio Format Conversion (Optional)

If the API doesn't accept M4A, you can:

### Option 1: Record in MP3 format
Change the recorder settings (requires different plugin):
```dart
// In call_detection_service.dart
// Use a different recording plugin that supports MP3
```

### Option 2: Convert M4A to MP3
Add `ffmpeg_kit_flutter` package and convert before sending:
```dart
// Add to pubspec.yaml:
// ffmpeg_kit_flutter: ^6.0.3

// Convert before API call
await FFmpegKit.execute('-i input.m4a output.mp3');
```

### Option 3: Update API to Accept M4A
If you control the API, update it to accept M4A format.

## 📊 Expected Performance

- **Cold Start**: 30-60 seconds (first request)
- **Warm Requests**: 2-5 seconds
- **Analysis Interval**: Every 5 seconds during calls
- **Accuracy**: Depends on your ML model (check your training metrics)

## 🎓 Demo Tips

1. **Pre-warm the API**: Make a test request before demo to wake up the Space
2. **Show Confidence Score**: The percentage bar is impressive
3. **Explain the Tech**: Mention base64 encoding, real-time analysis
4. **Have Backup**: Record a video of it working in case API is slow

## 🚀 Going to Production

Before deploying:

1. ✅ Keep API key secure (don't commit to git)
2. ✅ Add proper error handling
3. ✅ Implement retry logic for failed requests
4. ✅ Add logging for debugging
5. ✅ Test with various audio qualities
6. ✅ Consider caching results
7. ✅ Add user feedback for long waits
8. ✅ Test all supported languages

## 📝 Testing Checklist

- [ ] API key is configured
- [ ] App builds successfully
- [ ] Manual recording works
- [ ] API responds (even if slow)
- [ ] Results display correctly
- [ ] Confidence score shows
- [ ] Error messages are clear
- [ ] Works during actual phone calls

## 🎉 You're All Set!

Your app is now connected to your Hugging Face Deepfake Audio Detector API!

Just add your API key and you're ready to detect AI voices in real-time during phone calls.

**Good luck with your hackathon!** 🚀

---

**Questions?** Check the API documentation at:
https://nikhilsol9876-deepfake-audio-detector.hf.space/docs
