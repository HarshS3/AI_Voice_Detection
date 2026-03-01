# AI-Generated Voice Detection — Detailed Technical Approach

## Problem Statement

Build a secure REST API that accepts a Base64-encoded MP3 voice sample in one of five languages (Tamil, English, Hindi, Malayalam, Telugu) and correctly classifies it as **AI_GENERATED** or **HUMAN**.

---

## 1. High-Level Architecture

```
┌──────────────┐     ┌──────────────────┐     ┌───────────────────────┐
│  Evaluator   │────▶│  FastAPI Server   │────▶│  Wav2Vec2-XLS-R-300M  │
│  (POST JSON) │◀────│  (HF Spaces)      │◀────│  + Classification MLP │
└──────────────┘     └──────────────────┘     └───────────────────────┘
       │                     │
   x-api-key            Base64 → MP3
   validation           → 16kHz WAV
                        → Model Input
```

**Flow:**
1. Evaluator sends POST with `x-api-key`, `language`, `audioFormat`, `audioBase64`
2. API validates key, decodes Base64 to MP3, converts to 16kHz mono WAV
3. Audio passed through fine-tuned Wav2Vec2 model
4. Returns JSON with `classification`, `confidenceScore`, `explanation`

---

## 2. Model Selection & Justification

### Chosen Model: `facebook/wav2vec2-xls-r-300m`

**What it is:**
- A self-supervised speech representation model pretrained on **436,000 hours** of speech across **128 languages**
- 300 million parameters
- Produces contextual embeddings from raw audio waveforms (no handcrafted features needed)

**Why this model over alternatives:**

| Model | Pros | Cons | Verdict |
|---|---|---|---|
| **Wav2Vec2-XLS-R-300M** | Multilingual (128 langs incl. all 5 target), captures fine acoustic artifacts, strong HF ecosystem | 300M params, needs GPU for training | ✅ **Selected** |
| Whisper (encoder only) | Great speech understanding | Optimized for transcription, less research on spoofing detection | ❌ |
| MFCC + CNN/ResNet | Simple, fast training | Lower accuracy ceiling, misses phase/temporal artifacts | ❌ |
| RawNet2 / AASIST | SOTA on ASVspoof benchmark | Harder to adapt to multilingual, limited HF support | ❌ |
| WavLM | Strong on speaker tasks | Larger, less multilingual coverage | ❌ |

**Key insight:** Wav2Vec2-XLS-R already understands speech patterns across all 5 target languages. Fine-tuning adds a thin classification head that learns to distinguish real vs synthetic speech artifacts — pitch micro-jitter, formant naturalness, breathing patterns, prosodic variation.

---

## 3. Model Architecture (Detailed)

```
Raw Audio (16kHz mono)
        │
        ▼
┌─────────────────────────────┐
│  CNN Feature Extractor       │  ◀── FROZEN (7 conv layers)
│  (Raw waveform → latent)     │      Extracts 512-dim features
└─────────────────────────────┘      every 20ms
        │
        ▼
┌─────────────────────────────┐
│  Transformer Encoder         │  ◀── Layers 0-17: FROZEN
│  (24 transformer layers)     │      Layers 18-23: FINE-TUNED
│  768-dim hidden states       │      (last 6 layers)
└─────────────────────────────┘
        │
        ▼  (T × 768 time-step outputs)
┌─────────────────────────────┐
│  Attentive Weighted Pooling  │  ◀── NEW (learned attention
│  (T × 768 → 768)            │      weights over time steps)
└─────────────────────────────┘
        │
        ▼
┌─────────────────────────────┐
│  Classification MLP          │  ◀── NEW (trained from scratch)
│  768 → 256 → ReLU            │
│  Dropout(0.3)                │
│  256 → 2 (AI / Human)       │
└─────────────────────────────┘
        │
        ▼
   Softmax → confidenceScore
   argmax  → classification
```

**Why freeze CNN + first 18 transformer layers:**
- CNN features (acoustic spectral patterns) transfer well — no need to retrain
- Lower transformer layers capture general linguistic features — also transferable
- Upper layers (18-23) capture higher-level patterns — these are where the model learns to distinguish real vs synthetic speech characteristics
- Freezing most layers prevents overfitting on our relatively small dataset (~10K samples) and speeds up training by ~4x

