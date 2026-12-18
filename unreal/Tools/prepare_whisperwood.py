"""Prepare the four credited project tracks for import. No private data goes in git."""
import argparse
import subprocess
from pathlib import Path

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("music", type=Path, help="Original game/audio/music folder")
    parser.add_argument("destination", type=Path, help="Local Unreal project/Local/Whisperwood")
    args = parser.parse_args()
    args.destination.mkdir(exist_ok=True, parents=True)
    for take in 'ABCD':
        suffix = '' if take == 'A' else '_' + take.lower()
        src = args.music / f'into_the_whisperwood{suffix}.ogg'
        dst = args.destination / f'Whisper{take}.wav'
        if not src.is_file():
            raise FileNotFoundError(src)
        subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-n', '-i', str(src),
                        '-ar', '44100', '-ac', '2', '-c:a', 'pcm_s16le', str(dst)], check=True)
        print(f'{dst.name} ready')
