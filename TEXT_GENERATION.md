# Text Corpus Preparation Plan

Prepare text files FIRST, then generate audio. This ensures quality control, deduplication, engine assignment tracking, and easy resume on failures.

---

## 1. Output Structure

```
texts/
├── tamil.txt        (3000 lines, one sentence per line)
├── hindi.txt        (3000 lines)
├── telugu.txt       (3000 lines)
├── malayalam.txt    (3000 lines)
└── english.txt      (3000 lines)

assignments/
├── tamil_assignments.csv
├── hindi_assignments.csv
├── telugu_assignments.csv
├── malayalam_assignments.csv
└── english_assignments.csv
```

**Why 3000 lines when target is 2500 samples?** Buffer for TTS failures (~5-10%), sentences too short/long after generation, and QC rejections.

---

## 2. Text Sources

### Indian Languages (Tamil, Hindi, Telugu, Malayalam)

| Source | Priority | Volume | How to Get |
|---|---|---|---|
| **AI4Bharat IndicCorp v2** | PRIMARY (use this only) | Millions of sentences per lang | `load_dataset("ai4bharat/IndicCorp", "ta")` via HuggingFace |
| CommonVoice transcripts | FALLBACK (if IndicCorp fails) | 1000+ per lang | Download TSV from commonvoice.mozilla.org, extract `sentence` column |

**Use AI4Bharat only for Indian languages.** It's high-quality, native script, diverse topics, and has more than enough volume. Don't waste time mixing sources.

### English

| Source | Priority | Volume | How to Get |
|---|---|---|---|
| **LibriSpeech transcripts** | PRIMARY | 100K+ sentences | `load_dataset("librispeech_asr", "clean", split="train.360")` |
| CommonVoice English | SECONDARY | 50K+ | HuggingFace or mozilla download |
| LJ Speech transcripts | SECONDARY | 13K sentences | Included in many TTS repos |

Use LibriSpeech as primary — diverse speakers reading diverse books. Mix in CommonVoice for conversational style if needed.

---

## 3. Text Filtering Rules

Apply to every sentence before saving to .txt:

```python
def is_valid_sentence(text, lang):
    # Length: 10-150 characters (maps to ~2-15 seconds of speech)
    if len(text) < 10 or len(text) > 150:
        return False

    # No URLs, emails, special chars
    if any(c in text for c in ['http', 'www', '@', '#', '<', '>']):
        return False

    # No pure numbers / codes
    digit_ratio = sum(c.isdigit() for c in text) / len(text)
    if digit_ratio > 0.3:
        return False

    # Must have actual script characters for Indian langs
    if lang == 'tamil' and not any('\u0B80' <= c <= '\u0BFF' for c in text):
        return False
    if lang == 'hindi' and not any('\u0900' <= c <= '\u097F' for c in text):
        return False
    if lang == 'telugu' and not any('\u0C00' <= c <= '\u0C7F' for c in text):
        return False
    if lang == 'malayalam' and not any('\u0D00' <= c <= '\u0D7F' for c in text):
        return False

    # Must have at least 3 words
    words = text.split()
    if len(words) < 3:
        return False

    # No duplicate consecutive words (corrupted text)
    for i in range(len(words) - 1):
        if words[i] == words[i + 1]:
            return False

    return True
```

---

## 4. Engine Assignment Strategy

### Why Different Text Per Engine?

If the same sentence goes to MMS AND EdgeTTS, the model might learn to match text content rather than voice artifacts. Different text per engine forces the model to rely on acoustic features only.

### Assignment Split (Example: Tamil — 2500 target + 500 buffer)

| Line Range | Engine | Count | Notes |
|---|---|---|---|
| 1-750 | MMS-TTS | 750 | 30% of target |
| 751-1250 | EdgeTTS | 500 | 20%, split across all voice IDs |
| 1251-1625 | Google Cloud TTS | 375 | 15%, WaveNet voices |
| 1626-1875 | gTTS | 250 | 10% |
| 1876-2125 | Piper | 250 | 10%, if model exists |
| 2126-2250 | ElevenLabs | 125 | 5%, Tamil if supported |
| 2251-2375 | VITS | 125 | 5% |
| 2376-2500 | Bark | 125 | 5% |
| 2501-3000 | BUFFER | 500 | For failures/retries from any engine |

