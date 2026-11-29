#!/usr/bin/env python3
"""Renders the bundled sample clip for every voice in the catalog.

The deck voice picker plays these so a voice can be heard without downloading
it. Each clip is the voice saying a short greeting in its own language, made
with the same engine and settings the app uses to generate audio: sherpa-onnx,
noise scales fixed at 0.0, speed 1.0, first speaker, and for Supertonic the
same seed search (a fixed seed per sentence, tried in order until one ends
cleanly), so typing a sample's sentences into the generator gives the same
audio.

Run it again whenever a voice is added to `VoicePack.catalog` or a sentence
below changes. It reads the catalog from Lexi/Speech/VoicePack.swift, so the
two cannot drift apart, and skips voices whose clip already exists (pass
--force to redo them).

    python3 -m venv .venv && .venv/bin/pip install sherpa-onnx==1.13.8
    .venv/bin/python -I scripts/generate-voice-samples.py [--force] [voice-id ...]

Needs network access (each model is downloaded into a fresh temporary folder
and deleted again; set LEXI_MODEL_CACHE to a folder to keep and reuse models
instead, which saves downloading the 330 MB Kokoro model once per voice) and
`afconvert`, which ships with macOS.
"""

import math
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import wave
from pathlib import Path

import sherpa_onnx

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Lexi" / "Speech" / "VoicePack.swift"
OUTPUT = ROOT / "Lexi" / "Speech" / "Samples"
RELEASE = "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models"

# A short greeting in each language, as two sentences ("Hello." and "How are
# you today?") that are rendered separately with a pause between them, as the
# app does for generated audio.
SENTENCES = {
    "cs": ("Dobrý den.", "Jak se máte?"),
    "cy": ("Bore da.", "Sut ydych chi heddiw?"),
    "da": ("Goddag.", "Hvordan har du det i dag?"),
    "de": ("Guten Tag.", "Wie geht es Ihnen heute?"),
    "el": ("Καλημέρα.", "Πώς είστε σήμερα;"),
    "en": ("Hello.", "How are you today?"),
    "es": ("Hola.", "¿Cómo estás hoy?"),
    "eu": ("Egunon.", "Zer moduz zaude gaur?"),
    "fa": ("سلام.", "امروز حالتان چطور است؟"),
    "fi": ("Hyvää päivää.", "Mitä kuuluu tänään?"),
    "fr": ("Bonjour.", "Comment allez-vous aujourd'hui ?"),
    "hi": ("नमस्ते।", "आज आप कैसे हैं?"),
    "hu": ("Jó napot.", "Hogy van ma?"),
    "ja": ("こんにちは。", "今日はお元気ですか？"),
    "ko": ("안녕하세요.", "오늘 어떠세요?"),
    "ar": ("مرحباً.", "كيف حالك اليوم؟"),
    "tr": ("Merhaba.", "Bugün nasılsınız?"),
    "it": ("Ciao.", "Come stai oggi?"),
    "kk": ("Сәлеметсіз бе.", "Бүгін қалайсыз?"),
    "lv": ("Labdien.", "Kā jums šodien klājas?"),
    "ne": ("नमस्ते।", "तपाईंलाई आज कस्तो छ?"),
    "nl": ("Hallo.", "Hoe gaat het vandaag met je?"),
    "no": ("God dag.", "Hvordan har du det i dag?"),
    "pl": ("Dzień dobry.", "Jak się dzisiaj masz?"),
    "pt": ("Olá.", "Como você está hoje?"),
    "ro": ("Bună ziua.", "Ce mai faceți astăzi?"),
    "ru": ("Здравствуйте.", "Как у вас дела сегодня?"),
    "sk": ("Dobrý deň.", "Ako sa dnes máte?"),
    "sl": ("Dober dan.", "Kako ste danes?"),
    "sq": ("Përshëndetje.", "Si jeni sot?"),
    "sv": ("Hej.", "Hur mår du idag?"),
    "uk": ("Добрий день.", "Як ви сьогодні?"),
    "ur": ("السلام علیکم.", "آپ آج کیسے ہیں؟"),
    "vi": ("Xin chào.", "Hôm nay bạn khỏe không?"),
    "zh": ("你好。", "你今天过得怎么样？"),
}

