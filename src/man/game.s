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

.include "man/game.h.s"
.include "man/menu.h.s"
.include "man/match.h.s"
.include "man/help.h.s"
.include "man/ai.h.s"
.include "man/menu_level.h.s"
.include "man/save.h.s"
.include "cpctelera.h.s"
.include "../common.h.s"
.include "sys/render.h.s"
.include "sys/messages.h.s"
.include "sys/input.h.s"
.include "sys/text.h.s"
.include "sys/system.h.s"

.module game_system

;;
;; Game state constants
;;
GAME_STATE_MENU      = 0
GAME_STATE_PLAYING   = 1
GAME_STATE_HELP      = 2
GAME_STATE_AI_SELECT = 3   ;; AI level picker (1-player only)

;;
;; Start of _DATA area
;;
.area _DATA

_game_state:         .db 0
_game_loaded_string: .asciz " GAME LOADED - V.125"
_campaign_active:: .db 0
_campaign_stage::  .db 0
_push_help_enabled:: .db 0
_campaign_round1: .asciz "ROUND 1: GATITO TIMIDO"
_campaign_round2: .asciz "ROUND 2: GATO JUGUETON"
_campaign_round3: .asciz "ROUND 3: GATA ASTUTA"
_campaign_round4: .asciz "FINAL: MAESTRO FELINO"
_campaign_note1: .asciz "EMPTY BOARD"
_campaign_note2: .asciz "1 KITTEN EACH PLACED"
_campaign_note3: .asciz "2 KITTENS EACH PLACED"
_campaign_note4: .asciz "CAT AND KITTEN EACH PLACED"
_campaign_notes:
   .dw _campaign_note1, _campaign_note2, _campaign_note3, _campaign_note4
_campaign_rounds:
   .dw _campaign_round1, _campaign_round2, _campaign_round3, _campaign_round4
_campaign_title: .asciz "LEYENDA FELINA!"
_campaign_save_error: .asciz "SAVE FAILED - CHECK DISK"

.if BOOP_DEBUG_BUILD
_match_debug_banner_msg: .asciz "** DEBUG **"
.endif

;;
;; Start of _CODE area
;;
.area _CODE

;;-----------------------------------------------------------------
;;
;; sys_game_init
;;
;;  Initializes the game: render, splash screen, random seed, menu
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
sys_game_init::
   call sys_render_init
   call sys_sound_init

   m_msg_w_background PEN_BRIGHT_BLUE
   ld e, #6                            ;; x
   ld d, #78                           ;; y
   ld b, #44                           ;; h
   ld c, #60                           ;; w
   ld a, #1                            ;; wait for a key
   ld hl, #_game_loaded_string         ;; message
   call sys_messages_show

   ;; set random seed using hl from message show
   call cpct_setSeed_mxor_asm

   ;; Read the campaign checkpoint before drawing the menu. A bad or absent
   ;; save simply leaves CONTINUE unavailable.
   call save_load
   ;; AMSDOS ROM initialization resets CPC inks; restore our palette.
   call sys_render_init

   ;; Start in menu state with menu music
   xor a
   ld (_game_state), a
   call sys_sound_start_menu_music
   call man_menu_init

   ret

;;-----------------------------------------------------------------
;;
;; sys_game_update
;;
;;  Main game update, called every frame. Dispatches by state.
;;  Input:
;;  Output:
;;  Modified: AF, BC, DE, HL
;;
sys_game_update::
   call cpct_waitVSYNC_asm
   call _sgu_dispatch
.if BOOP_DEBUG_BUILD
   call _match_debug_draw_banner    ;; always redrawn last, so it stays on top
.endif
   ret

.if BOOP_DEBUG_BUILD
;;-----------------------------------------------------------------
;;
;; _match_debug_draw_banner
;;
;;  Debug-only (BOOP_DEBUG_BUILD, match.h.s). Draws "** DEBUG **" centered
;;  at the top of the screen. Called every frame, after whatever the
;;  current game state drew, so it's never overwritten.
;;  11 chars * 2 bytes/char = 22 bytes wide; x = (80-22)/2 = 29.
;;  Input:  -
;;  Output: -
;;  Modified: AF, BC, DE, HL
;;
_match_debug_draw_banner:
   cpctm_screenPtr_asm DE, CPCT_VMEM_START_ASM, 29, 0
   ld hl, #_match_debug_banner_msg
   ;; sys_text_draw_string's C is NOT a pen index — it's a 0-5 index into
   ;; text.s's _swapColors table (only 6 hardcoded font colours exist).
   ;; 1 = Bright Yellow. (Using a raw pen number here, e.g. 6, reads past
   ;; the table into unrelated memory — corrupted/invisible glyphs.)
   ld c, #1                            ;; Bright Yellow
   call sys_text_draw_string
   ret
.endif

;; The actual per-state dispatch — a real subroutine (not inlined into
;; sys_game_update) so every one of its many early "ret"s below still
;; converges back to the single call site above, letting the debug banner
;; draw unconditionally after every frame regardless of which branch ran.
_sgu_dispatch:
   ld a, (_game_state)
   or a
   jr z, _sgu_menu
   cp #GAME_STATE_PLAYING
   jp z, _sgu_playing
   cp #GAME_STATE_HELP
   jp z, _sgu_help
   jp _sgu_ai_select               ;; GAME_STATE_AI_SELECT = 3

