; bank 7: audio. audio_tick runs once a frame, after logic_tick (bank 6),
; and returns to the bank that called logic_tick: its number is on the
; stack. (No sound yet.)

    DEF_LBL audio_tick
            ; (the sound driver goes here)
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
