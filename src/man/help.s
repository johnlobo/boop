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

.include "man/help.h.s"
.include "cpctelera.h.s"
.include "../common.h.s"
.include "sys/render.h.s"
.include "sys/uitext.h.s"
.include "sys/input.h.s"
.include "sys/util.h.s"

.module man_help

;;
;; Pantalla de ayuda en dos paginas: assets/ui/mockups/help.png y help2.png.
;; Dos cajas negras con x 15..144 (borde izquierdo en pixel impar) y textos
;; en celdas x 21 (byte 11 con UITEXT_SHIFT) y x 68 (byte 34).
HELP_D        = UITEXT_DOUBLE
HELP_DS       = UITEXT_DOUBLE|UITEXT_SHIFT
HELP_SS       = UITEXT_SINGLE|UITEXT_SHIFT
HELP_S        = UITEXT_SINGLE

.area _DATA

man_help_done:: .db 0   ;; set to 1 when player presses Enter on the last page
_help_page:     .db 0   ;; 0 = rules, 1 = more rules and controls
_help_held:     .db 0   ;; Enter still down: wait for release

_help_p1_str0: .asciz "GOAL"
_help_p1_str1: .asciz "ON THE 6X6 BOARD, LINE UP 3"
_help_p1_str2: .asciz "OF YOUR CATS, OR GET ALL 8"
_help_p1_str3: .asciz "OF YOUR CATS ON IT, TO WIN."
_help_p1_str4: .asciz "LINES CAN ALSO BE DIAGONAL."
_help_p1_str5: .asciz "BOOP"
_help_p1_str6: .asciz "A NEW KITTEN PUSHES AWAY THE"
_help_p1_str7: .asciz "KITTENS AROUND IT. A CAT"
_help_p1_str8: .asciz "PUSHES CATS AND KITTENS."
_help_p1_str9: .asciz "PUSHED OFF? BACK TO YOU."
_help_p1_str10: .asciz "BLOCKED PIECES STAY PUT."
_help_p1_foot: .asciz "PRESS ENTER FOR MORE"
_help_p2_str0: .asciz "MORE CATS"
_help_p2_str1: .asciz "3 OF YOURS IN A LINE, WITH A"
_help_p2_str2: .asciz "KITTEN AMONG THEM, TURN INTO"
_help_p2_str3: .asciz "3 CATS IN YOUR RESERVE."
_help_p2_str4: .asciz "ALL 8 OF YOURS ON THE BOARD?"
_help_p2_str5: .asciz "ONE KITTEN COMES BACK TO YOU"
_help_p2_str6: .asciz "AS A CAT."
_help_p2_str7: .asciz "CONTROLS"
_help_p2_str8: .asciz "ARROWS"
_help_p2_str9: .asciz "MOVE CURSOR"
_help_p2_str10: .asciz "SPACE"
_help_p2_str11: .asciz "TOGGLE PIECE"
_help_p2_str12: .asciz "ENTER"
_help_p2_str13: .asciz "PLACE PIECE"
_help_p2_str14: .asciz "ESC"
_help_p2_str15: .asciz "QUIT MATCH"
_help_p2_foot: .asciz "PRESS ENTER FOR MENU"

;; x, y, flags, tinta, fondo, cadena
_help_page1:
   .db 11,  50, HELP_DS, PEN_YELLOW,       PEN_BLACK
   .dw _help_p1_str0
   .db 11,  64, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str1
   .db 11,  73, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str2
   .db 11,  82, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str3
   .db 11,  91, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str4
   .db 11, 110, HELP_DS, PEN_YELLOW,       PEN_BLACK
   .dw _help_p1_str5
   .db 11, 124, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str6
   .db 11, 133, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str7
   .db 11, 142, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str8
   .db 11, 151, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str9
   .db 11, 160, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p1_str10
   .db 20, 176, HELP_D,  PEN_PASTEL_YELLOW, PEN_BLUE
   .dw _help_p1_foot
   .db UITEXT_END

