import warnings
warnings.filterwarnings("ignore")

import os
import json
import torch
import torch.nn as nn
import torch.nn.functional as F
import torchaudio
import librosa
import numpy as np
import tempfile
import shutil
import uuid
import base64 as b64
from fastapi import FastAPI, HTTPException, File, UploadFile, Header, Depends
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, validator
from typing import Optional
from transformers import Wav2Vec2Model

# Device configuration
DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")
print("Using device:", DEVICE)

# API Configuration (Hugging Face Space style - using environment variables)
API_KEY = os.getenv("API_KEY")  # Set API_KEY in HF Space secrets
if API_KEY:
    print("✓ API key loaded from environment variable")
else:
    print("⚠️  WARNING: API_KEY not set! Set API_KEY environment variable in HF Spaces.")

SUPPORTED_LANGUAGES = ["Tamil", "English", "Hindi", "Malayalam", "Telugu"]

# Audio processing - FIXED LENGTH
SAMPLE_RATE = 16000
TARGET_DURATION = 5.0  # Each window will be 5 seconds
MAX_AUDIO_DURATION = 60.0  # Maximum audio duration to process (60 seconds)
SLIDING_WINDOW_HOP = 2.5  # Hop size in seconds for sliding window (50% overlap)

# Normalization settings
NORM_TYPE = "peak"
RMS_TARGET = 0.1
SILENCE_THRESHOLD = 1e-4

# Audio validation settings
MIN_RMS_ENERGY = 0.005  # Minimum RMS to not be considered silent (more permissive)
MAX_SILENCE_RATIO = 0.9  # Max 90% of audio can be silent (more permissive)
MIN_SPEECH_PROB = 0.3  # Minimum speech-like characteristics
MAX_ZERO_CROSSING_RATE = 0.7  # Music/noise has higher ZCR (relaxed for female/children voices)
MIN_ZERO_CROSSING_RATE = 0.02  # Too low = likely not speech (relaxed for deep voices)
MAX_SPECTRAL_CENTROID = 5000  # Hz, above this is likely noise/music (relaxed for female speech)
MIN_SPECTRAL_CENTROID = 150  # Hz, below this is likely rumble/noise (relaxed)
MAX_CLIPPING_RATIO = 0.02  # Max 2% samples can be clipped (slightly more permissive)

# Preprocessing (denoise / filtering)
USE_DENOISE = False  # MUST match training config - model was trained with denoise OFF
DENOISE_N_FFT = 1024
DENOISE_HOP_LENGTH = 256
DENOISE_NOISE_PERCENTILE = 10
DENOISE_THRESHOLD_MULT = 1.5
DENOISE_ATTENUATION = 0.2

USE_BANDPASS = True
HIGHPASS_CUTOFF_HZ = 80.0
LOWPASS_CUTOFF_HZ = 7800.0

# XLS-R Model architecture settings
XLSR_HIDDEN_DIM = 1024  # XLS-R 300M hidden size
DROPOUT_P = 0.1

# Optimal threshold (will be loaded from file or use default)
OPTIMAL_THRESHOLD = 0.5

# Temperature for calibration
TEMPERATURE = 1.0


def _apply_bandpass_torch(wav_t: torch.Tensor, sr: int) -> torch.Tensor:
    """Bandpass filter to focus on speech band and reduce rumble/hiss."""
    if not USE_BANDPASS:
        return wav_t
    wav_t = torchaudio.functional.highpass_biquad(wav_t, sr, cutoff_freq=HIGHPASS_CUTOFF_HZ)
    wav_t = torchaudio.functional.lowpass_biquad(wav_t, sr, cutoff_freq=LOWPASS_CUTOFF_HZ)
    return wav_t


