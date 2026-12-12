; bank 7: audio. audio_tick runs once a frame, after logic_tick (bank 6),
; in overscan, and returns to the bank that called logic_tick: its number
; is on the stack.
;
; The driver keeps no state: RAM is full. Every sound is a function of a
; source the game already keeps and that source's own clock:
;
; - channel 0, effects: the first source in audio_sources that is
;   sounding gives an effect (SFX_*) and t, its frames since it began (a
;   mode's from its timer, a turn's from shape_rot...). The effect is a
;   table of frames, played at t >> its rate; past its end, silence. A
;   source that stops (the mode moves on) stops its sound; one that comes
;   back from t = 0 starts it again. No queue, no overlap: the first
;   source wins, so the list is in priority order.
; - channel 1, drones: a level the game's state sets this frame (the
;   beam's hum from player_fire...), with no clock of its own but frame.
;
; The sounds are scripts/sfx.py's (task 30); their sources, but for the
; board holds', are task 31.
;
; Effect frames are two bytes, (volume << 4 | control), frequency, at a
; rate of 1, 2, 4 or 8 frames each, up to 127 of them: _sfx.asm, from
; scripts/sfx.py.

audio_ptr = hm_vars + 2         ; (2) the effect's table. hm_vars are the
                                ; kernels' and vblank's scratch: free in
                                ; overscan in every mode (the title's
                                ; masks end at hm_vars + 1)

    DEF_LBL audio_tick
;; channel 0: the first sounding source's effect, at its frame
            jsr audio_sources               ; X = SFX_* + 1, A = t; X = 0: none
            dex
            bmi ._audio_0_off
            ldy SFX_RATE,x                  ; t >> rate
            beq ._audio_0_at
._audio_0_rate
            lsr
            dey
            bne ._audio_0_rate
._audio_0_at
            cmp SFX_LEN,x
            bcs ._audio_0_off               ; past its end
            asl                             ; two bytes a frame
            tay
            lda SFX_LO,x
            sta audio_ptr
            lda SFX_HI,x
            sta audio_ptr + 1
            lda (audio_ptr),y               ; volume << 4 | control
            sta AUDC0                       ; (AUDC takes the low 4 bits)
            lsr
            lsr
            lsr
            lsr
            sta AUDV0
            iny
            lda (audio_ptr),y
            sta AUDF0
            jmp ._audio_1
._audio_0_off
            lda #0
            sta AUDV0

;; channel 1: the drone the game's state sets
._audio_1
            jsr audio_drone                 ; A = volume, X = control, Y = frequency
            sta AUDV1
            stx AUDC1
            sty AUDF1

;; back to the calling bank
            pla                             ; the calling bank
            tax
            lda TICK_RETURN_HI,x
            pha
            lda TICK_RETURN_LO,x
            pha
            txa
            tay
            jmp SWITCH_BANKS

; where each frame loop's tick returns to, by bank
TICK_RETURN_LO
    byte <(tick_return_0 - 1), <(tick_return_1 - 1)
TICK_RETURN_HI
    byte >(tick_return_0 - 1), >(tick_return_1 - 1)

;-----------------------------------------------------------------------
; the effects' sources, in priority order: return X = SFX_* + 1 and A = t
; (its frames since it began), or X = 0 for silence. No jsr in here (the
; stack: the calling bank's number, then this call).
audio_sources
            ldx game_mode
            cpx #GM_FAIL + 1
            bcs ._src_none
            cpx #GM_WIN
            bcc ._src_none                  ; play (task 31: shots, turns...)
            lda #MODE_FRAMES - 1            ; a hold: its frames in (overscan
            sec                             ; has counted its timer down
            sbc mode_timer                  ; once already: 0 on its first)
            ldx #SFX_MATCH + 1
            ldy game_mode
            cpy #GM_WIN
            beq ._src_done
            ldx #SFX_FAIL + 1
._src_done
            rts
._src_none
            ldx #0
            rts

; channel 1: A = volume, X = control, Y = frequency for this frame. No jsr
; in here. (Task 30 adds the title's rumble and the rest.)
audio_drone
            lda game_mode
            bne ._drone_off
            lda player_fire                 ; play: the beam hums as it charges,
            beq ._drone_off                 ; lower as the charge builds
            lsr
            lsr
            eor #DRONE_BEAM_F               ; 31 down to 18
            tay
            ldx #DRONE_BEAM_C
            lda #DRONE_BEAM_V
            rts
._drone_off
            lda #0
            tax
            tay
            rts

;-----------------------------------------------------------------------
; the effects and the drones' settings: scripts/sfx.py, which also writes
; a preview .wav of each (--wav DIR)
    include "_sfx.asm"
