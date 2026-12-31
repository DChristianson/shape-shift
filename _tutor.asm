; bank 7: the tutorial (shift 0), once a frame in overscan from logic_tick.
;
; tutor_flags_tick, first: the board's flags (LEVEL_FLAGS, by level_counter:
; the tutorial's from scripts/tutorial.py, then the shift table's) in
; tutor_flags, for the
; movement (bank 6, this frame) and the blinds (bank 0, the next): set in
; the entrances (only entrances start play), kept through play.
;
; tutor_tick, after tank_tick: in the tutorial the tank stays full in play
; (a fail tries the board again: never game over); with the board's aids
; (TUTOR_AIDS) the block above the pod is tinted (game_opts' high nibble,
; which the play kernel eors into that block's colour) by whether shooting
; it is safe. Then the tank's lines for the kernels, and on to audio_tick.
;
; Safe: some turn of the target that still fits the board (MATCH_YES or
; MATCH_POSSIBLE) doesn't use the block. The match test's last 4 results
; (target_match) are a turn each: slot s was tested (frame - s) & 3 frames
; ago, on the turn test_rot - 1 less that (test_game tests one turn a
; frame, the next each time, every frame the board is still; a turn of the
; board marks every slot MATCH_UNTESTED). The block in turn k of the target
; is at (c, r), where turn k - 1 has it at (r, 4 - c) (test_grid_match's
; turn): k steps back to target_shape's own. No tint with a turn untested,
; out of play, while the board turns, or with no block above the pod.
; Its scratch: grid_copy (free in overscan in play: nothing loads a shape)

tint_slots = grid_copy_0    ; target_match, shifted down a slot at a time
tint_s     = grid_copy_1    ; the slot
tint_hue   = grid_copy_2    ; TINT_SAFE or TINT_UNSAFE
tint_r     = grid_copy_3    ; (a turn's scratch)

    DEF_LBL tutor_flags_tick
            lda game_mode
            beq ._flags_done                ; play: kept from its entrance (and
            cmp #GM_ENTER                   ; TUTOR_REGREW, regrow_tick's, with
            beq ._flags_set                 ; them)
            cmp #GM_ENTER_COLS
            beq ._flags_set
            cmp #GM_ENTER_ROWS
            bne ._flags_done                ; an exit's (or not a board's)
._flags_set
            lda mode_timer                  ; not the load's frame (no time to
            cmp #ENTER_ANIM_FRAMES          ; spare there), nor the spin's
            bcs ._flags_done                ; first: still well before play
            ldy level_counter
            lda LEVEL_FLAGS,y
            sta tutor_flags
            and #LEVEL_HOLE
            beq ._flags_done
            cpy #LEVEL_STEP
            bcc ._flags_done                ; the tutorial's (its page's bit)
            jsr hole_tick