---

## 4. Dataset Strategy

### 4.1 Current Dataset Inventory

| Language | Human Samples | AI Samples (Edge TTS) | Total |
|---|---|---|---|
| Tamil | ~625 | ~425 | ~1,050 |
| Hindi | ~625 | ~425 | ~1,050 |
| Malayalam | ~625 | ~425 | ~1,050 |
| Telugu | ~625 | ~425 | ~1,050 |
| English | From Kaggle | From Kaggle | varies |
| **Total** | **~2,500 + Kaggle** | **~1,700 + Kaggle** | **~13 GB** |

### 4.2 Critical Risk: TTS Diversity

**Problem:** All Indian language AI samples are generated using **Edge TTS only**. If the evaluator uses a different TTS engine (Google TTS, Bark, ElevenLabs, Coqui XTTS), our model may have learned "Edge TTS fingerprint" rather than "general AI artifacts" — leading to poor generalization.

**Solution:** Generate additional AI samples using multiple TTS engines:

| TTS Engine | Type | Languages | Samples to Generate |
|---|---|---|---|
| Edge TTS | Already have | All 5 | (existing ~1,700) |
| Bark (Suno) | Open source, runs on Colab | All 5 | 200-300 per lang |
| gTTS | Google Translate TTS | All 5 | 200-300 per lang |
| Coqui XTTS v2 | Open source, multilingual | All 5 | 100-200 per lang |

This diversifies the AI class so the model learns **general synthetic speech artifacts** (unnaturally consistent pitch, missing micro-pauses, robotic timing) rather than one engine's specific signature.

### 4.3 Preprocessing Pipeline

```python
# For every audio file:
1. Load audio (any format) → convert to WAV
2. Resample to 16,000 Hz mono (Wav2Vec2's expected input)
3. Trim leading/trailing silence (librosa.effects.trim, top_db=20)
4. Segment into 5-second chunks (with 0.5s overlap for long files)
5. Discard chunks shorter than 1 second
6. Pad chunks between 1-5 seconds with trailing silence to 5 seconds
7. Normalize amplitude to [-1, 1]
```

**Why 5-second chunks:**
- Consistent input length for batched training
- Matches expected evaluation audio length (short clips)
- Long enough to capture prosodic patterns, short enough for efficient training

### 4.4 Train/Val/Test Split

- **80% train / 10% val / 10% test**
- Stratified by **language AND class** (ensures each split has proportional representation)
- No speaker overlap between splits (if speaker IDs are available)

---

## 5. Training Configuration

### 5.1 Hyperparameters

| Parameter | Value | Reason |
|---|---|---|
| Optimizer | AdamW | Standard for transformer fine-tuning |
| Learning rate | 2e-5 | Conservative — prevents catastrophic forgetting of pretrained features |
| Weight decay | 0.01 | Regularization |
| LR scheduler | Linear warmup (10% steps) + cosine decay | Smooth convergence |
| Batch size | 8 per GPU | T4 memory constraint |
| Gradient accumulation | 4 steps | Effective batch size = 32 |
| Epochs | 10 | With early stopping |
| Early stopping | Patience = 3 on val loss | Prevents overfitting |
| Loss function | CrossEntropy with label smoothing = 0.1 | Prevents overconfident predictions, better calibrated confidenceScore |
| Mixed precision | FP16 | 2x memory savings, faster training |
| Gradient checkpointing | ON | Trades compute for memory — essential for 300M model on T4 |
| Max audio length | 5 seconds (80,000 samples at 16kHz) | Consistent input |

### 5.2 Data Augmentation (Training Only)

Applied **only to HUMAN samples** during training (we want the model to learn raw AI artifacts, not augmented ones):

| Augmentation | Parameters | Purpose |
|---|---|---|
| Additive noise | SNR 10-20 dB, ESC-50 noise clips | Robustness to noisy recordings |
| Speed perturbation | 0.9x - 1.1x | Prevents reliance on exact speech rate |
| Pitch shift | ±2 semitones | Prevents reliance on absolute pitch |
| Room impulse response | Small/medium room convolutions | Simulates phone/room recording conditions |
| Time masking | Mask 0-10% of audio | SpecAugment-style regularization |

