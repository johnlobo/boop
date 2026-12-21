#!/usr/bin/env python3
"""Comprueba en obj/boop.map lo que el guardado en disco necesita de la memoria.

Durante save_load/save_write/save_clear (src/sys/save.s) el juego activa la ROM
baja (0x0000-0x3FFF) y la ROM alta (0xC000-0xFFFF) para llamar a AMSDOS. Todo
lo que se ejecuta o se lee en ese tiempo tiene que estar en RAM visible, entre
0x4000 y 0xBFFF. Hoy se cumple solo por el orden de enlazado: este script hace
que un cambio que lo rompa falle en `make test` en vez de colgar el juego al
guardar. Ademas, _save_select_disc reinicia AMSDOS con KL INIT BACK y tope
0xABFF; AMSDOS reserva por debajo hasta 0xA700, asi que el binario debe acabar
antes.

Uso: python3 tests/check_memory.py [obj/boop.map]
"""
import re
import sys
from pathlib import Path

ROM_LOW_END = 0x4000      # primera direccion por encima de la ROM baja
AMSDOS_LOW = 0xA700       # AMSDOS usa 0xA700..0xABFF tras KL INIT BACK

# Modulos cuyo codigo corre con las ROM activas: el guardado, el cambio de
# interrupciones del juego y las rutinas de firmware/ROM de CPCtelera.
ROM_WINDOW_MODULES = {"man_save", "system_system", "cpct_firmware"}
# Simbolos sueltos que se ejecutan o se leen en esa ventana.
ROM_WINDOW_SYMBOLS = {"cpct_waitVSYNC_asm", "_cpct_mode_rom_status"}

SYMBOL = re.compile(r"^\s+([0-9A-F]{8})\s+(\S+)\s+(\S+)\s*$")
AREA = re.compile(r"^\s+([0-9A-F]{8})\s+(s__\w+|l__\w+)\s*$")


def parse(path):
    symbols, areas = {}, {}
    for line in Path(path).read_text().splitlines():
        m = SYMBOL.match(line)
        if m:
            symbols[m.group(2)] = (int(m.group(1), 16), m.group(3))
            continue
        m = AREA.match(line)
        if m:
            areas[m.group(2)] = int(m.group(1), 16)
    return symbols, areas


def check(path):
    symbols, areas = parse(path)
    errors = []
    watched = {name: addr for name, (addr, module) in symbols.items()
               if module in ROM_WINDOW_MODULES or name in ROM_WINDOW_SYMBOLS}
    if "save_write" not in watched or "_cpct_mode_rom_status" not in watched:
        errors.append("no encuentro save_write o _cpct_mode_rom_status en el map")
    for name, addr in sorted(watched.items(), key=lambda kv: kv[1]):
        if addr < ROM_LOW_END:
            errors.append(f"{name} en 0x{addr:04X}: queda bajo la ROM baja durante el guardado")
        elif addr >= 0xC000:
            errors.append(f"{name} en 0x{addr:04X}: queda bajo la ROM alta durante el guardado")
    data = areas.get("s__DATA")
    if data is None:
        errors.append("no encuentro s__DATA en el map")
    elif data < ROM_LOW_END:
        errors.append(f"_DATA empieza en 0x{data:04X}: los buffers de guardado quedarian bajo la ROM baja")
    end = areas.get("s__GSFINAL")
    if end is None:
        errors.append("no encuentro s__GSFINAL en el map")
    elif end >= AMSDOS_LOW:
        errors.append(f"el binario acaba en 0x{end:04X}: pisa la memoria de AMSDOS (0x{AMSDOS_LOW:04X})")
    return errors, len(watched), data, end


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "obj" / "boop.map"
    errors, count, data, end = check(path)
    if errors:
        for e in errors:
            print("FALLO memoria:", e)
        return 1
    print(f"ok memoria: {count} simbolos de la ventana de ROM >= 0x4000, "
          f"_DATA en 0x{data:04X}, fin en 0x{end:04X} < 0x{AMSDOS_LOW:04X}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
