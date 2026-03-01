"""
Example Flask API server for AI Voice Detection
This is a template - adapt it to work with your ML model
"""

from flask import Flask, request, jsonify
from flask_cors import CORS
import os
import logging
from werkzeug.utils import secure_filename
import tempfile

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = Flask(__name__)
CORS(app)

# Configuration
UPLOAD_FOLDER = tempfile.gettempdir()
ALLOWED_EXTENSIONS = {'m4a', 'wav', 'mp3', 'aac'}
MAX_FILE_SIZE = 50 * 1024 * 1024  # 50 MB

app.config['UPLOAD_FOLDER'] = UPLOAD_FOLDER
app.config['MAX_CONTENT_LENGTH'] = MAX_FILE_SIZE

# TODO: Load your ML model here
# model = load_your_model('path/to/model')

def allowed_file(filename):
    """Check if file extension is allowed"""
    return '.' in filename and \
           filename.rsplit('.', 1)[1].lower() in ALLOWED_EXTENSIONS

def analyze_audio_file(file_path):
    """
    Analyze audio file with your ML model
    
    TODO: Replace this with your actual model prediction
    
    Args:
        file_path: Path to the audio file
        
    Returns:
        tuple: (result, confidence) where result is 'AI' or 'Human'
    """
    # EXAMPLE IMPLEMENTATION - REPLACE WITH YOUR MODEL
    import random
    
    # Simulate model prediction
    is_ai = random.choice([True, False])
    confidence = random.uniform(0.7, 0.99)
    
    result = 'AI' if is_ai else 'Human'
    
    # TODO: Replace above with your actual model:
    # features = extract_features(file_path)
    # prediction = model.predict(features)
    # is_ai = prediction[0] > 0.5
    # confidence = float(prediction[0] if is_ai else 1 - prediction[0])
    # result = 'AI' if is_ai else 'Human'
    
    return result, confidence

@app.route('/', methods=['GET'])
def index():
    """Health check endpoint"""
    return jsonify({
        'status': 'running',
        'service': 'AI Voice Detection API',
        'version': '1.0.0'
    })

@app.route('/analyze', methods=['POST'])
def analyze():
    """
    Analyze an audio file for AI voice detection
    
    Expected: multipart/form-data with 'audio' file
    
    Returns:
        JSON: {
            'result': 'AI' or 'Human',
            'confidence': float (0-1)
        }
    """
    try:
        # Check if file is present
        if 'audio' not in request.files:
            logger.warning('No audio file in request')
            return jsonify({
                'error': 'No audio file provided',
                'result': 'Error',
                'confidence': 0.0
            }), 400
        
        file = request.files['audio']
        
        # Check if file is valid
        if file.filename == '':
            logger.warning('Empty filename')
            return jsonify({
                'error': 'No file selected',
                'result': 'Error',
                'confidence': 0.0
            }), 400
        
        if not allowed_file(file.filename):
            logger.warning(f'Invalid file type: {file.filename}')
            return jsonify({
                'error': 'Invalid file type. Allowed: m4a, wav, mp3, aac',
                'result': 'Error',
                'confidence': 0.0
            }), 400
        
        # Save file temporarily
        filename = secure_filename(file.filename)
        temp_path = os.path.join(app.config['UPLOAD_FOLDER'], filename)
        file.save(temp_path)
        
        logger.info(f'Processing file: {filename} from {request.remote_addr}')
        
        # Analyze the audio
        result, confidence = analyze_audio_file(temp_path)
        
        # Clean up
        try:
            os.remove(temp_path)
        except:
            pass
        
        logger.info(f'Result: {result}, Confidence: {confidence:.2f}')
        
        return jsonify({
            'result': result,
            'confidence': float(confidence)
        }), 200
        
    except Exception as e:
        logger.error(f'Error processing request: {str(e)}')
        return jsonify({
            'error': str(e),
            'result': 'Error',
            'confidence': 0.0
        }), 500

@app.route('/analyze-realtime', methods=['POST'])
def analyze_realtime():
    """
    Analyze raw audio data for real-time detection
    
    Expected: application/octet-stream with raw audio bytes
    
    Returns:
        JSON: {
            'result': 'AI' or 'Human',
            'confidence': float (0-1)
        }
    """
    try:
        # Get raw audio data
        audio_data = request.get_data()
        
        if len(audio_data) == 0:
            return jsonify({
                'error': 'No audio data provided',
                'result': 'Error',
                'confidence': 0.0
            }), 400
        
        logger.info(f'Received {len(audio_data)} bytes of audio data')
        
        # TODO: Process raw audio bytes with your model
        # For now, using placeholder
        import random
        result = random.choice(['AI', 'Human'])
        confidence = random.uniform(0.7, 0.99)
        
        logger.info(f'Realtime result: {result}, Confidence: {confidence:.2f}')
        
        return jsonify({
            'result': result,
            'confidence': float(confidence)
        }), 200
        
    except Exception as e:
        logger.error(f'Error in realtime analysis: {str(e)}')
        return jsonify({
            'error': str(e),
            'result': 'Error',
            'confidence': 0.0
        }), 500

@app.errorhandler(413)
def request_entity_too_large(error):
    """Handle file too large error"""
    return jsonify({
        'error': f'File too large. Maximum size: {MAX_FILE_SIZE // (1024*1024)} MB',
        'result': 'Error',
        'confidence': 0.0
    }), 413

@app.errorhandler(500)
def internal_server_error(error):
    """Handle internal server errors"""
    logger.error(f'Internal error: {str(error)}')
    return jsonify({
        'error': 'Internal server error',
        'result': 'Error',
        'confidence': 0.0
    }), 500

if __name__ == '__main__':
    # Development server
    print("=" * 50)
    print("AI Voice Detection API Server")
    print("=" * 50)
    print("\nEndpoints:")
    print("  GET  /              - Health check")
    print("  POST /analyze       - Analyze audio file")
    print("  POST /analyze-realtime - Realtime analysis")
    print("\nStarting server...")
    print("=" * 50)
    
    # Run server
    # Use 0.0.0.0 to allow external connections
    app.run(
        host='0.0.0.0',
        port=5000,
        debug=True
    )

"""
To run this server:

1. Install dependencies:
   pip install flask flask-cors

2. Add your ML model loading and prediction code

3. Run the server:
   python example_api_server.py

4. Test with curl:
   curl -X POST -F "audio=@test.m4a" http://localhost:5000/analyze

5. Update app_config.dart with your server URL:
   - Local: http://YOUR_IP:5000
   - Production: https://your-domain.com
"""
