; bank 6: the movement engine. Once a frame in overscan (logic_tick), in
; play (GM_SHAPE) it sets the board's offset, board_x and board_y, from the
; shape's pattern at move_t, the frames into play, and counts move_t on; it
; may start a turn of its own (shape_rot_dir), as a player's press would.
; Out of play move_t is 0, so play starts at the pattern's start, where
; every pattern's offset is 0: where the entrance left the board. In the
; win and fail holds the board eases back to its place, for the exits.
;
; The rotated kernels clamp the offset while the board turns (x -25 to 13,
; y -3 to 4 or so), so a turn the engine starts is always one the board
; fits: the quarter spins as the sway crosses the middle, the full spin
; while the bob waits at it, the patrol's on its middle row at its walls.
; A turn the player starts far off centre still jumps, as before.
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

; the sway's quarter turns: each starts half a turn before the middle
QSPIN_CW_AT = 256 - SHAPE_ROT_MAX / 2       ; going right
QSPIN_CCW_AT = 128 - SHAPE_ROT_MAX / 2      ; going left
; the full spin: from FSPIN_AT, a quarter turn whenever the last has ended,
; until FSPIN_END (four turns fit: 4 * 21 frames)
FSPIN_AT = 128
FSPIN_END = 192

move_tick
            lda game_mode
            beq ._move_play
            ldx #0
            stx move_t                      ; out of play: the next starts at 0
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

;; play: the shape's pattern at move_t
._move_play
            lda level_counter               ; (until the shift table: by shape)
            and #7
            tax
            lda MOVE_BY_LEVEL,x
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

; the pattern by shape (level_counter mod 8), until the shift table
; (tasks 25 and 26) says which shapes move and how
MOVE_BY_LEVEL
    byte MOVE_NONE, MOVE_SWAY, MOVE_BOB, MOVE_EIGHT
    byte MOVE_QSPIN, MOVE_FSPIN, MOVE_PATROL, MOVE_WANDER

    include "_move_data.asm"
