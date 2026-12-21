# Boop

Juego de estrategia para Amstrad CPC 6128. Coloca gatitos y gatos en un tablero de 6 × 6: cada pieza empuja a sus vecinas y puedes convertir tríos de piezas en gatos. Gana quien forme una línea de tres gatos propios.

## Jugar

Carga `boop.dsk` en la unidad A de un CPC 6128 o un emulador compatible y ejecuta:

```text
RUN"BOOP"
```

En el menú, **Game** permite elegir **Ascension**, **1 Player** o **2 Players**. En Ascension, la fila **Start** ofrece **New** o **Continue** si existe una partida guardada. Pulsa **Enter** en Game para iniciar con la opción Start seleccionada. La ayuda de empuje empieza desactivada.

| Tecla | Acción |
| --- | --- |
| Cursores | Elegir opción o casilla |
| Enter | Confirmar opción o colocar pieza |
| Espacio | Alternar gatito y gato durante el combate |
| H | Activar o desactivar las marcas discontinuas de empuje |
| M | Activar o desactivar la música |
| Esc | Preguntar si quieres abandonar el combate |

En Ascension hay cuatro rivales y cuatro tableros. La cabecera indica la ronda y los movimientos del combate. Al vencer se guarda la siguiente ronda en `BOOP.SAV`; al perder o al ganar el título se borra el guardado. **New** borra de inmediato la partida anterior. Abandonar un combate conserva el último punto de control. Si falla la escritura, el juego muestra un aviso.

Para continuar en otro momento, conserva una copia **escribible** del disco con `BOOP.SAV`. La versión web de BluePixel guarda los archivos modificados en el almacenamiento de ese navegador. Espera a que aparezca el aviso de guardado antes de cerrar la pestaña. Las imágenes `.sna` y `.cdt` permiten jugar, pero necesitan un disco escribible montado para guardar la ascensión.

## Compilar y comprobar

Requiere CPCtelera, con `CPCT_PATH` apuntando a su instalación. `make` genera `boop.dsk`, `boop.sna` y `boop.cdt`. Las pruebas con emulador necesitan Pillow (`pip install -r tests/requirements.txt`).

```sh
make
make test
python3 tests/ui_smoke.py
python3 tests/boop_smoke.py
python3 tests/campaign_smoke.py
```

`make test` ejecuta las reglas en Z80 y comprueba en `obj/boop.map` que el código y los datos del guardado quedan entre `0x4000` y `0xBFFF` y que el binario no llega a la memoria de AMSDOS (`tests/check_memory.py`). Las pruebas con emulador usan `../tools/BluePixel/build/bluepixel-headless` y sus ROM; las tres aceptan `--emulator` y `--rom-dir` para usar otra ruta. Los recursos de interfaz se explican en [assets/ui/README.md](assets/ui/README.md), y la generación de audio en [assets/sound/AT3_AUDIO.md](assets/sound/AT3_AUDIO.md).

## Créditos y publicación

El proyecto utiliza [CPCtelera](https://github.com/lronaldo/cpctelera) y el reproductor de [Arkos Tracker 3](https://www.julien-nevo.com/arkostracker/). Antes de publicar el código o distribuir las imágenes, faltan por confirmar el autor o autores, los créditos de gráficos y música, y la licencia propia de Boop. Los avisos de licencia de las herramientas incluidas no establecen por sí solos la licencia del juego.
