; bank 6: the exits drawn by the game bank's kernels (stream D), which
; exit a hold plays, and the tank.

; X = GM_WIN, GM_FAIL or GM_INTRO: its hold ran out (the game bank's
; mode_timeout, in overscan). Start an exit (X = it; JMP_LBL start_mode),
; or load the board now (JMP_LBL timeout_load, X as given)
    DEF_LBL hold_timeout
            JMP_LBL timeout_load

; ANIM_STEP routines (anim_vblank): once a frame in vblank
anim_win_erase
            rts
anim_fail_shake
            rts
anim_fail_rows
            rts
anim_fail_cols
            rts

; once a frame in overscan, from logic_tick (no jsr in it: the stack)
tank_tick
            rts
