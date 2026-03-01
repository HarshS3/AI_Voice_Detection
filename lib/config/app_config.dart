/// Application configuration file
/// Update these values with your actual API details
class AppConfig {
  // Hugging Face API endpoint
  static const String apiBaseUrl = 'https://nikhilsol9876-deepfake-audio-detector.hf.space';
  
  // TODO: Add your API key here (get it from your Hugging Face space)
  static const String apiKey = 'megaknight';
  
  // API endpoints
  static const String analyzeVoiceEndpoint = '/api/voice-detection';
  static const String analyzeRealtimeEndpoint = '/detect/base64';
  
  // Recording settings
  static const int recordingSampleRate = 44100;
  static const int recordingBitRate = 128000;
  static const int analysisIntervalSeconds = 5;
  
  // API settings
  static const String defaultLanguage = 'English'; // Tamil, English, Hindi, Malayalam, Telugu
  static const String audioFormat = 'mp3';
  static const double detectionThreshold = 0.5; // 0.0-1.0
  
  // Thresholds
  static const double aiConfidenceThreshold = 0.7; // 70% confidence
  
  // App info
  static const String appName = 'VoiceGuard AI';
  static const String appVersion = '1.0.0';
}
