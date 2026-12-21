#!/usr/bin/env python3
"""Compara las pantallas de boop con sus maquetas usando BluePixel headless.

Uso (desde la raíz del repo, después de make):
  python3 tests/ui_smoke.py [--emulator ../tools/BluePixel/build/bluepixel-headless]

BluePixel recibe una petición JSON-RPC por línea. La captura CRTC mide
768x270; el área visible del CPC ocupa x=64..703, y=35..234. En modo 0,
cada píxel lógico ocupa cuatro columnas de la captura.
"""

import argparse
import base64
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_EMULATOR = ROOT.parent / "tools/BluePixel/build/bluepixel-headless"
KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT = 0, 1, 2, 8
KEY_ESC = 8 * 8 + 2

# (nombre, teclas desde la pantalla anterior, maqueta)
CASES = [
    ("title", [" "], "title.png"),
    ("title_wrap", [KEY_DOWN] * 4, "title.png"),
    ("solo", [KEY_RIGHT], "title_solo.png"),
    ("versus", [KEY_RIGHT], "title_versus.png"),
    ("asc_again", [KEY_RIGHT], "title.png"),
    ("asc_start", [KEY_DOWN], "title_asc.png"),
    ("asc_no_save", [KEY_RIGHT], "title_asc.png"),
    ("push_help_off", [KEY_DOWN], "title_off.png"),
    ("push_help_on", [KEY_RIGHT], "title_help_selected.png"),
    ("push_help_off_again", [KEY_LEFT], "title_off.png"),
    ("ai_select", [KEY_UP, KEY_UP, KEY_RIGHT, "\n"], "ai_select.png"),
    ("ai_select_wrap", [KEY_DOWN] * 4, "ai_select.png"),
    ("ai_back", [KEY_ESC], "title_solo.png"),
    ("help", [KEY_UP, "\n"], "help.png"),
    ("help_page2", ["\n"], "help2.png"),
    ("help_back", ["\n"], "title_solo.png"),
    ("match", [KEY_RIGHT, "\n"], "match.png"),
    ("match_move", [KEY_DOWN, KEY_UP], "match.png"),
    ("match_esc", [KEY_ESC, "n"], "match.png"),
]


class BluePixel:
    def __init__(self, executable: Path, rom_dir: Path):
        self.proc = subprocess.Popen(
            [str(executable), "--rom-dir", str(rom_dir)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            text=True, bufsize=1,
        )
        self.request_id = 0

    def close(self):
        self.proc.terminate()
        try:
            self.proc.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.communicate()

    def call(self, method, params=None):
        self.request_id += 1
        request = {"jsonrpc": "2.0", "id": self.request_id,
                   "method": method, "params": params or {}}
        self.proc.stdin.write(json.dumps(request) + "\n")
        self.proc.stdin.flush()
        line = self.proc.stdout.readline()
        if not line:
            raise RuntimeError(f"BluePixel terminó durante {method}")
        reply = json.loads(line)
        if "error" in reply:
            raise RuntimeError(f"BluePixel {method}: {reply['error']}")
        return reply["result"]

    def frames(self, count=100):
        self.call("run.frames", {"count": count})

    def press(self, key):
        if isinstance(key, int):
            self.call("input.key", {"key": key, "down": True})
            self.frames(5)
            self.call("input.key", {"key": key, "down": False})
            self.frames(60)
        else:
            self.call("input.text", {"text": key})
            self.frames(100)


def to_cpc(capture):
    """Reduce la captura CRTC a los 160x200 píxeles y colores de la maqueta."""
    if (capture["width"], capture["height"], capture["format"]) != (768, 270, "rgba8"):
        raise RuntimeError("Formato de screen.capture inesperado")
    pixels = base64.b64decode(capture["data_base64"])
    if len(pixels) != 768 * 270 * 4:
        raise RuntimeError("Longitud de screen.capture inesperada")
    image = Image.frombytes("RGBA", (768, 270), pixels).convert("RGB")
    out = Image.new("RGB", (160, 200))
    for y in range(200):
        for x in range(160):
            rgb = image.getpixel((64 + x * 4 + 2, 35 + y))
            out.putpixel((x, y), tuple(
                0 if channel < 64 else 128 if channel < 192 else 255
                for channel in rgb
            ))
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--emulator", type=Path, default=DEFAULT_EMULATOR)
    parser.add_argument("--rom-dir", type=Path)
    parser.add_argument("--sna", type=Path, default=ROOT / "boop.sna")
    parser.add_argument("--save", type=Path, help="guarda aquí las capturas")
    args = parser.parse_args()
    rom_dir = args.rom_dir or args.emulator.resolve().parent.parent / "web/roms"
    emulator = BluePixel(args.emulator.resolve(), rom_dir.resolve())
    failures = 0
    try:
        snapshot = base64.b64encode(args.sna.read_bytes()).decode("ascii")
        emulator.call("snapshot.load", {"data_base64": snapshot})
        emulator.frames(80)              # pantalla de carga: PRESS ANY KEY
        for name, keys, mockup in CASES:
            for key in keys:
                emulator.press(key)
            if name == "title":
                emulator.frames(500)  # BIOS probe when no disk is mounted
            shot = to_cpc(emulator.call("screen.capture"))
            if args.save:
                args.save.mkdir(parents=True, exist_ok=True)
                shot.save(args.save / f"{name}.png")
            expected = Image.open(ROOT / "assets/ui/mockups" / mockup).convert("RGB")
            if expected.size != shot.size:
                raise RuntimeError(f"Tamaño de maqueta inesperado: {mockup}")
            different = sum(a != b for a, b in zip(shot.getdata(), expected.getdata()))
            print(f"{'ok' if not different else 'FALLO'} {name}: "
                  f"{different} píxeles distintos de {mockup}")
            failures += bool(different)
    finally:
        emulator.close()
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
