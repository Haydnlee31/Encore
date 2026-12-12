"""Film the same rig against six independent inputs; solo each for two seconds."""

from contextlib import ExitStack
import os
import shutil
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.io import wavfile

from players import kick, skin
from render import ROOT, save_pcm
from score import RATE, Strike


STUDIO = ROOT / '.work/contrast'
FIRST = 5.4
FPS = 30
WIDTH, HEIGHT, BAR = 448, 324, 36
LABELS = ('Full band', 'Same mix, drums muted', 'Kick only', 'Snare roll', 'Held 55 Hz tone', 'Silence')


def track(name):
    rate, pcm = wavfile.read(ROOT / '.work/music' / name)
    if rate != RATE:
        raise ValueError('Regenerate the original stems with python3 Tools/Music/render.py')
    return pcm[:18*RATE].astype(np.float32) / 32767


def beats(voice, period):
    pcm = np.zeros((18*RATE, 2), np.float32)
    random = np.random.default_rng(48219)
    for index, onset in enumerate(np.arange(1.4, 17.4, period)):
        sample = round(RATE * onset)
        power = .43 if index % 4 == 0 else .31
        event = Strike(sample, onset, 'drums', voice, 'normal', power, 0, ())
        wave = (kick if voice == 'kick' else skin)(event, random)
        pcm[sample:sample+len(wave)] += wave
    return pcm


def inputs():
    band = track('Soundcheck.wav')
    held = np.sin(2*np.pi*55*np.arange(len(band))/RATE).astype(np.float32)
    sources = (band, band - track('drums.wav'), beats('kick', .5), beats('snare', .125),
               np.repeat(held[:, None], 2, axis=1)*.062, np.zeros_like(band))
    clips = []
    fade = np.ones(2*RATE)
    fade[:180] = np.linspace(0, 1, 180)
    fade[-180:] = fade[:180][::-1]
    for index, pcm in enumerate(sources):
        save_pcm(STUDIO / f'{index}.wav', pcm)
        start = round((FIRST + 2*index)*RATE)
        clips.append(pcm[start:start+2*RATE] * fade[:, None])
    save_pcm(STUDIO / 'mix.wav', np.concatenate(clips))


def encoder():
    binary = os.environ.get('FFMPEG') or shutil.which('ffmpeg')
    if binary:
        return binary
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def compose(streams, output):
    font = ImageFont.load_default(size=18)
    marker = ImageFont.load_default(size=14)
    for tick in range(12*FPS):
        frame = Image.new('RGB', (3*WIDTH, 2*(HEIGHT+BAR)), '#14121e')
        draw = ImageDraw.Draw(frame)
        for index, stream in enumerate(streams):
            left = (index%3)*WIDTH
            top = (index//3)*(HEIGHT+BAR)
            data = stream.read(WIDTH * HEIGHT * 4)
            tile = Image.frombytes('RGB', (WIDTH, HEIGHT), data, 'raw', 'BGRX')
            frame.paste(tile, (left, top+BAR))
            active = index == tick // (2*FPS)
            color = '#211827' if active else '#d3cbd7'
            if active:
                draw.rectangle((left, top, left+WIDTH-1, top+BAR-1), fill='#ffcc75')
                draw.rectangle((left, top, left+WIDTH-1, top+BAR+HEIGHT-1), outline='#ffcc75', width=3)
                draw.text((left+WIDTH-62, top+10), 'SOLO', font=marker, fill=color)
            draw.text((left+14, top+7), LABELS[index], font=font, fill=color)
        output.write(frame.tobytes())


def film():
    destination = ROOT / 'Evidence/Film/Listening-Test.mp4'
    destination.parent.mkdir(parents=True, exist_ok=True)
    result = STUDIO / destination.name
    binary = ROOT / 'dist/ENCORE.app/Contents/MacOS/Encore'
    command = [encoder(), '-loglevel', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
               '-s', f'{3*WIDTH}x{2*(HEIGHT+BAR)}', '-r', str(FPS), '-i', 'pipe:0', '-i', STUDIO / 'mix.wav',
               '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '18', '-preset', 'fast', '-threads', '4',
               '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', '-metadata',
               'title=ENCORE · Listening Test · offline Metal render', result]
    with ExitStack() as stack:
        movie = stack.enter_context(subprocess.Popen(command, stdin=subprocess.PIPE))
        players = []
        for index in range(len(LABELS)):
            log = stack.enter_context((STUDIO / f'{index}.log').open('w'))
            camera = ['--lenses', '0.28,0.76,-1.40,-0.51,0.68,-1.15,0.72'] if index == 2 else ['--shot', 'drums']
            render = [binary, '--file', STUDIO / f'{index}.wav', '--raw', *camera, '--contacts',
                      '--width', str(WIDTH), '--height', str(HEIGHT), '--bench', str(12*FPS),
                      '--from', str(FIRST), '--to', str(FIRST+12)]
            players.append(stack.enter_context(subprocess.Popen(render, stdout=subprocess.PIPE, stderr=log)))
        compose([player.stdout for player in players], movie.stdin)
    if any(job.returncode for job in [movie, *players]):
        raise RuntimeError('Check renderer logs in .work/contrast')
    result.replace(destination)


if __name__ == '__main__':
    inputs()
    film()
