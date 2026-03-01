# Post-Processing of Generated Audio (Before Training)

Applied AFTER TTS generation, BEFORE training. These transforms make the dataset realistic and prevent shortcut learning.

---

## 1. Processing Pipeline (Order Matters)

```
Raw generated audio (from TTS engines)
        │
        ▼
┌─ Step 1: Format Conversion ─────────────────┐
│  Convert all to WAV 16kHz mono               │
│  Apply to: ALL samples (AI + Human)          │
└──────────────────────────────────────────────┘
        │
        ▼
┌─ Step 2: Silence Trimming ───────────────────┐
│  Trim leading/trailing silence (top_db=20)   │
│  Apply to: ALL samples                       │
└──────────────────────────────────────────────┘
        │
        ▼
┌─ Step 3: Duration Handling ──────────────────┐
│  < 1s → DISCARD                              │
│  1-5s → PAD to 5s with trailing silence      │
│  5-10s → KEEP as-is                          │
│  > 10s → SEGMENT into 5s chunks (0.5s overlap)│
│  Apply to: ALL samples                       │
└──────────────────────────────────────────────┘
        │
        ▼
┌─ Step 4: Augmentations (see table below) ────┐
│  Compression, resampling, noise, reverb, etc.│
│  Rules differ for AI vs Human                │
└──────────────────────────────────────────────┘
        │
        ▼
┌─ Step 5: Volume Normalization ───────────────┐
│  Random amplitude jitter (0.5x-1.0x)         │
│  Then normalize to [-1, 1]                   │
│  Apply to: ALL samples                       │
└──────────────────────────────────────────────┘
        │
        ▼
┌─ Step 6: Quality Control ────────────────────┐
│  Reject corrupt, silent, or bad files        │
└──────────────────────────────────────────────┘
        │
        ▼
  Save final WAV + update metadata CSV
```

---

## 2. Augmentation Table

### Applied to BOTH AI and Human Samples

| Augmentation | % of Samples | Parameters | Purpose |
|---|---|---|---|
| **MP3 Compression** | 20-25% | 10% at 96kbps, 10% at 64kbps, 5% at 128kbps | Prevent "compressed = AI" shortcut. Evaluator may send compressed MP3. |
| **Resample chain** | 15-20% | 16kHz → 8kHz → back to 16kHz | Simulates real-world format conversion (upload/download/re-encode). Destroys some spectral info. |
| **Telephone bandpass** | 10-15% | Bandpass filter 300Hz-3400Hz | Simulates phone-recorded audio. Evaluator might send phone captures. |
| **Volume jitter** | 100% | Random scale 0.5x-1.0x before final normalization | Prevents model from using loudness as classification feature. |

### Applied to HUMAN Samples ONLY

| Augmentation | % of Human Samples | Parameters | Purpose |
|---|---|---|---|
| **Background noise** | 20-30% | SNR 10-25 dB, ESC-50 noise clips | Real human recordings have ambient noise. TTS output is studio-clean. Without this, model learns "clean = AI" shortcut. |
| **Room reverb** | 15-20% | Small/medium room impulse responses | Real recordings have room acoustics. TTS doesn't. Use `pyroomacoustics` or pre-computed RIRs. |

### DO NOT Apply to AI Samples

