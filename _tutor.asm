; bank 7: the tutorial (shift 0), once a frame in overscan from logic_tick.
;
; tutor_flags_tick, first: the board's flags (TUTOR_FLAGS, from
; scripts/tutorial.py: the tutorial's, else 0) in tutor_flags, for the
; movement (bank 6, this frame) and the blinds (bank 0, the next): in play
; and the entrances before it (anim_state is the exits' own).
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
            beq ._flags_set                 ; play
            cmp #GM_ENTER
            beq ._flags_set
            cmp #GM_ENTER_COLS
            beq ._flags_set
            cmp #GM_ENTER_ROWS
            bne ._flags_done                ; an exit's (or not a board's)
._flags_set
            lda #0
            ldy level_counter
            cpy #TUTOR_BOARDS
            bcs ._flags_save                ; not the tutorial: none
            lda TUTOR_FLAGS,y
._flags_save
            sta tutor_flags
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

; each board's flags (scripts/tutorial.py)
TUTOR_FLAGS
    TUTOR_FLAG_TABLE
