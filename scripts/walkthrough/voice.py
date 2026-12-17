"""Says the film's sentences with ElevenLabs, one file each, and keeps the ones it has.

ELEVENLABS_API_KEY comes from the environment and goes only to api.elevenlabs.io.
"""

import hashlib
import json
import os
import urllib.request
from pathlib import Path

# "Chris", one of the stock voices, with the model's default settings.
VOICE = "iP95p4xoKVk53GoZ742B"
MODEL = "eleven_v4"


def say(text: str, folder: Path) -> Path:
    """The sentence as an mp3 in the folder, made once."""
    name = hashlib.sha256(f"{VOICE}{MODEL}{text}".encode()).hexdigest()[:16]
    spoken = folder / f"{name}.mp3"
    if spoken.exists():
        return spoken
    request = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE}?output_format=mp3_44100_192",
        data=json.dumps({"text": text, "model_id": MODEL}).encode(),
        headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"], "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=120) as answer:
        spoken.write_bytes(answer.read())
    return spoken
