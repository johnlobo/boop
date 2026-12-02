;;-----------------------------LICENSE NOTICE------------------------------------
;;
;;  This program is free software: you can redistribute it and/or modify
;;  it under the terms of the GNU Lesser General Public License as published by
;;  the Free Software Foundation, either version 3 of the License, or
;;  (at your option) any later version.
;;
;;  This program is distributed in the hope that it will be useful,
;;  but WITHOUT ANY WARRANTY; without even the implied warranty of
;;  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;;  GNU Lesser General Public License for more details.
;;
;;  You should have received a copy of the GNU Lesser General Public License
;;  along with this program.  If not, see <http://www.gnu.org/licenses/>.
;;-------------------------------------------------------------------------------

.include "man/menu.h.s"
.include "cpctelera.h.s"
.include "../common.h.s"
.include "sys/render.h.s"
.include "sys/uitext.h.s"
.include "sys/input.h.s"
.include "sys/util.h.s"
.include "man/save.h.s"
.include "man/game.h.s"


.module man_menu

;; Pantalla de titulo (assets/ui/mockups/title.png). Arriba/abajo eligen fila,
;; izquierda/derecha cambian el valor y Enter inicia el modo elegido. GAME ofrece Ascension,
;; 1 Player y 2 Players; START solo aparece con Ascension. Cada fila visible
;; usa una caja de 96x16 px (amarilla la elegida). Al moverse solo se repintan
;; las filas que cambian.
MENU_BTN_X       = 16         ;; caja: x en bytes
MENU_BTN_W       = 48
MENU_BTN_DY      = 3          ;; la caja empieza 3 lineas sobre el texto
MENU_BTN_H       = 16
MENU_ROW_Y       = 105        ;; texto de la primera fila
MENU_ROW_PITCH   = 21         ;; (x21 en _menu_draw_row)
MENU_LABEL_X     = 17
MENU_VALUE_X     = 37
MENU_HELP_X      = 36
MENU_ROWS        = 4
MENU_ROW_GAME    = 0
MENU_ROW_START   = 1
MENU_ROW_PUSH    = 2
MENU_ROW_HELP    = 3

.area _DATA

_menu_game_label:   .asciz "GAME"
_menu_start_label:  .asciz "START"
_menu_push_label:   .asciz "PUSH HELP"
_menu_help_label:   .asciz "HELP"
_menu_val_ascension:.asciz "< ASCENSION >"
_menu_val_solo:     .asciz "< 1 PLAYER  >"
_menu_val_versus:   .asciz "< 2 PLAYERS >"
_menu_val_new:      .asciz "<    NEW    >"
_menu_val_continue: .asciz "< CONTINUE  >"
_menu_val_only_new: .asciz "     NEW     "    ;; sin partida guardada
_menu_val_on:       .asciz "<    ON     >"
_menu_val_off:      .asciz "<    OFF    >"
_menu_hint_string:  .asciz "ARROWS CHOOSE   ENTER SELECT"
_menu_music_string: .asciz "M MUSIC ON/OFF"
_menu_star_string:  .asciz "+"    ;; el caracter se cambia por estrella

;; Estrellas: x en bytes, y, pen, glyph ('+' centro en pixel impar, '*' par)
_menu_stars:
   .db 14, 59, PEN_BRIGHT_CYAN, '+
   .db 39, 60, PEN_PASTEL_BLUE, '+
   .db 64, 57, PEN_YELLOW,      '*
   .db 19, 74, PEN_SKY_BLUE,    '+
   .db 59, 72, PEN_SKY_BLUE,    '+
MENU_NUM_STARS = 5

man_menu_selected::  .db 0      ;; fila elegida
man_menu_confirmed:: .db 0      ;; 1=solo,2=versus,3=new,4=continue,5=help
man_menu_game::      .db 0      ;; 0=Ascension, 1=1 Player, 2=2 Players
man_menu_asc::       .db 0      ;; 0=NEW, 1=CONTINUE
_mdr_row:            .db 0
_mdr_y:              .db 0

.area _CODE

;;-----------------------------------------------------------------
;;
;; man_menu_draw
;;
;;  Draws the four menu rows.
;;  Modified: AF, BC, DE, HL
;;
man_menu_draw::
   xor a
_mmd_loop:
   push af
   call _menu_draw_row
   pop af
   inc a
   cp #MENU_ROWS
   jr nz, _mmd_loop
   ret