_help_page2:
   .db 11,  50, HELP_DS, PEN_YELLOW,       PEN_BLACK
   .dw _help_p2_str0
   .db 11,  64, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str1
   .db 11,  73, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str2
   .db 11,  82, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str3
   .db 11,  91, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str4
   .db 11, 100, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str5
   .db 11, 109, HELP_SS, PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str6
   .db 11, 123, HELP_DS, PEN_YELLOW,       PEN_BLACK
   .dw _help_p2_str7
   .db 11, 137, HELP_SS, PEN_PASTEL_CYAN,  PEN_BLACK
   .dw _help_p2_str8
   .db 34, 137, HELP_S,  PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str9
   .db 11, 145, HELP_SS, PEN_PASTEL_CYAN,  PEN_BLACK
   .dw _help_p2_str10
   .db 34, 145, HELP_S,  PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str11
   .db 11, 153, HELP_SS, PEN_PASTEL_CYAN,  PEN_BLACK
   .dw _help_p2_str12
   .db 34, 153, HELP_S,  PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str13
   .db 11, 161, HELP_SS, PEN_PASTEL_CYAN,  PEN_BLACK
   .dw _help_p2_str14
   .db 34, 161, HELP_S,  PEN_WHITE,        PEN_BLACK
   .dw _help_p2_str15
   .db 20, 176, HELP_D,  PEN_PASTEL_YELLOW, PEN_BLUE
   .dw _help_p2_foot
   .db UITEXT_END

.area _CODE

;;-----------------------------------------------------------------
;; _help_box
;;   Caja negra x 15..144 desde la linea B, C lineas de alto.
;;   Modified: AF, BC, DE, HL
;;
_help_box:
   push bc
   ld c, #7
   ld de, #CPCT_VMEM_START_ASM
   call cpct_getScreenPtr_asm        ;; HL = byte 7 (x 14, 15)
   pop bc
   ld b, c                           ;; B = height
   push hl
   push bc
   ex de, hl
   ld a, #PAT_BLUE_BLACK
   ld c, #1
   call cpct_drawSolidBox_asm
   pop bc
   pop hl
   inc hl                            ;; bytes 8..71: two boxes of 32 (max 63)
   push hl
   push bc
   ex de, hl
   xor a
   ld c, #32
   call cpct_drawSolidBox_asm
   pop bc
   pop hl
   ld de, #32
   add hl, de
   push hl
   push bc
   ex de, hl
   xor a
   ld c, #32
   call cpct_drawSolidBox_asm
   pop bc
   pop hl
   ld de, #32
   add hl, de                        ;; byte 72 (x 144, 145)
   ex de, hl
   ld a, #PAT_BLACK_BLUE
   ld c, #1
   jp cpct_drawSolidBox_asm

;;-----------------------------------------------------------------
;; man_help_draw
;;  Draws the page selected by _help_page.
;;  Modified: AF, BC, DE, HL
;;
man_help_draw:
   ld a, #PATTERN_BLUE
   call sys_render_fill_screen

   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 28, 19
   ld hl, #_s_logo_small
   ld c, #S_LOGO_SMALL_W
   ld b, #S_LOGO_SMALL_H
   call cpct_drawSprite_asm

   ld a, (_help_page)
   or a
   jr nz, _mhd_page2

   ld b, #44
   ld c, #56
   call _help_box
   ld b, #104
   ld c, #68
   call _help_box
   ld hl, #_help_page1
   jp sys_uitext_draw_list

_mhd_page2:
   ld b, #44
   ld c, #74
   call _help_box
   ld b, #120
   ld c, #52
   call _help_box
   ld hl, #_help_page2
   jp sys_uitext_draw_list

;;-----------------------------------------------------------------
;; _help_show
;;  Fades to the current page.
;;  Modified: AF, BC, DE, HL
;;
_help_show:
   call sys_util_fadeOut
   call man_help_draw
   jp sys_util_fadeIn

;;-----------------------------------------------------------------
;;
;; man_help_init
;;
;;  Shows the first help page.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
man_help_init::
   xor a
   ld (man_help_done), a
   ld (_help_page), a
   inc a
   ld (_help_held), a          ;; the Enter that opened help may still be down
   jr _help_show

;;-----------------------------------------------------------------
;;
;; man_help_update
;;
;;  Called every frame while the help screen is active. Each new press
;;  of Enter turns the page; on the last one sets man_help_done=1 so
;;  game.s returns to the menu.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
man_help_update::
   ld hl, #Key_Return
   call cpct_isKeyPressed_asm
   or a
   jr nz, _mhu_pressed
   ld (_help_held), a          ;; released (A = 0)
   ret

_mhu_pressed:
   ld a, (_help_held)
   or a
   ret nz                      ;; same press as before

   ld a, #1
   ld (_help_held), a
   ld a, (_help_page)
   or a
   jr nz, _mhu_exit
   inc a
   ld (_help_page), a
   jr _help_show

_mhu_exit:
   ld a, #1
   ld (man_help_done), a
   ret
