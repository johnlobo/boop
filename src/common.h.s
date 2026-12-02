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

;;===============================================================================
;; SPRITES
;;===============================================================================
.globl _g_palette0
.globl _s_font_0
.globl _s_small_numbers_00
.globl _s_small_numbers_01
.globl _s_small_numbers_02
.globl _s_small_numbers_03
.globl _s_small_numbers_04
.globl _s_small_numbers_05
.globl _s_small_numbers_06
.globl _s_small_numbers_07
.globl _s_small_numbers_08
.globl _s_small_numbers_09

.globl transparency_table



;;===============================================================================
;; CPCTELERA FUNCTIONS
;;===============================================================================
.globl cpct_disableFirmware_asm
.globl cpct_getScreenPtr_asm
.globl cpct_drawSprite_asm
.globl cpct_drawSpriteMasked_asm
.globl cpct_setVideoMode_asm
.globl cpct_setPalette_asm
.globl cpct_scanKeyboard_if_asm
.globl cpct_isKeyPressed_asm
.globl cpct_waitHalts_asm
.globl cpct_drawSolidBox_asm
.globl cpct_setSeed_mxor_asm
.globl cpct_isAnyKeyPressed_asm
.globl cpct_setInterruptHandler_asm
.globl cpct_waitVSYNC_asm
.globl _cpct_keyboardStatusBuffer
.globl cpct_waitVSYNCStart_asm
.globl cpct_getScreenToSprite_asm
.globl cpct_drawSpriteMaskedAlignedTable_asm
.globl cpct_pens2pixelPatternPairM0_asm
.globl sys_render_drawSpriteMaskedAlignedColorizeM0_asm
.globl cpct_getRandom_mxor_u8_asm
.globl cpct_hflipSpriteM0_asm
.globl cpct_px2byteM0_asm
.globl cpct_setPALColour_asm

;;===============================================================================
;; PUBLIC VARIBLES
;;===============================================================================

;; Keyboard constants
BUFFER_SIZE = 10
ZERO_KEYS_ACTIVATED = #0xFF





;; Nuevo interfaz: sprites opacos (src/assets/ui) y pens
.globl _s_logo_big
.globl _s_title_cats
.globl _s_menu_button
.globl _s_logo_small
.globl _s_ai_icon_1
.globl _s_ai_icon_2
.globl _s_ai_icon_3
.globl _s_ai_icon_4
.globl _s_cell_blue
.globl _s_cell_teal
.globl _s_cell_1a
.globl _s_cell_1b
.globl _s_cell_2a
.globl _s_cell_2b
.globl _s_cell_3a
.globl _s_cell_3b
.globl _s_cat_0
.globl _s_kitten_0
.globl _s_hud_cat_0
.globl _s_hud_kitten_0
.globl _s_cat_1
.globl _s_kitten_1
.globl _s_hud_cat_1
.globl _s_hud_kitten_1
.globl _s_cat_2
.globl _s_kitten_2
.globl _s_hud_cat_2
.globl _s_hud_kitten_2
.globl _s_cat_3
.globl _s_kitten_3
.globl _s_hud_cat_3
.globl _s_hud_kitten_3
.globl _s_cat_4
.globl _s_kitten_4
.globl _s_hud_cat_4
.globl _s_hud_kitten_4
S_CELL_W = 5
S_CELL_H = 19
S_PIECE_W = 5               ;; mascara entrelazada
S_PIECE_H = 12
S_HUD_PIECE_W = 6           ;; mascara entrelazada
S_LOGO_BIG_W = 45
S_LOGO_BIG_H = 36
S_TITLE_CATS_W = 36
S_TITLE_CATS_H = 31
S_MENU_BUTTON_W = 44
S_MENU_BUTTON_H = 21
S_LOGO_SMALL_W = 24
S_LOGO_SMALL_H = 20
S_AI_ICON_W = 6             ;; mascara entrelazada: 12 bytes por linea
S_AI_ICON_H = 13

PEN_BLACK        = 0
PEN_RED          = 3
PEN_PASTEL_YELLOW = 4
PEN_ORANGE       = 5
PEN_BRIGHT_BLUE  = 2
PEN_YELLOW       = 6
PEN_PASTEL_CYAN  = 7
PEN_GREEN        = 9
PEN_PASTEL_BLUE  = 11
PEN_SKY_BLUE     = 12
PEN_BRIGHT_CYAN  = 13
PEN_BLUE         = 14
PEN_WHITE        = 15
PATTERN_BLUE        = 0x3F   ;; pen 14 en los dos pixels
PATTERN_BRIGHT_BLUE = 0x0C   ;; pen 2 en los dos pixels
PAT_YELLOW      = 0x3C       ;; pen 6 / pen 6
PAT_BLUE_YELLOW = 0x3E       ;; izquierdo pen 14, derecho pen 6
PAT_BLUE_BBLUE  = 0x2E       ;; izquierdo pen 14, derecho pen 2
PAT_BBLUE_BLUE  = 0x1D       ;; izquierdo pen 2, derecho pen 14
PAT_BLACK_BLUE  = 0x15       ;; izquierdo pen 0, derecho pen 14
PAT_BLUE_BLACK  = 0x2A       ;; izquierdo pen 14, derecho pen 0

;; Font constants
FONT_WIDTH = 2
FONT_HEIGHT = 9

;; Score constants
SCORE_NUM_BYTES = 4

;; Sprites sizes
S_SMALL_NUMBERS_WIDTH = 2
S_SMALL_NUMBERS_HEIGHT = 5

;; Sprites sizes


;;===============================================================================
;; SOUND MODULE (Arkos Tracker 3 / AKG)
;;===============================================================================
.globl sys_sound_init
.globl sys_sound_stop
.globl sys_sound_start_music
.globl sys_sound_start_menu_music
.globl sys_sound_start_win_music
.globl sys_sound_start_lose_music
.globl sys_sound_play_sfx
.globl _snd_lines_found

;; BoopFX output IDs are linear and 1-based. Zero disables an unassigned event.
SFX_CURSOR  = 0
SFX_KITTEN  = 1    ;; PLACE SMALL CAT
SFX_CAT     = 2    ;; PLACE FAT CAT
SFX_EJECT   = 0
SFX_LINE    = 3    ;; MERGE 3 CATS

;;===============================================================================
;; DEFINED MACROS
;;===============================================================================
.mdelete BeginStruct
.macro BeginStruct struct
    struct'_offset = 0
.endm

.mdelete Field
.macro Field struct, field, size
    struct'_'field = struct'_offset
    struct'_offset = struct'_offset + size
.endm

.mdelete EndStruct
.macro EndStruct struct
    sizeof_'struct = struct'_offset
.endm

.mdelete ld__hl__hl_with_a
.macro ld__hl__hl_with_a
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
.endm

.mdelete test_hl_0
.macro test_hl_0
    ld a, l
    or h
.endm

.globl sys_messages_pen_bg
.mdelete m_msg_w_background
.macro m_msg_w_background bk
    ld a, #(bk)                         ;; text background pen (see messages.s)
    ld (sys_messages_pen_bg), a
    ld h, #(bk)                         ;;
    ld l, #(bk)                         ;;
    call cpct_px2byteM0_asm             ;;
    ex af, af'                          ;;
    ld a, l                             ;;
    ex af, af'                          ;;
.endm