**Library:** `audiomentations` (CPU-based, applied on-the-fly in DataLoader)

### 5.3 Training Infrastructure

| Resource | Specification |
|---|---|
| Platform | Google Colab |
| GPU | T4 (16GB VRAM) or college supercomputer |
| Training time estimate | 4-6 hours on T4 |
| Checkpoint storage | Google Drive (auto-save after each epoch) |
| Framework | PyTorch 2.x + HuggingFace Transformers |

---

## 6. Evaluation Metrics

### 6.1 Primary Metrics

| Metric | Target | Why |
|---|---|---|
| Overall accuracy | > 90% | Primary leaderboard metric (assumed) |
| Per-language accuracy | > 85% each | Eval criteria: "consistency across all 5 languages" |
| F1 score (macro) | > 0.88 | Balances precision and recall across classes |
| EER (Equal Error Rate) | < 10% | Standard metric for voice spoofing detection |

### 6.2 Per-Language Breakdown

We will evaluate and report accuracy, precision, recall, F1 for each of:
- Tamil
- English
- Hindi
- Malayalam
- Telugu

If any language falls below 85% accuracy, we investigate and apply targeted fixes (more training data for that language, language-specific threshold tuning).

### 6.3 Confidence Calibration

The `confidenceScore` must be meaningful (not always 0.95+). We will:
1. Plot reliability diagrams (predicted confidence vs actual accuracy)
2. Apply temperature scaling (post-hoc calibration) if needed
3. Label smoothing during training already helps calibration

---

## 7. API Implementation

### 7.1 Tech Stack

| Component | Technology |
|---|---|
| Web framework | FastAPI |
| ASGI server | Uvicorn |
| Audio processing | pydub, soundfile, librosa |
| ML inference | PyTorch + HuggingFace Transformers |
| Deployment | HuggingFace Spaces (Docker SDK) |
| Auth | Custom middleware (x-api-key header) |

### 7.2 Request Processing Pipeline

```
POST /api/voice-detection
        │
        ▼
┌─ Validate x-api-key header ─┐
│  Invalid? → 401 error JSON   │
└──────────────────────────────┘
        │
        ▼
┌─ Parse JSON body ────────────┐
│  Extract: language,           │
│  audioFormat, audioBase64     │
│  Missing field? → 400 error   │
└──────────────────────────────┘
        │
        ▼
┌─ Decode Base64 → MP3 bytes ──┐
│  Invalid Base64? → 400 error  │
└──────────────────────────────┘
        │
        ▼
┌─ Convert MP3 → 16kHz WAV ───┐
│  Using pydub (in-memory)      │
│  No temp files on disk        │
└──────────────────────────────┘
        │
        ▼
┌─ Model Inference ────────────┐
│  Wav2Vec2 forward pass        │
│  → logits → softmax           │
│  → class + confidence         │
└──────────────────────────────┘
        │
        ▼
┌─ Generate Explanation ───────┐
│  Based on confidence level    │
│  + prediction + language      │
└──────────────────────────────┘
        │
        ▼
  Return JSON response
```

### 7.3 Response Format (Exact Spec Match)

```json
{
  "status": "success",
  "language": "Tamil",
  "classification": "AI_GENERATED",
  "confidenceScore": 0.91,
  "explanation": "Synthetic speech patterns detected: unnaturally consistent pitch contour and mechanical timing between syllables in Tamil speech"
}
```

### 7.4 Explanation Generation Logic

```python
def generate_explanation(classification, confidence, language):
    if classification == "AI_GENERATED":
        if confidence > 0.85:
            return f"Synthetic speech patterns detected in {language} audio: unnaturally consistent pitch, robotic prosody, and absence of natural micro-variations in speech timing"
        elif confidence > 0.65:
            return f"Probable synthetic origin in {language} audio: subtle regularities in pitch and timing patterns suggest AI-generated speech"
        else:
            return f"Borderline detection in {language} audio: some synthetic characteristics present but with notable natural speech elements"
    else:  # HUMAN
        if confidence > 0.85:
            return f"Natural human speech confirmed in {language} audio: organic pitch variation, natural breathing patterns, and authentic prosodic features detected"
        elif confidence > 0.65:
            return f"Likely human speech in {language} audio: natural vocal characteristics present including micro-pitch variations and organic timing"
        else:
            return f"Probable human speech in {language} audio: predominantly natural characteristics with some ambiguous features"
```