._flags_done
            JMP_LBL logic_rules

    DEF_LBL tutor_tick
            jsr easy_tick
            lda tank_dry                    ; the dry lines, for the kernels
            lsr                             ; (TANK_UNITS a line)
            lsr
            sta tank_lines
    IF TANK_UNITS != 4
        ECHO "tutor_tick: tank_lines is tank_dry / 4"
        ERR
    ENDIF
            ; TUTOR_FLASH: look at the tank. Its image drawn empty (the
            ; target lit) and full by turns, FLASH_FRAMES each, for the first
            ; FLASH_END frames of the board's play (move_t, move_cycle: from
            ; 0 each time the board enters)
            lda game_mode
            bne ._flash_done                ; not play
            bit tutor_flags                 ; (play: the regrowth's turn)
            bpl ._flash_flags               ; not SHIFT_REGROW (or the tutorial's
            jsr regrow_tick                 ;   page's bit: regrow_tick checks)
._flash_flags
            lda tutor_flags
            and #TUTOR_FLASH
            beq ._flash_done
            lda move_cycle
            bne ._flash_done
            lda move_t
            cmp #FLASH_END
            bcs ._flash_done
            and #FLASH_FRAMES
            beq ._flash_done
            lda #TANK_EMPTY / TANK_UNITS
            sta tank_lines
._flash_done
            JMP_LBL audio_tick
FLASH_FRAMES = $10                          ; (a power of 2)
FLASH_END    = 6 * 2 * FLASH_FRAMES         ; 6 flashes

easy_tick
            lda game_opts
            and #OPT_FLAGS                  ; no tint
            sta game_opts
            lda level_counter
            cmp #LEVEL_STEP
            bcs ._easy_done                 ; not the tutorial
            lda game_mode
            bne ._easy_done                 ; not play
            sta tank_dry                    ; (A = 0) full
            lda tutor_flags
            and #TUTOR_AIDS
            beq ._easy_done                 ; no aids: no tint
            lda shape_rot
            ora shape_rot_dir
            bne ._easy_done                 ; turning
            lda target_row
            bmi ._easy_done                 ; no block above the pod
            lda target_match
            sta tint_slots
            lda #0
            sta tint_s
            lda #TINT_UNSAFE
            sta tint_hue
._tint_slot
            lda tint_slots
            and #3
            cmp #MATCH_UNTESTED
            beq ._easy_done                 ; the board just turned: no tint yet
            cmp #MATCH_NEVER
            beq ._tint_next                 ; a turn that doesn't fit
            lda frame                       ; its turn: test_rot - 1 - ((frame - s) & 3)
            sec
            sbc tint_s
            and #3
            eor #$ff
            clc
            adc test_rot
            and #3
            tay
            ldx target_col                  ; c
            lda target_row                  ; r
._tint_turn
            dey
            bmi ._tint_bit
            sta tint_r                      ; (c, r) <- (r, 4 - c)
            txa
            eor #$ff
            clc
            adc #NUM_COLUMNS                ; 4 - c
            ldx tint_r
            bpl ._tint_turn                 ; always
._tint_bit
            tay
            lda target_shape,x
            and TINT_ROW_BIT,y
            bne ._tint_next                 ; this turn needs the block
            lda #TINT_SAFE                  ; this one doesn't: safe
            sta tint_hue
            jmp ._tint_set
._tint_next
            lsr tint_slots
            lsr tint_slots
            inc tint_s
            lda tint_s
            cmp #4
            bne ._tint_slot
._tint_set
            lda board_color                 ; the eor that turns the board's hue
            and #$f0                        ; into the tint's
            eor tint_hue
            ora game_opts
            sta game_opts
._easy_done
            rts

; a grid column's bit for each row, top first
TINT_ROW_BIT
    byte $80, $40, $20, $10, $08

; each board's flags, by level_counter: the tutorial's (scripts/tutorial.py),
; then the shift table's (SHIFT_COL_LEVEL_FLAGS)
LEVEL_FLAGS
    SHIFT_COLUMN SHIFT_COL_LEVEL_FLAGS

;-----------------------------------------------------------------------
; the game's missing pieces and regrowth (the shift table's LEVEL_HOLE and
; SHIFT_REGROW: game shifts only). Their scratch: grid_copy, free in play's
; overscan (nothing loads a shape) and in an entrance's after its first
hole_cols  = grid_copy_0    ; the columns tried
hole_bit   = grid_copy_1    ; the cell's bit in its column
hole_tmp   = grid_copy_2

;; a LEVEL_HOLE board: on its entrance's first frames after the one that
;; loaded it (that overscan has no time to spare: there mode_timer is the
;; entrance's start), while the grid is still full, one block the target
;; doesn't use goes: the lowest such in the first column, from a seeded
;; start, that has one. A board tried again loses the same block. The
;; board stays winnable with no turn; the pour's refill is as for a full
;; board (a shot's power to spare). Never in play: the grid is the
;; player's then
hole_tick
            lda grid+0
            and grid+1
            and grid+2
            and grid+3
            and grid+4
            cmp #$f8
            bne ._hole_done                 ; not full: done already
            lda game_seed
            eor level_counter
            and #7
            tax
            ldy HOLE_COL,x
            lda #NUM_COLUMNS
            sta hole_cols
._hole_col
            lda target_shape,y
            eor #$f8                        ; the cells it doesn't use
            bne ._hole_found
            iny
            cpy #NUM_COLUMNS
            bcc ._hole_next
            ldy #0
._hole_next
            dec hole_cols
            bne ._hole_col
._hole_done
            rts                             ; (the target fills the board)
._hole_found
            sta hole_tmp
            eor #$ff                        ; its lowest: the bottom-most
            clc
            adc #1
            and hole_tmp
            sta hole_bit
            eor #$ff
            and grid,y
            sta grid,y
            lda #0                          ; its graphics' cell, col * 5 + row
            beq cell_set                    ; always
    IF ENTER_ANIM_FRAMES >= ENTER_FRAMES - ENTER_HERO_FRAMES + ENTER_BURST_FRAMES || ENTER_ANIM_FRAMES < 2
        ECHO "hole_tick: the spin's board shows after its first ENTER_ANIM_FRAMES"
        ERR
    ENDIF

;; Y = a column, hole_bit = a row's bit in it, A = the cell's graphics
;; ($ff a block, 0 none): grid_gfx's cell, col * 5 + row (load_gfx)
cell_set
            sta hole_tmp
            ldx CELL_ROW_4,y                ; col * 5 + 4: row 4's bit is $08
            lda hole_bit
._cell_row
            cmp #$08
            beq ._cell_found
            lsr
            dex
            bne ._cell_row                  ; (always: x > 0 above row 4)
._cell_found
            lda hole_tmp
            sta grid_gfx,x
            rts

;; a SHIFT_REGROW board, in play: every REGROW_FRAMES of it (move_t, held
;; while the board turns: at full speed there), one empty cell grows back.
;; Never the board's last empty cell (the grid never grows back whole), and
;; not in the column over the pod (target_col: the beam's). The cell: the
;; lowest empty one in the first column, from a start mixed from the board
;; and the seed, that has one. TUTOR_REGREW says whether one grew at the
;; last count, for its sound. No RAM: move_t, the seed, grid_copy
regrow_tick
            lda level_counter
            cmp #LEVEL_STEP
            bcc ._regrow_done               ; the tutorial
            lda move_t
            and #REGROW_FRAMES - 1
            bne ._regrow_done
            lda move_t
            ora move_cycle
            beq ._regrow_done               ; play's first frame
            lda shape_rot
            ora shape_rot_dir
            bne ._regrow_done               ; turning (move_t holds)
            lda tutor_flags
            and #~TUTOR_REGREW
            sta tutor_flags                 ; (none yet)
            ; two empty cells or more: in two columns, or two in one
            ldx #NUM_COLUMNS - 1
            ldy #0                          ; columns with an empty cell
._regrow_count
            lda grid,x
            eor #$f8
            beq ._regrow_count_next
            iny
            sta hole_tmp                    ; (two in it: e & (e - 1))
            sec
            sbc #1
            and hole_tmp
            beq ._regrow_count_next
            iny                             ; (counts as two)
._regrow_count_next
            dex
            bpl ._regrow_count
            cpy #2
            bcc ._regrow_done
            ; the first column with one, from the start
            lda move_cycle
            eor game_seed
            eor grid+2
            and #7
            tax
            ldy HOLE_COL,x
            lda #NUM_COLUMNS
            sta hole_cols
._regrow_col
            cpy target_col
            beq ._regrow_next
            lda grid,y
            eor #$f8
            bne ._regrow_found
._regrow_next
            iny
            cpy #NUM_COLUMNS
            bcc ._regrow_dec
            ldy #0
._regrow_dec
            dec hole_cols
            bne ._regrow_col
._regrow_done
            rts
._regrow_found
            sta hole_tmp
            eor #$ff                        ; its lowest
            clc
            adc #1
            and hole_tmp
            sta hole_bit
            ora grid,y
            sta grid,y
            lda tutor_flags
            ora #TUTOR_REGREW
            sta tutor_flags
            lda #MATCH_UNTESTED * $55       ; the board changed: test it again
            sta target_match
            lda #$ff
            jmp cell_set
    IF REGROW_FRAMES & (REGROW_FRAMES - 1) || SHIFT_REGROW != $80
        ECHO "regrow_tick: REGROW_FRAMES a power of 2, SHIFT_REGROW bit 7"
        ERR
    ENDIF

; a seeded start column: 0-4, the middle ones twice
HOLE_COL
    byte 0, 1, 2, 3, 4, 1, 2, 3
; each column's row 4 cell in grid_gfx: col * 5 + 4
CELL_ROW_4
    byte 4, 9, 14, 19, 24