# Seconds of silence between the two sentences, on top of EDGE_MARGIN either
# side of it. A little longer than the app's default (0.1), so a sample
# clearly sounds like two sentences.
SAMPLE_PAUSE = 0.225
# Mirrors SherpaEngine.edgeMargin: models leave silence around what they say
# (Supertonic: ~0.4 s before, ~0.55 s after), which is cut, keeping this much.
EDGE_MARGIN = 0.03


def trim_silence(samples, sample_rate):
    """Mirrors SherpaEngine.trimmingSilence."""
    samples = list(samples)
    peak = max((abs(s) for s in samples), default=0.0)
    if peak == 0:
        return samples
    threshold = peak * 0.005
    loud = [i for i, s in enumerate(samples) if abs(s) > threshold]
    margin = round(sample_rate * EDGE_MARGIN)
    return samples[max(0, loud[0] - margin) : min(len(samples) - 1, loud[-1] + margin) + 1]


KOKORO_MODEL = "kokoro-multi-lang-v1_0"
SUPERTONIC_MODEL = "sherpa-onnx-supertonic-3-tts-int8-2026-05-11"
SUPERTONIC_STEPS = 16  # mirrors SherpaEngine.supertonicSteps
SUPERTONIC_SEED_ATTEMPTS = 5  # mirrors SherpaEngine.supertonicSeedAttempts
CLEAN_END_LEVEL = -35.0  # mirrors SherpaEngine.cleanEndLevel


