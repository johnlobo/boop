#!/usr/bin/env python3
"""Ascension save/restart smoke test in BluePixel headless.

Run after make: python3 tests/campaign_smoke.py
Match wins are injected through debugger memory so this checks campaign state,
AMSDOS persistence and board setup without relying on a particular AI game.
"""

import argparse
import base64
import re
from pathlib import Path

from ui_smoke import BluePixel, DEFAULT_EMULATOR, KEY_DOWN, KEY_UP, ROOT, to_cpc
from PIL import Image


SYMBOLS = [
    "_campaign_active", "_campaign_stage", "_match_cancelled",
    "_match_winner", "_match_board", "man_match_player1",
    "man_match_player2", "save_stage", "save_valid", "man_menu_selected",
    "man_menu_asc",
    "man_ai_level", "_match_round_num", "_match_move_digits",
]


def addresses():
    mapping = (ROOT / "obj/boop.map").read_text()
    return {
        name: int(re.search(r"([0-9A-F]{8})\s+" + name + r"\s", mapping).group(1), 16)
        for name in SYMBOLS
    }


# Emulador y ROM: por defecto los de ../tools/BluePixel; main() los cambia
# con --emulator y --rom-dir, igual que boop_smoke.py.
EMULATOR = DEFAULT_EMULATOR
ROM_DIR = None


def boot(disk):
    executable = EMULATOR.resolve()
    rom_dir = (ROM_DIR or executable.parent.parent / "web/roms").resolve()
    emulator = BluePixel(executable, rom_dir)
    emulator.call("disc.load", {"drive": 0, "data_base64": base64.b64encode(disk).decode()})
    emulator.frames(200)
    emulator.call("input.text", {"text": 'RUN"BOOP"\n'})
    emulator.frames(1000)
    emulator.press(" ")
    emulator.frames(1000)
    return emulator


def read(emulator, addresses, symbol, length=1):
    return bytes.fromhex(emulator.call("debug.mem.read", {
        "address": addresses[symbol], "length": length,
    })["hex"])


def write(emulator, addresses, symbol, value):
    emulator.call("debug.mem.write", {"address": addresses[symbol], "value": value})


def export_disk(emulator):
    return base64.b64decode(emulator.call("disc.export", {"drive": 0})["data_base64"])


def win(emulator, addresses, expected_stage):
    write(emulator, addresses, "_match_winner", 1)
    write(emulator, addresses, "_match_cancelled", 1)
    emulator.frames(1000)
    assert read(emulator, addresses, "_campaign_stage") == bytes([expected_stage])


def start_round(emulator, addresses, stage, cells, kittens):
    emulator.press(" ")
    emulator.frames(500)
    assert read(emulator, addresses, "_campaign_stage") == bytes([stage])
    assert read(emulator, addresses, "man_ai_level") == bytes([stage]), \
        "la ronda no usa su rival"
    assert read(emulator, addresses, "_match_round_num") == bytes([ord("1") + stage]), \
        "la cabecera no muestra la ronda actual"
    assert read(emulator, addresses, "_match_move_digits", 3) == b"000", \
        "el contador no se reinició para la ronda"
    if stage == 0:
        shot = to_cpc(emulator.call("screen.capture"))
        expected = Image.open(ROOT / "assets/ui/mockups/match_asc.png").convert("RGB")
        assert shot.crop((0, 0, 160, 43)).tobytes() == \
               expected.crop((0, 0, 160, 43)).tobytes(), \
               "ROUND y MOVES no aparecen junto al logo"
    board = read(emulator, addresses, "_match_board", 36)
    assert {i: piece for i, piece in enumerate(board) if piece} == cells
    for player in ("man_match_player1", "man_match_player2"):
        reserve = bytes.fromhex(emulator.call("debug.mem.read", {
            "address": addresses[player] + 4, "length": 2,
        })["hex"])
        assert reserve == bytes([0, kittens])