### Assignment Split (English — 2500 target + 500 buffer)

| Line Range | Engine | Count | Notes |
|---|---|---|---|
| 1-500 | EdgeTTS | 500 | 20%, 6+ voice IDs |
| 501-875 | MMS-TTS | 375 | 15% |
| 876-1250 | Kokoro | 375 | 15% |
| 1251-1500 | Parler | 250 | 10%, vary prompts |
| 1501-1750 | Google Cloud TTS | 250 | 10%, WaveNet + Neural2 |
| 1751-1875 | ElevenLabs | 125 | 5% |
| 1876-2000 | VITS | 125 | 5% |
| 2001-2250 | gTTS | 250 | 10% |
| 2251-2375 | Bark | 125 | 5% |
| 2376-2500 | — | 125 | Extra buffer rows |
| 2501-3000 | BUFFER | 500 | For failures/retries |

### Assignment Split (Hindi — 2500 target + 500 buffer)

| Line Range | Engine | Count | Notes |
|---|---|---|---|
| 1-625 | MMS-TTS | 625 | 25% |
| 626-1125 | EdgeTTS | 500 | 20%, 4+ Hindi voices |
| 1126-1500 | Google Cloud TTS | 375 | 15% |
| 1501-1750 | Kokoro | 250 | 10%, test quality first |
| 1751-2000 | Piper | 250 | 10% |
| 2001-2250 | gTTS | 250 | 10% |
| 2251-2375 | ElevenLabs | 125 | 5% |
| 2376-2500 | Bark | 125 | 5% |
| 2501-3000 | BUFFER | 500 | For failures/retries |

### Assignment Split (Telugu & Malayalam — 2500 target + 500 buffer each)

No ElevenLabs support. MMS gets extra 5%.

| Line Range | Engine | Count | Notes |
|---|---|---|---|
| 1-875 | MMS-TTS | 875 | 35% |
| 876-1375 | EdgeTTS | 500 | 20% |
| 1376-1750 | Google Cloud TTS | 375 | 15% |
| 1751-2000 | gTTS | 250 | 10% |
| 2001-2250 | Piper | 250 | 10% |
| 2251-2375 | VITS | 125 | 5% |
| 2376-2500 | Bark | 125 | 5% |
| 2501-3000 | BUFFER | 500 | For failures/retries |

---

## 5. Assignment CSV Format

Each device reads its engine's rows from this CSV and generates audio.

```csv
line_num,text,engine,voice_id,rate,pitch
1,"தமிழ் உரை இங்கே",mms-tts,tam,1.0,0
2,"மற்றொரு வாக்கியம்",mms-tts,tam,1.0,0
751,"வேறு உரை",edge-tts,ta-IN-PallaviNeural,+5%,+2Hz
752,"இன்னொரு உரை",edge-tts,ta-IN-ValluvarNeural,-10%,-3Hz
1251,"இது கூகுள் உரை",gcloud-tts,ta-IN-Wavenet-A,0.95,-1.0
```

**Columns:**
| Column | Description |
|---|---|
| `line_num` | Line number from the .txt file (for traceability) |
| `text` | The sentence to synthesize |
| `engine` | TTS engine to use |
| `voice_id` | Specific voice/model for that engine |
| `rate` | Speaking rate variation (format depends on engine) |
| `pitch` | Pitch variation (format depends on engine) |

---

## 6. Voice ID Round-Robin (Within Each Engine)

For engines with multiple voices, cycle through them evenly:

### EdgeTTS Voice Assignment