def _validate_audio_quality(wav_np: np.ndarray, sr: int) -> dict:
    """
    Validate audio quality and content. Returns dict with validation results.
    Raises ValueError if audio should be rejected.
    """
    if len(wav_np) == 0:
        raise ValueError("Audio is empty")
    
    # 1. Check for silence
    rms = np.sqrt(np.mean(wav_np ** 2))
    if rms < MIN_RMS_ENERGY:
        raise ValueError(f"Audio is too quiet (RMS: {rms:.6f}). Please provide clear audio.")
    
    # Check percentage of silent frames
    frame_length = int(0.02 * sr)  # 20ms frames
    hop_length = frame_length // 2
    frames = librosa.util.frame(wav_np, frame_length=frame_length, hop_length=hop_length)
    frame_rms = np.sqrt(np.mean(frames ** 2, axis=0))
    silence_ratio = np.sum(frame_rms < MIN_RMS_ENERGY * 0.5) / len(frame_rms)
    
    if silence_ratio > MAX_SILENCE_RATIO:
        raise ValueError(f"Audio contains {silence_ratio*100:.1f}% silence. Please provide clear speech.")
    
    # 2. Check for clipping (distortion)
    clipping_ratio = np.sum(np.abs(wav_np) > 0.99) / len(wav_np)
    if clipping_ratio > MAX_CLIPPING_RATIO:
        raise ValueError(f"Audio is clipped/distorted ({clipping_ratio*100:.1f}% samples). Please provide undistorted audio.")
    
    # 3. Check if audio is speech-like (not music/noise)
    # Use multiple indicators - only reject if multiple indicators suggest non-speech
    non_speech_indicators = 0
    
    # Zero Crossing Rate - speech has moderate ZCR, music/noise is higher
    zcr = np.mean(librosa.zero_crossings(wav_np))
    
    if zcr > MAX_ZERO_CROSSING_RATE:
        non_speech_indicators += 1
    
    if zcr < MIN_ZERO_CROSSING_RATE:
        non_speech_indicators += 1
    
    # Spectral Centroid - speech has centroid in specific range
    spectral_centroid = np.mean(librosa.feature.spectral_centroid(y=wav_np, sr=sr))
    
    if spectral_centroid > MAX_SPECTRAL_CENTROID:
        non_speech_indicators += 1
    
    if spectral_centroid < MIN_SPECTRAL_CENTROID:
        non_speech_indicators += 1
    
    # 4. Check spectral rolloff (energy distribution)
    rolloff = np.mean(librosa.feature.spectral_rolloff(y=wav_np, sr=sr, roll_percent=0.85))
    
    # Speech typically has rolloff between 2000-6000 Hz (but can vary widely)
    if rolloff > 10000:
        non_speech_indicators += 1
    
    if rolloff < 800:
        non_speech_indicators += 1
    
    # Only reject if 2 or more indicators suggest non-speech (more robust)
    if non_speech_indicators >= 2:
        raise ValueError(f"Audio does not appear to be clear speech (ZCR: {zcr:.3f}, Centroid: {spectral_centroid:.0f}Hz, Rolloff: {rolloff:.0f}Hz). Please provide speech-only audio.")
    
    # All checks passed
    return {
        "rms": float(rms),
        "silence_ratio": float(silence_ratio),
        "zero_crossing_rate": float(zcr),
        "spectral_centroid": float(spectral_centroid),
        "spectral_rolloff": float(rolloff),
        "clipping_ratio": float(clipping_ratio)
    }


def _denoise_spectral_gate_np(wav_np: np.ndarray, sr: int) -> np.ndarray:
    """Mild spectral gating denoise (keeps speech; reduces steady background noise)."""
    if not USE_DENOISE:
        return wav_np
    if wav_np.size == 0:
        return wav_np
    if not np.isfinite(wav_np).all():
        return wav_np

    stft = librosa.stft(wav_np, n_fft=DENOISE_N_FFT, hop_length=DENOISE_HOP_LENGTH)
    mag = np.abs(stft)
    phase = np.exp(1j * np.angle(stft))

    noise_floor = np.percentile(mag, DENOISE_NOISE_PERCENTILE, axis=1, keepdims=True)
    thresh = noise_floor * float(DENOISE_THRESHOLD_MULT)

    mask = (mag >= thresh).astype(np.float32)
    mag_d = mag * mask + mag * (1.0 - mask) * float(DENOISE_ATTENUATION)

    stft_d = mag_d * phase
    wav_out = librosa.istft(stft_d, hop_length=DENOISE_HOP_LENGTH, length=len(wav_np))
    return wav_out.astype(np.float32)


def _sniff_audio_ext(audio_bytes: bytes) -> str:
    """Best-effort format sniffing for base64/bytes inputs."""
    if not audio_bytes:
        return ".wav"
    head = audio_bytes[:64]
    if head.startswith(b"RIFF") and b"WAVE" in head:
        return ".wav"
    if head.startswith(b"ID3") or (len(head) >= 2 and head[0] == 0xFF and (head[1] & 0xE0) == 0xE0):
        return ".mp3"
    return ".mp3"


