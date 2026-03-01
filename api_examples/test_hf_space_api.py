#!/usr/bin/env python3
"""Test the Hugging Face Space API using a local audio file.

Usage (PowerShell):
    python .\api_examples\test_hf_space_api.py --file "C:/path/to/audio.mp3" --key "YOUR_KEY"

Notes:
- Does NOT print the key.
- Sends both x-api-key and (if key starts with hf_) Authorization: Bearer.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

DEFAULT_BASE_URL = "https://nikhilsol9876-deepfake-audio-detector.hf.space"
DEFAULT_ENDPOINT = "/api/voice-detection"


def _guess_audio_format(file_path: Path) -> str:
    ext = file_path.suffix.lower().lstrip(".")
    if ext in {"mp3", "wav", "m4a", "aac", "flac", "ogg"}:
        return ext
    return "mp3"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--file", required=True, help="Path to an audio file (mp3/wav/m4a/etc)")
    parser.add_argument("--key", default=os.environ.get("HF_SPACE_API_KEY", ""), help="API key")
    parser.add_argument("--base-url", default=DEFAULT_BASE_URL)
    parser.add_argument("--endpoint", default=DEFAULT_ENDPOINT)
    parser.add_argument("--language", default="English")
    parser.add_argument("--threshold", type=float, default=0.5)
    parser.add_argument("--audio-format", default="", help="Override audioFormat value")
    args = parser.parse_args()

    file_path = Path(args.file)
    if not file_path.exists():
        print(f"ERROR: file not found: {file_path}")
        return 2

    api_key = (args.key or "").strip()
    if not api_key:
        print("ERROR: missing --key (or set env var HF_SPACE_API_KEY)")
        return 2

    audio_bytes = file_path.read_bytes()
    audio_b64 = base64.b64encode(audio_bytes).decode("ascii")

    audio_format = args.audio_format.strip() or _guess_audio_format(file_path)

    payload = {
        "language": args.language,
        "audioFormat": audio_format,
        "audioBase64": audio_b64,
        "threshold": args.threshold,
    }

    url = args.base_url.rstrip("/") + args.endpoint

    headers = {
        "Content-Type": "application/json",
        "x-api-key": api_key,
    }
    if api_key.startswith("hf_"):
        headers["Authorization"] = f"Bearer {api_key}"

    req = urllib.request.Request(
        url=url,
        method="POST",
        headers=headers,
        data=json.dumps(payload).encode("utf-8"),
    )

    print(f"POST {url}")
    print(f"file={file_path.name} bytes={len(audio_bytes)} audioFormat={audio_format} keyPresent=true")

    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            body = resp.read().decode("utf-8", errors="replace")
            print(f"STATUS {resp.status}")
            print(body)
            return 0
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        print(f"STATUS {e.code}")
        print(body)
        return 1
    except Exception as e:
        print(f"ERROR: {e}")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
