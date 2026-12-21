#!/usr/bin/env python3
"""Comprueba empujes y su vista previa en una partida real de BluePixel.

Uso (desde la raíz del repo, después de make):
  python3 tests/boop_smoke.py
"""

import argparse
import base64
import re
import sys
from pathlib import Path

from ui_smoke import BluePixel, DEFAULT_EMULATOR, ROOT, KEY_UP, KEY_DOWN, to_cpc


KEY_LEFT = 8
KEY_RIGHT = 1
KEY_H = 5 * 8 + 4
KEY_ESC = 8 * 8 + 2
ORANGE = (255, 128, 0)
CYAN = (0, 255, 255)
GREEN = (128, 255, 128)
RED = (128, 0, 0)
GRID_TOP = 50
CELL_HEIGHT = 19
P1_KITTEN = 2
P2_KITTEN = 4


def symbols(path: Path):
    result = {}
    for line in path.read_text().splitlines():
        match = re.fullmatch(r"DEF (\S+) 0x([0-9A-Fa-f]+)", line)
        if match:
            result[match.group(1)] = int(match.group(2), 16)
    return result


class Game:
    def __init__(self, executable: Path, rom_dir: Path, snapshot: Path, noi: Path):
        self.emulator = BluePixel(executable, rom_dir)
        self.addresses = symbols(noi)
        self.snapshot = snapshot

    def close(self):
        self.emulator.close()

    def boot_two_players(self, push_off=False):
        data = base64.b64encode(self.snapshot.read_bytes()).decode("ascii")
        self.emulator.call("snapshot.load", {"data_base64": data})
        self.emulator.frames(80)
        self.press(" ")
        self.emulator.frames(500)  # BIOS disk probe on snapshot-only runs
        self.expect(self.read("_push_help_enabled") == b"\x00",
                    "la ayuda de empuje no empieza desactivada")
        if not push_off:
            self.press(KEY_DOWN)
            self.press(KEY_DOWN)
            self.press("\n")  # PUSH HELP ON in main menu
            self.expect(self.read("_push_help_enabled") == b"\x01",
                        "el menú no activó la ayuda")
            self.press(KEY_UP)
            self.press(KEY_UP)
        self.press(KEY_RIGHT)  # GAME < 1 PLAYER >
        self.press(KEY_RIGHT)  # GAME < 2 PLAYERS >
        self.press("\n")
        self.expect(self.read("man_match_num_players") == b"\x02",
                    "no se abrió la partida de dos jugadores")
        self.expect(self.read("_match_state") == b"\x00",
                    "el primer turno no pertenece a P1")

    def press(self, key):
        self.emulator.press(key)

    def read(self, name, length=1):
        address = self.addresses[name]
        reply = self.emulator.call("mem.read", {"address": address, "length": length})
        return bytes.fromhex(reply["hex"])

    def write(self, name, offset, value):
        self.emulator.call("mem.write", {
            "address": self.addresses[name] + offset, "value": value
        })

    def capture(self):
        return to_cpc(self.emulator.call("screen.capture"))

    @staticmethod
    def expect(condition, message):
        if not condition:
            raise AssertionError(message)


def test_ejection(game):
    game.boot_two_players()
    game.press("\n")                 # P1: kitten at (0,0)
    game.press("\n")                 # P2: kitten at (0,5)
    before = game.read("_match_board", 36)
    reserve = game.read("man_match_player1", 6)
    game.expect(before[0] == P1_KITTEN and before[5] == P2_KITTEN,
                "posición inicial de expulsión incorrecta")

    game.press(KEY_RIGHT)            # cursor P1 at (0,1)
    game.expect(game.capture().getpixel((50, GRID_TOP)) == ORANGE,
                "la expulsión prevista no está marcada en naranja")
    game.expect(game.read("_match_board", 36) == before and
                game.read("man_match_player1", 6) == reserve,
                "la vista previa modificó el tablero o la reserva")
    game.expect(game.read("_match_simulation_mode") == b"\x00",
                "la simulación siguió activa tras dibujar la vista previa")

    game.press(KEY_RIGHT)            # cursor P1 at (0,2)
    game.expect(game.capture().getpixel((50, GRID_TOP)) != ORANGE,
                "el marco de expulsión quedó al mover el cursor")
    game.press(KEY_LEFT)             # back to (0,1)
    game.press("\n")
    after = game.read("_match_board", 36)
    game.expect(after[0] == 0 and after[1] == P1_KITTEN,
                "la pieza no fue expulsada al colocar")
    game.expect(game.read("man_match_player1", 6)[5] == 7,
                "el gatito expulsado no volvió a la reserva")
    print("ok expulsión: vista previa, limpieza y reserva")


