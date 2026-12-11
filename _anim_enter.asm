; bank 6: the entrances drawn by the game bank's kernels (stream C), and
; how each new board enters.

; how the new board enters, from the game bank's load_shape_return
; (game_mode: the mode whose end loaded it) or a transition's NEXT_ENTRANCE
; (game_mode: that transition). The game's first board shows the shift's
; instructions first.
    DEF_LBL next_board_mode
            ldx #GM_INSTRUCT
            lda game_mode
            cmp #GM_INTRO
            beq ._next_board_start
            ldx #GM_ENTER
._next_board_start
            JMP_LBL start_mode

; ANIM_STEP routines (anim_vblank): once a frame in vblank
anim_enter_cols
            rts
anim_enter_rows
            rts