def end_level(samples, sample_rate):
    """Mirrors SherpaEngine.endLevel: how loud (dB below the peak) the speech
    still is where it stops."""
    peak = max((abs(s) for s in samples), default=0.0)
    frame = max(1, int(sample_rate * 0.005))
    if peak == 0 or len(samples) < frame:
        return float("-inf")
    start = (len(samples) // frame - 1) * frame
    while start >= 0:
        energy = sum(s * s for s in samples[start : start + frame])
        level = 20 * math.log10(max(math.sqrt(energy / frame), 1e-9) / peak)
        if level > -45:
            return level
        start -= frame
    return float("-inf")


def best_take(render):
    """Mirrors SherpaEngine.bestTake. `render(seed)` returns (samples, sample_rate)."""
    best = None
    for seed in range(SUPERTONIC_SEED_ATTEMPTS):
        samples, sample_rate = render(seed)
        level = end_level(samples, sample_rate)
        if level <= CLEAN_END_LEVEL:
            return samples, sample_rate
        if best is None or level < best[0]:
            best = (level, samples, sample_rate)
    return best[1], best[2]


def catalog_voices():
    """Every catalog voice as (voice id, model id, language, kokoro speaker
    id and language or None, supertonic speaker id or None)."""
    source = CATALOG.read_text(encoding="utf-8")
    voices = []
    for locale, name, tier in re.findall(r'pack\("([a-z]{2,3}_[A-Z]{2})", "([^"]+)", "([^"]+)"', source):
        voice_id = f"vits-piper-{locale}-{name}-{tier}"
        voices.append((voice_id, voice_id, locale.split("_")[0], None, None))
    for locale, name, speaker, lang in re.findall(
        r'kokoro\("([a-z]{2,3}(?:-[A-Z]{2})?)", "([^"]+)", (\d+), "([^"]+)"(?:, displayName: "[^"]*")?\)', source
    ):
        voices.append((f"{KOKORO_MODEL}-{name}", KOKORO_MODEL, locale.split("-")[0], (int(speaker), lang), None))
    for language, name in re.findall(r'supertonic\("([a-z]{2,3})", "([FM][1-5])"(?:, "[^"]*")?\)', source):
        # F1-F5 are speakers 0-4, M1-M5 are 5-9 (see VoicePack.supertonic).
        speaker = int(name[1]) - 1 + (5 if name[0] == "M" else 0)
        voices.append((f"{SUPERTONIC_MODEL}-{name}-{language}", SUPERTONIC_MODEL, language, None, speaker))
    return voices


def catalog_voice_ids():
    return [voice[0] for voice in catalog_voices()]


def prepare_model(model_id, scratch):
    """The unpacked model folder. With LEXI_MODEL_CACHE set, models are kept
    there and reused, which matters for Kokoro: one 330 MB download serves
    all of its voices."""
    cache = os.environ.get("LEXI_MODEL_CACHE")
    root = Path(cache) if cache else scratch
    model_dir = root / model_id
    if model_dir.exists():
        return model_dir

    root.mkdir(parents=True, exist_ok=True)
    archive = scratch / "model.tar.bz2"
    urllib.request.urlretrieve(f"{RELEASE}/{model_id}.tar.bz2", archive)
    with tarfile.open(archive) as tar:
        tar.extractall(root, filter="data")
    archive.unlink()
    return model_dir


def render(voice_id, destination):
    _, model_id, language, kokoro, supertonic = next(v for v in catalog_voices() if v[0] == voice_id)
    sentences = SENTENCES[language]

    with tempfile.TemporaryDirectory() as scratch:
        scratch = Path(scratch)
        model_dir = prepare_model(model_id, scratch)

        if supertonic is not None:
            # Mirrors SherpaEngine.loadSupertonic.
            speaker = supertonic
            config = sherpa_onnx.OfflineTtsConfig(
                model=sherpa_onnx.OfflineTtsModelConfig(
                    supertonic=sherpa_onnx.OfflineTtsSupertonicModelConfig(
                        duration_predictor=str(model_dir / "duration_predictor.int8.onnx"),
                        text_encoder=str(model_dir / "text_encoder.int8.onnx"),
                        vector_estimator=str(model_dir / "vector_estimator.int8.onnx"),
                        vocoder=str(model_dir / "vocoder.int8.onnx"),
                        tts_json=str(model_dir / "tts.json"),
                        unicode_indexer=str(model_dir / "unicode_indexer.bin"),
                        voice_style=str(model_dir / "voice.bin"),
                    ),
                    num_threads=2,
                    provider="cpu",
                ),
            )
        elif kokoro:
            # Mirrors SherpaEngine.loadKokoro.
            speaker, lang = kokoro
            english = "lexicon-gb-en.txt" if lang == "en-gb" else "lexicon-us-en.txt"
            config = sherpa_onnx.OfflineTtsConfig(
                model=sherpa_onnx.OfflineTtsModelConfig(
                    kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
                        model=str(model_dir / "model.onnx"),
                        voices=str(model_dir / "voices.bin"),
                        tokens=str(model_dir / "tokens.txt"),
                        data_dir=str(model_dir / "espeak-ng-data"),
                        dict_dir=str(model_dir / "dict"),
                        lexicon=f"{model_dir / english},{model_dir / 'lexicon-zh.txt'}",
                        lang="en-us" if lang == "en-gb" else lang,
                    ),
                    num_threads=2,
                    provider="cpu",
                ),
                rule_fsts=",".join(str(model_dir / f"{n}-zh.fst") for n in ("phone", "date", "number")),
            )
        else:
            speaker = 0
            model = next(model_dir.glob("*.onnx"))
            # Most voices phonemize with espeak-ng; a few (Mandarin) ship a
            # lexicon and text-normalisation grammars instead. Mirrors
            # SherpaEngine.swift.
            lexicon = model_dir / "lexicon.txt"
            config = sherpa_onnx.OfflineTtsConfig(
                model=sherpa_onnx.OfflineTtsModelConfig(
                    vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                        model=str(model),
                        lexicon=str(lexicon) if lexicon.exists() else "",
                        tokens=str(model_dir / "tokens.txt"),
                        data_dir="" if lexicon.exists() else str(model_dir / "espeak-ng-data"),
                        noise_scale=0.0,
                        noise_scale_w=0.0,
                    ),
                    num_threads=2,
                    provider="cpu",
                ),
                rule_fsts=",".join(str(p) for p in sorted(model_dir.glob("*.fst"))),
            )
        tts = sherpa_onnx.OfflineTts(config)
        # One sentence at a time with silence between, like SherpaEngine.synthesize.
        samples = []
        sample_rate = None
        for index, sentence in enumerate(sentences):
            if supertonic is not None:

                def render_take(seed, sentence=sentence):
                    generation = sherpa_onnx.GenerationConfig()
                    generation.sid = speaker
                    generation.speed = 1.0
                    generation.num_steps = SUPERTONIC_STEPS
                    generation.extra = {"lang": language, "seed": str(seed)}
                    audio = tts.generate(sentence, generation)
                    return list(audio.samples), audio.sample_rate

                spoken, sample_rate = best_take(render_take)
            else:
                audio = tts.generate(sentence, sid=speaker, speed=1.0)
                spoken, sample_rate = audio.samples, audio.sample_rate
            if not spoken:
                raise RuntimeError("the voice produced no audio")
            if index > 0:
                samples.extend([0.0] * round(sample_rate * SAMPLE_PAUSE))
            samples.extend(trim_silence(spoken, sample_rate))

        wav_path = scratch / "sample.wav"
        with wave.open(str(wav_path), "wb") as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(sample_rate)
            wav.writeframes(
                b"".join(int(max(-1.0, min(1.0, s)) * 32767).to_bytes(2, "little", signed=True) for s in samples)
            )

        # Mirrors AudioClipProcessor.trimSpeech: AAC at 96 kbps, which the
        # encoder only takes from 32 kHz up (64 kbps below that).
        bit_rate = 96_000 if sample_rate >= 32_000 else 64_000
        subprocess.run(
            ["afconvert", "-f", "m4af", "-d", "aac", "-b", str(bit_rate), "-q", "127", "-c", "1", str(wav_path), str(destination)],
            check=True,
        )