def test_push(game):
    game.boot_two_players()
    for key in (KEY_DOWN, KEY_DOWN, KEY_RIGHT, KEY_RIGHT):
        game.press(key)
    game.press("\n")                 # P1: kitten at (2,2)
    game.press("\n")                 # P2: kitten at (0,5)
    for key in (KEY_DOWN, KEY_DOWN, KEY_RIGHT):
        game.press(key)               # P1 cursor at (2,1)
    before = game.read("_match_board", 36)
    reserve = game.read("man_match_player1", 6)
    game.expect(before[14] == P1_KITTEN and before[15] == 0,
                "posición inicial de empuje incorrecta")
    shot = game.capture()
    game.expect(shot.getpixel((70, GRID_TOP + 2 * CELL_HEIGHT)) == CYAN and
                shot.getpixel((80, GRID_TOP + 2 * CELL_HEIGHT)) == CYAN,
                "origen y destino del empuje no están marcados en cian")
    top = GRID_TOP + 2 * CELL_HEIGHT
    game.expect(shot.getpixel((72, top)) != CYAN and
                shot.getpixel((74, top)) == CYAN and
                shot.getpixel((70, top + 4)) == CYAN and
                shot.getpixel((70, top + 6)) != CYAN,
                "el marco de empuje no tiene trazos discontinuos")
    game.expect(game.read("_match_board", 36) == before and
                game.read("man_match_player1", 6) == reserve,
                "la vista previa de empuje modificó el estado")
    game.press(KEY_H)
    game.expect(game.read("_push_help_enabled") == b"\x00" and
                game.capture().getpixel((70, top)) != CYAN,
                "H no desactivó la ayuda de empuje")
    game.press(KEY_H)
    game.expect(game.read("_push_help_enabled") == b"\x01" and
                game.capture().getpixel((70, top)) == CYAN and
                game.read("_match_board", 36) == before,
                "H no restauró la ayuda sin alterar el tablero")
    game.press("\n")
    after = game.read("_match_board", 36)
    game.expect(after[13:16] == bytes((P1_KITTEN, 0, P1_KITTEN)),
                "el gatito no se desplazó a la casilla prevista")
    game.expect(game.read("man_match_player1", 6)[5] == 6,
                "la reserva cambió incorrectamente tras el empuje")
    print("ok empuje: origen, destino y resultado")


def test_blocked(game):
    game.boot_two_players()
    for key in (KEY_DOWN, KEY_DOWN, KEY_RIGHT):
        game.press(key)               # P1 cursor at (2,1)
    baseline = game.capture().tobytes()
    # Posición válida: P1 tiene un gatito en (2,2), P2 bloquea (2,3).
    # La escritura de memoria evita turnos intermedios que empujarían
    # cualquiera de esas piezas antes de construir esta posición.
    game.write("_match_board", 14, P1_KITTEN)
    game.write("_match_board", 15, P2_KITTEN)
    game.write("man_match_player1", 5, 7)
    game.write("man_match_player2", 5, 7)
    before = game.read("_match_board", 36)
    game.press(KEY_LEFT)
    game.press(KEY_RIGHT)            # fuerza a recalcular la vista previa
    game.expect(game.capture().tobytes() == baseline,
                "se mostró un empuje aunque el destino estaba ocupado")
    game.expect(game.read("_match_board", 36) == before,
                "la vista previa movió una pieza bloqueada")
    game.press("\n")
    after = game.read("_match_board", 36)
    game.expect(after[13:16] == bytes((P1_KITTEN, P1_KITTEN, P2_KITTEN)),
                "el empuje atravesó una casilla ocupada")
    print("ok bloqueo: sin vista previa ni desplazamiento")


