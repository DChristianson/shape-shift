; bank 6: the exits drawn by the game bank's kernels (stream D), which
; exit a hold plays, and the tank.
;
; An exit edits grid_gfx (col * 5 + row, $ff a block, 0 none: load_gfx),
; board_x, board_y and board_color once a frame in vblank (anim_vblank);
; the game bank's kernels draw them. Its frame t counts up from 0 (t =
; its FAR_FRAMES - mode_timer: on its first, mode_timer is FAR_FRAMES).
; The kernels can't move or fade a single cell, so a cell moves a row (or
; a column) at a time, and fades or flashes by showing on only some frames.
; An exit ends with board_x and board_y 0 (the next board draws with them)
; and needn't clear the board: its end loads the next.
;
; anim_state (3 bytes) is an exit's own while it runs; hm_vars is scratch
; within the step (the kernels set it later in vblank).

EXIT_ERASE_FRAMES = 96  ; GM_WIN_ERASE
EXIT_DROP_FRAMES = 110  ; GM_FAIL_SHAKE: the shake, then the drop
EXIT_ROWS_FRAMES = 90   ; GM_FAIL_ROWS
EXIT_COLS_FRAMES = 90   ; GM_FAIL_COLS
EXIT_SHAKE = 24         ; a fail exit's first frames: the board shakes
EXIT_ERASE_SPAN = 80    ; the erase's frames: the blocks share them
EXIT_STEP = 10          ; rows and cols: frames between moves
EXIT_BLINK = 16         ; the last cell's blink, then it's gone
DROP_STEP_MASK = 1      ; a falling cell moves a row every 2 frames

