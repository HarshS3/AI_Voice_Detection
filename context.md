# AI Voice Detector — Full Project Context

## Project Overview

Building an AI-Generated Voice Detection system for a hackathon. The system is a REST API that accepts a Base64-encoded MP3 voice sample in one of 5 languages (Tamil, English, Hindi, Malayalam, Telugu) and classifies it as **AI_GENERATED** or **HUMAN** with a confidence score.

---

## Architecture


- **Model**: `facebook/wav2vec2-xls-r-300m` (frozen CNN + first 18 transformer layers, fine-tune last 6) + LCNN backend
- **Backup**: XLS-R + MLP
- **Deployment**: FastAPI on HuggingFace Spaces (Docker SDK)
- **Endpoint**: `POST /api/voice-detection`, auth via `x-api-key` header
- **Training**: Google Colab T4 GPU, AdamW lr=2e-5, batch 8 with grad accum 4, 10 epochs, FP16

---

## Dataset Strategy

- **Target**: 2,500 AI samples per language × 5 languages = 12,500 AI total
- **Text sources**: AI4Bharat IndicVoices (Indian langs, conversational transcripts) + LibriSpeech (English, audiobook transcripts) + Wikipedia (gap fill)
- **Text filter**: Min 5 words, 25-150 chars, script validation per language, no URLs/excessive digits/repetition
- **Human samples**: CommonVoice, MUCS, OpenSLR (to be collected separately)
- **Compression**: 20-25% applied to BOTH classes to prevent shortcut learning

---

## TTS Engine Distribution (from DISTRIBUTION config in Cell 3)

### English
| Engine | % | Count |
|--------|---|-------|
| EdgeTTS | 20% | 500 |
| MMS-TTS | 15% | 375 |
| Kokoro | 15% | 375 |
| Parler | 10% | 250 |
| gcloud_tts | 10% | 250 |
| gTTS | 10% | 250 |
| ElevenLabs | 5% | 125 |
| VITS | 5% | 125 |
| Bark | 5% | 125 |

### Hindi
| Engine | % | Count |
|--------|---|-------|
| MMS-TTS | 25% | 625 |
| EdgeTTS | 20% | 500 |
| gcloud_tts | 15% | 375 |
| Kokoro | 10% | 250 |
| Piper | 10% | 250 |
| gTTS | 10% | 250 |
| ElevenLabs | 5% | 125 |
| Bark | 5% | 125 |

### Tamil
| Engine | % | Count |
|--------|---|-------|
| MMS-TTS | 30% | 750 |
| EdgeTTS | 20% | 500 |
| gcloud_tts | 15% | 375 |
| gTTS | 10% | 250 |
| Piper | 10% | 250 |
| ElevenLabs | 5% | 125 |
| VITS | 5% | 125 |
| Bark | 5% | 125 |

### Telugu & Malayalam
| Engine | % | Count |
|--------|---|-------|
| MMS-TTS | 35% | 875 |
| EdgeTTS | 20% | 500 |
| gcloud_tts | 15% | 375 |
| gTTS | 10% | 250 |
| Piper | 10% | 250 |
| VITS | 5% | 125 |
| Bark | 5% | 125 |

---

## Current Generation Progress

### Completed Engines
| Engine | Samples | Status |
|--------|---------|--------|
| **EdgeTTS** | 2250/2500 | ✅ Done — 250 Hindi failures (bad text encoding) |
| **gTTS** | 1250/1250 | ✅ Done — zero failures |
| **MMS-TTS** | 3500/3500 | ✅ Done — zero failures, all 5 languages |
| **Kokoro** | 375/375 | ✅ Done — English only, zero failures |
| **Total generated** | **~7375** | |

### Skipped / Failed Engines
| Engine | Reason | Gap |
|--------|--------|-----|
| **Google Cloud TTS** | No credentials — should not have been included | ~1625 samples |
| **Piper** | No Indian language models available, Hindi download failed | ~1000 samples |
| **ElevenLabs** | Free tier = ~15 samples, meaningless | ~375 samples |
| **VITS** | Redundant with MMS-TTS (same architecture) | ~375 samples |
| **Bark** | Very slow (30-60s/sample), poor Indian language quality | ~625 samples |

### Pending
| Engine | Status | Samples |
|--------|--------|---------|
| **Parler** | Install fix needed (`git+https://github.com/huggingface/parler-tts.git`) | 250 (English only) |

### Gap by Language
| Language | Target | Generated | Gap |
|----------|--------|-----------|-----|
| Tamil | 2500 | ~1500 (500 edge + 250 gtts + 750 mms) | ~1000 |
| Hindi | 2500 | ~1125 (250 edge + 250 gtts + 625 mms) | ~1375 |
| Telugu | 2500 | ~1625 (500 edge + 250 gtts + 875 mms) | ~875 |
| Malayalam | 2500 | ~1625 (500 edge + 250 gtts + 875 mms) | ~875 |
| English | 2500 | ~1500 (500 edge + 250 gtts + 375 mms + 375 kokoro) | ~1000 |
| **TOTAL** | **12500** | **~7375** | **~5125** |