| Augmentation | Why NOT |
|---|---|
| ❌ Background noise on AI | Masks the very AI artifacts the model needs to learn |
| ❌ Pitch shift on AI | Alters formant ratios and pitch contour — key AI detection signals |
| ❌ Speed change on AI | Alters timing artifacts — one of the strongest AI tells |
| ❌ Heavy reverb on AI | Masks spectral gaps and phase coherence artifacts |
| ❌ Time stretch on either class | Creates processing artifacts that confuse model (what's "AI artifact" vs "processing artifact") |

### Key Principle

> **Make human samples messier (noisy, reverby, compressed). Keep AI samples relatively clean. This forces the model to learn actual AI voice artifacts rather than shortcuts like "clean audio = AI".**

Exception: Compression applied to both classes because the evaluator sends MP3 for both.

---

## 3. Augmentation Overlap Rules

Percentages **overlap** — one sample can receive multiple augmentations. This is intentional: real-world audio goes through multiple degradation stages.

Example: A human sample might be:
1. Compressed to 96kbps
2. Have background noise added at SNR 15dB
3. Have room reverb applied
4. Volume jittered

This mimics "recorded in a room → compressed → uploaded → downloaded."

**But limit stacking:** Max 3 augmentations per sample to avoid destroying the signal entirely.

---

## 4. Noise Source: ESC-50 Dataset

**Download:** ~600 MB, 2000 clips across 50 categories

**Use these categories** (non-speech, non-music ambient sounds):

| Category | Example |
|---|---|
| Rain | Rainfall, drizzle |
| Wind | Wind gusts |
| Street traffic | Car passing, traffic hum |
| Crowd noise | Distant crowd murmur |
| Air conditioner | HVAC hum |
| Keyboard typing | Typing sounds |
| Footsteps | Walking on floor |
| Door knock | Knocking |

**DO NOT use:**
- ❌ Music categories — would confuse the speech classifier
- ❌ Speech/voice categories — would interfere with voice detection
- ❌ Very loud categories (siren, gunshot) — unrealistic SNR

**SNR mixing formula:**
```python
import numpy as np

def add_noise(signal, noise, snr_db):
    signal_power = np.mean(signal ** 2)
    noise_power = np.mean(noise ** 2)
    target_noise_power = signal_power / (10 ** (snr_db / 10))
    scale = np.sqrt(target_noise_power / (noise_power + 1e-10))
    return signal + scale * noise
```

---

## 5. Implementation Code Snippets

### Compression (MP3 encode/decode round-trip)

```python
from pydub import AudioSegment
import io

def compress_audio(wav_path, bitrate='96k'):
    audio = AudioSegment.from_wav(wav_path)
    mp3_buffer = io.BytesIO()
    audio.export(mp3_buffer, format='mp3', bitrate=bitrate)
    mp3_buffer.seek(0)
    compressed = AudioSegment.from_mp3(mp3_buffer)
    compressed.export(wav_path, format='wav')
```

### Resample Chain

```python
import librosa
import soundfile as sf

def resample_chain(wav_path):
    audio, sr = librosa.load(wav_path, sr=16000)
    audio_8k = librosa.resample(audio, orig_sr=16000, target_sr=8000)
    audio_back = librosa.resample(audio_8k, orig_sr=8000, target_sr=16000)
    sf.write(wav_path, audio_back, 16000)
```

### Telephone Bandpass Filter

```python
from scipy.signal import butter, sosfilt

def telephone_filter(audio, sr=16000):
    sos = butter(5, [300, 3400], btype='bandpass', fs=sr, output='sos')
    return sosfilt(sos, audio)
```

### Room Reverb

```python
import pyroomacoustics as pra
import numpy as np

def add_reverb(audio, sr=16000):
    room = pra.ShoeBox(
        [4, 5, 3], fs=sr,
        materials=pra.Material(0.3),
        max_order=10
    )
    room.add_source([2, 2.5, 1.5], signal=audio)
    room.add_microphone([2.5, 3, 1.5])
    room.simulate()
    result = room.mic_signals[0]
    return result[:len(audio)]
```

### Volume Jitter + Normalization

```python
import numpy as np

def volume_jitter_and_normalize(audio):
    scale = np.random.uniform(0.5, 1.0)
    audio = audio * scale
    max_val = np.max(np.abs(audio))
    if max_val > 0:
        audio = audio / max_val
    return audio
```

---

## 6. Quality Control Checks (After All Processing)

| Check | Threshold | Action |
|---|---|---|
| File exists and loads | — | Delete if corrupt |
| File size | > 5 KB | Discard if smaller |
| Duration | 1-10 seconds | Discard if outside range |
| SNR | > 10 dB | Discard if pure silence/noise |
| Sample rate | Exactly 16,000 Hz | Re-convert if wrong |
| Amplitude range | Within [-1, 1] | Re-normalize if clipped |
| NaN/Inf check | No NaN or Inf values | Discard if present |

### Automated QC Script

```python
import librosa, numpy as np, os

def quality_check(wav_path):
    issues = []
    if os.path.getsize(wav_path) < 5000:
        return ["too_small"]
    try:
        audio, sr = librosa.load(wav_path, sr=16000)
    except:
        return ["corrupt"]
    duration = len(audio) / sr
    if duration < 1.0: issues.append("too_short")
    if duration > 10.0: issues.append("too_long")
    if np.any(np.isnan(audio)) or np.any(np.isinf(audio)):
        issues.append("nan_inf")
    if np.sqrt(np.mean(audio ** 2)) < 0.001:
        issues.append("silent")
    return issues  # empty = passed
```

---

## 7. Processing Summary Per Class

| Step | AI Samples | Human Samples |
|---|---|---|
| Format conversion (16kHz mono WAV) | ✅ | ✅ |
| Silence trimming | ✅ | ✅ |
| Duration segmenting/padding | ✅ | ✅ |
| MP3 compression (20-25%) | ✅ | ✅ |
| Resample chain (15-20%) | ✅ | ✅ |
| Telephone bandpass (10-15%) | ✅ | ✅ |
| Background noise (20-30%) | ❌ | ✅ |
| Room reverb (15-20%) | ❌ | ✅ |
| Volume jitter + normalize | ✅ | ✅ |
| Quality control | ✅ | ✅ |

---

## 8. Python Dependencies

```
librosa>=0.10
soundfile>=0.12
pydub>=0.25
scipy>=1.11
pyroomacoustics>=0.7
numpy>=1.24
tqdm>=4.65
```

Also needed: **ffmpeg** installed system-wide (for pydub MP3 encode/decode).

---

## 9. Expected File Counts After Processing

| Language | AI Target | AI After Processing (est.) | Human After Processing (est.) |
|---|---|---|---|
| Tamil | 2,500 | 2,300-2,700 | 2,300-2,700 |
| Hindi | 2,500 | 2,300-2,700 | 2,300-2,700 |
| Telugu | 2,500 | 2,300-2,700 | 2,300-2,700 |
| Malayalam | 2,500 | 2,300-2,700 | 2,300-2,700 |
| English | 2,500 | 2,300-2,700 | 2,300-2,700 |

Trim or add samples to balance if needed after QC pass.
