;; Ascension checkpoint on the currently mounted AMSDOS disk.
;; Four bytes: 'B', 'P', next opponent (0..3), xor checksum.
.module man_save
.include "man/save.h.s"
.include "sys/system.h.s"

.area _DATA
save_stage:: .db 0
save_valid:: .db 0
_save_name: .ascii "BOOP.SAV"
_save_disc_cmd: .db 'D, 'I, 'S, 0xC3  ;; "DISC"
_save_silent_cmd: .db 0x81          ;; hidden BIOS SET MESSAGE (CTRL/A)
_save_disc_far: .ds 3
_save_buffer: .ds 2048

.area _CODE
save_load::
   xor a
   ld (save_valid), a
   call sys_system_enable_firmware
   call _save_select_disc
   jr nc, _sl_done
   ld b, #8
   ld hl, #_save_name
   ld de, #_save_buffer
   call #0xBC77                     ;; CAS IN OPEN
   jr nc, _sl_done
   call #0xBC80                     ;; CAS IN CHAR
   jr nc, _sl_close
   cp #'B
   jr nz, _sl_close
   call #0xBC80
   jr nc, _sl_close
   cp #'P
   jr nz, _sl_close
   call #0xBC80
   jr nc, _sl_close
   cp #4
   jr nc, _sl_close
   ld (save_stage), a
   xor #0xE7
   ld (_save_check), a
   call #0xBC80
   jr nc, _sl_close
_save_check = .+1
   cp #0
   jr nz, _sl_close
   ld a, #1
   ld (save_valid), a
_sl_close:
   call #0xBC7A                     ;; CAS IN CLOSE
_sl_done:
   call sys_system_restore_game_irq
   ret

;; A = stage to save. Returns A=1 on success, A=0 on failure.
save_write::
   ld (save_stage), a
   xor a
   ld (save_valid), a
   call sys_system_enable_firmware
   call _save_select_disc
   jr nc, _sw_fail
   ld b, #8
   ld hl, #_save_name
   ld de, #_save_buffer
   call #0xBC8C                     ;; CAS OUT OPEN
   jr nc, _sw_fail
   ld a, #'B
   call #0xBC95
   jr nc, _sw_abandon
   ld a, #'P
   call #0xBC95
   jr nc, _sw_abandon
   ld a, (save_stage)
   call #0xBC95
   jr nc, _sw_abandon
   ld a, (save_stage)
   xor #0xE7
   call #0xBC95
   jr nc, _sw_abandon
   call #0xBC8F                     ;; CAS OUT CLOSE
   jr nc, _sw_fail
   call sys_system_restore_game_irq
   ld a, #1
   ld (save_valid), a
   ret
_sw_abandon:
   call #0xBC92                     ;; CAS OUT ABANDON
_sw_fail:
   call sys_system_restore_game_irq
   xor a
   ret

;; Invalidate the checkpoint after starting a new run, a defeat or the title.
;; A=1 on successful disk write, A=0 on failure; RAM is invalidated either way.
save_clear::
   xor a
   ld (save_valid), a
   ld a, #0xFF
   ld (save_stage), a
   call sys_system_enable_firmware
   call _save_select_disc
   jr nc, _sc_fail
   ld b, #8
   ld hl, #_save_name
   ld de, #_save_buffer
   call #0xBC8C
   jr nc, _sc_fail
   ld a, #0xFF
   call #0xBC95
   jr nc, _sc_abandon
   call #0xBC8F
   jr nc, _sc_fail
   call sys_system_restore_game_irq
   ld a, #1
   ret
_sc_abandon:
   call #0xBC92                     ;; CAS OUT ABANDON
_sc_fail:
   call sys_system_restore_game_irq
   xor a
   ret

;; BASIC's RUN restores the cassette vectors to tape before entering the
;; binary. Select AMSDOS again, and fail cleanly when no disk ROM is present.
_save_select_disc:
   ld hl, #_save_disc_cmd
   call #0xBCD4                     ;; KL FIND COMMAND
   jr c, _ssd_found
   ;; A RUN binary loses BASIC's background ROM registrations. Restore
   ;; AMSDOS in its reserved upper RAM area, then look up its RSX again.
   ld c, #7
   ld de, #0x8000
   ld hl, #0xABFF
   call #0xBCCE                     ;; KL INIT BACK
   ld hl, #_save_disc_cmd
   call #0xBCD4
   ret nc
_ssd_found:
   ld (_save_disc_far), hl
   ld a, c
   ld (_save_disc_far + 2), a
   xor a                             ;; RSX parameter count
   rst #0x18                        ;; KL FAR CALL through 3-byte address
   .dw _save_disc_far
   ;; Missing disks and absent save files must return an error to the game
   ;; instead of replacing its screen with an interactive Retry prompt.
   ld hl, #_save_silent_cmd
   call #0xBCD4
   jr nc, _ssd_ready
   ld (_save_disc_far), hl
   ld a, c
   ld (_save_disc_far + 2), a
   ld a, #0xFF
   rst #0x18
   .dw _save_disc_far
_ssd_ready:
   scf
   ret