### Plan to Fill Gaps
After Parler finishes (250 English), remaining ~4875 samples will be redistributed to **EdgeTTS + gTTS** via a gap-fill cell that takes ungenerated assignment rows and re-runs them through working engines.

---

## Colab Setup & Issues Encountered

### Account Setup
- **Account 1 (5GB Drive)**: Successfully ran Cells 1-10 (text prep + assignments). AI4Bharat IndicVoices worked with HF token. Has the `texts/` and `assignments/` folders.
- **Account 2 (1TB Drive)**: Running actual TTS generation. Had HF token issues (old token cached, couldn't be overwritten). Using shared Drive or copied files from Account 1.

### Issues & Resolutions
1. **AI4Bharat IndicCorp**: Removed from HuggingFace Hub. Switched to IndicVoices (Account 1) and Wikipedia (Account 2).
2. **HF Token stuck**: Colab's built-in HF integration cached old token in `~/.cache/huggingface/token`. Even after restart, old token persisted. Workaround: used no-auth datasets (Wikipedia).
3. **OSCAR gated**: OSCAR-2301 also requires gated access. Fell back to Wikipedia.
4. **Wikipedia loading script**: Old `wikipedia` dataset ID deprecated. Fixed with `wikimedia/wikipedia` and removed `trust_remote_code=True`.
5. **Short sentences**: Original filter (3 words, 10 chars) let through sentences producing <4s audio. Tightened to 5 words, 25 chars. Required re-downloading ~500-660 sentences for Tamil/Hindi.
6. **Parler install**: `pip install parler-tts` fails due to `SlidingWindowCache` import. Fix: install from git `pip install -q git+https://github.com/huggingface/parler-tts.git`.
7. **Google Cloud TTS**: Included in distribution without confirming credentials. Must be skipped — gap filled later.
8. **Piper**: No ONNX models for Tamil/Telugu/Malayalam. Hindi model download URL wrong. Skipped entirely.
9. **EdgeTTS Hindi failures**: 250/500 Hindi samples failed with "No audio was received" — likely problematic Unicode characters in text.

---

## Notebook Structure (dataset_generation.ipynb)

### Section 1: Setup (Cells 1-3)
- Cell 1: Install dependencies (pip + apt)
- Cell 2: Mount Google Drive, create folder structure
- Cell 3: Configuration — DISTRIBUTION, EDGE_VOICES, MMS_MODELS, GTTS_LANG_CODES

### Section 2: Text Prep (Cells 4-8)
- Cell 4: `is_valid_sentence()` filter (5+ words, 25-150 chars, script validation)
- Cell 5: Download Indian language texts (AI4Bharat IndicVoices / Wikipedia)
- Cell 6: Fallback — CommonVoice if primary failed
- Cell 7: Download English texts (LibriSpeech + CommonVoice fallback)
- Cell 8: Shuffle, save .txt files

### Section 3: Assignments (Cells 9-10)
- Cell 9: Create assignment CSVs — splits sentences across engines with voice IDs, rate/pitch randomization
- Cell 10: Verify assignments — no overlaps, correct counts

### Section 4: TTS Generation (Cells 11-27)
- Cell 11: Helper functions — `load_assignments()`, `get_output_path()`, `count_existing()`
- Cell 12: EdgeTTS (CPU, async, resume support)
- Cell 13: nest_asyncio install
- Cell 14: gTTS (CPU, rate limiting)
- Cell 15: MMS-TTS (GPU, one language at a time, torch.cuda.empty_cache)
- Cell 16: Google Cloud TTS (SKIP — no credentials)
- Cell 17: VITS (GPU, SKIP — redundant with MMS)
- Cell 18: Bark (GPU, SKIP — slow, bad Indian quality)
- Cell 19: Kokoro (GPU, English only, speed 0.8-1.2x)
- Cell 20: Parler (GPU, English only, prompt-based voice descriptions)
- Cell 21: Piper (CPU, SKIP — no Indian models)
- Cell 22: ElevenLabs (API, SKIP — free tier too limited)

### Section 5: Audit & QC (Cells 23-27)
- Cell 23: Audit — count files per engine per language
- Cell 24: Quality Check — detect corrupt/silent/too-short (<4s) files
- Cell 25: Master metadata CSV (`ai_samples_metadata.csv`)
- Cell 26: Visualization — bar charts + duration histogram
- Cell 27: Summary markdown

---

## File Structure on Google Drive
