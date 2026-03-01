

Let me check what's already written in your approach docs to avoid repeating and to build on it.  

Read [](file:///d%3A/Projects/ai_phone/ai_voice_detector/APPROACH.md#1-1), lines 1 to 100

Read [](file:///d%3A/Projects/ai_phone/ai_voice_detector/POST_PROCESSING.md#1-1), lines 1 to 100

Read [](file:///d%3A/Projects/ai_phone/ai_voice_detector/APPROACH.md#100-100), lines 100 to 300

Read [](file:///d%3A/Projects/ai_phone/ai_voice_detector/POST_PROCESSING.md#100-100), lines 100 to 301

Read [](file:///d%3A/Projects/ai_phone/ai_voice_detector/APPROACH.md#300-300), lines 300 to 603

Now I have the full picture of what's already documented. Let me give you the concrete end-to-end plan.

---

Here's the complete pipeline from "audio generated" to "model predicting on competition day":

## Phase 1: Post-Processing (~1-2 hours in Colab)

Already planned in your POST_PROCESSING.md. Create a single notebook `post_processing.ipynb`:

```python
# ============================================================
# POST-PROCESSING NOTEBOOK
# Input:  ai_generated/ folder with raw TTS audio
# Output: processed/ folder with clean, augmented, split data
# ============================================================

# Cell 1: Setup
!pip install -q librosa soundfile pydub pyroomacoustics audiomentations tqdm

import os, random, shutil, json
import numpy as np
import librosa, soundfile as sf
from pydub import AudioSegment
from scipy.signal import butter, sosfilt
from tqdm import tqdm
from pathlib import Path
import io

BASE = "/content/drive/MyDrive/ai_voice_dataset"
AI_DIR = f"{BASE}/ai_generated"
HUMAN_DIR = f"{BASE}/human_samples"       # you'll populate this
PROCESSED_DIR = f"{BASE}/processed"
os.makedirs(f"{PROCESSED_DIR}/ai", exist_ok=True)
os.makedirs(f"{PROCESSED_DIR}/human", exist_ok=True)
```

```python
# Cell 2: Core processing functions

def load_and_convert(path):
    """Load any audio file → 16kHz mono numpy array"""
    try:
        if path.endswith('.mp3'):
            audio = AudioSegment.from_mp3(path)
            audio = audio.set_frame_rate(16000).set_channels(1)
            samples = np.array(audio.get_array_of_samples(), dtype=np.float32) / 32768.0
            return samples, 16000
        else:
            audio, sr = librosa.load(path, sr=16000, mono=True)
            return audio, sr
    except Exception as e:
        print(f"  Failed to load {path}: {e}")
        return None, None

def trim_silence(audio, sr=16000, top_db=20):
    """Trim leading/trailing silence"""
    trimmed, _ = librosa.effects.trim(audio, top_db=top_db)
    return trimmed

def segment_audio(audio, sr=16000, chunk_sec=5.0, overlap_sec=0.5, min_sec=1.0):
    """Segment long audio into chunks, pad short audio"""
    duration = len(audio) / sr
    if duration < min_sec:
        return []  # discard
    if duration <= chunk_sec:
        # Pad to chunk_sec
        target_len = int(chunk_sec * sr)
        padded = np.zeros(target_len)
        padded[:len(audio)] = audio
        return [padded]
    # Segment
    chunk_len = int(chunk_sec * sr)
    hop = int((chunk_sec - overlap_sec) * sr)
    chunks = []
    for start in range(0, len(audio) - chunk_len + 1, hop):
        chunks.append(audio[start:start + chunk_len])
    return chunks

def mp3_compress(audio, sr=16000, bitrate='96k'):
    """MP3 encode/decode round-trip"""
    audio_int16 = (audio * 32767).astype(np.int16)
    seg = AudioSegment(audio_int16.tobytes(), frame_rate=sr, sample_width=2, channels=1)
    buf = io.BytesIO()
    seg.export(buf, format='mp3', bitrate=bitrate)
    buf.seek(0)
    compressed = AudioSegment.from_mp3(buf)
    compressed = compressed.set_frame_rate(sr).set_channels(1)
    return np.array(compressed.get_array_of_samples(), dtype=np.float32) / 32768.0

def resample_chain(audio, sr=16000):
    """16k → 8k → 16k lossy round-trip"""
    down = librosa.resample(audio, orig_sr=sr, target_sr=8000)
    return librosa.resample(down, orig_sr=8000, target_sr=sr)

def telephone_filter(audio, sr=16000):
    """Bandpass 300-3400 Hz"""
    sos = butter(5, [300, 3400], btype='bandpass', fs=sr, output='sos')
    return sosfilt(sos, audio).astype(np.float32)

def volume_jitter_and_normalize(audio):
    """Random volume scale then normalize to [-1, 1]"""
    scale = np.random.uniform(0.5, 1.0)
    audio = audio * scale
    mx = np.max(np.abs(audio))
    if mx > 0:
        audio = audio / mx
    return audio

def add_noise(signal, noise, snr_db):
    """Mix noise at target SNR"""
    sig_power = np.mean(signal ** 2) + 1e-10
    noise_power = np.mean(noise ** 2) + 1e-10
    target = sig_power / (10 ** (snr_db / 10))
    scale = np.sqrt(target / noise_power)
    mixed = signal + scale * noise[:len(signal)]
    return mixed
```

```python
# Cell 3: Process all AI samples

def process_file(path, label, out_dir, noise_clips=None, file_counter=[0]):
    """Process one audio file → one or more 5s chunks in out_dir"""
    audio, sr = load_and_convert(path)
    if audio is None:
        return 0

    audio = trim_silence(audio, sr)
    chunks = segment_audio(audio, sr)
    if not chunks:
        return 0

    saved = 0
    for chunk in chunks:
        # Augmentations (probabilistic)
        r = random.random()

        # MP3 compression: 20-25% of all samples
        if r < 0.25:
            bitrate = random.choice(['64k', '96k', '128k'])
            chunk = mp3_compress(chunk, sr, bitrate)

        # Resample chain: 15-20%
        if random.random() < 0.18:
            chunk = resample_chain(chunk, sr)

        # Telephone filter: 10-15%
        if random.random() < 0.12:
            chunk = telephone_filter(chunk, sr)

        # HUMAN ONLY augmentations
        if label == 'human':
            # Background noise: 20-30%
            if random.random() < 0.25 and noise_clips:
                noise = random.choice(noise_clips)
                if len(noise) >= len(chunk):
                    snr = random.uniform(10, 25)
                    chunk = add_noise(chunk, noise[:len(chunk)], snr)

            # Room reverb: 15-20% (simplified convolution)
            if random.random() < 0.17:
                try:
                    import pyroomacoustics as pra
                    room = pra.ShoeBox([random.uniform(3,6), random.uniform(3,6), 3],
                                       fs=sr, materials=pra.Material(0.3), max_order=10)
                    room.add_source([2, 2.5, 1.5], signal=chunk)
                    room.add_microphone([2.5, 3, 1.5])
                    room.simulate()
                    chunk = room.mic_signals[0][:len(chunk)]
                except:
                    pass

        # Always: volume jitter + normalize
        chunk = volume_jitter_and_normalize(chunk)

        # Ensure correct length
        target_len = int(5.0 * sr)
        if len(chunk) < target_len:
            padded = np.zeros(target_len)
            padded[:len(chunk)] = chunk
            chunk = padded
        elif len(chunk) > target_len:
            chunk = chunk[:target_len]

        # Save
        lang = Path(path).parent.name
        engine = Path(path).parent.parent.name if label == 'ai' else 'human'
        file_counter[0] += 1
        fname = f"{label}_{lang}_{engine}_{file_counter[0]:06d}.wav"
        sf.write(os.path.join(out_dir, fname), chunk, sr)
        saved += 1

    return saved

# Process AI samples
print("Processing AI samples...")
ai_total = 0
for engine_dir in tqdm(sorted(os.listdir(AI_DIR))):
    engine_path = os.path.join(AI_DIR, engine_dir)
    if not os.path.isdir(engine_path):
        continue
    for lang_dir in sorted(os.listdir(engine_path)):
        lang_path = os.path.join(engine_path, lang_dir)
        if not os.path.isdir(lang_path):
            continue
        files = [os.path.join(lang_path, f) for f in os.listdir(lang_path)
                 if f.endswith(('.wav', '.mp3'))]
        for fpath in tqdm(files, desc=f"{engine_dir}/{lang_dir}", leave=False):
            ai_total += process_file(fpath, 'ai', f"{PROCESSED_DIR}/ai")

print(f"\n✅ AI: {ai_total} processed chunks saved")
```

```python
# Cell 4: Process Human samples (same structure — add noise/reverb augmentation)
# Similar loop over HUMAN_DIR
```

## Phase 2: Human Samples Collection (~1 hour)

```python
# Cell: Download human voice samples from CommonVoice & OpenSLR

from datasets import load_dataset

LANGUAGES = {
    'tamil': {'cv': 'ta', 'openslr': [65]},
    'hindi': {'cv': 'hi', 'openslr': [104]},
    'telugu': {'cv': 'te', 'openslr': [66]},
    'malayalam': {'cv': 'ml', 'openslr': [63]},
    'english': {'cv': 'en', 'openslr': [12]},
}

TARGET_PER_LANG = 2500

for lang, cfg in LANGUAGES.items():
    out_dir = f"{BASE}/human_samples/{lang}"
    os.makedirs(out_dir, exist_ok=True)

    # CommonVoice (primary source — needs HF token for gated dataset)
    try:
        ds = load_dataset("mozilla-foundation/common_voice_16_1",
                          cfg['cv'], split="train", streaming=True,
                          token="YOUR_HF_TOKEN")
        count = 0
        for sample in ds:
            if count >= TARGET_PER_LANG:
                break
            audio = sample['audio']['array']
            sr = sample['audio']['sampling_rate']
            # Resample to 16kHz
            if sr != 16000:
                audio = librosa.resample(audio, orig_sr=sr, target_sr=16000)
            duration = len(audio) / 16000
            if 1.0 < duration < 15.0:  # reasonable length
                sf.write(f"{out_dir}/cv_{count:05d}.wav", audio, 16000)
                count += 1
        print(f"{lang}: {count} from CommonVoice")
    except Exception as e:
        print(f"{lang} CommonVoice failed: {e}")
```

## Phase 3: Create Train/Val/Test Splits

```python
# Cell: Stratified split

import pandas as pd
from sklearn.model_selection import train_test_split

# Build metadata from processed/ folder
rows = []
for label in ['ai', 'human']:
    d = f"{PROCESSED_DIR}/{label}"
    for fname in os.listdir(d):
        if not fname.endswith('.wav'):
            continue
        parts = fname.replace('.wav', '').split('_')
        # label_lang_engine_000001
        lang = parts[1]
        engine = parts[2]
        rows.append({
            'path': os.path.join(d, fname),
            'label': 0 if label == 'human' else 1,
            'language': lang,
            'engine': engine
        })

df = pd.DataFrame(rows)
print(f"Total: {len(df)} samples")
print(df.groupby(['language', 'label']).size())

# Stratified split: 80/10/10
train_df, temp_df = train_test_split(df, test_size=0.2,
    stratify=df[['label', 'language']], random_state=42)
val_df, test_df = train_test_split(temp_df, test_size=0.5,
    stratify=temp_df[['label', 'language']], random_state=42)

print(f"Train: {len(train_df)}, Val: {len(val_df)}, Test: {len(test_df)}")
train_df.to_csv(f"{BASE}/train.csv", index=False)
val_df.to_csv(f"{BASE}/val.csv", index=False)
test_df.to_csv(f"{BASE}/test.csv", index=False)
```

## Phase 4: Model Training (~4-6 hours on T4)

This is the core. **XLS-R + LCNN** as primary, **XLS-R + MLP** as backup.

```python
# ============================================================
# TRAINING NOTEBOOK: XLS-R + LCNN
# ============================================================

# Cell 1: Installs
!pip install -q transformers accelerate datasets evaluate scikit-learn

import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.utils.data import Dataset, DataLoader
from transformers import Wav2Vec2Model, Wav2Vec2FeatureExtractor
import librosa, soundfile as sf, numpy as np, pandas as pd
from tqdm import tqdm
from pathlib import Path
```

```python
# Cell 2: Dataset class

class VoiceDataset(Dataset):
    def __init__(self, csv_path, max_len=80000):  # 5s @ 16kHz
        self.df = pd.read_csv(csv_path)
        self.max_len = max_len

    def __len__(self):
        return len(self.df)

    def __getitem__(self, idx):
        row = self.df.iloc[idx]
        audio, sr = librosa.load(row['path'], sr=16000, mono=True)

        # Pad/truncate to max_len
        if len(audio) > self.max_len:
            audio = audio[:self.max_len]
        elif len(audio) < self.max_len:
            audio = np.pad(audio, (0, self.max_len - len(audio)))

        return {
            'input_values': torch.tensor(audio, dtype=torch.float32),
            'label': torch.tensor(row['label'], dtype=torch.long),
            'language': row['language']
        }
```

```python
# Cell 3: LCNN Backend

class MaxFeatureMap(nn.Module):
    """MFM activation — takes max of two competing feature maps"""
    def forward(self, x):
        # x: (B, 2C, T) → (B, C, T) by taking element-wise max of two halves
        c = x.shape[1] // 2
        return torch.max(x[:, :c, :], x[:, c:, :])

class LCNN(nn.Module):
    """Light CNN backend for artifact detection"""
    def __init__(self, input_dim=768, num_classes=2):
        super().__init__()

        # Project XLS-R 768-dim → 1D conv input
        self.proj = nn.Conv1d(input_dim, 128, 1)

        # 5 conv blocks with MFM
        self.blocks = nn.Sequential(
            # Block 1: 128 → 128 (64 after MFM)
            nn.Conv1d(128, 128, 3, padding=1),
            nn.BatchNorm1d(128),
            MaxFeatureMap(),  # → 64

            # Block 2: 64 → 128 (64 after MFM)
            nn.Conv1d(64, 128, 3, padding=1),
            nn.BatchNorm1d(128),
            MaxFeatureMap(),  # → 64

            # Block 3: 64 → 128 (64 after MFM)
            nn.Conv1d(64, 128, 3, padding=1),
            nn.BatchNorm1d(128),
            MaxFeatureMap(),  # → 64

            # Block 4: 64 → 64 (32 after MFM)
            nn.Conv1d(64, 64, 3, padding=1),
            nn.BatchNorm1d(64),
            MaxFeatureMap(),  # → 32

            # Block 5: 32 → 64 (32 after MFM)
            nn.Conv1d(32, 64, 3, padding=1),
            nn.BatchNorm1d(64),
            MaxFeatureMap(),  # → 32
        )

        # Classification head
        self.classifier = nn.Sequential(
            nn.AdaptiveAvgPool1d(1),  # (B, 32, T) → (B, 32, 1)
            nn.Flatten(),
            nn.Linear(32, 32),
            nn.ReLU(),
            nn.Dropout(0.3),
            nn.Linear(32, num_classes)
        )

    def forward(self, x):
        # x: (B, T, 768) from XLS-R
        x = x.transpose(1, 2)  # → (B, 768, T)
        x = self.proj(x)        # → (B, 128, T)
        x = self.blocks(x)      # → (B, 32, T)
        x = self.classifier(x)  # → (B, 2)
        return x
```

```python
# Cell 4: Full model — XLS-R + LCNN

class XLSRWithLCNN(nn.Module):
    def __init__(self, freeze_layers=18):
        super().__init__()

        # Load pretrained XLS-R
        self.xlsr = Wav2Vec2Model.from_pretrained("facebook/wav2vec2-xls-r-300m")

        # Freeze CNN feature extractor entirely
        for param in self.xlsr.feature_extractor.parameters():
            param.requires_grad = False

        # Freeze first N transformer layers
        for i, layer in enumerate(self.xlsr.encoder.layers):
            if i < freeze_layers:
                for param in layer.parameters():
                    param.requires_grad = False

        # LCNN backend
        self.lcnn = LCNN(input_dim=768, num_classes=2)

    def forward(self, input_values, attention_mask=None):
        # XLS-R forward — get hidden states from last layer
        outputs = self.xlsr(input_values, attention_mask=attention_mask)
        hidden = outputs.last_hidden_state  # (B, T, 768)

        # LCNN classification
        logits = self.lcnn(hidden)  # (B, 2)
        return logits
```

```python
# Cell 5: MLP Backup model (simpler, guaranteed to work)

class XLSRWithMLP(nn.Module):
    def __init__(self, freeze_layers=18):
        super().__init__()

        self.xlsr = Wav2Vec2Model.from_pretrained("facebook/wav2vec2-xls-r-300m")

        # Same freezing
        for param in self.xlsr.feature_extractor.parameters():
            param.requires_grad = False
        for i, layer in enumerate(self.xlsr.encoder.layers):
            if i < freeze_layers:
                for param in layer.parameters():
                    param.requires_grad = False

        # Attentive pooling
        self.attention = nn.Sequential(
            nn.Linear(768, 128),
            nn.Tanh(),
            nn.Linear(128, 1)
        )

        # MLP head
        self.classifier = nn.Sequential(
            nn.Linear(768, 256),
            nn.ReLU(),
            nn.Dropout(0.3),
            nn.Linear(256, 2)
        )

    def forward(self, input_values, attention_mask=None):
        outputs = self.xlsr(input_values, attention_mask=attention_mask)
        hidden = outputs.last_hidden_state  # (B, T, 768)

        # Attentive pooling
        attn_weights = self.attention(hidden)  # (B, T, 1)
        attn_weights = F.softmax(attn_weights, dim=1)
        pooled = (hidden * attn_weights).sum(dim=1)  # (B, 768)

        logits = self.classifier(pooled)  # (B, 2)
        return logits
```

```python
# Cell 6: Training loop

from torch.cuda.amp import autocast, GradScaler

def train_model(model, train_loader, val_loader, epochs=10, lr=2e-5, save_dir=None):
    device = torch.device('cuda' if torch.cuda.is_available() else 'cpu')
    model = model.to(device)

    # Only optimize unfrozen params
    params = [p for p in model.parameters() if p.requires_grad]
    print(f"Trainable params: {sum(p.numel() for p in params):,}")

    optimizer = torch.optim.AdamW(params, lr=lr, weight_decay=0.01)
    criterion = nn.CrossEntropyLoss(label_smoothing=0.1)
    scaler = GradScaler()

    # LR scheduler: linear warmup + cosine decay
    total_steps = epochs * len(train_loader)
    warmup_steps = int(0.1 * total_steps)
    scheduler = torch.optim.lr_scheduler.OneCycleLR(
        optimizer, max_lr=lr, total_steps=total_steps,
        pct_start=warmup_steps/total_steps, anneal_strategy='cos'
    )

    best_val_acc = 0
    patience_counter = 0
    grad_accum = 4

    for epoch in range(epochs):
        model.train()
        total_loss, correct, total = 0, 0, 0

        pbar = tqdm(train_loader, desc=f"Epoch {epoch+1}/{epochs}")
        optimizer.zero_grad()

        for step, batch in enumerate(pbar):
            input_values = batch['input_values'].to(device)
            labels = batch['label'].to(device)

            with autocast():
                logits = model(input_values)
                loss = criterion(logits, labels) / grad_accum

            scaler.scale(loss).backward()

            if (step + 1) % grad_accum == 0:
                scaler.unscale_(optimizer)
                torch.nn.utils.clip_grad_norm_(params, 1.0)
                scaler.step(optimizer)
                scaler.update()
                optimizer.zero_grad()
                scheduler.step()

            total_loss += loss.item() * grad_accum
            preds = logits.argmax(dim=-1)
            correct += (preds == labels).sum().item()
            total += labels.size(0)
            pbar.set_postfix(loss=f"{total_loss/(step+1):.4f}", acc=f"{correct/total:.3f}")

        # Validation
        val_acc, val_loss = evaluate(model, val_loader, criterion, device)
        print(f"  Val — loss: {val_loss:.4f}, acc: {val_acc:.4f}")

        # Save best
        if val_acc > best_val_acc:
            best_val_acc = val_acc
            patience_counter = 0
            if save_dir:
                os.makedirs(save_dir, exist_ok=True)
                torch.save(model.state_dict(), f"{save_dir}/best_model.pt")
                print(f"  💾 Saved best model (acc={val_acc:.4f})")
        else:
            patience_counter += 1
            if patience_counter >= 3:
                print(f"  ⛔ Early stopping at epoch {epoch+1}")
                break

    return model

@torch.no_grad()
def evaluate(model, loader, criterion, device):
    model.eval()
    total_loss, correct, total = 0, 0, 0
    for batch in loader:
        input_values = batch['input_values'].to(device)
        labels = batch['label'].to(device)
        with autocast():
            logits = model(input_values)
            loss = criterion(logits, labels)
        total_loss += loss.item()
        preds = logits.argmax(dim=-1)
        correct += (preds == labels).sum().item()
        total += labels.size(0)
    return correct / total, total_loss / len(loader)
```

```python
# Cell 7: Run training

BASE = "/content/drive/MyDrive/ai_voice_dataset"
SAVE_DIR = f"{BASE}/checkpoints/xlsr_lcnn"

# DataLoaders
train_ds = VoiceDataset(f"{BASE}/train.csv")
val_ds = VoiceDataset(f"{BASE}/val.csv")
train_loader = DataLoader(train_ds, batch_size=8, shuffle=True, num_workers=2)
val_loader = DataLoader(val_ds, batch_size=8, shuffle=False, num_workers=2)

print(f"Train: {len(train_ds)}, Val: {len(val_ds)}")

# Primary: XLS-R + LCNN
model = XLSRWithLCNN(freeze_layers=18)
model.xlsr.gradient_checkpointing_enable()  # save VRAM
model = train_model(model, train_loader, val_loader, epochs=10, lr=2e-5, save_dir=SAVE_DIR)
```

```python
# Cell 8: If LCNN struggles, train backup MLP
SAVE_DIR_MLP = f"{BASE}/checkpoints/xlsr_mlp"
model_mlp = XLSRWithMLP(freeze_layers=18)
model_mlp.xlsr.gradient_checkpointing_enable()
model_mlp = train_model(model_mlp, train_loader, val_loader, epochs=10, lr=2e-5, save_dir=SAVE_DIR_MLP)
```

## Phase 5: Evaluation & Per-Language Metrics

```python
# Cell: Full evaluation

from sklearn.metrics import classification_report, confusion_matrix

@torch.no_grad()
def full_eval(model, test_csv, device='cuda'):
    model.eval()
    ds = VoiceDataset(test_csv)
    loader = DataLoader(ds, batch_size=16, shuffle=False)

    all_preds, all_labels, all_langs, all_probs = [], [], [], []

    for batch in tqdm(loader, desc="Evaluating"):
        inputs = batch['input_values'].to(device)
        labels = batch['label']
        logits = model(inputs)
        probs = F.softmax(logits, dim=-1).cpu()

        all_preds.extend(logits.argmax(-1).cpu().tolist())
        all_labels.extend(labels.tolist())
        all_langs.extend(batch['language'])
        all_probs.extend(probs[:, 1].tolist())  # P(AI)

    # Overall
    print("=== OVERALL ===")
    print(classification_report(all_labels, all_preds, target_names=['HUMAN', 'AI']))

    # Per language
    for lang in ['tamil', 'hindi', 'telugu', 'malayalam', 'english']:
        idxs = [i for i, l in enumerate(all_langs) if l == lang]
        if not idxs:
            continue
        y_true = [all_labels[i] for i in idxs]
        y_pred = [all_preds[i] for i in idxs]
        print(f"\n=== {lang.upper()} ({len(idxs)} samples) ===")
        print(classification_report(y_true, y_pred, target_names=['HUMAN', 'AI']))

    return all_preds, all_labels, all_probs

preds, labels, probs = full_eval(model, f"{BASE}/test.csv")
```

## Phase 6: Export & Deploy to HuggingFace Spaces

```python
# Cell: Save model for deployment

EXPORT_DIR = f"{BASE}/deployment_model"
os.makedirs(EXPORT_DIR, exist_ok=True)

# Save state dict + architecture info
torch.save({
    'model_state_dict': model.state_dict(),
    'architecture': 'xlsr_lcnn',
    'freeze_layers': 18,
    'num_classes': 2,
}, f"{EXPORT_DIR}/model.pt")

# Save feature extractor config (needed for inference)
from transformers import Wav2Vec2FeatureExtractor
fe = Wav2Vec2FeatureExtractor.from_pretrained("facebook/wav2vec2-xls-r-300m")
fe.save_pretrained(EXPORT_DIR)

print(f"✅ Model exported to {EXPORT_DIR}")
```

Then your FastAPI `app.py` on HF Spaces loads this and runs inference as described in APPROACH.md.

---

## Timeline Summary

| Phase | Task | Time | GPU? |
|---|---|---|---|
| 1 | Post-processing + augmentation | 1-2 hrs | No |
| 2 | Download human samples (CommonVoice) | 1 hr | No |
| 3 | Create train/val/test splits | 10 min | No |
| 4 | Train XLS-R + LCNN | 4-6 hrs | T4 |
| 4b | Train XLS-R + MLP (backup) | 2-3 hrs | T4 |
| 5 | Evaluation + threshold tuning | 30 min | T4 |
| 6 | Export + deploy FastAPI to HF Spaces | 1-2 hrs | No |
| **Total** | | **~10-14 hrs** | |

The LCNN architecture is the key differentiator over a basic MLP — the Max Feature Map activation specifically learns to pick out subtle spectral artifacts that distinguish AI from human voice. If LCNN doesn't converge or overfits, the MLP backup is ready to swap in.