def main():
    global EMULATOR, ROM_DIR
    parser = argparse.ArgumentParser()
    parser.add_argument("--emulator", type=Path, default=DEFAULT_EMULATOR)
    parser.add_argument("--rom-dir", type=Path)
    args = parser.parse_args()
    EMULATOR, ROM_DIR = args.emulator, args.rom_dir
    symbols = addresses()
    emulator = boot((ROOT / "boop.dsk").read_bytes())
    try:
        assert read(emulator, symbols, "save_valid") == b"\x00"
        emulator.press("\n")  # GAME: ASCENSION -> NEW directamente
        emulator.frames(1000)
        # Starting does not touch the disk; the first win writes it.
        assert read(emulator, symbols, "save_valid") == b"\x00"
        start_round(emulator, symbols, 0, {}, 8)
        before = to_cpc(emulator.call("screen.capture")).crop((120, 13, 158, 23))
        emulator.press("\n")  # first legal placement; AI may answer
        emulator.frames(1000)
        assert read(emulator, symbols, "_match_move_digits", 3) != b"000"
        after = to_cpc(emulator.call("screen.capture")).crop((120, 13, 158, 23))
        assert after.tobytes() != before.tobytes(), \
            "MOVES no se actualizó a la derecha del logo"
        win(emulator, symbols, 1)
        assert read(emulator, symbols, "save_stage") == b"\x01"
        checkpoint = export_disk(emulator)
    finally:
        emulator.close()

    emulator = boot(checkpoint)
    try:
        emulator.press(KEY_DOWN)  # START
        emulator.press(8)         # CONTINUE -> NEW
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
        emulator.press(KEY_UP)    # GAME
        emulator.press("\n")      # launch selected NEW with one Enter
        emulator.frames(1000)
        start_round(emulator, symbols, 0, {}, 8)
        assert read(emulator, symbols, "save_valid") == b"\x00"
        assert read(emulator, symbols, "save_stage") == b"\xff"
        new_run_disk = export_disk(emulator)
    finally:
        emulator.close()

    emulator = boot(new_run_disk)
    try:
        assert read(emulator, symbols, "save_valid") == b"\x00"
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
    finally:
        emulator.close()

    emulator = boot(checkpoint)  # fresh CPC process, same disk image
    try:
        assert read(emulator, symbols, "save_valid") == b"\x01"
        assert read(emulator, symbols, "save_stage") == b"\x01"
        # START offers CONTINUE by default; Enter on GAME must launch it.
        assert read(emulator, symbols, "man_menu_asc") == b"\x01"
        emulator.press("\n")
        emulator.frames(1000)
        assert read(emulator, symbols, "_campaign_active") == b"\x01"
        start_round(emulator, symbols, 1, {2: 4, 33: 2}, 7)

        write(emulator, symbols, "_match_winner", 2)  # AI wins: run is lost
        write(emulator, symbols, "_match_cancelled", 1)
        emulator.frames(500)
        assert read(emulator, symbols, "save_stage") == b"\xff"
        assert read(emulator, symbols, "save_valid") == b"\x00"
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
        defeated_disk = export_disk(emulator)
    finally:
        emulator.close()

    emulator = boot(defeated_disk)
    try:
        assert read(emulator, symbols, "save_valid") == b"\x00"
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
        emulator.press(KEY_DOWN)  # START cannot switch to CONTINUE
        emulator.press(1)
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
        emulator.press(KEY_UP)
        emulator.press("\n")  # only NEW starts from GAME
        emulator.frames(1000)
        start_round(emulator, symbols, 0, {}, 8)
    finally:
        emulator.close()

    # A voluntary abandon is different from losing: the old checkpoint stays.
    emulator = boot(checkpoint)
    try:
        emulator.press("\n")
        emulator.frames(1000)
        start_round(emulator, symbols, 1, {2: 4, 33: 2}, 7)
        write(emulator, symbols, "_match_winner", 0)
        write(emulator, symbols, "_match_cancelled", 1)
        emulator.frames(500)
        assert read(emulator, symbols, "save_valid") == b"\x01"
        assert read(emulator, symbols, "save_stage") == b"\x01"
    finally:
        emulator.close()

    emulator = boot(checkpoint)  # continue the unbeaten checkpoint to the title
    try:
        emulator.press("\n")
        emulator.frames(1000)
        start_round(emulator, symbols, 1, {2: 4, 33: 2}, 7)

        win(emulator, symbols, 2)
        assert read(emulator, symbols, "save_stage") == b"\x02"
        start_round(emulator, symbols, 2, {1: 4, 10: 4, 25: 2, 34: 2}, 6)

        win(emulator, symbols, 3)
        assert read(emulator, symbols, "save_stage") == b"\x03"
        start_round(emulator, symbols, 3, {2: 3, 10: 4, 25: 2, 33: 1}, 7)

        win(emulator, symbols, 3)
        assert read(emulator, symbols, "save_valid") == b"\x00"
        emulator.press(" ")  # title dialog -> menu
        emulator.frames(500)
        completed_disk = export_disk(emulator)
    finally:
        emulator.close()

    emulator = boot(completed_disk)
    try:
        assert read(emulator, symbols, "save_valid") == b"\x00"
        emulator.press(KEY_DOWN)  # START: NEW is the only value
        emulator.press(1)  # right: no CONTINUE without a saved game
        assert read(emulator, symbols, "man_menu_asc") == b"\x00"
    finally:
        emulator.close()
    print("ok ascension: NEW borra checkpoint, derrota lo borra, abandono lo conserva y 4 rondas")


if __name__ == "__main__":
    main()
