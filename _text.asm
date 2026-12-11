; bank 5: text screens (stream B): the shift's instructions (GM_INSTRUCT),
; the boss's announcement (GM_BOSS), game over (GM_GAMEOVER).

; their vblank, from the dispatcher; for now, drawn as a board transition
; with no step
    DEF_LBL text_vblank
            JMP_LBL anim_vblank
