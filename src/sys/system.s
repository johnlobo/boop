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

.module system_system

.include "sys/sound.h.s"
.include "system.h.s"
.globl sys_sound_poll_mute_key
.include "common.h.s"
.include "cpctelera.h.s"
.include "sys/render.h.s"
.globl cpct_reenableFirmware_asm
.globl cpct_enableLowerROM_asm
.globl cpct_disableLowerROM_asm
.globl cpct_enableUpperROM_asm
.globl cpct_disableUpperROM_asm
.globl _cpct_mode_rom_status

;;
;; Start of _DATA area 
;;
.area _DATA

nInterrupt:: .db 0

;;
;; Start of _CODE area
;; 
.area _CODE



;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
set_int_handler:
	ld hl, #0x38
	ld (hl), #0xc3
	inc hl
	ld (hl), #<int_handler1
	inc hl
	ld (hl), #>int_handler1
	inc hl
	ld (hl), #0xc9
   m_reset_nInterrupt                           ;; reset number of interruption
	ret


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called on the first interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler1:
   ;;cpctm_setBorder_asm HW_WHITE
   m_inc_nInterrupt                                ;;increment the number of interruption
	ld hl, #int_handler2
 	call cpct_setInterruptHandler_asm	
	ret

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler2:
   ;;cpctm_setBorder_asm HW_RED

   m_inc_nInterrupt                                ;;increment the number of interruption

	call cpct_scanKeyboard_if_asm
   call sys_sound_poll_mute_key


	ld hl, #int_handler3
   call cpct_setInterruptHandler_asm
	ret

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler3:
   ;;cpctm_setBorder_asm HW_GREEN

   m_inc_nInterrupt                                ;;increment the number of interruption

	ld hl, #int_handler4
   call cpct_setInterruptHandler_asm
	ret

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler4:
   ;;cpctm_setBorder_asm HW_BLUE

   m_inc_nInterrupt                                ;;increment the number of interruption

	ld hl, #int_handler5
   call cpct_setInterruptHandler_asm
	ret

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler5:
   ;;cpctm_setBorder_asm HW_ORANGE

   m_inc_nInterrupt

   ld a, (_snd_music_active)
   or a
   jr z, int_handler5_exit
   exx
   ex af, af'
   push af
   push bc
   push de
   push hl
   call _PLY_AKG_PLAY
   pop hl
   pop de
   pop bc
   pop af
   ex af, af'
   exx
int_handler5_exit:
	ld hl, #int_handler6
   call cpct_setInterruptHandler_asm
	ret

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;DESCRIPTION
;; Called every interruption
;;
;;DESTROYS: AF, BC, DE
;;
int_handler6:
   ;;cpctm_setBorder_asm HW_PURPLE

   m_reset_nInterrupt

	ld hl, #int_handler1
   call cpct_setInterruptHandler_asm
	ret



;;-----------------------------------------------------------------
;;
;; sys_system_disable_firmware
;; Disable firmware
;;  Input:  
;;  Output: 
;;  Destroyed: af, bc,de, hl
;;
sys_system_disable_firmware::
   call cpct_disableFirmware_asm
   ld (_system_firmware_irq), hl
   ld hl, #int_handler1
   call cpct_waitVSYNC_asm
   halt
   halt
   call cpct_waitVSYNC_asm
   call cpct_setInterruptHandler_asm
   
   ret

;; Temporarily restore ROM interrupts for AMSDOS file I/O. Music must be
;; stopped by the caller before entering firmware.
;;
;; The firmware must not change what is on screen. Its interrupt handler takes
;; the screen mode and ROM state from C' (B' = Gate Array port), which the game
;; and the music player leave with anything, and rewrites the inks from its own
;; table, which still holds the boot colours. So both are set up here.
sys_system_enable_firmware::
   call cpct_enableLowerROM_asm
   call cpct_enableUpperROM_asm
   di
   ld a, (_cpct_mode_rom_status)     ;; mode 0 and the ROMs enabled above
   exx
   ld b, #0x7F
   ld c, a
   exx
   ex af, af'
   or a                             ;; carry' = 0: not inside an interrupt
   ex af, af'
   ld hl, (_system_firmware_irq)
   call cpct_reenableFirmware_asm   ;; returns with interrupts enabled

   ld hl, #_system_fw_inks
   xor a                            ;; A = pen
_ssef_ink:
   ld b, (hl)
   ld c, b                          ;; same colour twice: no flashing
   inc hl
   push af
   push hl
   call #0xBC32                     ;; SCR SET INK
   pop hl
   pop af
   inc a
   cp #16
   jr nz, _ssef_ink
   ld bc, #0
   call #0xBC38                     ;; SCR SET BORDER: black
   ret

sys_system_restore_game_irq::
   di
   call cpct_disableLowerROM_asm
   call cpct_disableUpperROM_asm
   call cpct_disableFirmware_asm
   ld hl, #int_handler1
   call cpct_setInterruptHandler_asm
   ei
   ret

.area _DATA
_system_firmware_irq: .dw 0
;; Firmware colour of each pen: same as PALETTE0 (cfg/image_conversion.mk)
_system_fw_inks: .db 0, 13, 2, 3, 25, 15, 24, 23, 16, 22, 10, 14, 11, 20, 1, 26