---

## 8. Deployment Configuration

### 8.1 HuggingFace Spaces Setup

**Space type:** Docker (not Gradio — we need full control over the REST API format)

**File structure:**
```
hf_space/
├── Dockerfile
├── app.py              # FastAPI application
├── model.py            # Model loading + inference
├── utils.py            # Base64 decoding, audio conversion
├── requirements.txt    # Python dependencies
└── model/              # Saved model weights
    ├── config.json
    ├── preprocessor_config.json
    └── pytorch_model.bin
```

**Dockerfile:**
```dockerfile
FROM python:3.10-slim
RUN apt-get update && apt-get install -y ffmpeg libsndfile1
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . /app
WORKDIR /app
EXPOSE 7860
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "7860"]
```

### 8.2 Performance Targets

| Metric | Target | Notes |
|---|---|---|
| Cold start | < 30s | Model loads once at startup |
| Inference latency | < 3s per request | On CPU; < 1s on GPU |
| Memory usage | < 2GB | Model ~1.2GB + overhead |
| Concurrent requests | Handle sequential (1 at a time is fine for eval) | |

### 8.3 Model Loading Optimization

```python
# Load model once at startup, keep in memory
model = Wav2Vec2ForSequenceClassification.from_pretrained("./model")
model.eval()
model.half()  # FP16 inference — 2x faster, half memory

# Use torch.no_grad() for all inference
@torch.no_grad()
def predict(audio_array):
    inputs = processor(audio_array, sampling_rate=16000, return_tensors="pt")
    logits = model(**inputs).logits
    probs = torch.softmax(logits, dim=-1)
    ...
```

---

## 9. Competition-Day Refinement Strategy (30 min window)

### Pre-prepared options:

1. **Threshold tuning** — If leaderboard shows bias toward false positives or false negatives:
   - Default: classify as AI if P(AI) > 0.5
   - Aggressive: lower to 0.45 (catches more AI)
   - Conservative: raise to 0.55 (fewer false alarms)
   - Script ready to hot-swap threshold and redeploy in < 2 min

2. **Backup model** — If time permits, train a second model variant:
   - Model A: Standard fine-tuned (primary)
   - Model B: Trained with heavier augmentation (fallback)
   - Quick swap via environment variable

3. **Ensemble fallback** — If both models are available:
   - Average their confidence scores
   - Typically +1-2% accuracy over single model

4. **Explanation tuning** — Adjust wording based on leaderboard feedback

---

## 10. Risk Analysis & Mitigations

| Risk | Impact | Probability | Mitigation |
|---|---|---|---|
| Evaluator uses unseen TTS engine | Model fails on AI samples | HIGH | Diversify training AI data with 3+ TTS engines |
| Colab disconnects during training | Lost progress | MEDIUM | Auto-save checkpoints every epoch to Drive |
| HF Spaces cold start timeout | First request fails | LOW | Pre-warm endpoint with health check |
| Audio too long (> 30s) | OOM or timeout | MEDIUM | Auto-chunk to 5s, classify on highest-confidence chunk |
| Noisy audio | Lower accuracy | MEDIUM | Noise augmentation in training |
| Edge case: music/non-speech | Unpredictable output | LOW | Add audio duration/energy check, return low confidence |
| Model overconfident | Poor calibration | MEDIUM | Label smoothing + temperature scaling |

---

## 11. Notebook Execution Plan

| # | Notebook | Purpose | Estimated Time |
|---|---|---|---|
| 1 | `01_data_audit.ipynb` | Mount Drive, inventory dataset, visualize distributions | 30 min |
| 2 | `02_tts_augmentation.ipynb` | Generate extra AI samples using Bark/gTTS/Coqui | 1-2 hr |
| 3 | `03_preprocessing.ipynb` | Resample to 16kHz, trim, segment, create splits | 1 hr |
| 4 | `04_training.ipynb` | Fine-tune Wav2Vec2-XLS-R-300M, save best checkpoint | 4-6 hr |
| 5 | `05_evaluation.ipynb` | Test metrics, per-language breakdown, threshold tuning | 1 hr |
| 6 | `06_export_deploy.ipynb` | Export model, build FastAPI app, deploy to HF Spaces | 1-2 hr |

