; bank 6: the entrances drawn by the game bank's kernels (stream C), and
; how each new board enters.

; how the new board enters, from the game bank's load_shape_return
; (game_mode: the mode whose end loaded it) or a transition's NEXT_ENTRANCE
; (game_mode: that transition). The game's first board shows the shift's
; instructions first; a dry tank's (after the fail it forced) is game
; over. (A shift's title and a boss's announcement come before the pour:
; GM_SINK's NEXT_LEVEL.) The entrances take turns: position plus shift, mod 3, picks spin
; & burst, column drop or row slide (no RAM: a shape tried again enters
; the same way). A table, not a division: this
; runs in the overscan that loads the shape, which has little time left
    DEF_LBL next_board_mode
            ldx #GM_FORM                    ; a load at the pour's end: it forms
            lda game_mode
            cmp #GM_POUR
            beq ._next_board_start
            cmp #GM_INTRO                   ; a new game: its shift's title (the
            bne ._next_board_play           ; tutorial's own at board 0); the
            ldx #GM_HOWTO                   ; title's idle: how to play
            lda game_opts
            and #OPT_ATTRACT
            bne ._next_board_how
            ldx #GM_INSTRUCT
            lda level_counter
            bne ._next_board_start
            ldx #GM_TUTORIAL
            bne ._next_board_start          ; always
._next_board_how
            lda #0
            sta how_page
            beq ._next_board_start          ; always
._next_board_play
            ldx #GM_GAMEOVER                ; the tank ran dry (tank_tick):
            lda tank_dry                    ; the shift is lost (empty, after
            cmp #TANK_EMPTY                 ; a fail: nothing left to shoot)
            bcs ._next_board_start
            lda level_counter               ; the entrance: by position plus
            LEVEL_SHIFT                     ; shift, mod 3 (the shift's mod 3
            tay                             ; first: two lookups, no loop, as
            lda level_counter               ; this overscan has little to
            and #LEVEL_POS                  ; spare)
            clc
            adc SHIFT_MOD3,y
            tay
            ldx ENTER_BY_MOD3,y
._next_board_start
            JMP_LBL start_mode

; each shift's number mod 3
SHIFT_MOD3
SHIFT_I SET 0
    REPEAT NUM_SHIFTS
    byte SHIFT_I % 3
SHIFT_I SET SHIFT_I + 1
    REPEND
; by (position + shift) mod 3, position + the shift's mod 3 (0 to
; LEVEL_POS + 2) (the game's shifts start at 1)
ENTER_BY_MOD3
SHIFT_I SET 0
    REPEAT LEVEL_POS + 3
      IF SHIFT_I % 3 == 0
    byte GM_ENTER_ROWS
      ENDIF
      IF SHIFT_I % 3 == 1
    byte GM_ENTER
      ENDIF
      IF SHIFT_I % 3 == 2
    byte GM_ENTER_COLS
      ENDIF
SHIFT_I SET SHIFT_I + 1
    REPEND

;-----------------------------------------------------------------------
; the column drop and the row slide, from the board transitions sketches:
; the centre line (column 2, or row 2) alone comes in (a short bouncy drop
; from above on board_y, or a slide from the right on board_x, easing in),
; then the lines either side of it replicate out (1 and 3), then the outer
; two (0 and 4). The game bank draws the board from grid_gfx: each frame
; the step builds it from grid as load_gfx does, with only the shown lines'
; cells. From ENTER_ANIM_STAGE_2 on that is load_gfx's board exactly, and
; the offset is 0 well before the end (ENTER_ANIM_FRAMES, the dispatcher's
; FAR_FRAMES for both), so play starts as it does after spin & burst.
; No RAM of their own: the frame comes from mode_timer.
ENTER_ANIM_FRAMES = 64
ENTER_ANIM_STAGE_1 = 32 ; frames in: lines 1 and 3 join
ENTER_ANIM_STAGE_2 = 44 ; and 0 and 4: the full board, held to the end

; ANIM_STEP routines (anim_vblank): once a frame in vblank
anim_enter_cols
            jsr anim_enter_stage
            sta hm_vars                     ; the columns shown
            lda #3
            sta hm_vars+1                   ; every row
            lda #0
            cpx #ENTER_DROP_FRAMES
            bcs ._enter_cols_y
            lda ENTER_DROP_Y,x
._enter_cols_y
            sta board_y
            jmp anim_enter_gfx

anim_enter_rows
            jsr anim_enter_stage
            sta hm_vars+1                   ; the rows shown
            lda #3
            sta hm_vars                     ; every column
            lda #0
            cpx #ENTER_SLIDE_FRAMES
            bcs ._enter_rows_x
            lda ENTER_SLIDE_X,x
._enter_rows_x
            sta board_x
            jmp anim_enter_gfx

; X = frames into the entrance (0 on its first), A = the lines shown as a
; reach from the centre + 1: 1 the centre line, 2 three lines, 3 all five
anim_enter_stage
            lda #ENTER_ANIM_FRAMES
            sec
            sbc mode_timer
            tax
            lda #1
            cpx #ENTER_ANIM_STAGE_1
            bcc ._enter_stage_done
            lda #2
            cpx #ENTER_ANIM_STAGE_2
            bcc ._enter_stage_done
            lda #3
._enter_stage_done
            rts

; grid_gfx from grid as load_gfx makes it ($ff a block, 0 none; 5 bytes a
; column, column 0 first; a column's grid bits 3..7 to its bytes 4..0),
; keeping only the cells within hm_vars of the centre column (2) and
; hm_vars+1 of the centre row: a cell shows if ENTER_DIST < that.
; Scratch: hm_vars+2 (the column's bits), hm_vars+3 (the column)
anim_enter_gfx
            ldx #24
            ldy #4
._enter_gfx_col
            lda grid,y
            lsr
            lsr
            lsr
            sta hm_vars+2
            lda ENTER_DIST,y
            cmp hm_vars
            bcc ._enter_gfx_col_shown
            lda #0
            sta hm_vars+2                   ; a column not shown yet: empty
._enter_gfx_col_shown
            sty hm_vars+3
            ldy #4                          ; the row: ENTER_DIST is symmetric,
._enter_gfx_row                             ; so either order will do
            lda #0
            lsr hm_vars+2
            bcc ._enter_gfx_cell
            lda ENTER_DIST,y
            cmp hm_vars+1
            lda #0
            bcs ._enter_gfx_cell
            lda #$ff
._enter_gfx_cell
            sta grid_gfx,x
            dex
            dey
            bpl ._enter_gfx_row
            ldy hm_vars+3
            dey
            bpl ._enter_gfx_col
            rts

; a line's distance from the centre line
ENTER_DIST
    byte 2, 1, 0, 1, 2

; the centre column's drop: board_y (lines down) by frame. A fall from 12
; lines up (the play kernel's most), a bounce of 4 lines and one of 1-2.
; round(-12 (1 - (t/10)^2)) for 10 frames, then -4 sin(pi t/10) for 10,
; then -1.5 sin(pi t/6) for 6
ENTER_DROP_Y
    byte -12, -12, -12, -11, -10, -9, -8, -6, -4, -2
    byte -1, -2, -3, -4, -4, -4, -3, -2, -1, 0
    byte -1, -1, -2, -1, -1, 0
ENTER_DROP_FRAMES = . - ENTER_DROP_Y

; the middle row's slide in from the right: board_x (pixels right) by
; frame, easing out: round(35 (1 - t/28)^3)
ENTER_SLIDE_X
    byte 35, 31, 28, 25, 22, 19, 17, 15, 13, 11, 9, 8, 7, 5
    byte 4, 4, 3, 2, 2, 1, 1, 1, 0
ENTER_SLIDE_FRAMES = . - ENTER_SLIDE_X

    IF ENTER_DROP_FRAMES > ENTER_ANIM_STAGE_1 || ENTER_SLIDE_FRAMES > ENTER_ANIM_STAGE_1
        ECHO "the entrances' centre line still moves when the others join"
        ERR
    ENDIF