def _load_audio_any(audio_input, *, is_base64: bool, base64_format: str | None = None):
    """Load audio from a filepath or base64 string. Returns (wav_np, sr)."""
    if not is_base64:
        path = str(audio_input)
        try:
            wav, sr = librosa.load(path, sr=SAMPLE_RATE, mono=True)
            return wav, sr
        except Exception as e:
            if path.lower().endswith(".mp3") and shutil.which("ffmpeg") is None:
                raise ValueError(
                    "MP3 decoding failed and ffmpeg was not found."
                ) from e
            raise

    # base64 path
    try:
        audio_bytes = b64.b64decode(audio_input)
    except Exception as e:
        raise ValueError("Invalid base64 audio") from e

    ext = None
    if base64_format is not None:
        ext = ("." + base64_format.lower().lstrip("."))
    else:
        ext = _sniff_audio_ext(audio_bytes)

    tmp_dir = tempfile.gettempdir()
    tmp_path = os.path.join(tmp_dir, f"tmp_audio_{uuid.uuid4().hex}{ext}")
    try:
        with open(tmp_path, "wb") as f:
            f.write(audio_bytes)
        wav, sr = librosa.load(tmp_path, sr=SAMPLE_RATE, mono=True)
        return wav, sr
    except Exception as e:
        if ext == ".mp3" and shutil.which("ffmpeg") is None:
            raise ValueError(
                "Base64 MP3 decoding failed and ffmpeg was not found."
            ) from e
        raise ValueError(f"Error decoding base64 audio ({ext}): {str(e)}") from e
    finally:
        try:
            if os.path.exists(tmp_path):
                os.remove(tmp_path)
        except Exception:
            pass


# ============================================================
# XLS-R MODEL ARCHITECTURE (matches training notebook)
# ============================================================

class LinearHead(nn.Module):
    """Simple mean-pooling + linear. Matches training notebook."""
    def __init__(self, input_dim=1024, num_classes=2, dropout=0.1):
        super().__init__()
        self.norm = nn.LayerNorm(input_dim)
        self.dropout = nn.Dropout(dropout)
        self.fc = nn.Linear(input_dim, num_classes)
    
    def forward(self, x):
        """x: (B, T, D) → (B, num_classes)"""
        x = x.mean(dim=1)         # (B, D)
        x = self.norm(x)
        x = self.dropout(x)
        return self.fc(x)


class CNNPoolHead(nn.Module):
    """
    1D CNN + Attentive Statistics Pooling + Linear.
    Uses LayerNorm (NOT BatchNorm — unstable at batch 4).
    """
    def __init__(self, input_dim=1024, hidden_dim=256, num_classes=2, dropout=0.15):
        super().__init__()
        self.conv1 = nn.Conv1d(input_dim, hidden_dim, kernel_size=3, padding=1)
        self.norm1 = nn.LayerNorm(hidden_dim)
        self.conv2 = nn.Conv1d(hidden_dim, hidden_dim, kernel_size=3, padding=1)
        self.norm2 = nn.LayerNorm(hidden_dim)
        
        # Attentive statistics pooling
        self.attention = nn.Sequential(
            nn.Linear(hidden_dim, hidden_dim),
            nn.Tanh(),
            nn.Linear(hidden_dim, 1),
        )
        
        # Output: mean + std → 2 * hidden_dim
        self.dropout = nn.Dropout(dropout)
        self.fc = nn.Linear(hidden_dim * 2, num_classes)
    
    def forward(self, x):
        """x: (B, T, D) → (B, num_classes)"""
        # Conv expects (B, D, T)
        h = x.transpose(1, 2)                    # (B, D, T)
        h = self.conv1(h).transpose(1, 2)         # (B, T, hidden)
        h = F.gelu(self.norm1(h))
        h = h.transpose(1, 2)                     # (B, hidden, T)
        h = self.conv2(h).transpose(1, 2)         # (B, T, hidden)
        h = F.gelu(self.norm2(h))                  # (B, T, hidden)
        
        # Attentive statistics pooling
        attn_weights = self.attention(h)           # (B, T, 1)
        attn_weights = F.softmax(attn_weights, dim=1)  # (B, T, 1)
        
        # Weighted mean
        mean = (attn_weights * h).sum(dim=1)       # (B, hidden)
        
        # Weighted std with epsilon for numerical stability
        var = (attn_weights * (h - mean.unsqueeze(1)).pow(2)).sum(dim=1)  # (B, hidden)
        std = torch.sqrt(var + 1e-5)               # (B, hidden) — eps prevents NaN
        
        # Concat mean + std
        out = torch.cat([mean, std], dim=1)        # (B, hidden*2)
        out = self.dropout(out)
        return self.fc(out)


