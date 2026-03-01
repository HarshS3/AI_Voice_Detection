# ⚡ DEPLOY IN 5 MINUTES

## Option 1: Gradio + Colab (FASTEST - 2 minutes)

1. Open [Google Colab](https://colab.research.google.com)
2. Upload `DEPLOY_NOW.ipynb`
3. Run all cells
4. Copy the public URL (e.g., `https://xxxxx.gradio.live`)
5. Update your Flutter app's API URL

**✅ You'll get a public API URL in 2 minutes**

---

## Option 2: ngrok Tunnel (Alternative)

If Gradio doesn't work:

```bash
# In Colab
!pip install ngrok pyngrok flask

# Run this Python code:
from pyngrok import ngrok
from flask import Flask, request, jsonify

app = Flask(__name__)

@app.route('/api/voice-detection', methods=['POST'])
def predict():
    # Your prediction code here
    return jsonify({"classification": "AI_GENERATED", "confidence": 95.5})

# Create tunnel
public_url = ngrok.connect(5000)
print(f"🚀 PUBLIC URL: {public_url}")

# Run server
app.run(port=5000)
```

---

## Option 3: Use Pre-trained Model Hub (30 seconds)

If you don't have a trained model yet:

```python
# In Colab
import gradio as gr
from transformers import pipeline

# Use pre-trained audio classification
classifier = pipeline("audio-classification", model="MIT/ast-finetuned-audioset-10-10-0.4593")

def predict(audio):
    result = classifier(audio)
    return result

demo = gr.Interface(fn=predict, inputs="audio", outputs="json")
demo.launch(share=True)
```

---

## Update Flutter App

Edit `lib/config/app_config.dart`:

```dart
static const String apiBaseUrl = 'https://xxxxx.gradio.live';
// Or your ngrok URL
```

---

## For Hackathon Presentation

If demo time:
1. Keep Colab tab open
2. URL valid for 72 hours
3. Free GPU acceleration
4. No setup needed

**That's it! Your API is live.** 🎉
