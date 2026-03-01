# AI Voice Dataset Generation Plan

**Target:** 2,500 AI samples per language × 5 languages = **12,500 total AI samples**

**Languages:** English, Hindi, Tamil, Telugu, Malayalam

---

## 1. Distribution Tables (Per Language)

### English (2,500) — Most Diverse Stack

| Generator | % | Samples | Device | Est. Time |
|---|---|---|---|---|
| EdgeTTS | 20% | 500 | CPU | 17 min |
| MMS-TTS | 15% | 375 | GPU | 19 min |
| Kokoro | 15% | 375 | GPU | 31 min |
| Parler | 10% | 250 | GPU | 42 min |
| Google Cloud TTS | 10% | 250 | CPU/API | 4 min |
| ElevenLabs | 5% | 125 | Any | Manual |
| VITS | 5% | 125 | GPU | 6 min |
| gTTS | 10% | 250 | CPU | 4 min |
| Bark | 5% | 125 | GPU | 1-2 hr |

### Hindi (2,500)

| Generator | % | Samples | Device | Est. Time |
|---|---|---|---|---|
| MMS-TTS | 25% | 625 | GPU | 31 min |
| EdgeTTS | 20% | 500 | CPU | 17 min |
| Google Cloud TTS | 15% | 375 | CPU/API | 6 min |
| Kokoro | 10% | 250 | GPU | 21 min |
| Piper | 10% | 250 | CPU | 4 min |
| gTTS | 10% | 250 | CPU | 4 min |
| ElevenLabs | 5% | 125 | Any | Manual |
| Bark | 5% | 125 | GPU | 1-2 hr |

### Tamil (2,500)

| Generator | % | Samples | Device | Est. Time |
|---|---|---|---|---|
| MMS-TTS | 30% | 750 | GPU | 38 min |
| EdgeTTS | 20% | 500 | CPU | 17 min |
| Google Cloud TTS | 15% | 375 | CPU/API | 6 min |
| gTTS | 10% | 250 | CPU | 4 min |
| Piper | 10% | 250 | CPU | 4 min |
| ElevenLabs | 5% | 125 | Any | Manual |
| VITS | 5% | 125 | GPU | 6 min |
| Bark | 5% | 125 | GPU | 1-2 hr |

### Telugu (2,500) — No ElevenLabs support

| Generator | % | Samples | Device | Est. Time |
|---|---|---|---|---|
| MMS-TTS | 35% | 875 | GPU | 44 min |
| EdgeTTS | 20% | 500 | CPU | 17 min |
| Google Cloud TTS | 15% | 375 | CPU/API | 6 min |
| gTTS | 10% | 250 | CPU | 4 min |
| Piper | 10% | 250 | CPU | 4 min |
| VITS | 5% | 125 | GPU | 6 min |
| Bark | 5% | 125 | GPU | 1-2 hr |

### Malayalam (2,500) — No ElevenLabs support

| Generator | % | Samples | Device | Est. Time |
|---|---|---|---|---|
| MMS-TTS | 35% | 875 | GPU | 44 min |
| EdgeTTS | 20% | 500 | CPU | 17 min |
| Google Cloud TTS | 15% | 375 | CPU/API | 6 min |
| gTTS | 10% | 250 | CPU | 4 min |
| Piper | 10% | 250 | CPU | 4 min |
| VITS | 5% | 125 | GPU | 6 min |
| Bark | 5% | 125 | GPU | 1-2 hr |

---

## 2. Engine Language Support Matrix

| Engine | English | Hindi | Tamil | Telugu | Malayalam | Notes |
|---|---|---|---|---|---|---|
| EdgeTTS | ✅ 5+ voices | ✅ 4+ voices | ✅ 2 voices | ✅ 2 voices | ✅ 2 voices | Vary rate, pitch, voice IDs |
| MMS-TTS | ✅ | ✅ | ✅ | ✅ | ✅ | VITS architecture, 1100+ langs |
| gTTS | ✅ | ✅ | ✅ | ✅ | ✅ | 1 voice per lang, lower quality |
| Google Cloud TTS | ✅ WaveNet+Neural2 | ✅ WaveNet | ✅ WaveNet | ✅ Standard | ✅ WaveNet | Free 1M chars/month |
| Kokoro | ✅ | ⚠️ Marginal | ❌ | ❌ | ❌ | English + Japanese focused |
| Parler | ✅ | ❌ | ❌ | ❌ | ❌ | English only, prompt-based |
| ElevenLabs | ✅ | ✅ | ✅ | ❌ | ❌ | 10K free chars/account, 3 of our 5 langs |
| Piper | ✅ | ✅ | ⚠️ Check | ⚠️ Check | ⚠️ Check | Community models, verify availability |
| VITS | ✅ | ✅ | ✅ | ✅ | ✅ | Same arch as MMS but different training data |
| Bark | ✅ | ⚠️ | ⚠️ | ⚠️ | ⚠️ | Very slow (30-60s/sample), Indian lang quality varies |

---

## 3. Per-Generator Diversity Settings (CRITICAL)