;;-----------------------------------------------------------------
;; _menu_draw_row
;;  Input:  A = row (0..3)
;;  Modified: AF, BC, DE, HL
;;
_menu_draw_row:
   ld (_mdr_row), a
   ld e, a
   add a, a
   add a, a
   add a, e                          ;; x5
   add a, a
   add a, a                          ;; x20
   add a, e                          ;; x21
   add a, #MENU_ROW_Y
   ld (_mdr_y), a
   sub #MENU_BTN_DY
   ld b, a
   ld c, #MENU_BTN_X
   ld de, #CPCT_VMEM_START_ASM
   call cpct_getScreenPtr_asm
   ex de, hl                         ;; DE = box
   ld a, (_mdr_row)
   cp #MENU_ROW_START
   jr nz, _mdr_check_selected
   ld a, (man_menu_game)
   or a
   jr z, _mdr_check_selected
   ;; The second line belongs only to Ascension. Clear the old contents
   ;; when GAME switches to a quick match.
   ld a, #PATTERN_BLUE
   ld c, #MENU_BTN_W
   ld b, #MENU_BTN_H
   jp cpct_drawSolidBox_asm
_mdr_check_selected:
   ld a, (_mdr_row)
   ld hl, #man_menu_selected
   cp (hl)
   jr nz, _mdr_unselected
   ld a, #PAT_YELLOW
   ld c, #MENU_BTN_W
   ld b, #MENU_BTN_H
   call cpct_drawSolidBox_asm
   ld l, #PEN_BLACK
   ld h, #PEN_YELLOW
   jr _mdr_colors
_mdr_unselected:
   ld a, #PATTERN_BLUE
   ld c, #MENU_BTN_W
   ld b, #MENU_BTN_H
   call cpct_drawSolidBox_asm
   ld l, #PEN_WHITE
   ld h, #PEN_BLUE
_mdr_colors:
   call sys_uitext_set_colors
   ld a, (_mdr_row)
   cp #MENU_ROW_HELP
   jr nz, _mdr_labelled
   ld c, #MENU_HELP_X
   ld hl, #_menu_help_label
   jr _mdr_text

_mdr_labelled:
   ld hl, #_menu_game_label
   or a
   jr z, _mdr_label
   ld hl, #_menu_start_label
   cp #MENU_ROW_START
   jr z, _mdr_label
   ld hl, #_menu_push_label
_mdr_label:
   ld c, #MENU_LABEL_X
   call _mdr_text
   ld a, (_mdr_row)
   or a
   jr z, _mdr_val_game
   cp #MENU_ROW_START
   jr z, _mdr_val_asc
   ld a, (_push_help_enabled)
   or a
   ld hl, #_menu_val_off
   jr z, _mdr_value
   ld hl, #_menu_val_on
   jr _mdr_value
_mdr_val_game:
   ld a, (man_menu_game)
   or a
   ld hl, #_menu_val_ascension
   jr z, _mdr_value
   dec a
   ld hl, #_menu_val_solo
   jr z, _mdr_value
   ld hl, #_menu_val_versus
   jr _mdr_value
_mdr_val_asc:
   ld a, (save_valid)
   or a
   ld hl, #_menu_val_only_new
   jr z, _mdr_value
   ld a, (man_menu_asc)
   or a
   ld hl, #_menu_val_new
   jr z, _mdr_value
   ld hl, #_menu_val_continue
_mdr_value:
   ld c, #MENU_VALUE_X
   ;; fall through

;; C = x in bytes, HL = string; draws on the current row
_mdr_text:
   push hl
   ld a, (_mdr_y)
   ld b, a
   ld de, #CPCT_VMEM_START_ASM
   call cpct_getScreenPtr_asm
   ex de, hl                         ;; DE = video
   pop hl
   ld a, #UITEXT_DOUBLE
   jp sys_uitext_draw

;;-----------------------------------------------------------------
;;
;; _menu_draw_static
;;
;;  Draws everything on the title screen that never changes.
;;  Modified: AF, BC, DE, HL
;;
_menu_draw_static:
   ld a, #PATTERN_BLUE
   call sys_render_fill_screen

   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 17, 20
   ld hl, #_s_logo_big
   ld c, #S_LOGO_BIG_W
   ld b, #S_LOGO_BIG_H
   call cpct_drawSprite_asm

   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 22, 69
   ld hl, #_s_title_cats
   ld c, #S_TITLE_CATS_W
   ld b, #S_TITLE_CATS_H
   call cpct_drawSprite_asm

   ld hl, #_menu_stars
   ld b, #MENU_NUM_STARS
_mds_star:
   push bc
   ld c, (hl)                        ;; x
   inc hl
   ld b, (hl)                        ;; y
   inc hl
   ld a, (hl)                        ;; pen
   inc hl
   ld e, (hl)                        ;; glyph
   inc hl
   push hl
   ld hl, #_menu_star_string
   ld (hl), e
   push bc
   ld l, a
   ld h, #PEN_BLUE
   call sys_uitext_set_colors
   pop bc
   ld de, #CPCT_VMEM_START_ASM
   call cpct_getScreenPtr_asm
   ex de, hl
   ld hl, #_menu_star_string
   ld a, #UITEXT_SINGLE
   call sys_uitext_draw
   pop hl
   pop bc
   djnz _mds_star

   ld l, #PEN_PASTEL_CYAN
   ld h, #PEN_BLUE
   call sys_uitext_set_colors
   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 12, 184
   ld hl, #_menu_hint_string
   ld a, #UITEXT_SINGLE
   call sys_uitext_draw
   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 26, 193
   ld hl, #_menu_music_string
   ld a, #UITEXT_SINGLE
   jp sys_uitext_draw

