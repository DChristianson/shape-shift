; bank 6: the game's logic, once a frame. Both frame loops call logic_tick
; in their overscan (the game bank's and the screens bank's), with X = their
; bank. The board's flags first (tutor_flags_tick, bank 7), then the rules
; (movement, the tank), then the tutorial's (tutor_tick, bank 7: its full
; tank, the tint), which chains to audio_tick (bank 7), which returns to
; that bank. The bank number waits on the stack meanwhile: with the call,
; 3 bytes at most.

    DEF_LBL logic_tick
            txa
            pha                             ; the bank to come back to
            JMP_LBL tutor_flags_tick
    DEF_LBL logic_rules
            jsr move_tick                   ; (_move.asm: no jsr in it)
            jsr move_tint                   ;   (the board where move_tick left it)
            jsr tank_tick                   ; (_anim_exit.asm: no jsr in it)
            JMP_LBL tutor_tick

;-----------------------------------------------------------------------
; board transitions: a transition the game bank's kernels draw (GM_FAR):
; from the dispatcher (far_vblank) after the game bank's input, run its
; step (ANIM_STEP, a line per transition) and go back for the rest of the
; game bank's vblank. A step may jsr once (the stack: this jsr, and its)
    DEF_LBL anim_vblank
            jsr anim_step
            lda player_input                ; no beam in a transition: as if fire
            ora #$80                        ; were up (play takes a held fire as
            sta player_input                ; a fresh press: it charges the same)
            JMP_LBL board_vblank
anim_step
            ldx game_mode
            lda ANIM_STEP_HI-GM_FAR,x
            pha
            lda ANIM_STEP_LO-GM_FAR,x
            pha
anim_none
            rts

ANIM_STEP_LO
    byte <(anim_none - 1)           ; GM_ENTER
    byte <(anim_none - 1)           ; GM_INSTRUCT
    byte <(anim_none - 1)           ; GM_BOSS
    byte <(anim_none - 1)           ; GM_GAMEOVER
    byte <(anim_enter_cols - 1)     ; GM_ENTER_COLS
    byte <(anim_enter_rows - 1)     ; GM_ENTER_ROWS
    byte <(anim_none - 1)           ; GM_WIN_COLLAPSE
    byte <(anim_win_erase - 1)      ; GM_WIN_ERASE
    byte <(anim_fail_shake - 1)     ; GM_FAIL_SHAKE
    byte <(anim_fail_rows - 1)      ; GM_FAIL_ROWS
    byte <(anim_fail_cols - 1)      ; GM_FAIL_COLS
    byte <(anim_none - 1)           ; GM_POUR
    byte <(anim_none - 1)           ; GM_FORM
    byte <(anim_none - 1)           ; GM_SINK
    byte <(anim_none - 1)           ; GM_VICTORY
    byte <(anim_none - 1)           ; GM_HOWTO
    byte <(anim_none - 1)           ; GM_SHIFT_OVER
    byte <(anim_none - 1)           ; GM_TUTORIAL
ANIM_STEP_HI
    byte >(anim_none - 1)           ; GM_ENTER
    byte >(anim_none - 1)           ; GM_INSTRUCT
    byte >(anim_none - 1)           ; GM_BOSS
    byte >(anim_none - 1)           ; GM_GAMEOVER
    byte >(anim_enter_cols - 1)     ; GM_ENTER_COLS
    byte >(anim_enter_rows - 1)     ; GM_ENTER_ROWS
    byte >(anim_none - 1)           ; GM_WIN_COLLAPSE
    byte >(anim_win_erase - 1)      ; GM_WIN_ERASE
    byte >(anim_fail_shake - 1)     ; GM_FAIL_SHAKE
    byte >(anim_fail_rows - 1)      ; GM_FAIL_ROWS
    byte >(anim_fail_cols - 1)      ; GM_FAIL_COLS
    byte >(anim_none - 1)           ; GM_POUR
    byte >(anim_none - 1)           ; GM_FORM
    byte >(anim_none - 1)           ; GM_SINK
    byte >(anim_none - 1)           ; GM_VICTORY
    byte >(anim_none - 1)           ; GM_HOWTO
    byte >(anim_none - 1)           ; GM_SHIFT_OVER
    byte >(anim_none - 1)           ; GM_TUTORIAL
    IF ANIM_STEP_HI - ANIM_STEP_LO != GM_LAST - GM_FAR + 1
        ECHO "ANIM_STEP: a line per transition, GM_FAR to GM_LAST"
        ERR
    ENDIF