def main(arguments):
    if arguments[:1] == ["--render-one"]:
        render(arguments[1], Path(arguments[2]))
        return

    force = "--force" in arguments
    requested = [a for a in arguments if not a.startswith("--")]
    voices = catalog_voice_ids()
    unknown = [v for v in requested if v not in voices]
    if unknown:
        sys.exit(f"Not in the catalog: {', '.join(unknown)}")

    OUTPUT.mkdir(parents=True, exist_ok=True)
    failures = []
    for voice_id in requested or voices:
        destination = OUTPUT / f"{voice_id}.m4a"
        if destination.exists() and not force:
            print(f"skip   {voice_id}")
            continue
        # One process per voice: espeak-ng keeps its data folder in a process
        # global, so a second model in the same process would read the first
        # one's (by then deleted) folder and speak garbage.
        outcome = subprocess.run(
            [sys.executable, "-I", str(Path(__file__).resolve()), "--render-one", voice_id, str(destination)],
            capture_output=True,
            text=True,
        )
        if outcome.returncode == 0 and destination.exists():
            print(f"ok     {voice_id}  {destination.stat().st_size // 1024} KB", flush=True)
        else:
            failures.append(voice_id)
            print(f"FAILED {voice_id}: {outcome.stderr.strip().splitlines()[-1:] or outcome.returncode}", flush=True)

    # Clips for voices that have left the catalog would only bloat the app.
    for stale in OUTPUT.glob("*.m4a"):
        if stale.stem not in voices:
            stale.unlink()
            print(f"removed {stale.name}")

    if failures:
        sys.exit(f"{len(failures)} failed: {', '.join(failures)}")


if __name__ == "__main__":
    main(sys.argv[1:])
