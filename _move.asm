; bank 6: the movement engine. Once a frame in overscan (logic_tick), in
; play (GM_SHAPE) it sets the board's offset, board_x and board_y, from the
; shape's pattern at move_t, the frames into play, and counts move_t on; it
; may start a turn of its own (shape_rot_dir), as a player's press would.
; Out of play move_t is 0, so play starts at the pattern's start, where
; every pattern's offset is 0: where the entrance left the board. In the
; win and fail holds the board eases back to its place, for the exits.
;
; The rotated kernels clamp the offset while the board turns (x -25 to 13,
; y -3 to 4 or so), so every turn starts near the middle and the pattern
; holds still (move_t too) until it ends. The engine's own: the quarter
; spins as the sway crosses the middle, the full spin while the bob waits
; at it, the patrol's on its middle row at its walls. The player's
; (turn_req, from bank 0's stick handler): taken only within TURN_RANGE_X
; and TURN_RANGE_Y of the middle, for the shift's turn cost, with a
; white flash of the power rail; refused outside, with a red one. A press
; mid turn is dropped. The board is its shift's hue, dimmer out of range
; (BOARD_LUM, BOARD_DIM_LUM).
;
; The curves: _move_data.asm (scripts/move.py).
; No jsr in here: logic_tick's caller has the stack (move_tick is jsr'd).

; (the patterns, MOVE_*: shape-shift.asm, with the shift table)

; the sway's quarter turns: each as it crosses the middle (the sway holds
; while the board turns)
QSPIN_CW_AT = 255                           ; going right
QSPIN_CCW_AT = 127                          ; going left
; the full spin: four quarter turns from FSPIN_AT (move_t holds during
; each, so one a step), then still
FSPIN_AT = 128
FSPIN_END = FSPIN_AT + 4

; the player's turns: taken within this of the middle (inside the rotated
; kernels' window), for this much of the tank
TURN_RANGE_X = 12           ; pixels either side
TURN_RANGE_Y = 3            ; lines either side
TURN_FLASH_LEVEL = $0e      ; the rail's flash: full, at this luminance
TURN_OK_HUE = $00           ;   white, a turn taken
TURN_NO_HUE = RED & $f0     ;   red, refused
BOARD_NEAR = $08            ; the luminance bit set in range, clear out of it
    IF (BOARD_LUM & BOARD_NEAR) == 0 || (BOARD_DIM_LUM & BOARD_NEAR) != 0
        ECHO "BOARD_NEAR: set in BOARD_LUM, clear in BOARD_DIM_LUM"
        ERR
    ENDIF

move_tick
            lda game_mode
            beq ._move_play
            ldx #0
            stx move_t                      ; out of play: the next starts at 0
            stx turn_req                    ; (a press the frame play ended)
            ldy #ENERGY_HUE
            sty rail_hue
            cmp #GM_ENTER                   ; a board entering: the final bosses'
            beq ._move_cycle_reset          ; patterns start from their first
            cmp #GM_ENTER_COLS              ; (anim_state is the exits' own:
            beq ._move_cycle_reset          ; the entrances leave it alone)
            cmp #GM_ENTER_ROWS
            bne ._move_cycle_kept
._move_cycle_reset
            stx move_cycle                  ; (X = 0)
._move_cycle_kept
            cmp #GM_FAIL + 1
            bcs ._move_done                 ; a transition has the offset
;; the win and fail holds: x 2 pixels a frame, y a line, back to 0
            lda board_x
            beq ._move_home_y
            bmi ._move_home_x_neg
            sec
            sbc #2
            bcs ._move_home_x               ; (from 1: past 0)
            txa
            beq ._move_home_x               ; always
._move_home_x_neg
            clc
            adc #2
            bcc ._move_home_x               ; (from -1: past 0)
            txa
._move_home_x
            sta board_x
._move_home_y
            lda board_y
            beq ._move_done
            bmi ._move_home_y_neg
            dec board_y
            rts
._move_home_y_neg
            inc board_y
._move_done
            rts

