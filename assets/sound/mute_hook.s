;; --- boop: music mute (assets/sound/mute_hook.s) ---
;; Replaces the player's call to its sound effect mixer. A = music mixer.
;; When muted, drops the three music volumes and closes every channel; the
;; effects are mixed on top as usual.
.globl _snd_music_muted
_boop_mix_effects:
    ld hl,#_snd_music_muted
    bit 0,(hl)
    jr z,_boop_mix_go
    ld hl,#0
    ld (PLY_AKG_PSGREG9),hl
    xor a
    ld (PLY_AKG_PSGREG8),a
    ld a,#63
_boop_mix_go:
    jp PLY_AKG_PLAYSOUNDEFFECTSSTREAM