; X = GM_WIN, GM_FAIL or GM_INTRO: its hold ran out (the game bank's
; mode_timeout, in overscan). Start an exit (X = it; JMP_LBL start_mode),
; or load the board now (JMP_LBL timeout_load, X as given). A win's exit
; takes turns by shape (the erase, stream C's collapse); a fail's is one
; of three by frame mod 3 (the fail comes when the player's shot does)
    DEF_LBL hold_timeout
            cpx #GM_WIN
            beq ._hold_win
            cpx #GM_FAIL
            bne ._hold_load                 ; the intro: no exit
            lda frame
            and #$0f                        ; (mod 3 of 16: 0 a little more often)
._hold_mod3
            cmp #3
            bcc ._hold_fail
            sbc #3
            bcs ._hold_mod3                 ; always
._hold_fail
            adc #GM_FAIL_SHAKE              ; carry clear: shake, rows or cols
            tax
            bne ._hold_start                ; always
._hold_win
            ldx #GM_WIN_ERASE
            lda level_counter
            lsr
            bcc ._hold_start
            ldx #GM_WIN_COLLAPSE
._hold_start
            JMP_LBL start_mode
._hold_load
            JMP_LBL timeout_load

; ANIM_STEP routines (anim_vblank): once a frame in vblank. Each may jsr
; once more (the stack): the exit_ helpers below don't jsr

;-----------------------------------------------------------------------
; GM_WIN_ERASE, "random erase": the blocks flash and go one at a time, in
; random order, EXIT_ERASE_SPAN frames shared among them (ERASE_PERIOD).
;   anim_state    the random byte
;   anim_state+1  the flashing cell; $ff: pick one, $fe: none left
;   anim_state+2  the cell's period << 4 | its frames left
anim_win_erase
            lda #EXIT_ERASE_FRAMES
            sec
            sbc mode_timer
            bne ._erase_run
            ldx #NUM_COLUMNS * NUM_COLUMNS - 1 ; the first frame: count the blocks
            ldy #0
._erase_count
            lda grid_gfx,x
            beq ._erase_count_next
            iny
._erase_count_next
            dex
            bpl ._erase_count
            lda ERASE_PERIOD,y
            sta anim_state+2                ; (no frames left)
            stx anim_state+1                ; X = $ff: pick one
            lda frame
            ora #1                          ; (never 0)
            sta anim_state
._erase_run
            jsr exit_rand
            ldx anim_state+1
            inx
            beq ._erase_pick                ; $ff
            bmi ._erase_done                ; $fe: none left
            dex
            dec anim_state+2
            lda anim_state+2
            and #$0f
            beq ._erase_clear
            and #2                          ; flash: 2 frames on, 2 off
            beq ._erase_flash
            lda #$ff
._erase_flash
            sta grid_gfx,x
._erase_done
            rts
._erase_clear
            sta grid_gfx,x                  ; A = 0: gone
._erase_pick
            lda anim_state                  ; a random cell to start from
            and #31
            cmp #NUM_COLUMNS * NUM_COLUMNS
            bcc ._erase_from
            sbc #NUM_COLUMNS * NUM_COLUMNS
._erase_from
            tax
            jsr exit_scan
            bcc ._erase_found
            ldx #$fe                        ; none left
._erase_found
            stx anim_state+1
            lda anim_state+2                ; its frames: the period
            and #$f0
            sta hm_vars
            lsr
            lsr
            lsr
            lsr
            ora hm_vars
            sta anim_state+2
            rts

;-----------------------------------------------------------------------
; GM_FAIL_SHAKE, "random drop": the board shakes and reddens (exit_shake),
; then blocks drop out at random: a random column's lowest block falls a
; row every DROP_STEP_MASK + 1 frames, fading (shown on fewer frames) as
; it falls, and goes below the board. Two fall at once; the next starts
; as one goes. A column's falling blocks are always below its others, so
; a block only ever falls into empty cells.
;   anim_state    the random byte
;   anim_state+1  the falling blocks, one a byte: rows fallen (0-3: it
;   anim_state+2  fades no more after 3) << 5 | its cell; $ff: none
anim_fail_shake
            lda #EXIT_DROP_FRAMES
            sec
            sbc mode_timer
            tay                             ; t
            bne ._drop_run
            lda #$ff                        ; the first frame
            sta anim_state+1
            sta anim_state+2
            lda frame
            ora #1                          ; (never 0)
            sta anim_state
._drop_run
            jsr exit_shake
            bcs ._drop_fall
            rts                             ; shaking
._drop_fall
            tya                             ; Y = frames since
            and #DROP_STEP_MASK
            bne ._drop_draw
            ; a step: take the falling blocks out, then put them a row down
            ldx #2
._drop_clear
            lda anim_state,x
            bmi ._drop_clear_next
            and #$1f
            tay
            lda #0
            sta grid_gfx,y
._drop_clear_next
            dex
            bne ._drop_clear
            ldx #2
._drop_move
            lda anim_state,x
            bmi ._drop_move_next
            and #$1f
            tay
            lda EXIT_ROW,y
            cmp #NUM_COLUMNS - 1
            beq ._drop_out                  ; off the bottom
            lda anim_state,x
            cmp #$60                        ; carry set: faded as far as it goes,
            bcc ._drop_fade
            sbc #$20                        ;   so the row only
._drop_fade
            clc
            adc #$21                        ; a row down, a row fallen
            sta anim_state,x
            bpl ._drop_move_next            ; always
._drop_out
            lda #$ff
            sta anim_state,x
._drop_move_next
            dex
            bne ._drop_move
            ; a free slot: a random column's lowest block starts to fall
            ; (none there: the next column's to the left)
            ldx #2
._drop_free
            lda anim_state,x
            bmi ._drop_pick
            dex
            bne ._drop_free
            beq ._drop_draw                 ; always
._drop_pick
            stx hm_vars                     ; the slot
            jsr exit_rand
            and #7
            cmp #NUM_COLUMNS
            bcc ._drop_col
            sbc #NUM_COLUMNS
._drop_col
            tay
            ldx EXIT_COL_BOTTOM,y
            jsr exit_scan                   ; down the column, then the next's
            bcs ._drop_draw                 ; none left
            txa
            ldx hm_vars
            sta anim_state,x
._drop_draw
            ; every frame: a falling block shows on the frames its fade allows
            ldx #2
._drop_draw_loop
            lda anim_state,x
            bmi ._drop_draw_next
            lsr
            lsr
            lsr
            and #$0c                        ; rows fallen * 4
            sta hm_vars
            lda frame
            and #3
            ora hm_vars
            tay
            lda DROP_FADE,y
            sta hm_vars
            lda anim_state,x
            and #$1f
            tay
            lda hm_vars
            sta grid_gfx,y
._drop_draw_next
            dex
            bne ._drop_draw_loop
            rts

;-----------------------------------------------------------------------
; GM_FAIL_ROWS, "row, then line": the shake, then the blocks close on the
; centre row a row at a time; the row becomes a solid line, which shrinks
; to its centre cell from the ends, and that blinks out.
;   anim_state    the line: $ff, or 0 if there were no blocks
anim_fail_rows
            lda #EXIT_ROWS_FRAMES
            sec
            sbc mode_timer
            tay
            jsr exit_shake
            bcc ._rows_rts
            cpy #EXIT_STEP * 2
            bcc ._rows_close
            beq ._rows_line
            cpy #EXIT_STEP * 3
            beq ._rows_shrink_ends
            cpy #EXIT_STEP * 3 + EXIT_STEP / 2 + 3
            beq ._rows_shrink
            tya
            sec
            sbc #EXIT_STEP * 4 + 6
            bcs exit_blink
._rows_rts
            rts
._rows_close
            tya                             ; on 0 and EXIT_STEP
            beq ._rows_close_go
            cpy #EXIT_STEP
            bne ._rows_rts
._rows_close_go
            jmp exit_close_rows
._rows_line
            lda grid_gfx + 0 * NUM_COLUMNS + 2
            ora grid_gfx + 1 * NUM_COLUMNS + 2
            ora grid_gfx + 2 * NUM_COLUMNS + 2
            ora grid_gfx + 3 * NUM_COLUMNS + 2
            ora grid_gfx + 4 * NUM_COLUMNS + 2
            sta anim_state
            sta grid_gfx + 0 * NUM_COLUMNS + 2
            sta grid_gfx + 1 * NUM_COLUMNS + 2
            sta grid_gfx + 2 * NUM_COLUMNS + 2
            sta grid_gfx + 3 * NUM_COLUMNS + 2
            sta grid_gfx + 4 * NUM_COLUMNS + 2
            rts
._rows_shrink_ends
            lda #0
            sta grid_gfx + 0 * NUM_COLUMNS + 2
            sta grid_gfx + 4 * NUM_COLUMNS + 2
            rts
._rows_shrink
            lda #0
            sta grid_gfx + 1 * NUM_COLUMNS + 2
            sta grid_gfx + 3 * NUM_COLUMNS + 2
            rts

;-----------------------------------------------------------------------
; GM_FAIL_COLS, "column, then collapse": the shake, then the blocks close
; on the centre column a column at a time, then the column closes on its
; centre cell, and that blinks out.
;   anim_state    the centre cell: $ff, or 0 if there were no blocks
anim_fail_cols
            lda #EXIT_COLS_FRAMES
            sec
            sbc mode_timer
            tay
            jsr exit_shake
            bcc ._cols_rts
            cpy #EXIT_STEP * 4
            bcs ._cols_blink
            tya
            beq ._cols_close_cols           ; 0, EXIT_STEP: the columns in
            cpy #EXIT_STEP
            beq ._cols_close_cols
            cpy #EXIT_STEP * 2              ; then the column's rows
            beq ._cols_close_rows
            cpy #EXIT_STEP * 3
            bne ._cols_rts
            jsr exit_close_rows
            lda grid_gfx + 2 * NUM_COLUMNS + 2
            sta anim_state
._cols_rts
            rts
._cols_close_cols
            jmp exit_close_cols
._cols_close_rows
            jmp exit_close_rows
._cols_blink
            tya
            sbc #EXIT_STEP * 4              ; carry set
            ; fall through

;-----------------------------------------------------------------------
; the exit_ helpers: no jsr in them

; A = frames into the blink: the centre cell (if anim_state) on and off,
; then gone
exit_blink
            ldx #0
            cmp #EXIT_BLINK
            bcs ._blink_save
            and #4
            beq ._blink_save
            ldx anim_state
._blink_save
            stx grid_gfx + 2 * NUM_COLUMNS + 2
            rts

; Y = t: a fail exit's shake, its first EXIT_SHAKE frames: the board
; jitters left and right (and a little up and down), less and less, and
; glows, then settles red. Returns carry clear while it shakes; else
; carry set, Y = frames since the shake (and board_x, board_y 0)
exit_shake
            tya
            sec
            sbc #EXIT_SHAKE
            bcc ._shake
            tay
            lda #RED
            sta board_color
            lda #0
            sta board_x
            sta board_y
            rts                             ; carry set
._shake
            eor #$ff                        ; EXIT_SHAKE - 1 - t
            lsr
            lsr
            sta hm_vars                     ; the jitter: 5 down to 0
            asl                             ; (carry clear)
            adc #RED                        ; brighter: 2 luminance a pixel
            sta board_color
            tya
            lsr
            lda hm_vars
            bcs ._shake_x                   ; odd frames right, even left
            eor #$ff
            adc #1                          ; carry clear
._shake_x
            sta board_x
            lda hm_vars
            lsr
            tax
            tya
            and #2
            beq ._shake_y_up
            txa
            bpl ._shake_y                   ; always
._shake_y_up
            txa
            eor #$ff
            sec
            adc #0
._shake_y
            sta board_y
            clc
            rts

; the next random byte, in A and anim_state (an 8 bit LFSR: never 0)
exit_rand
            lda anim_state
            lsr
            bcc ._rand_save
            eor #$b4
._rand_save
            sta anim_state
            rts

; X = a cell: the first block from it, down (col * 5 + row: up the column,
; then the next column to the left, round from 0 to 24). Returns carry
; clear and X = it, or carry set if there are none
exit_scan
            ldy #NUM_COLUMNS * NUM_COLUMNS
._scan_loop
            lda grid_gfx,x
            bne ._scan_found
            dex
            bpl ._scan_next
            ldx #NUM_COLUMNS * NUM_COLUMNS - 1
._scan_next
            dey
            bne ._scan_loop
            sec
            rts
._scan_found
            clc
            rts

; the blocks a row nearer the centre row, in every column (rows 0, 1 down;
; 3, 4 up; into row 2 they pile up)
exit_close_rows
            ldx #(NUM_COLUMNS - 1) * NUM_COLUMNS
._close_rows_loop
            lda grid_gfx + 1,x
            ora grid_gfx + 2,x
            ora grid_gfx + 3,x
            sta grid_gfx + 2,x
            lda grid_gfx + 0,x
            sta grid_gfx + 1,x
            lda grid_gfx + 4,x
            sta grid_gfx + 3,x
            lda #0
            sta grid_gfx + 0,x
            sta grid_gfx + 4,x
            txa
            sec
            sbc #NUM_COLUMNS
            tax
            bcs ._close_rows_loop
            rts

; the blocks a column nearer the centre column, in every row
exit_close_cols
            ldx #NUM_COLUMNS - 1
._close_cols_loop
            lda grid_gfx + 1 * NUM_COLUMNS,x
            ora grid_gfx + 2 * NUM_COLUMNS,x
            ora grid_gfx + 3 * NUM_COLUMNS,x
            sta grid_gfx + 2 * NUM_COLUMNS,x
            lda grid_gfx + 0 * NUM_COLUMNS,x
            sta grid_gfx + 1 * NUM_COLUMNS,x
            lda grid_gfx + 4 * NUM_COLUMNS,x
            sta grid_gfx + 3 * NUM_COLUMNS,x
            lda #0
            sta grid_gfx + 0 * NUM_COLUMNS,x
            sta grid_gfx + 4 * NUM_COLUMNS,x
            dex
            bpl ._close_cols_loop
            rts

;-----------------------------------------------------------------------
; the tank (tank_dry: its lines dry, 0 full to IMAGE_LINES empty), once a
; frame in overscan, from logic_tick (no jsr in it: the stack).
; Drain: each block shot in play dries the shift's shot cost more
; (SHIFT_SHOT_LINES, the shift table's). A shot is a
; play frame that ends with fire held and player_fire 0: firing counts it
; up every frame (jx_game_fire), and only the shot puts it back to 0 with
; fire held, unless the board is turning, when test_game leaves this
; frame's target_match slot MATCH_UNTESTED (a turn that ends on the frame
; fire is first held would otherwise count as a shot). A shot can also end
; play on its frame (test_game: the board already matched, or failed, while
; fire was held): a hold's first frame (test_rot $80 from test_game, and
; its timer one down) with fire held was a shot's too.
; Refill: after a match, the pour (GM_POUR, bank 4) puts the shift's gain
; back as its stream hits the water.
; Empty: in play, once the tank is dry (and TANK_DRY_WAIT frames on) and
; the match test has every turn's answer without a match (a final shot
; that matches still wins), the board
; fails as a wrong shot does: the fail's hold and exit, then game over
; (next_board_mode) in place of the same shape.
tank_tick
            lda game_mode
            beq ._tank_play
            cmp #GM_FAIL + 1
            bcc ._tank_hold                 ; GM_WIN, GM_FAIL
._tank_done
            rts
._tank_hold
            lda mode_timer
            cmp #MODE_FRAMES - 1
            bne ._tank_done                 ; not its first frame
            lda test_rot
            cmp #$80
            bne ._tank_done                 ; (win_align has had a frame)
            bit player_input
            bpl ._tank_drain                ; fire held (player_fire is 0)
            rts
._tank_play
            lda player_fire
            bne ._tank_empty
            bit player_input
            bmi ._tank_empty                ; fire not held
            lda frame
            and #3
            tax
            lda target_match
            and TANK_SLOT,x
            cmp TANK_SLOT,x
            beq ._tank_empty                ; untested: turning
._tank_drain
            lda level_counter               ; the shift's shot cost
            lsr
            lsr
            lsr
            lsr
            tay
            lda tank_dry
            clc
            adc SHIFT_SHOT_LINES,y
            cmp #IMAGE_LINES
            bcc ._tank_save
            lda #IMAGE_LINES + TANK_DRY_WAIT ; dry: the test's answer first
._tank_save
            sta tank_dry
            lda game_mode
            bne ._tank_out                  ; a hold's
;; play: dry, once the wait is out, with every turn tested and none a
;; match, fails the board
._tank_empty
            lda tank_dry
            cmp #IMAGE_LINES
            bcc ._tank_out
            beq ._tank_dry
            dec tank_dry                    ; the wait (TANK_DRY_WAIT)
            rts
._tank_dry
            lda target_match
            lsr
            and target_match
            and #$55
            bne ._tank_out                  ; a turn untested (MATCH_UNTESTED: 3)
            lda target_match
            lsr
            ora target_match
            and #$55
            cmp #$55
            bne ._tank_out                  ; a turn matches (MATCH_YES: 0): the win comes
            lda #GM_FAIL                    ; as test_game's fail (set_mode,
            sta game_mode                   ; set_board_color)
            lda #MODE_FRAMES
            sta mode_timer
            lda #RED
            sta board_color
            lda #0
            sta test_rot                    ; (not a shot's hold: no drain)
._tank_out
            rts

; target_match's slot k (frame & 3): bits 2k+1..2k, MATCH_UNTESTED all set
TANK_SLOT
    byte $03, $0c, $30, $c0
    IF MATCH_UNTESTED != 3
        ECHO "TANK_SLOT: MATCH_UNTESTED is a slot's bits all set"
        ERR
    ENDIF
    IF MATCH_YES != 0
        ECHO "tank_tick: MATCH_YES is a slot's bits all clear"
        ERR
    ENDIF

; the erase: by the board's blocks (0-25), each one's frames << 4
; (EXIT_ERASE_SPAN / blocks, 3 to 15)
ERASE_PERIOD
    byte 15 << 4
    byte 15 << 4, 15 << 4, 15 << 4, 15 << 4, 15 << 4
    byte 13 << 4, 11 << 4, 10 << 4,  8 << 4,  8 << 4
    byte  7 << 4,  6 << 4,  6 << 4,  5 << 4,  5 << 4
    byte  5 << 4,  4 << 4,  4 << 4,  4 << 4,  4 << 4
    byte  3 << 4,  3 << 4,  3 << 4,  3 << 4,  3 << 4
    IF EXIT_ERASE_SPAN != 80
        ECHO "ERASE_PERIOD: made for EXIT_ERASE_SPAN 80"
        ERR
    ENDIF

; the drop's fade: by rows fallen * 4 + (frame & 3), the block shown ($ff)
; or not: all frames, 3 of 4, 2 of 4, 1 of 4
DROP_FADE
    byte $ff, $ff, $ff, $ff
    byte $ff, $ff, $ff, 0
    byte $ff, 0, $ff, 0
    byte $ff, 0, 0, 0

; a cell's row (col * 5 + row)
EXIT_ROW
    byte 0, 1, 2, 3, 4, 0, 1, 2, 3, 4, 0, 1, 2, 3, 4
    byte 0, 1, 2, 3, 4, 0, 1, 2, 3, 4
; a column's bottom cell
EXIT_COL_BOTTOM
    byte 4, 9, 14, 19, 24
