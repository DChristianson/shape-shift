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
; and TURN_RANGE_Y of the middle, for TANK_TURN_LINES of the tank, with a
; white flash of the power rail; refused outside, with a red one. A press
; mid turn is dropped. Out of range the board is drawn dimmer (BOARD_DIM).
;
; The curves: _move_data.asm (scripts/move.py).
; No jsr in here: logic_tick's caller has the stack (move_tick is jsr'd).

MOVE_NONE   = 0             ; still
MOVE_SWAY   = 1             ; side to side
MOVE_BOB    = 2             ; up and down, twice as fast
MOVE_EIGHT  = 3             ; both: a figure eight
MOVE_QSPIN  = 4             ; sway, a quarter turn each time it crosses the middle
MOVE_FSPIN  = 5             ; bob, then a full turn at the middle, then still
MOVE_PATROL = 6             ; back and forth, a row a wall, turning at the middle row's
MOVE_WANDER = 7             ; straight drifts that bounce, x and y at 2:3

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
BOARD_DIM = WHITE - 6       ; the board out of turning range

move_tick
            lda game_mode
            beq ._move_play
            ldx #0
            stx move_t                      ; out of play: the next starts at 0
            stx turn_req                    ; (a press the frame play ended)
            ldy #ENERGY_HUE
            sty rail_hue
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
            ldy #TURN_NO_HUE
            lda board_color
            cmp #WHITE
            bne ._move_flash                ; out of range
            stx shape_rot_dir
            lda tank_dry
            clc
            adc #TANK_TURN_LINES
            cmp #IMAGE_LINES
            bcc ._move_turn_tank
            lda #IMAGE_LINES + TANK_DRY_WAIT ; dry (tank_tick)
._move_turn_tank
            sta tank_dry
            ldy #TURN_OK_HUE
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
            lsr                             ; or its shapes'
            lsr
            lsr
            lsr
            tax
            lda level_counter
            and #$0f
            cmp #SHIFT_SHAPES
            lda SHIFT_MOVE,x
            bcc ._move_regular
            lda SHIFT_BOSS_MOVE,x
._move_regular
            ldy move_t
            inc move_t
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

;; in play, after move_tick: the board dimmer out of the player's turning
;; range (the board's colour in play: test_game no longer sets it)
move_tint
            lda game_mode
            bne ._move_tint_done
            ldy #BOARD_DIM
            lda board_x
            clc
            adc #TURN_RANGE_X
            cmp #TURN_RANGE_X * 2 + 1
            bcs ._move_far
            lda board_y
            clc
            adc #TURN_RANGE_Y
            cmp #TURN_RANGE_Y * 2 + 1
            bcs ._move_far
            ldy #WHITE
._move_far
            sty board_color
._move_tint_done
            rts

; by shift, the pattern of its shapes and of its boss. The shapes are
; still for the first two shifts; every boss moves. (Placeholders: the
; shift table, task 26, sets them.)
SHIFT_MOVE
    byte MOVE_NONE, MOVE_NONE, MOVE_SWAY, MOVE_BOB, MOVE_SWAY
    byte MOVE_EIGHT, MOVE_BOB, MOVE_WANDER, MOVE_EIGHT, MOVE_PATROL
SHIFT_BOSS_MOVE
    byte MOVE_SWAY, MOVE_BOB, MOVE_EIGHT, MOVE_QSPIN, MOVE_FSPIN
    byte MOVE_PATROL, MOVE_WANDER, MOVE_QSPIN, MOVE_PATROL, MOVE_WANDER
SHIFT_MOVE_END
    IF SHIFT_BOSS_MOVE - SHIFT_MOVE != NUM_SHIFTS || SHIFT_MOVE_END - SHIFT_BOSS_MOVE != NUM_SHIFTS
        ECHO "SHIFT_MOVE, SHIFT_BOSS_MOVE: a pattern a shift"
        ERR
    ENDIF

    include "_move_data.asm"