```python
# Tamil: 2 voices, 500 samples → 250 each
tamil_voices = ['ta-IN-PallaviNeural', 'ta-IN-ValluvarNeural']

# Hindi: 4 voices, 500 samples → 125 each
hindi_voices = ['hi-IN-SwaraNeural', 'hi-IN-MadhurNeural',
                'hi-IN-AnanyaNeural', 'hi-IN-AaravNeural']

# Telugu: 2 voices, 500 samples → 250 each
telugu_voices = ['te-IN-ShrutiNeural', 'te-IN-MohanNeural']

# Malayalam: 2 voices, 500 samples → 250 each
malayalam_voices = ['ml-IN-SobhanaNeural', 'ml-IN-MidhunNeural']

# English: 6 voices, 500 samples → ~83 each
english_voices = ['en-US-JennyNeural', 'en-US-GuyNeural',
                  'en-IN-NeerjaNeural', 'en-IN-PrabhatNeural',
                  'en-GB-SoniaNeural', 'en-US-AriaNeural']

# Round-robin assignment
for i, text in enumerate(engine_texts):
    voice = voices[i % len(voices)]
```

### Rate & Pitch Randomization

```python
import random

def random_edge_params():
    rate = random.choice(['-15%', '-10%', '-5%', '+0%', '+5%', '+10%', '+15%'])
    pitch = random.choice(['-5Hz', '-3Hz', '-1Hz', '+0Hz', '+1Hz', '+3Hz', '+5Hz'])
    return rate, pitch

def random_gcloud_params():
    rate = round(random.uniform(0.85, 1.15), 2)
    pitch = round(random.uniform(-2.0, 2.0), 1)
    return rate, pitch
```

---

## 7. Notebook Execution Plan

```
Notebook: 01_prepare_texts.ipynb

Cell 1: Install & Mount
    pip install datasets huggingface_hub
    from google.colab import drive
    drive.mount('/content/drive')

Cell 2: Download AI4Bharat Data (Indian Languages)
    from datasets import load_dataset
    tamil_ds = load_dataset("ai4bharat/IndicCorp", "ta")
    hindi_ds = load_dataset("ai4bharat/IndicCorp", "hi")
    telugu_ds = load_dataset("ai4bharat/IndicCorp", "te")
    malayalam_ds = load_dataset("ai4bharat/IndicCorp", "ml")

Cell 3: Download English Data
    english_ds = load_dataset("librispeech_asr", "clean", split="train.360")
    # Extract text column from each sample

Cell 4: Filter All Languages
    for each language:
        Apply is_valid_sentence()
        Shuffle randomly (seed=42 for reproducibility)
        Take first 3000 valid sentences

Cell 5: Save .txt Files
    for lang, sentences in all_languages.items():
        with open(f"texts/{lang}.txt", "w", encoding="utf-8") as f:
            for s in sentences:
                f.write(s.strip() + "\n")

Cell 6: Create Assignment CSVs
    for each language:
        Read .txt file
        Split lines across engines per distribution table
        Assign voice IDs (round-robin)
        Randomize rate/pitch within allowed ranges
        Save as assignments/{lang}_assignments.csv

Cell 7: Verification
    Print counts: sentences per engine per language
    Print 3 sample sentences per language
    Check no text duplicates across engine assignments
    Check all lines assigned (no gaps)
    Print total: should be 15,000 sentences (3000 × 5 langs)
```

---

## 8. File Flow Summary

```
AI4Bharat IndicCorp / LibriSpeech
        │
        ▼
  Download via HuggingFace datasets library
        │
        ▼
  Filter (10-150 chars, valid script, no junk, 3+ words)
        │
        ▼
  Shuffle + take 3000 per language
        │
        ▼
  texts/{language}.txt  (3000 lines each, one sentence per line)
        │
        ▼
  Split across engines (NO text overlap between engines)
  Assign voice IDs (round-robin)
  Randomize rate/pitch per engine rules
        │
        ▼
  assignments/{language}_assignments.csv
        │
        ▼
  Each device reads its engine's rows from CSV → generates audio
        │
        ▼
  Post-processing pipeline (see POST_PROCESSING.md)
```

---

## 9. Estimated Time

| Step | Time |
|---|---|
| Download datasets | 10-15 min |
| Filter + clean | 5 min |
| Save .txt files | < 1 min |
| Create assignment CSVs | 5 min |
| Verification | 5 min |
| **Total** | **~30 min** |
