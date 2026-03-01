# 🎯 Kaggle Training → Colab Deployment Pipeline

## Why This Works:
- ✅ Kaggle: Free GPU for training (30h/week)
- ✅ Save as .pt file (model weights only, ~100-400MB)
- ✅ Colab: Free GPU for deployment (12h sessions)
- ✅ No size limits on Kaggle outputs

---

## STEP 1: Train on Kaggle (15-30 min)

### 1.1 Create New Kaggle Notebook
1. Go to https://kaggle.com/code
2. Click "New Notebook"
3. Enable GPU: Settings → Accelerator → GPU T4 x2

### 1.2 Upload Dataset
```python
# Option A: Use Kaggle dataset
# Add dataset from Kaggle Datasets tab

# Option B: Upload your data
from kaggle import api
# Upload via Kaggle UI under "Add Data"
```

### 1.3 Train and Save
```python
# Quick training script
from transformers import Wav2Vec2ForSequenceClassification, Trainer, TrainingArguments
import torch

# Use SMALLER model to avoid size issues
model = Wav2Vec2ForSequenceClassification.from_pretrained(
    "facebook/wav2vec2-base",  # 95M params = ~360MB
    num_labels=2
)

# ... your training code ...

# SAVE ONLY WEIGHTS (not full model)
torch.save({
    'model_state_dict': model.state_dict(),
    'model_name': 'facebook/wav2vec2-base',
    'num_labels': 2,
    'label_map': {0: 'HUMAN', 1: 'AI_GENERATED'},
    'config': model.config.to_dict()
}, '/kaggle/working/ai_voice_model.pt')

print(f"Model saved! Size: {os.path.getsize('/kaggle/working/ai_voice_model.pt')/1e6:.1f} MB")
```

### 1.4 Download Output
1. Click "Save Version" (top right)
2. Wait for notebook to finish
3. Go to Output tab
4. Download `ai_voice_model.pt`

---

## STEP 2: Deploy on Colab (2 min)

### 2.1 Open Colab
- Go to https://colab.research.google.com
- Upload `DEPLOY_NOW.ipynb`

### 2.2 Upload Model
In Cell 3, when prompted:
```python
# It will show file upload dialog
# Select your ai_voice_model.pt (downloaded from Kaggle)
```

### 2.3 Run All Cells
- Runtime → Run all
- Wait 1-2 minutes
- Copy the public URL: `https://xxxxx.gradio.live`

---

## STEP 3: Update Flutter App (30 sec)

```dart
// lib/config/app_config.dart
static const String apiBaseUrl = 'https://xxxxx.gradio.live';
```

---

## 🎯 FULL PIPELINE SUMMARY

```
┌─────────────┐
│   KAGGLE    │  1. Train model (15-30 min)
│   (GPU)     │  2. Save as .pt (~100-400MB)
│             │  3. Download from Output
└──────┬──────┘
       │
       ▼ (ai_voice_model.pt)
┌─────────────┐
│   COLAB     │  4. Upload .pt file
│   (GPU)     │  5. Load weights
│             │  6. Deploy Gradio API (2 min)
└──────┬──────┘
       │
       ▼ (Public URL)
┌─────────────┐
│  FLUTTER    │  7. Update API endpoint
│    APP      │  8. Test & Demo! 🎉
└─────────────┘
```

---

## Advantages:

1. **No HuggingFace Space limits** - Kaggle allows any output size
2. **Free GPUs both ways** - Training and deployment
3. **Fast deployment** - Just upload .pt file to Colab
4. **Easy updates** - Retrain in Kaggle, re-upload to Colab
5. **Works for hackathons** - 72-hour Gradio URLs

---

## Model Size Guide:

| Model | Params | .pt Size | HF Space | Kaggle/Colab |
|-------|--------|----------|----------|--------------|
| wav2vec2-base | 95M | ~360MB | ❌ No | ✅ Yes |
| wav2vec2-large | 317M | ~1.2GB | ❌ No | ✅ Yes |
| wav2vec2-xls-r-300m | 300M | ~1.1GB | ❌ No | ✅ Yes |
| Custom CNN | ~10M | ~40MB | ✅ Yes | ✅ Yes |

---

## Time Breakdown:

- Kaggle training: 15-30 min (one-time)
- Download .pt: 1 min
- Upload to Colab: 1 min
- Deploy API: 1 min
- **Total: 18-33 minutes**

For hackathons: Train once, deploy instantly! 🚀