Without variation within each engine, the model learns per-voice fingerprints instead of general AI artifacts.

### EdgeTTS
- **Rate:** Vary from -15% to +15%
- **Pitch:** Vary from -5Hz to +5Hz
- **Voices:** Use ALL available voice IDs per language (male + female)
- Minimum **3-5 different voice IDs** per language

| Language | Voice IDs |
|---|---|
| Tamil | `ta-IN-PallaviNeural`, `ta-IN-ValluvarNeural` |
| Hindi | `hi-IN-SwaraNeural`, `hi-IN-MadhurNeural`, `hi-IN-AnanyaNeural`, `hi-IN-AaravNeural` |
| Telugu | `te-IN-ShrutiNeural`, `te-IN-MohanNeural` |
| Malayalam | `ml-IN-SobhanaNeural`, `ml-IN-MidhunNeural` |
| English | `en-US-JennyNeural`, `en-US-GuyNeural`, `en-IN-NeerjaNeural`, `en-IN-PrabhatNeural`, `en-GB-SoniaNeural`, `en-US-AriaNeural` |

### MMS-TTS / VITS
- Vary **random seed** per generation
- Vary **speed** if supported
- Use **different speaker IDs** if multi-speaker model
- MMS model IDs: `facebook/mms-tts-tam`, `facebook/mms-tts-hin`, `facebook/mms-tts-tel`, `facebook/mms-tts-mal`, `facebook/mms-tts-eng`

### Kokoro (English/Hindi only)
- Speed: 0.8x to 1.2x
- US vs UK voice variants
- Emotional styles if available

### Parler (English only)
- **Vary prompts** — this is the key diversity lever:
  - "A soft-spoken female narrator"
  - "A confident male speaker"
  - "A slightly hesitant person speaking casually"
  - "An energetic young speaker"
  - "A calm elderly voice"
- Do NOT keep neutral style only

### ElevenLabs
- Use **different voice profiles** across accounts
- Vary **stability** slider: 0.3 to 0.8
- Vary **similarity boost**: 0.5 to 0.9
- Each setting combo = different artifact pattern
- **Never** single-voice dataset

### Bark
- Inject occasionally: `[laugh]`, `[sigh]`, `[pause]`
- BUT cap weirdness — max 20% of Bark samples with special tokens
- Do NOT let dataset become "Bark circus"
- Use different `history_prompt` seeds

### gTTS
- Minimal variation available
- Vary: slow mode on/off
- Vary: random text selection to get different prosody patterns
- Keep low % — mainly adds a "low-quality TTS" category

### Piper
- Use **different voice models** if available per language
- Vary speed slightly (0.9x-1.1x)
- Check `rhasspy/piper-voices` repo for available models

### Google Cloud TTS
- Use **WaveNet** voices (not Standard — different architecture)
- Multiple voice variants per language: A, B, C, D
- Male + female voices
- Vary **speaking rate**: 0.85 to 1.15
- Vary **pitch**: -2.0 to +2.0 semitones

---

## 4. Compression Strategy

**Purpose:** Prevent model from learning "compressed = AI" shortcut.

| Setting | Value |
|---|---|
| % of ALL samples compressed | **20-25%** (not 40-50%) |
| Applied to | **BOTH AI and Human samples** equally |
| Compression levels | 10% at 96 kbps (mild), 10% at 64 kbps (heavy), 5% at 128 kbps (standard) |
| Remaining 75-80% | Original quality (128-320 kbps) |
| Selection method | Globally random across all engines and languages |

**Why not higher compression %:** Heavy compression (64 kbps) destroys high-frequency AI artifacts (8-16 kHz range). Over-compressing training data hides the very signals the model needs to learn.

**Why compress human samples too:** If only AI samples are compressed, model uses compression as a shortcut classification feature instead of learning actual voice artifacts.

---

## 5. Parallel Generation Strategy

### Device Assignment

| Device | Engines | Reason |
|---|---|---|
| **Device 1** (Colab GPU) | MMS-TTS (all langs) + VITS + Bark | GPU-required |
| **Device 2** (Colab GPU) | Kokoro + Parler | GPU-preferred |
| **Device 3** (Laptop/CPU) | EdgeTTS + gTTS | CPU-only, API-based, fastest |
| **Device 4** (Laptop/CPU) | Google Cloud TTS + Piper | API + CPU inference |
| **Any device** | ElevenLabs | Manual/script, small volume |

### Timeline (3-4 Devices in Parallel)

| Time | Device 1 (GPU) | Device 2 (GPU) | Device 3 (CPU) |
|---|---|---|---|
| 0:00-0:45 | MMS — English + Hindi | Kokoro — all langs | EdgeTTS — all langs |
| 0:45-1:30 | MMS — Tamil + Telugu + Malayalam | Parler — English | gTTS — all langs |
| 1:30-2:30 | VITS — all langs | Bark — all langs (start) | Google Cloud TTS + Piper |
| 2:30-4:00 | Done → start merge | Bark finishing | ElevenLabs (manual) |
| 4:00-4:30 | **Merge + audit + compression** | | |

