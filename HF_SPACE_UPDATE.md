# Updating Hugging Face API to Support M4A/WAV

Since we cannot convert audio on the Android device due to network restrictions blocking the FFmpeg download, the best solution is to update your **Hugging Face Space** to accept `.m4a` and `.wav` files directly.

## 1. Edit `app.py`
Login to Hugging Face, go to your Space **Files**, and edit `app.py`.
Replace the audio processing section (or the whole file if it matches) with this robust version that uses `pydub` to convert incoming audio to MP3/WAV automatically.

### Code Snippet for `app.py`

Ensure you have `pydub` in your `requirements.txt`.

```python
import os
import tempfile
from flask import Flask, request, jsonify
from flask_cors import CORS
from pydub import AudioSegment

app = Flask(__name__)
CORS(app)

ALLOWED_EXTENSIONS = {'mp3', 'wav', 'm4a', 'aac', 'flac', 'ogg'}

def convert_to_wav(source_path):
    """
    Converts any audio file to WAV (16kHz, mono) which is ideal for AI models.
    """
    try:
        # Load audio (pydub handles m4a/aac/mp3 automatically if ffmpeg is on system)
        # Hugging Face Spaces usually have ffmpeg pre-installed.
        audio = AudioSegment.from_file(source_path)
        
        # Convert to standard format (e.g., 16000Hz, Mono for speech models)
        audio = audio.set_frame_rate(16000).set_channels(1)
        
        # Export as temporary WAV
        fd, wav_path = tempfile.mkstemp(suffix='.wav')
        os.close(fd)
        audio.export(wav_path, format="wav")
        return wav_path, None
    except Exception as e:
        return None, str(e)

@app.route('/api/voice-detection', methods=['POST'])
def analyze_voice():
    # 1. Check if audio file is present
    if 'audio' not in request.files:
        return jsonify({'error': 'No audio file part'}), 400
        
    file = request.files['audio']
    if file.filename == '':
        return jsonify({'error': 'No selected file'}), 400

    # 2. Save uploaded file temporarily
    fd, temp_path = tempfile.mkstemp(suffix=os.path.splitext(file.filename)[1])
    os.close(fd)
    file.save(temp_path)

    try:
        # 3. Convert to standardized WAV (Fixes "Preprocessing error")
        wav_path, error = convert_to_wav(temp_path)
        if error:
            return jsonify({'error': f'Audio conversion failed: {error}', 'details': 'Ensure ffmpeg is installed in Space'}), 422

        # 4. Run your Model Prediction here
        # prediction = model.predict(wav_path)
        # For demo:
        import random
        result = "AI Voice" if random.random() > 0.5 else "Human Voice"
        confidence = 0.95

        # 5. Cleanup
        if os.path.exists(wav_path):
            os.remove(wav_path)
            
        return jsonify({
            'success': True,
            'result': result,
            'confidence': confidence
        })
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500
    finally:
        if os.path.exists(temp_path):
            os.remove(temp_path)

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=7860)
```

## 2. Update `requirements.txt`
Add this line to `requirements.txt` in your Space:
```
pydub
```

## 3. Configure `packages.txt` (Important)
Create a file named `packages.txt` in your Space root (if not exists) and add:
```
ffmpeg
```
This ensures the underlying Linux system has the `ffmpeg` binary required by `pydub` to read M4A files.