;;-----------------------------------------------------------------
;;
;; man_menu_init
;;
;;  Draws the whole title screen. Only used when coming from another screen.
;;  ASCENSION starts on CONTINUE when there is a saved game, so that Enter
;;  does not overwrite it by accident.
;;  Modified: AF, BC, DE, HL
;;
man_menu_init::
   xor a
   ld (man_menu_selected), a
   ld (man_menu_confirmed), a
   ld a, (save_valid)
   or a
   jr z, _mmi_asc
   ld a, #1
_mmi_asc:
   ld (man_menu_asc), a
   call sys_util_fadeOut
   call _menu_draw_static
   call man_menu_draw
   call sys_util_fadeIn
   ret

;;-----------------------------------------------------------------
;;
;; man_menu_update
;;
;;  Updates the main menu each frame: cursor navigation and confirm.
;;  Modified: AF, BC, DE, HL
;;
man_menu_update::
   jp sys_input_menu_update          ;; tail call: debounced input dispatch

;;-----------------------------------------------------------------
;; Menu input action routines — called by sys_input_menu_update
;;-----------------------------------------------------------------

_menu_input_up::
   ld a, (man_menu_selected)
   cp #MENU_ROW_PUSH
   jr nz, _miu_up_simple
   ld a, (man_menu_game)
   or a
   ld a, #MENU_ROW_START
   jr z, _miu_move
   xor a                             ;; skip empty START row
   jr _miu_move
_miu_up_simple:
   dec a
   jr _miu_move

_menu_input_down::
   ld a, (man_menu_selected)
   or a
   jr nz, _miu_down_simple
   ld a, (man_menu_game)
   or a
   ld a, #MENU_ROW_START
   jr z, _miu_move
   ld a, #MENU_ROW_PUSH              ;; skip empty START row
   jr _miu_move
_miu_down_simple:
   inc a
_miu_move:
   and #(MENU_ROWS - 1)              ;; wraps both ways (4 rows)
   ld e, a
   ld a, (man_menu_selected)         ;; row to unhighlight
   ld d, a
   ld a, e
   ld (man_menu_selected), a
   push de
   ld a, d
   call _menu_draw_row
   pop de
   ld a, e
   jp _menu_draw_row

_menu_input_left::
   ld b, #0
   jr _mic_dispatch

_menu_input_right::
   ld b, #1
_mic_dispatch:
   ld a, (man_menu_selected)
   cp #MENU_ROW_HELP
   ret z
   or a
   jr z, _mic_game
   cp #MENU_ROW_PUSH
   ld hl, #_push_help_enabled
   jr z, _mic_flip
   ld a, (save_valid)                ;; START: nothing to continue
   or a
   ret z
   ld hl, #man_menu_asc
_mic_flip:
   ld a, (hl)
   xor #1
   ld (hl), a
   ld a, (man_menu_selected)
   jp _menu_draw_row

_mic_game:
   ld a, (man_menu_game)
   ld c, a
   ld a, b
   or a
   ld a, c
   jr nz, _mic_game_right
   dec a
   cp #0xFF
   jr nz, _mic_game_set
   ld a, #2
   jr _mic_game_set
_mic_game_right:
   inc a
   cp #3
   jr nz, _mic_game_set
   xor a
_mic_game_set:
   ld (man_menu_game), a
   ld a, #MENU_ROW_GAME
   call _menu_draw_row
   ld a, #MENU_ROW_START
   jp _menu_draw_row

_menu_input_confirm::
   ld a, (man_menu_selected)
   or a
   jr z, _mico_game
   cp #MENU_ROW_START
   jr z, _mico_asc
   cp #MENU_ROW_PUSH
   jr z, _menu_input_right
   ld a, #5                          ;; HELP
   jr _mico_set
_mico_game:
   ld a, (man_menu_game)
   or a
   jr nz, _mico_quick
   jr _mico_asc                      ;; launch the selected NEW/CONTINUE value
_mico_quick:
   ;; GAME values 1/2 are leaf choices 1/2.
   jr _mico_set
_mico_asc:
   ld a, (man_menu_asc)
   add a, #3                         ;; 3 = new, 4 = continue
_mico_set:
   ld (man_menu_confirmed), a
   ret