**Wall-clock estimate: ~4.5 hours** (vs 18-22 hours sequential)

### Merge Rules
- Each device writes to its own folder: `device1_mms/`, `device2_kokoro/`, etc.
- Upload all folders to shared Google Drive location
- Final merge notebook: walk all folders → rename → build master CSV

---

## 6. Output File Naming Convention

```
{engine}_{language}_{voiceId}_{index:04d}.mp3

Examples:
  edge_tamil_PallaviNeural_0001.mp3
  mms_hindi_default_0142.mp3
  gtts_english_default_0087.mp3
  bark_telugu_seed42_0033.mp3
  gcloud_malayalam_WavenetA_0201.mp3
  elevenlabs_tamil_rachel_0015.mp3
```

---

## 7. Master Metadata CSV

Every generated sample gets an entry:

```csv
filename,language,label,tts_engine,voice_id,text,duration_sec,sample_rate,bitrate,compressed,split
edge_tamil_PallaviNeural_0001.mp3,Tamil,AI_GENERATED,edge-tts,ta-IN-PallaviNeural,"தமிழ் உரை",4.2,16000,128,false,train
mms_hindi_default_0142.mp3,Hindi,AI_GENERATED,mms-tts,hin,"हिंदी पाठ",5.0,16000,128,false,val
```

**Purpose:**
- Track exact source of every sample
- Filter by engine during error analysis
- Ensure no data leakage (same text in train AND test)
- Verify class + language balance per split

---

## 8. Human Sample Requirements

**Problem:** With 2,500 AI samples/lang, we need balanced human samples too.

| Language | Current Human Samples | Target | Gap |
|---|---|---|---|
| Tamil | ~625 | 2,500 | ~1,875 |
| Hindi | ~625 | 2,500 | ~1,875 |
| Telugu | ~625 | 2,500 | ~1,875 |
| Malayalam | ~625 | 2,500 | ~1,875 |
| English | Kaggle (varies) | 2,500 | Check |

### Sources for More Human Samples

| Source | Languages | Volume | Link |
|---|---|---|---|
| Mozilla CommonVoice | All 5 | 1000+ validated/lang | commonvoice.mozilla.org |
| IndicVoices (AI4Bharat) | Ta, Hi, Te, Ml | Thousands of hours | ai4bharat.iitm.ac.in |
| OpenSLR | Hi, Ta, Te, Ml | Varies | openslr.org |
| LibriSpeech | English | 1000+ hours | openslr.org/12 |
| VoxPopuli | English | Large | github.com/facebookresearch/voxpopuli |

### Augmentation (to fill remaining gap)
- Apply to real human audio to create augmented copies
- Noise addition (SNR 10-20 dB)
- Speed perturbation (0.9x-1.1x)
- Pitch shift (±2 semitones)
- Room impulse response convolution
- **Max 3x augmentation** per original (625 × 3 = 1,875 augmented + 625 original = 2,500)

---

## 9. Post-Generation Processing Pipeline

```
For EVERY generated audio file:
1. Load audio (MP3/WAV)
2. Convert to WAV 16kHz mono
3. Trim leading/trailing silence (top_db=20)
4. Duration check:
   - < 1 second  → DISCARD
   - 1-5 seconds → PAD to 5 seconds with trailing silence
   - 5-10 seconds → KEEP as-is
   - > 10 seconds → SEGMENT into 5-second chunks (0.5s overlap)
5. Normalize amplitude to [-1, 1]
6. Save with unified naming
```

### Quality Control Checks
- File size > 5 KB (reject corrupt/empty)
- Duration 1-10 seconds after trimming
- SNR > 10 dB (reject pure silence/noise)
- Sample rate exactly 16,000 Hz after conversion
- Manual spot-check: 5-10 random samples per engine per language

---

## 10. Total Dataset Summary (Target)

| Language | Human | AI (multi-engine) | Total |
|---|---|---|---|
| Tamil | 2,500 | 2,500 | 5,000 |
| Hindi | 2,500 | 2,500 | 5,000 |
| Telugu | 2,500 | 2,500 | 5,000 |
| Malayalam | 2,500 | 2,500 | 5,000 |
| English | 2,500 | 2,500 | 5,000 |
| **Grand Total** | **12,500** | **12,500** | **25,000** |

### Train/Val/Test Split
- **80% / 10% / 10%** — stratified by language AND class
- No same-text overlap between splits
- No same-speaker overlap between splits (for human samples)

---

## 11. Tracking Sheet (Use During Generation)

Keep a shared Google Sheet or local log:

| Device | Engine | Language | Status | Count | Failures | Notes |
|---|---|---|---|---|---|---|
| D1 | MMS | Tamil | DONE | 753 | 3 | 3 failed on long text |
| D2 | Kokoro | English | RUNNING | 180/375 | 0 | |
| D3 | EdgeTTS | Telugu | DONE | 502 | 0 | All good |
| D3 | gTTS | Hindi | QUEUED | 0/250 | - | |

Prevents: "Did anyone generate Bark for Malayalam?" on merge day.