**Total estimated time: 8-12 hours**

---

## 12. Python Dependencies

```
torch>=2.0
torchaudio>=2.0
transformers>=4.35
datasets>=2.14
librosa>=0.10
soundfile>=0.12
pydub>=0.25
audiomentations>=0.34
scikit-learn>=1.3
fastapi>=0.104
uvicorn>=0.24
python-multipart>=0.0.6
accelerate>=0.24
evaluate>=0.4
edge-tts>=6.1
gTTS>=2.3
```

---

## 13. Key Technical Decisions Summary

| Decision | Choice | Rationale |
|---|---|---|
| Base model | Wav2Vec2-XLS-R-300M | Best multilingual coverage (128 langs), 300M params trainable on T4 |
| Fine-tuning strategy | Freeze CNN + first 18 transformer layers | Prevents overfitting, 4x faster training |
| Pooling | Attentive weighted pooling | Better than mean — learns which time steps matter for classification |
| Audio input | 5-second 16kHz mono chunks | Consistent, matches eval format, efficient |
| Loss | CrossEntropy + label smoothing (0.1) | Better confidence calibration |
| Augmentation | Human samples only, 5 types | Prevents shortcut learning without corrupting AI artifacts |
| TTS diversity | 4 engines (Edge, Bark, gTTS, Coqui) | Critical for generalization to unseen TTS systems |
| API framework | FastAPI (Docker on HF Spaces) | Full control over exact request/response format |
| Inference | FP16 + torch.no_grad() | 2x faster, half memory |

---

*Document created for hackathon reference. All implementation will be done in Google Colab notebooks.*






 Great question — this is the most important architectural decision. Let me break down every combination systematically.

## The Components

**Frontends (feature extractors):**
- **Wav2Vec2-XLS-R-300M** — 436K hrs, 128 languages (includes all 5 target langs)
- **WavLM-Large** — 94K hrs, mostly English

**Backends (classifiers):**
- **MLP** — simple linear layers
- **LCNN** — Light CNN with Max Feature Map activation, good at fine-grained artifacts
- **AASIST** — Graph Attention Network over spectro-temporal nodes, designed for anti-spoofing

## All Combinations Ranked

| # | Frontend | Backend | Accuracy Potential | Multilingual | Complexity | Hackathon Feasibility | **Overall** |
|---|---|---|---|---|---|---|---|
| 1 | **XLS-R** | **AASIST** | ★★★★★ | ★★★★★ | ★★★☆☆ | ★★★☆☆ | **Best if time allows** |
| 2 | **XLS-R** | **LCNN** | ★★★★☆ | ★★★★★ | ★★★★☆ | ★★★★☆ | **Best balance** |
| 3 | **WavLM** | **AASIST** | ★★★★★ | ★★☆☆☆ | ★★★☆☆ | ★★★☆☆ | SOTA for English only |
| 4 | **XLS-R** | **MLP** | ★★★☆☆ | ★★★★★ | ★★★★★ | ★★★★★ | Safest/fastest |
| 5 | **WavLM** | **LCNN** | ★★★★☆ | ★★☆☆☆ | ★★★★☆ | ★★★★☆ | Good but English-biased |
| 6 | **WavLM** | **MLP** | ★★★☆☆ | ★★☆☆☆ | ★★★★★ | ★★★★★ | Weak for Indian langs |
| 7 | **XLS-R + WavLM** | **AASIST** | ★★★★★ | ★★★★☆ | ★★☆☆☆ | ★★☆☆☆ | Over-engineered |

---

## The Critical Factor: Multilingual

This is what eliminates most WavLM-primary setups:

**WavLM-Large** was trained on:
- Libri-Light (60K hrs English)
- GigaSpeech (English)
- VoxPopuli (mostly European)
- **Zero Indian language data**

**Wav2Vec2-XLS-R-300M** was trained on:
- CommonVoice + VoxPopuli + multilingual sources
- **436K hrs across 128 languages including Tamil, Hindi, Telugu, Malayalam**

