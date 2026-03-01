# API Integration Guide

This guide explains how to integrate your ML model API with the AI Voice Detector app.

## API Endpoint Structure

Your ML model API needs to expose endpoints that the mobile app can call to analyze voice recordings.

## Required Endpoint: `/analyze`

### Request Format

**Method**: `POST`  
**Content-Type**: `multipart/form-data`

**Form Data**:
- `audio`: Audio file (M4A, WAV, or MP3 format)

### Example Request (Python Flask)

```python
from flask import Flask, request, jsonify
import numpy as np
from your_model import load_model, predict

app = Flask(__name__)
model = load_model('path/to/your/model.h5')

@app.route('/analyze', methods=['POST'])
def analyze_voice():
    try:
        # Get the audio file from request
        if 'audio' not in request.files:
            return jsonify({'error': 'No audio file'}), 400
        
        audio_file = request.files['audio']
        
        # Save temporarily
        temp_path = f'/tmp/{audio_file.filename}'
        audio_file.save(temp_path)
        
        # Process audio and predict
        features = extract_features(temp_path)
        prediction = model.predict(features)
        
        # Determine result
        is_ai = prediction[0] > 0.5
        confidence = float(prediction[0] if is_ai else 1 - prediction[0])
        result = 'AI' if is_ai else 'Human'
        
        return jsonify({
            'result': result,
            'confidence': confidence
        }), 200
        
    except Exception as e:
        return jsonify({
            'error': str(e),
            'result': 'Error',
            'confidence': 0.0
        }), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
```

### Response Format

**Success Response** (200 OK):
```json
{
  "result": "AI",
  "confidence": 0.95
}
```

Or:
```json
{
  "result": "Human",
  "confidence": 0.87
}
```

**Error Response** (400/500):
```json
{
  "error": "Error message",
  "result": "Error",
  "confidence": 0.0
}
```

## Optional Endpoint: `/analyze-realtime`

For real-time streaming analysis (advanced feature).

### Request Format

**Method**: `POST`  
**Content-Type**: `application/octet-stream`

**Body**: Raw audio bytes

### Example Implementation

```python
@app.route('/analyze-realtime', methods=['POST'])
def analyze_realtime():
    try:
        # Get raw audio data
        audio_data = request.get_data()
        
        # Convert bytes to audio format
        audio_array = np.frombuffer(audio_data, dtype=np.int16)
        
        # Process and predict
        features = extract_features_from_array(audio_array)
        prediction = model.predict(features)
        
        is_ai = prediction[0] > 0.5
        confidence = float(prediction[0] if is_ai else 1 - prediction[0])
        result = 'AI' if is_ai else 'Human'
        
        return jsonify({
            'result': result,
            'confidence': confidence
        }), 200
        
    except Exception as e:
        return jsonify({
            'error': str(e),
            'result': 'Error',
            'confidence': 0.0
        }), 500
```

## Audio Format Details

The app sends audio in **M4A (AAC)** format with:
- **Sample Rate**: 44100 Hz
- **Bit Rate**: 128 kbps
- **Channels**: Mono (typically from phone calls)
- **Codec**: AAC-LC

### Processing Audio in Python

```python
import librosa
import soundfile as sf

def extract_features(audio_path):
    """Extract features from audio file"""
    # Load audio file
    audio, sr = librosa.load(audio_path, sr=44100, mono=True)
    
    # Extract MFCC features
    mfccs = librosa.feature.mfcc(y=audio, sr=sr, n_mfcc=40)
    
    # Calculate other features
    spectral_centroid = librosa.feature.spectral_centroid(y=audio, sr=sr)
    zero_crossing_rate = librosa.feature.zero_crossing_rate(audio)
    
    # Combine features
    features = np.concatenate([
        np.mean(mfccs, axis=1),
        np.mean(spectral_centroid),
        np.mean(zero_crossing_rate)
    ])
    
    return features.reshape(1, -1)
```

## Testing Your API

### Using cURL

```bash
# Test with an audio file
curl -X POST \
  -F "audio=@test_audio.m4a" \
  http://localhost:5000/analyze
```

### Using Python requests

```python
import requests

url = 'http://localhost:5000/analyze'
files = {'audio': open('test_audio.m4a', 'rb')}
response = requests.post(url, files=files)
print(response.json())
```

### Using Postman

1. Open Postman
2. Create POST request to `http://your-ip:5000/analyze`
3. Go to Body → form-data
4. Add key: `audio`, type: File
5. Select an audio file
6. Send request

## Deployment Options

### Option 1: Local Testing
```bash
# Run Flask server
python app.py

# Update app_config.dart
static const String apiBaseUrl = 'http://YOUR_LOCAL_IP:5000';
```

### Option 2: Heroku
```bash
# Deploy to Heroku
heroku create your-app-name
git push heroku main

# Update app_config.dart
static const String apiBaseUrl = 'https://your-app-name.herokuapp.com';
```

### Option 3: AWS Lambda + API Gateway
- Package your model
- Create Lambda function
- Set up API Gateway
- Update endpoint in app

### Option 4: Google Cloud Run
```bash
# Containerize and deploy
gcloud run deploy your-service \
  --image gcr.io/your-project/your-image \
  --platform managed

# Update app_config.dart with the provided URL
```

## Security Considerations

### Add API Key Authentication

```python
from flask import request
import os

API_KEY = os.environ.get('API_KEY', 'your-secret-key')

@app.route('/analyze', methods=['POST'])
def analyze_voice():
    # Check API key
    if request.headers.get('X-API-Key') != API_KEY:
        return jsonify({'error': 'Unauthorized'}), 401
    
    # ... rest of the code
```

Update API service in Flutter:
```dart
// In api_service.dart, add header:
request.headers['X-API-Key'] = 'your-secret-key';
```

### Enable CORS (if needed)

```python
from flask_cors import CORS

app = Flask(__name__)
CORS(app)
```

## Performance Optimization

### 1. Async Processing
```python
from concurrent.futures import ThreadPoolExecutor
executor = ThreadPoolExecutor(max_workers=4)

@app.route('/analyze', methods=['POST'])
def analyze_voice():
    # Process in background
    future = executor.submit(process_audio, audio_file)
    result = future.result(timeout=30)
    return jsonify(result)
```

### 2. Caching Results
```python
from functools import lru_cache

@lru_cache(maxsize=100)
def predict_cached(audio_hash):
    return model.predict(features)
```

### 3. Model Optimization
- Use quantized models for faster inference
- Implement batch processing
- Use GPU acceleration if available

## Error Handling

Handle common errors:
```python
@app.errorhandler(413)
def request_entity_too_large(error):
    return jsonify({
        'error': 'File too large',
        'result': 'Error',
        'confidence': 0.0
    }), 413

@app.errorhandler(500)
def internal_error(error):
    return jsonify({
        'error': 'Internal server error',
        'result': 'Error',
        'confidence': 0.0
    }), 500
```

## Monitoring

Add logging:
```python
import logging

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

@app.route('/analyze', methods=['POST'])
def analyze_voice():
    logger.info(f'Received request from {request.remote_addr}')
    # ... process
    logger.info(f'Prediction: {result}, Confidence: {confidence}')
```

## Example Complete API Server

See `example_api_server.py` in the `/api_examples` folder for a complete, production-ready Flask server implementation.

## Questions?

If you encounter issues:
1. Check server logs for errors
2. Verify audio file format compatibility
3. Test API independently before integrating
4. Ensure network connectivity between app and server

Good luck with your hackathon! 🎉