def test_menu_help_off(game):
    game.boot_two_players(push_off=True)
    for key in (KEY_DOWN, KEY_DOWN, KEY_RIGHT):
        game.press(key)               # P1 cursor at (2,1)
    game.write("_match_board", 14, P1_KITTEN)
    game.write("man_match_player1", 5, 7)
    game.press(KEY_LEFT)
    game.press(KEY_RIGHT)
    top = GRID_TOP + 2 * CELL_HEIGHT
    game.expect(game.capture().getpixel((70, top)) != CYAN,
                "la ayuda desactivada en el menú aparece en la partida")
    game.press(KEY_H)
    game.expect(game.capture().getpixel((70, top)) == CYAN,
                "H no activó la ayuda durante la partida")
    print("ok ayuda: menú, partida y activación con H")


def test_cat_win_before_trio_choice(game):
    game.boot_two_players()
    # Antes de colocar: gatito, gato, hueco, gato, gatito.
    # El gato colocado en el centro forma a la vez dos tríos mixtos y
    # una línea de tres gatos adultos. Los vecinos no se desplazan porque
    # sus casillas de destino están ocupadas.
    for col, piece in ((0, 2), (1, 1), (3, 1), (4, 2)):
        game.write("_match_board", col, piece)
    game.write("man_match_player1", 4, 1)  # gato disponible
    game.write("man_match_player1", 5, 3)
    game.write("_cursor_col", 0, 2)
    game.write("_cursor_piece", 0, 0)  # colocar gato
    game.press("\n")
    game.emulator.frames(400)
    game.expect(game.read("_match_winner") == b"\x01",
                "la elección de un trío mixto impidió ganar con tres gatos")
    game.expect(game.read("_match_move_digits", 3) == b"001",
                "la jugada ganadora no se contó")
    game.expect(game.capture().getpixel((80, 88)) == GREEN,
                "la ventana de victoria no tiene fondo verde")
    game.expect(game.read("_match_board", 5) == bytes((2, 1, 1, 1, 2)),
                "la línea ganadora se modificó antes de declararse la victoria")
    print("ok victoria: tres gatos adultos prevalecen sobre los tríos mixtos")


def test_move_counter_and_negative_window(game):
    game.boot_two_players(push_off=True)
    game.expect(game.read("_match_move_digits", 3) == b"000",
                "el contador no empezó en cero")
    game.press("\n")  # P1 at (0,0)
    game.expect(game.read("_match_move_digits", 3) == b"001",
                "no se contó la primera colocación")
    game.press("\n")  # P2 at (0,5)
    game.expect(game.read("_match_move_digits", 3) == b"002",
                "no se contó la segunda colocación")
    game.press("\n")  # P1 tries occupied (0,0)
    game.expect(game.read("_match_move_digits", 3) == b"002",
                "se contó un intento de colocación inválido")
    game.press(KEY_RIGHT)
    game.press("\n")  # P1 at (0,1)
    game.expect(game.read("_match_move_digits", 3) == b"003",
                "el contador no continuó después de un intento inválido")
    for offset, digit in enumerate(b"009"):
        game.write("_match_move_digits", offset, digit)
    game.press(KEY_LEFT)  # P2 from (0,5) to (0,4)
    game.press("\n")
    game.expect(game.read("_match_move_digits", 3) == b"010",
                "el contador no pasó de 009 a 010")
    for offset, digit in enumerate(b"999"):
        game.write("_match_move_digits", offset, digit)
    game.press(KEY_RIGHT)  # P1 skips occupied cells to (0,2)
    game.press("\n")
    game.expect(game.read("_match_move_digits", 3) == b"999",
                "el contador desbordó al llegar a 999")
    game.press(KEY_ESC)
    game.expect(game.capture().getpixel((80, 88)) == RED,
                "la ventana de abandono no tiene fondo rojo")
    print("ok contador: colocaciones válidas e inválidas, diálogo rojo")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--emulator", type=Path, default=DEFAULT_EMULATOR)
    parser.add_argument("--rom-dir", type=Path)
    parser.add_argument("--sna", type=Path, default=ROOT / "boop.sna")
    parser.add_argument("--noi", type=Path, default=ROOT / "obj/boop.noi")
    args = parser.parse_args()
    executable = args.emulator.resolve()
    rom_dir = (args.rom_dir or executable.parent.parent / "web/roms").resolve()
    for test in (test_ejection, test_push, test_blocked, test_menu_help_off,
                 test_cat_win_before_trio_choice,
                 test_move_counter_and_negative_window):
        game = Game(executable, rom_dir, args.sna, args.noi)
        try:
            test(game)
        finally:
            game.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