For detecting AI-generated speech, the model needs to understand what **natural prosody** sounds like in each language. Tamil prosody is fundamentally different from English. WavLM has never heard Tamil — it can still catch low-level spectral artifacts (phase gaps, unnaturally smooth pitch), but it will miss **language-specific naturalness cues** (breathing patterns in Tamil compound words, Malayalam's gemination timing, Hindi's schwa deletion patterns, Telugu's vowel length distinctions).

**Bottom line:** WavLM + AASIST is SOTA on ASVspoof (English benchmark). But your eval is 80% Indian languages.

---

## Deep Dive on the Top 3

### Option 1: XLS-R + AASIST (Best theoretical)

```
Raw Audio → XLS-R (frozen CNN, fine-tune last 6 layers)
                    ↓
            768-dim embeddings per frame
                    ↓
         ┌─── Spectral subgraph (GAT) ───┐
         │                                │
         └─── Temporal subgraph (GAT) ────┘
                    ↓
            Heterogeneous Graph Attention
                    ↓
            Readout → Binary classification
```

- AASIST's graph attention captures **both** spectral patterns (within each frame) and temporal patterns (across frames) — then reasons over their interaction
- With XLS-R frontend, it gets multilingual representations that already encode phonetic structure
- **Risk:** AASIST has ~300 lines of custom PyTorch code (sinc layers, GAT, heterogeneous graph, readout). Debugging on a hackathon timeline is risky. One wrong tensor shape and you lose hours.

### Option 2: XLS-R + LCNN (Best balance) ← **My recommendation**

```
Raw Audio → XLS-R (frozen CNN, fine-tune last 6 layers)
                    ↓
            768-dim embeddings per frame
                    ↓
         LCNN (5 conv blocks with MFM activation)
                    ↓
            Max Feature Map suppresses noise,
            amplifies discriminative artifacts
                    ↓
            Global Average Pooling → FC → 2 classes
```

- LCNN's **Max Feature Map (MFM)** activation is key — instead of ReLU, it takes the max of two competing feature maps. This acts as a feature selector that's particularly good at finding subtle artifacts (pitch micro-jitter, spectral gaps) while suppressing irrelevant variation
- Much simpler than AASIST (< 100 lines of code), fewer hyperparameters
- Published results show LCNN backend reaches ~90-95% of AASIST performance with 3x less implementation effort
- XLS-R handles the multilingual part perfectly

### Option 3: XLS-R + MLP (Safest fallback)

```
Raw Audio → XLS-R (frozen CNN, fine-tune last 6 layers)
                    ↓
            768-dim embeddings per frame
                    ↓
            Attentive Pooling (T×768 → 768)
                    ↓
            768 → 256 → ReLU → Dropout → 2
```

- Dead simple, guaranteed to work
- XLS-R does the heavy lifting — the pretrained features are already very informative
- Lower accuracy ceiling because MLP can't model temporal artifact patterns the way LCNN/AASIST can
- But if your dataset is small (~10K samples), this might actually **match** LCNN/AASIST because the simpler model is less prone to overfitting

---

## My Recommendation

**Build two models in sequence:**

| Priority | Model | Purpose | Time |
|---|---|---|---|
| **First** | XLS-R + LCNN | Primary model — best accuracy-to-effort ratio | 5-6 hrs |
| **Second** | XLS-R + MLP | Backup model — guaranteed to work, fast to train | 2-3 hrs |

**Why not AASIST?** With 1-3 days, AASIST's graph attention implementation is a risk. If you get it working perfectly, you gain maybe 2-3% accuracy over LCNN. If you hit a bug, you lose half a day debugging custom GAT layers. LCNN gives you 90-95% of AASIST's performance with much less risk.

**Why not WavLM?** 4 out of 5 evaluation languages are Indian. WavLM has never seen them. XLS-R has.

**Competition-day strategy:** Start with XLS-R + LCNN. If leaderboard accuracy is weak, hot-swap to ensemble (average both models' confidence scores — typically +1-2% boost).

---

Want me to update the APPROACH.md with this revised architecture (XLS-R + LCNN primary, XLS-R + MLP backup), or shall we start building the notebooks?