class AASISTHead(nn.Module):
    """
    Simplified AASIST-style graph attention head.
    Uses heterogeneous graph attention on temporal segments.
    """
    def __init__(self, input_dim=1024, hidden_dim=128, num_classes=2,
                 num_heads=4, num_segments=8, dropout=0.15):
        super().__init__()
        self.num_segments = num_segments
        
        # Project input
        self.proj = nn.Linear(input_dim, hidden_dim)
        self.norm = nn.LayerNorm(hidden_dim)
        
        # Graph attention (multi-head)
        self.num_heads = num_heads
        self.head_dim = hidden_dim // num_heads
        self.q = nn.Linear(hidden_dim, hidden_dim)
        self.k = nn.Linear(hidden_dim, hidden_dim)
        self.v = nn.Linear(hidden_dim, hidden_dim)
        
        self.out_proj = nn.Linear(hidden_dim, hidden_dim)
        self.dropout = nn.Dropout(dropout)
        
        # Classification
        self.fc = nn.Sequential(
            nn.Linear(hidden_dim, hidden_dim // 2),
            nn.GELU(),
            nn.Dropout(dropout),
            nn.Linear(hidden_dim // 2, num_classes),
        )
    
    def forward(self, x):
        """x: (B, T, D) → (B, num_classes)"""
        B, T, D = x.shape
        
        # Project to smaller hidden dim
        x = self.proj(x)  # (B, T, hidden)
        x = self.norm(x)
        
        # Segment pooling: split T into num_segments
        seg_len = T // self.num_segments
        if seg_len == 0:
            seg_len = 1
        segments = []
        for i in range(self.num_segments):
            start = i * seg_len
            end = min((i + 1) * seg_len, T)
            if start >= T:
                break
            seg = x[:, start:end, :].mean(dim=1)  # (B, hidden)
            segments.append(seg)
        
        if len(segments) == 0:
            segments = [x.mean(dim=1)]
        
        # Stack segments: (B, num_seg, hidden)
        node_feats = torch.stack(segments, dim=1)
        S = node_feats.shape[1]
        
        # Multi-head attention over segments
        q = self.q(node_feats).view(B, S, self.num_heads, self.head_dim).transpose(1, 2)
        k = self.k(node_feats).view(B, S, self.num_heads, self.head_dim).transpose(1, 2)
        v = self.v(node_feats).view(B, S, self.num_heads, self.head_dim).transpose(1, 2)
        
        # Scaled dot-product attention
        attn = torch.matmul(q, k.transpose(-2, -1)) / (self.head_dim ** 0.5)
        attn = F.softmax(attn, dim=-1)
        attn = self.dropout(attn)
        
        out = torch.matmul(attn, v)  # (B, heads, S, head_dim)
        out = out.transpose(1, 2).contiguous().view(B, S, -1)  # (B, S, hidden)
        out = self.out_proj(out)
        
        # Global pool over segments
        out = out.mean(dim=1)  # (B, hidden)
        
        return self.fc(out)


class XLSRDetector(nn.Module):
    """
    XLS-R 300M backbone + switchable classification head.
    Matches training notebook architecture exactly.
    """
    def __init__(self, model_name="facebook/wav2vec2-xls-r-300m", head_type="linear", dropout=0.1):
        super().__init__()
        
        # Load XLS-R backbone
        self.backbone = Wav2Vec2Model.from_pretrained(model_name)
        hidden_size = self.backbone.config.hidden_size  # 1024
        
        # Classification head (swappable: linear, cnn_pool, aasist)
        self.head_type = head_type
        if head_type == "linear":
            self.head = LinearHead(hidden_size, num_classes=2, dropout=dropout)
        elif head_type == "cnn_pool":
            self.head = CNNPoolHead(hidden_size, num_classes=2, dropout=dropout)
        elif head_type == "aasist":
            self.head = AASISTHead(hidden_size, num_classes=2, dropout=dropout)
        else:
            raise ValueError(f"Unknown head type: {head_type}")
    
    def forward(self, waveform):
        """
        waveform: (B, T_samples) raw audio at 16kHz
        Returns: logits (B, 2)
        """
        # XLS-R forward — outputs hidden states
        outputs = self.backbone(waveform, output_hidden_states=False)
        hidden = outputs.last_hidden_state  # (B, T_frames, 1024)
        
        # Classification head
        logits = self.head(hidden)
        
        return logits


# Initialize model
print("Loading XLS-R 300M model...")
model = XLSRDetector(
    model_name="facebook/wav2vec2-xls-r-300m",
    head_type="linear",  # Will be updated from checkpoint
    dropout=DROPOUT_P
)
model.to(DEVICE)
model.eval()

# Helper function to handle DataParallel state dict loading
def load_state_dict_flexible(model, state_dict):
    """Load state dict, handling DataParallel 'module.' prefix if present."""
    # Check if state dict has 'module.' prefix
    if any(k.startswith('module.') for k in state_dict.keys()):
        # Remove 'module.' prefix
        new_state_dict = {}
        for k, v in state_dict.items():
            new_key = k.replace('module.', '')
            new_state_dict[new_key] = v
        model.load_state_dict(new_state_dict)
    else:
        model.load_state_dict(state_dict)


# Load trained weights if available
MODEL_PATH = "voiceguard_xlsr.pt"
if os.path.exists(MODEL_PATH):
    print(f"Loading trained weights from {MODEL_PATH}")
    checkpoint = torch.load(MODEL_PATH, map_location=DEVICE, weights_only=False)
    
    # Update head type from checkpoint
    head_type = checkpoint.get('head_type', 'linear')
    if head_type != model.head_type:
        print(f"  Rebuilding model with head type: {head_type}")
        model = XLSRDetector(
            model_name="facebook/wav2vec2-xls-r-300m",
            head_type=head_type,
            dropout=DROPOUT_P
        ).to(DEVICE)
    
    load_state_dict_flexible(model, checkpoint['model_state_dict'])
    
    # Load temperature if available
    TEMPERATURE = checkpoint.get('temperature', 1.0)
    
    # Load optimal threshold if in checkpoint
    if 'best_eer' in checkpoint:
        print(f"  Best EER from training: {checkpoint['best_eer']:.4f}")
    
    print("Trained weights loaded successfully!")
    print(f"  Head type: {head_type}")
    print(f"  Temperature: {TEMPERATURE:.4f}")
else:
    print("Warning: No trained weights found. Using randomly initialized model.")

# Load optimal threshold if available in separate file
THRESHOLD_PATH = "optimal_threshold.txt"
if os.path.exists(THRESHOLD_PATH):
    with open(THRESHOLD_PATH, 'r') as f:
        OPTIMAL_THRESHOLD = float(f.read().strip())
    print(f"Loaded optimal threshold: {OPTIMAL_THRESHOLD:.4f}")
else:
    print(f"Using default threshold: {OPTIMAL_THRESHOLD:.4f}")

model.eval()
for param in model.parameters():
    param.requires_grad = False


def _extract_crop(wav: np.ndarray, target_length: int, crop_type: str = "center", seed: int = None) -> np.ndarray:
    """
    Extract a crop from audio.
    crop_type: 'center', 'random', 'start', 'end'
    """
    current_length = len(wav)
    
    if current_length <= target_length:
        # Pad with reflection instead of tiling (more natural)
        pad_length = target_length - current_length
        if pad_length > current_length:
            # If need to pad more than original length, tile first then pad
            repeats = (target_length // current_length) + 1
            wav = np.tile(wav, repeats)[:current_length]
            pad_length = target_length - current_length
        
        if pad_length > 0:
            wav = np.pad(wav, (0, pad_length), mode='reflect')
        return wav[:target_length]
    
    # Audio is longer than target
    if crop_type == "center":
        start = (current_length - target_length) // 2
    elif crop_type == "start":
        start = 0
    elif crop_type == "end":
        start = current_length - target_length
    elif crop_type == "random":
        if seed is not None:
            np.random.seed(seed)
        start = np.random.randint(0, current_length - target_length + 1)
    else:
        start = (current_length - target_length) // 2
    
    return wav[start:start + target_length]


def preprocess_audio(audio_input, is_base64=False, base64_format: str | None = None, return_multiple=False):
    """
    Preprocess audio for inference.
    For short audio (<=5s): pads to 5 seconds
    For long audio (>5s): uses sliding window to process entire audio
    
    Returns:
    - Single crop (tensor) if return_multiple=False
    - List of windows + duration if return_multiple=True
    """
    try:
        wav, sr = _load_audio_any(audio_input, is_base64=is_base64, base64_format=base64_format)

        if len(wav) == 0:
            raise ValueError("Audio is empty after loading")
        if not np.isfinite(wav).all():
            raise ValueError("Audio contains NaN or Inf values")
        
        # Check duration before processing
        audio_duration = len(wav) / sr
        if audio_duration > MAX_AUDIO_DURATION:
            raise ValueError(f"Audio duration ({audio_duration:.1f}s) exceeds maximum ({MAX_AUDIO_DURATION}s)")
        
        # Validate audio quality BEFORE processing
        validation_result = _validate_audio_quality(wav, sr)

        # Preprocessing pipeline to match training: Bandpass → Normalize → Crop
        # Step 1: Denoise (disabled to match training, but function still respects flag)
        wav = _denoise_spectral_gate_np(wav.astype(np.float32), sr)
        
        # Step 2: Bandpass filter
        wav_t = torch.tensor(wav).float()
        wav_t = _apply_bandpass_torch(wav_t, sr)
        wav = wav_t.cpu().numpy()
        
        # Step 3: Normalize FULL audio (IMPORTANT: must normalize before cropping to match training)
        if abs(wav).max() < SILENCE_THRESHOLD:
            raise ValueError("Audio is silent after preprocessing")
        elif NORM_TYPE == "peak":
            wav = wav / (abs(wav).max() + 1e-10)
        elif NORM_TYPE == "rms":
            rms = np.sqrt(np.mean(wav ** 2))
            if rms > SILENCE_THRESHOLD:
                wav = wav * (RMS_TARGET / (rms + 1e-10))
                wav = np.clip(wav, -1.0, 1.0)

        # Step 4: Extract windows from normalized audio
        target_length = int(TARGET_DURATION * sr)
        current_length = len(wav)
        windows = []
        
        if audio_duration <= TARGET_DURATION:
            # Short audio: pad to 5s
            window = _extract_crop(wav, target_length, crop_type="center")
            windows.append(window)
        elif not return_multiple:
            # Single window mode: use center crop
            window = _extract_crop(wav, target_length, crop_type="center")
            windows.append(window)
        else:
            # Long audio: sliding window with 50% overlap
            hop_length = int(SLIDING_WINDOW_HOP * sr)
            start = 0
            while start + target_length <= current_length:
                window = wav[start:start + target_length]
                windows.append(window)
                start += hop_length
            
            # Add final window if there's remaining audio
            if start < current_length:
                window = wav[-target_length:]
                windows.append(window)
        
        # Convert windows to tensors
        normalized_windows = []
        for window in windows:
            window_tensor = torch.from_numpy(window).float()
            normalized_windows.append(window_tensor)
        
        if return_multiple:
            return normalized_windows, audio_duration
        else:
            return normalized_windows[0]

    except Exception as e:
        raise ValueError(f"Error preprocessing audio: {str(e)}")


def detect_ai_voice(audio_input, is_base64=False, language="English", threshold=None, base64_format: str | None = None):
    """
    Detect if voice is AI-generated or human.
    For long audio: processes entire audio using sliding windows with 50% overlap.
    """
    try:
        if threshold is None:
            threshold = OPTIMAL_THRESHOLD

        # Get windows covering entire audio
        wav_windows, audio_duration = preprocess_audio(audio_input, is_base64=is_base64, base64_format=base64_format, return_multiple=True)

        all_scores = []
        with torch.no_grad():
            for window in wav_windows:
                window = window.unsqueeze(0).to(DEVICE)  # (1, T)
                logits = model(window)
                # Apply temperature scaling
                logits = logits.cpu().float() / TEMPERATURE
                probs = F.softmax(logits, dim=-1)
                ai_score = probs[0, 1].item()  # P(AI_GENERATED)
                all_scores.append(ai_score)
        
        # Ensemble: average scores from all windows
        final_score = float(np.mean(all_scores))  # AI probability (0 to 1)
        
        # Apply threshold: >= threshold is AI, < threshold is HUMAN
        if final_score >= threshold:
            classification = "AI_GENERATED"
            confidence = final_score
        else:
            classification = "HUMAN"
            confidence = 1.0 - final_score

        return {
            "status": "success",
            "classification": str(classification),
            "confidenceScore": float(confidence)
        }

    except Exception as e:
        # All errors return error status
        raise ValueError(f"Error processing audio: {str(e)}")


# FastAPI App
app = FastAPI(
    title="VoiceGuard AI Audio Detector API",
    description="API for detecting AI-generated vs human speech using XLS-R 300M",
    version="1.0.0"
)

# Add CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# API Key validation
async def verify_api_key(x_api_key: str = Header(...)):
    """
    Validate API key from request headers against environment variable.
    User supplies their key in x-api-key header, which is checked against API_KEY env variable.
    """
    if not x_api_key or len(x_api_key.strip()) == 0:
        raise HTTPException(
            status_code=401,
            detail={"status": "error", "message": "API key is required in x-api-key header"}
        )
    
    if x_api_key != API_KEY:
        raise HTTPException(
            status_code=401,
            detail={"status": "error", "message": "Invalid API key"}
        )
    
    return x_api_key


# Request/Response Models
class Base64AudioRequest(BaseModel):
    language: str = Field(..., description="Language of the audio: Tamil, English, Hindi, Malayalam, Telugu")
    audioFormat: str = Field(..., description="Audio format (mp3, wav)")
    audioBase64: str = Field(..., description="Base64 encoded audio file")
    threshold: Optional[float] = Field(None, description="Custom detection threshold (0.0-1.0)")

    @validator('language')
    def validate_language(cls, v):
        if v not in SUPPORTED_LANGUAGES:
            raise ValueError(f"Unsupported language. Must be one of: {', '.join(SUPPORTED_LANGUAGES)}")
        return v
    
    @validator('audioFormat')
    def validate_format(cls, v):
        allowed = ['mp3', 'wav', 'flac', 'ogg', 'm4a']
        if v.lower() not in allowed:
            raise ValueError(f"Unsupported format. Must be one of: {', '.join(allowed)}")
        return v.lower()

    class Config:
        json_schema_extra = {
            "example": {
                "language": "English",
                "audioFormat": "mp3",
                "audioBase64": "SUQzBAAAAAAAI1RTU0UAAAAPAAADTGF2ZjU2LjM2LjEwMAAAAAAA...",
                "threshold": 0.5
            }
        }


class DetectionResponse(BaseModel):
    status: str = Field(..., description="Status of the request: 'success' or 'error'")
    classification: str = Field(..., description="Classification: 'AI_GENERATED' or 'HUMAN'")
    confidenceScore: float = Field(..., description="Confidence score (0.0-1.0). Higher values indicate greater confidence in the classification")


class ErrorResponse(BaseModel):
    status: str = Field("error", description="Status of the request")
    message: str = Field(..., description="Error message")


class Base64EncodeResponse(BaseModel):
    status: str = Field(..., description="Status of the request")
    filename: str = Field(..., description="Original filename")
    fileSize: int = Field(..., description="File size in bytes")
    base64Length: int = Field(..., description="Length of base64 string")
    audioBase64: str = Field(..., description="Base64 encoded audio string")


@app.get("/")
async def root():
    """Root endpoint"""
    return {
        "message": "VoiceGuard AI Audio Detector API - Voice Classification System",
        "version": "1.0.0",
        "model": "XLS-R 300M (facebook/wav2vec2-xls-r-300m)",
        "description": "Detects AI-generated vs Human voice across multiple languages",
        "supported_languages": SUPPORTED_LANGUAGES,
        "max_audio_duration": f"{MAX_AUDIO_DURATION}s",
        "processing_method": "Sliding window analysis for complete audio coverage",
        "authentication": "Required: x-api-key header",
        "endpoints": {
            "POST /api/detect-from-file": "Upload audio file directly - easiest method! (requires API key)",
            "POST /api/voice-detection": "Detect AI voice from base64 audio (requires API key)",
            "POST /api/encode-to-base64": "Encode audio file to base64 string (requires API key)",
            "GET /health": "Health check endpoint",
            "GET /docs": "Interactive API documentation"
        },
        "classification_types": ["AI_GENERATED", "HUMAN"],
        "confidence_range": "Confidence scores range from 0.0 to 1.0"
    }


@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {
        "status": "healthy",
        "device": str(DEVICE),
        "model": "XLS-R 300M",
        "model_loaded": os.path.exists(MODEL_PATH),
        "threshold": OPTIMAL_THRESHOLD,
        "temperature": TEMPERATURE,
        "supported_languages": SUPPORTED_LANGUAGES,
        "api_version": "1.0.0"
    }


@app.post("/api/voice-detection", response_model=DetectionResponse)
async def voice_detection(
    request: Base64AudioRequest,
    api_key: str = Depends(verify_api_key)
):
    """
    Detect AI-generated voice from base64 encoded audio
    
    Required Headers:
    - **x-api-key**: Your API key for authentication
    
    Request Body:
    - **language**: Language of the audio (Tamil, English, Hindi, Malayalam, Telugu)
    - **audioFormat**: Audio format (mp3, wav, etc.)
    - **audioBase64**: Base64 encoded audio file
    - **threshold**: Optional custom threshold (0.0-1.0)
    """
    try:
        result = detect_ai_voice(
            request.audioBase64,
            is_base64=True,
            language=request.language,
            threshold=request.threshold,
            base64_format=request.audioFormat
        )
        return result
    
    except ValueError as e:
        # Validation or processing errors
        raise HTTPException(
            status_code=400,
            detail={"status": "error", "message": str(e)}
        )
    except Exception as e:
        # Unexpected errors
        raise HTTPException(
            status_code=500,
            detail={"status": "error", "message": f"Internal server error: {str(e)}"}
        )


@app.post("/detect/base64", response_model=DetectionResponse)
async def detect_from_base64(
    request: Base64AudioRequest,
    api_key: str = Depends(verify_api_key)
):
    """
    Legacy endpoint - use /api/voice-detection instead
    """
    return await voice_detection(request, api_key)


@app.post("/api/detect-from-file", response_model=DetectionResponse)
async def detect_from_file(
    file: UploadFile = File(..., description="Audio file (MP3, WAV, FLAC, etc.)"),
    language: str = "English",
    threshold: Optional[float] = None,
    api_key: str = Depends(verify_api_key)
):
    """
    Direct audio file upload endpoint - no base64 encoding needed!
    
    Upload an audio file directly and get AI detection results.
    The API handles all preprocessing automatically.
    
    Required Headers:
    - **x-api-key**: Your API key for authentication
    
    Form Data:
    - **file**: Audio file to analyze (MP3, WAV, FLAC, etc.)
    - **language**: Language of the audio (optional, default: English)
    - **threshold**: Custom detection threshold 0.0-1.0 (optional)
    
    Returns the same DetectionResponse as /api/voice-detection
    """
    # Validate language (case-insensitive)
    language_lower = language.lower()
    validated_language = None
    for lang in SUPPORTED_LANGUAGES:
        if lang.lower() == language_lower:
            validated_language = lang
            break
    
    if validated_language is None:
        raise HTTPException(
            status_code=400,
            detail={"status": "error", "message": f"Unsupported language: {language}. Must be one of: {', '.join(SUPPORTED_LANGUAGES)}"}
        )
    
    language = validated_language
    
    # Validate threshold if provided
    if threshold is not None and (threshold < 0.0 or threshold > 1.0):
        raise HTTPException(
            status_code=400,
            detail={"status": "error", "message": "Threshold must be between 0.0 and 1.0"}
        )
    
    # Save uploaded file temporarily
    temp_dir = tempfile.gettempdir()
    file_ext = os.path.splitext(file.filename or "audio.mp3")[1] or ".mp3"
    temp_path = os.path.join(temp_dir, f"upload_{uuid.uuid4().hex}{file_ext}")
    
    try:
        # Write uploaded file
        with open(temp_path, "wb") as f:
            content = await file.read()
            f.write(content)
        
        # Process
        result = detect_ai_voice(
            temp_path,
            is_base64=False,
            language=language,
            threshold=threshold
        )
        
        return result
    
    except ValueError as e:
        raise HTTPException(
            status_code=400,
            detail={"status": "error", "message": str(e)}
        )
    except Exception as e:
        raise HTTPException(
            status_code=500,
            detail={"status": "error", "message": f"Internal server error: {str(e)}"}
        )
    finally:
        # Cleanup
        if os.path.exists(temp_path):
            try:
                os.remove(temp_path)
            except Exception:
                pass


@app.post("/api/encode-to-base64", response_model=Base64EncodeResponse)
async def encode_audio_to_base64(
    file: UploadFile = File(..., description="Audio file to encode to base64"),
    api_key: str = Depends(verify_api_key)
):
    """
    Helper endpoint to convert audio file to base64 string.
    Useful for testing the /api/voice-detection endpoint.
    
    Required Headers:
    - **x-api-key**: Your API key for authentication
    
    Form Data:
    - **file**: Audio file to encode
    
    Returns:
    - Base64 encoded string that can be used in /api/voice-detection
    """
    try:
        content = await file.read()
        file_size = len(content)
        
        # Encode to base64
        base64_str = b64.b64encode(content).decode('utf-8')
        
        return {
            "status": "success",
            "filename": file.filename or "unknown",
            "fileSize": file_size,
            "base64Length": len(base64_str),
            "audioBase64": base64_str
        }
    
    except Exception as e:
        raise HTTPException(
            status_code=500,
            detail={"status": "error", "message": f"Failed to encode file: {str(e)}"}
        )


if __name__ == "__main__":
    import uvicorn
    print("🚀 Starting VoiceGuard AI API server...")
    uvicorn.run(app, host="0.0.0.0", port=8000)