_sgu_menu:
   call man_menu_update

   ;; Check if player confirmed a selection
   ld a, (man_menu_confirmed)
   or a
   ret z                            ;; not confirmed yet, stay in menu

   ;; confirmed=5 means HELP was selected
   cp #5
   jp z, _sgu_goto_help

   cp #3
   jr z, _sgu_new_campaign
   cp #4
   jr z, _sgu_continue_campaign

   push af
   xor a
   ld (_campaign_active), a
   pop af

   ;; confirmed=1 means ONE PLAYER → show AI level picker first
   cp #1
   jr nz, _sgu_goto_playing

   ld a, #GAME_STATE_AI_SELECT
   ld (_game_state), a
   call man_menu_level_init
   ret

_sgu_goto_playing:
   ;; TWO PLAYERS or returning from AI-select: start match directly
   ld a, #GAME_STATE_PLAYING
   ld (_game_state), a
   call sys_sound_start_music
   call man_match_init
   ret

_sgu_new_campaign:
   ld a, (save_valid)
   or a
   jr z, _sgu_new_ready             ;; no old checkpoint to clear
   call sys_sound_stop              ;; stop menu music for firmware disk I/O
   call save_clear                  ;; NEW starts a distinct run immediately
   push af
   call sys_render_init             ;; firmware may reset the palette
   pop af
   call _campaign_warn_if_unsaved
_sgu_new_ready:
   xor a
   ld (_campaign_stage), a
   jr _sgu_campaign_start

_sgu_continue_campaign:
   ld a, (save_valid)
   or a
   ret z
   ld a, (save_stage)
   ld (_campaign_stage), a
_sgu_campaign_start:
   ld a, #1
   ld (_campaign_active), a
   ld a, (_campaign_stage)
   ld (man_ai_level), a          ;; round N is played against opponent N
   call _campaign_show_intro
   ld a, #GAME_STATE_PLAYING
   ld (_game_state), a
   call sys_sound_start_music
   call man_match_init
   ret

;; Round window: opponent on the first line, what is already on the board on
;; the second (rounds 2-4 start with pieces placed, see _match_campaign_opening).
_campaign_show_intro:
   ld a, (_campaign_stage)
   add a, a
   ld e, a
   ld d, #0
   ld hl, #_campaign_notes
   add hl, de
   ld c, (hl)
   inc hl
   ld b, (hl)
   ld (sys_messages_line2), bc
   ld hl, #_campaign_rounds
   add hl, de
   ld e, (hl)
   inc hl
   ld d, (hl)
   ex de, hl
   push hl
   m_msg_w_background PEN_BRIGHT_BLUE
   pop hl
   ld e, #8
   ld d, #72
   ld b, #51
   ld c, #64
   ld a, #1
   call sys_messages_show
   ld hl, #0
   ld (sys_messages_line2), hl      ;; other windows have a single line
   ret

_campaign_warn_if_unsaved:
   or a
   ret nz
   ld hl, #_campaign_save_error
   push hl
   m_msg_w_background PEN_RED
   pop hl
   jr _campaign_message_draw
_campaign_message:
   push hl
   m_msg_w_background PEN_GREEN
   pop hl
_campaign_message_draw:
   ld e, #8
   ld d, #78
   ld b, #39
   ld c, #64
   ld a, #1
   jp sys_messages_show

_sgu_goto_help:
   ld a, #GAME_STATE_HELP
   ld (_game_state), a
   call man_help_init
   ret

_sgu_ai_select:
   call man_menu_level_update

   ld a, (man_menu_level_done)
   or a
   ret z                            ;; still choosing

   cp #2
   jr z, _sgu_ai_select_cancel      ;; ESC: back to menu

   ;; Level confirmed → start match (man_menu_confirmed still = 1 = ONE PLAYER)
   ld a, #GAME_STATE_PLAYING
   ld (_game_state), a
   call sys_sound_start_music
   call man_match_init
   ret

_sgu_ai_select_cancel:
   ;; Player pressed ESC: return to the menu.
   xor a
   ld (_game_state), a
   ld (man_menu_confirmed), a       ;; reset so menu doesn't auto-confirm again
   call sys_sound_start_menu_music
   call man_menu_init
   ret

_sgu_playing:
   call man_match_update

   ;; Check if the player abandoned the match
   ld a, (_match_cancelled)
   or a
   ret z

   ld a, (_campaign_active)
   or a
   jr z, _sgu_match_to_menu
   ld a, (_match_winner)
   cp #1
   jr z, _sgu_campaign_won_round
   cp #2
   jr nz, _sgu_match_to_menu          ;; voluntary abandon keeps checkpoint
   call save_clear                    ;; defeat ends this Ascension run
   push af
   call sys_render_init               ;; disk firmware may reset the palette
   pop af
   call _campaign_warn_if_unsaved
   jr _sgu_match_to_menu
_sgu_campaign_won_round:
   ld a, (_campaign_stage)
   inc a
   cp #4
   jr z, _sgu_campaign_complete
   ld (_campaign_stage), a
   call save_write
   push af
   call sys_render_init
   pop af
   call _campaign_warn_if_unsaved
   jp _sgu_campaign_start

_sgu_campaign_complete:
   call save_clear
   push af
   call sys_render_init
   pop af
   call _campaign_warn_if_unsaved
   ld hl, #_campaign_title
   call _campaign_message

_sgu_match_to_menu:
   xor a
   ld (_campaign_active), a

   ;; Transition back to menu
   xor a
   ld (_game_state), a              ;; GAME_STATE_MENU = 0
   call sys_sound_start_menu_music
   call man_menu_init
   ret

_sgu_help:
   call man_help_update

   ;; Return to menu when done
   ld a, (man_help_done)
   or a
   ret z                            ;; not done yet, stay on help screen

   xor a
   ld (_game_state), a
   ;; Help uses the menu track already playing; keep its current position.
   call man_menu_init
   ret
