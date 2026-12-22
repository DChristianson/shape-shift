; bank 0: the tutorial's venetian blinds. The blocks one solution doesn't
; use (a turn of the target that still fits the board) are drawn striped:
; missing from 2-line bands of each row (lines 2-3, 6-7 and 10-11 of the
; 13). The solutions take turns, BLINK_FRAMES each, so a board with two
; ways to carve it blinks between them; a block striped at any time is safe
; to shoot, the tint's test (easy_tick).
;
; Gathered in test_game: each frame the match test tries one turn of the
; target, grid_test (in the board's frame). Over each run of 4 turns
; (test_rot & 3 from 0 to 3; the run's first sets blind_acc all $ff),
; blind_gather copies the picked turn's (blind_pick & 3) cells to blind_acc
; if it fits (no cell the grid lacks). Its low bits stay set if not.
; blind_build (vblank) publishes the run to blind_keep once every slot of
; target_match is fresh, so the 4 turns came after the board last turned;
; if the picked turn didn't fit it keeps the last and picks the next turn,
; and every BLINK_FRAMES it picks the next anyway. blind_keep's bit 0 marks
; it good: a turn fit (a turn's frames copy grid_draw_line over all of this
; RAM, and an untested slot clears it).
;
; Drawn by DRAW_BOARD_0: line 0 of a row of blocks jumps through blind_ptr_t
; (the target's row) or blind_ptr_n (the others). Without blinds both are
; its own loop, _grid_draw_line_loop, so nothing changes; with them, the
; loops here. They swap each object between its own value and its blind
; value, from BLIND_T0-4 indexed by the row's blind_rows byte (bit k: object
; k shows on a blind line). On the target's row the ball (the block above
; the pod, tinted) blinds by its colour instead (blind_loop_t).

; RAM (at 0 degrees, grid_draw_line's routine isn't in RAM: board_obj)
blind_acc   = grid_draw_line + 5    ; (5) cells the run's fits all use, as grid
blind_keep  = grid_draw_line + 10   ; (5) the last run's; bit 0 of the first: good
blind_rows  = grid_draw_line + 15   ; (5) per row: bit k, object k shows
blind_row   = grid_draw_line + 20   ; the kernel's row while X counts lines
blind_ptr_n = grid_draw_line + 21   ; (2) the loop for lines 1-13 of a row
blind_ptr_t = grid_draw_line + 23   ; (2)   and of the target's
blind_tc    = grid_draw_line + 25   ; the target's tinted colour (lines 1-12)
blind_t     = grid_draw_line + 26   ; vblank: the ball's column (4: its own)
blind_bc    = grid_draw_line + 27   ; the target's colour on blind lines
blind_pick  = grid_draw_line + 28   ; bits 1-0: the turn the stripes show
BLINK_FRAMES = 64                   ; a solution's stripes (a power of 2)
    IF blind_pick >= grid_draw_line + __grid_draw_line_code_size
        ECHO "blinds: RAM past grid_draw_line's"
        ERR
    ENDIF

; test_game, before the test turns grid_test (the tutorial's aids only)
blind_gather
            lda tutor_flags
            and #TUTOR_AIDS
            beq ._bg_done                   ; no aids
            ldx #NUM_COLUMNS-1
            lda test_rot
            and #3
            bne ._bg_pick                   ; 0: the run's first
            lda #$ff
._bg_start
            sta blind_acc,x
            dex
            bpl ._bg_start
._bg_pick
            lda test_rot
            eor blind_pick
            and #3
            bne ._bg_done                   ; not the picked turn
            ldx #NUM_COLUMNS-1
._bg_fit
            lda grid,x
            eor #$ff
            and grid_test,x
            bne ._bg_done                   ; a cell the grid lacks
            dex
            bpl ._bg_fit
            ldx #NUM_COLUMNS-1              ; it fits: the cells it uses
._bg_keep
            lda grid_test,x
            sta blind_acc,x
            dex
            bpl ._bg_keep
._bg_done
            rts

; vblank, after ball_slot: DRAW_BOARD_0's loops, and blind_rows
blind_build
            lda shape_rot
            and #$fc
            bne ._bb_done                   ; a rotated kernel: its routine is here
            lda #<_grid_draw_line_loop      ; no blinds
            sta blind_ptr_n
            sta blind_ptr_t
            lda #>_grid_draw_line_loop
            sta blind_ptr_n + 1
            sta blind_ptr_t + 1
            lda tutor_flags
            and #TUTOR_AIDS
            beq ._bb_done                   ; no aids
            lda game_mode
            ora shape_rot
            bne ._bb_done                   ; not play, or turning
            lda target_match                ; a slot MATCH_UNTESTED (3)?
            lsr
            and target_match
            and #$55
            beq ._bb_tested
            lda blind_keep                  ; not good
            and #$fe
            sta blind_keep
._bb_done
            rts
._bb_tested
            lda test_rot
            and #3
            bne ._bb_keep                   ; a run just ended: publish it
            lda blind_acc
            lsr
            bcs ._bb_next                   ; the picked turn didn't fit
            ldx #NUM_COLUMNS-1
._bb_publish
            lda blind_acc,x
            sta blind_keep,x
            dex
            bpl ._bb_publish
            inc blind_keep                  ; good (bit 0 clear: grid_test's)
            lda frame
            and #BLINK_FRAMES - 4           ; (frame's bits 5-2)
            bne ._bb_keep                   ; once in BLINK_FRAMES (a run ends
._bb_next                                   ; every 4 frames): the next turn
            inc blind_pick
._bb_keep
            lda blind_keep
            lsr
            bcc ._bb_done                   ; not good
            lda ball_slot
            lsr
            lsr
            sta blind_t
            lda #0
            ldx #NUM_COLUMNS-1
._bb_clear
            sta blind_rows,x
            dex
            bpl ._bb_clear
            ldy #4                          ; object 4 to 0: its column's blocks
._bb_obj                                    ; every fit uses, a bit to each row
            tya
            cpy #4
            bne ._bb_not_ball
            lda blind_t                     ; the ball: the target's column
            bpl ._bb_col                    ; always
._bb_not_ball
            cpy blind_t
            bne ._bb_col
            lda #4                          ; the target column's object: column 4
._bb_col
            tax
            lda grid,x
            and blind_keep,x
            asl
            rol blind_rows
            asl
            rol blind_rows + 1
            asl
            rol blind_rows + 2
            asl
            rol blind_rows + 3
            asl
            rol blind_rows + 4
            dey
            bpl ._bb_obj
            lda #<blind_loop_n
            sta blind_ptr_n
            lda #>blind_loop_n
            sta blind_ptr_n + 1
            lda #<blind_loop_t
            sta blind_ptr_t
            lda #>blind_loop_t
            sta blind_ptr_t + 1
            rts

; ._stream_row tells the blinds by blind_ptr_n's bit 7 (bit blind_ptr_n):
; clear on blind_loop_n, set on _grid_draw_line_loop (an undefined symbol,
; as TIMED_AT's: an early pass may see other addresses)
    IF ((blind_loop_n & $80) | (~_grid_draw_line_loop & $80)) != 0
        ECHO "._stream_row: blind_ptr_n's bit 7 no longer tells the blinds"
        byte STREAM_ROW_BLIND_BIT
    ENDIF

; blind values by blind_rows byte: object k shows ($ff: GRPx all 8 pixels,
; ENAMx/ENABL bit 1) where bit k is set. 32 bytes each, in one page
        MAC BLIND_TABLE ; {1}: the object's bit
.blind_v SET 0
        REPEAT 32
          IF .blind_v & {1}
            byte $ff
          ELSE
            byte 0
          ENDIF
.blind_v SET .blind_v + 1
        REPEND
        ENDM

    ALIGN 32
BLIND_T0
    BLIND_TABLE 1
BLIND_T1
    BLIND_TABLE 2
BLIND_T2
    BLIND_TABLE 4
BLIND_T3
    BLIND_TABLE 8
BLIND_T4
    BLIND_TABLE 16