;; play: the player's turn, if pressed: taken in range (white flash),
;; refused out of it (red), dropped mid turn. In range: the board as drawn
;; (move_tint's colour, from where it was last frame)
._move_play
            ldx turn_req
            beq ._move_rail
            lda #0
            sta turn_req
            lda shape_rot
            ora shape_rot_dir
            bne ._move_rail                 ; mid turn
            lda board_color
            and #BOARD_NEAR                 ; (an entrance's colour: in range)
            bne ._move_turn_ok
            lda #TURN_REFUSED_UNITS         ; out of range: refused, for a little
            ldy #TURN_NO_HUE
            bne ._move_turn_pay             ; always
._move_turn_ok
            stx shape_rot_dir
            lda level_counter               ; the shift's turn cost
            LEVEL_SHIFT
            tay
            lda SHIFT_COSTS,y
            and #$0f                        ; the turn's
            asl                             ; in units (TANK_UNITS 4)
            asl
            ldy #TURN_OK_HUE
._move_turn_pay
            clc
            adc tank_dry
            cmp #TANK_DRY
            bcc ._move_turn_tank
            lda #TANK_DRY + TANK_DRY_WAIT   ; can't pay: dry (tank_tick)
._move_turn_tank
            sta tank_dry
._move_flash
            sty rail_hue                    ; the whole rail lit, to fade as
            lda #TURN_FLASH_LEVEL           ; the beam's does
            sta power_level
            lda #POWER_PIXELS
            sta power_head
._move_rail
            lda power_level                 ; the energy's hue again once the
            beq ._move_rail_hue             ; flash has faded, or the beam fires
            bit player_input
            bmi ._move_hold                 ; fire up
._move_rail_hue
            lda #ENERGY_HUE
            sta rail_hue
;; the pattern holds while the board turns
._move_hold
            lda shape_rot
            ora shape_rot_dir
            beq ._move_pattern
            rts
;; the shape's pattern at move_t
._move_pattern
            lda level_counter               ; the shift's pattern: its boss's,
            LEVEL_SHIFT                     ; or its shapes'; the tutorial's
            tax                             ; from its board's flags
            bne ._move_shift
            lda tutor_flags
            and #TUTOR_MOVE
            lsr
            bpl ._move_regular              ; always
._move_shift
            lda level_counter
            and #LEVEL_POS
            cmp #SHIFT_SHAPES
            lda SHIFT_MOVE,x
            bcc ._move_regular
            lda SHIFT_BOSS_MOVE,x
._move_regular
            cmp #MOVE_CYCLE_A               ; a final boss: its cycle's pattern,
            bcc ._move_pattern_go           ; the next each time move_t comes
            sbc #MOVE_CYCLE_A               ; round (every pattern starts and
            asl                             ; ends at the board's place)
            asl                             ; (carry set: the cycle * 4)
            sta move_tmp
            lda move_cycle
            and #3
            ora move_tmp
            tax
            lda MOVE_CYCLES,x
._move_pattern_go
            tax                             ; (the pattern)
            ldy move_t
            lda tutor_flags                 ; TUTOR_SLOW (bit 0): move_t on
            and frame                       ; every other frame, at half speed
            lsr
            bcs ._move_t_round
            inc move_t
            bne ._move_t_round
            inc move_cycle
._move_t_round
            txa
            cmp #MOVE_SWAY
            beq ._move_sway
            cmp #MOVE_BOB
            beq ._move_bob
            cmp #MOVE_EIGHT
            beq ._move_eight
            cmp #MOVE_QSPIN
            beq ._move_qspin
            cmp #MOVE_FSPIN
            beq ._move_fspin
            cmp #MOVE_PATROL
            beq ._move_patrol
            cmp #MOVE_WANDER
            beq ._move_wander
            lda #0                          ; still
            sta board_x
            sta board_y
            rts

._move_sway
            lda MOVE_SIN_X,y
            sta board_x
            lda #0
            sta board_y
            rts

._move_bob
            lda #0
            sta board_x
            tya
            asl
            tay
            lda MOVE_SIN_Y,y
            sta board_y
            rts

._move_eight
            lda MOVE_SIN_X,y
            sta board_x
            tya
            asl
            tay
            lda MOVE_SIN_Y,y
            sta board_y
            rts

._move_qspin
            lda MOVE_SIN_X,y
            sta board_x
            lda #0
            sta board_y
            ldx #1
            cpy #QSPIN_CW_AT
            beq ._move_turn
            ldx #-1
            cpy #QSPIN_CCW_AT
            beq ._move_turn
            rts

._move_fspin
            lda #0
            sta board_x
            cpy #FSPIN_AT
            bcs ._move_fspin_turn
            tya                             ; the bob, once over, at 2t
            asl
            tay
            lda MOVE_SIN_Y,y
            sta board_y
            rts
._move_fspin_turn
            sta board_y                     ; (0) at the middle
            ldx #1
            cpy #FSPIN_END
            bcc ._move_turn
            rts

._move_patrol
            lda PATROL_X,y
            sta board_x
            lda PATROL_Y,y
            sta board_y
            ldx #PATROL_SPIN_DIR_0
            cpy #PATROL_SPIN_0
            beq ._move_turn
            ldx #PATROL_SPIN_DIR_1
            cpy #PATROL_SPIN_1
            beq ._move_turn
            ldx #PATROL_SPIN_DIR_2
            cpy #PATROL_SPIN_2
            beq ._move_turn
            ldx #PATROL_SPIN_DIR_3
            cpy #PATROL_SPIN_3
            beq ._move_turn
            rts

._move_wander
            tya
            asl
            tax
            lda MOVE_TRI_X,x                ; x at 2t
            sta board_x
            tya
            asl
            sty move_tmp
            clc
            adc move_tmp                    ; y at 3t (mod 256)
            tax
            lda MOVE_TRI_Y,x
            sta board_y
            rts

;; X = a turn (1 cw, -1 ccw): start it, unless one is on
._move_turn
            lda shape_rot
            ora shape_rot_dir
            bne ._move_turn_busy
            stx shape_rot_dir
._move_turn_busy
            rts

;; in play, after move_tick: the board its shift's hue, dimmer out of the
;; player's turning range (the board's colour in play: test_game no longer
;; sets it)
move_tint
            lda game_mode
            bne ._move_tint_done
            lda level_counter
            LEVEL_SHIFT
            tay                             ; the shift's first board's hue
            lda level_counter
            and #LEVEL_POS                  ; and on a hue a board (the
            cmp #SHIFT_SHAPES               ; boss, carry set, one more:
            adc SHIFT_HUE,y                 ; BOARD_HUE_TABLE)
            tay
            lda board_x
            clc
            adc #TURN_RANGE_X
            cmp #TURN_RANGE_X * 2 + 1
            bcs ._move_far
            lda board_y
            clc
            adc #TURN_RANGE_Y
            cmp #TURN_RANGE_Y * 2 + 1
            lda BOARD_HUES,y                ; (keeps the carry)
            bcc ._move_near
._move_far
            lda BOARD_HUES,y
            eor #BOARD_LUM ^ BOARD_DIM_LUM
._move_near
            sta board_color
._move_tint_done
            rts

; the final bosses' cycles (MOVE_CYCLE_A, _B), four patterns each
MOVE_CYCLES
    byte MOVE_PATROL, MOVE_EIGHT, MOVE_QSPIN, MOVE_SWAY      ; A: KATALYST
    byte MOVE_WANDER, MOVE_FSPIN, MOVE_BOB, MOVE_EIGHT       ; B: FHURNACE

; the shift table's columns this bank reads (shape-shift.asm)
SHIFT_MOVE
    SHIFT_COLUMN SHIFT_COL_MOVE
SHIFT_BOSS_MOVE
    SHIFT_COLUMN SHIFT_COL_BOSS_MOVE
SHIFT_COSTS                                 ; shot << 4 | turn (the lines)
    SHIFT_COLUMN SHIFT_COL_COSTS
SHIFT_HUE
    SHIFT_COLUMN SHIFT_COL_HUE
BOARD_HUES
    BOARD_HUE_TABLE

    include "_move_data.asm"
