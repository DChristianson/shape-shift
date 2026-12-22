CENTER_X = SIDEBAR_X / 2        ; the board's center: the middle of the play area
MIRROR_X = 2 * CENTER_X - 8     ; resp_obj x of an 8 pixel object mirrored about the board center

; The sidebar on the board's lines (see SIDEBAR_X) is black like the board:
; the lines write no COLUBK (the header clears it, and the playfield). The
; tank's grey starts below the board.
;
; The line routines, as a macro: the rotated kernels (bank 2) have their own.
;   {1} X lines (X >= 1), the first setting the board's colours
;   {2} X lines (X >= 0)
; Each ends the current line first, then begins one more line and returns in
; it at cycle 16. The sidebar above the tank is black like the board, so the
; lines write no COLUBK (the lda #0 and SLEEP keep the return on cycle 16).
        MAC SIDEBAR_LINES
{1}
            sta WSYNC
            SLEEP 8                 ; 8  8
            SLEEP 6                 ; 6 14  (CTRLPF: vblank set it)
            lda board_color         ; 3 17
            sta COLUP0              ; 3 20
            sta COLUP1              ; 3 23
            dex                     ; 2 25
            jmp .lines              ; 3 28
{2}
.lines
            sta WSYNC
            lda #0                  ; 2  2
            SLEEP 3                 ; 3  5
            dex                     ; 2  7
            bmi .done               ; 2  9
            jmp .lines              ; 3 12
.done
            rts                     ; 6 16
        ENDM

    TIMED_AT $60b
    SIDEBAR_LINES sidebar_on, sidebar_skip

rotate_grid
            bit shape_rot_dir
            bmi ._rotate_ccw
            ldx #0
._rotate_cw_loop
            asl grid,x
            ror grid_copy_0
            asl grid,x
            ror grid_copy_1
            asl grid,x
            ror grid_copy_2
            asl grid,x
            ror grid_copy_3
            asl grid,x
            ror grid_copy_4
            inx
            cpx #NUM_COLUMNS
            bne ._rotate_cw_loop
            beq ._rotate_grid_swap
._rotate_ccw 
            ldx #NUM_COLUMNS-1
._rotate_ccw_loop
            asl grid,x
            ror grid_copy_4
            asl grid,x
            ror grid_copy_3
            asl grid,x
            ror grid_copy_2
            asl grid,x
            ror grid_copy_1
            asl grid,x
            ror grid_copy_0
            dex
            bpl ._rotate_ccw_loop
._rotate_grid_swap
            ldx #NUM_COLUMNS-1
._grid_copy_swap_loop
            lda grid_copy,x
            and #$f8
            sta grid,x
            dex 
            bpl ._grid_copy_swap_loop
            rts

test_grid_copy
            ldx #NUM_COLUMNS-1
._copy_test_grid_loop
            lda target_shape,x
            sta grid_test,x
            dex
            bpl ._copy_test_grid_loop
            inx
            stx test_rot
            rts

test_grid_match
            ldx #NUM_COLUMNS-1
            ldy #NUM_COLUMNS
._test_grid_match_loop
            lda grid_test,x
            cmp grid,x
            bne ._test_grid_ne
            dey
._test_grid_ne
            eor grid,x
            and grid_test,x
            bne ._test_grid_fail
            dex
            bpl ._test_grid_match_loop
            byte $2c
._test_grid_fail
            ldy #-1
            inc test_rot
            ldx #NUM_COLUMNS-1
._test_grid_rotate_loop
            asl grid_test,x
            ror grid_copy_4
            asl grid_test,x
            ror grid_copy_3
            asl grid_test,x
            ror grid_copy_2
            asl grid_test,x
            ror grid_copy_1
            asl grid_test,x
            ror grid_copy_0
            dex
            bpl ._test_grid_rotate_loop
            ldx #NUM_COLUMNS-1
._test_grid_copy_swap_loop
            lda grid_copy,x
            and #$f8
            sta grid_test,x
            dex 
            bpl ._test_grid_copy_swap_loop
            tya
            rts

load_gfx
            lda #$0
            ldx #24
._init_board_loop
            sta grid_gfx,x
            dex
            bpl ._init_board_loop
            ldy #NUM_COLUMNS
            ldx #24
._init_board_next_col
            dey
            lda grid,y
            sec
            ror
            lsr
            lsr
._carve_shape_loop
            lsr
            beq ._init_board_next_col
            bcc ._init_board_next_row
            dec grid_gfx,x
._init_board_next_row
            dex
            bpl ._carve_shape_loop
            rts

   
draw_line_copy
            ldx #__grid_draw_line_code_size - 1
.draw_line_copy_loop
            lda __grid_draw_line_code,x
            sta grid_draw_line,x
            dex 
            bpl .draw_line_copy_loop
            rts 

; a board line: the 5 slots (the SLEEP keeps them on their cycles). In one
; page: draw_line_copy reads it every frame, and a page crossing costs a cycle
; a byte
    IN_ONE_PAGE __grid_draw_line_code_size
__grid_draw_line_code
            sta WSYNC
            sta HMOVE           ; 3  3
            SLEEP 3             ; 3  6
__grid_draw_col_0_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2  8
__grid_draw_reg_0_offset = . - __grid_draw_line_code + 1
            sta GRP0            ; 3 11
__grid_draw_col_1_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 13
            sta GRP1            ; 3 16
__grid_draw_col_2_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 18
            sta ENAM0           ; 3 21
__grid_draw_col_3_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 23
            sta ENAM1           ; 3 26
__grid_draw_col_4_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 28
__grid_draw_reg_4_offset = . - __grid_draw_line_code + 1
            sta ENABL           ; 3 31  slot 4: from pixel 25
            sta HMCLR           ; 3 34
            rts                 ; 6 40
__grid_draw_line_code_size = . - __grid_draw_line_code

    ; (the rotated kernels patch slots by column * 4)
    IF (__grid_draw_col_1_offset - __grid_draw_col_0_offset) != 4 || (__grid_draw_reg_4_offset - __grid_draw_reg_0_offset) != 16
        ECHO "grid_draw_line slots must be 4 bytes apart"
        ERR
    ENDIF

        ; object {1} draws grid cell {2} (grid_gfx index, col * 5 + row)
        MAC UPDATE_GFX
            lda grid_gfx+{2}
            sta grid_draw_col_{1}
        ENDM

; per rotation step (0, 75, 60, 45, 30, 15 degrees): 75 and 60 are the 15
; and 30 kernels (bank 2) mirrored left-right
BOARD_MIRROR
    byte 0, $80, $80, 0, 0, 0
BOARD_XPOS_LAST                     ; index of the kernel's last BOARD_XPOS entry
    byte BOARD_XPOS_15 - BOARD_XPOS + 4
    byte BOARD_XPOS_15 - BOARD_XPOS + 4
    byte BOARD_XPOS_30 - BOARD_XPOS + 4
    byte BOARD_XPOS_45 - BOARD_XPOS + 4
    byte BOARD_XPOS_30 - BOARD_XPOS + 4
    byte BOARD_XPOS_15 - BOARD_XPOS + 4

; header (on the timer): hmove amounts, and the column swap if mirrored, or
; at 0 degrees the ball's (board_mirror bit 6: overscan swaps it back)
board_header
            ldy #4
            bit board_mirror
            bpl ._board_header_hm
            ldy #9
._board_header_hm
            ldx #4
._board_header_hm_loop
            lda HM_VALUES,y
            sta hm_vars,x
            dey
            dex
            bpl ._board_header_hm_loop
            bit board_mirror
            bmi swap_gfx_cols
            lda ball_slot
            cmp #16
            bcs ._board_header_done         ; ball_slot 16: column 4's own
            lda #$40
            sta board_mirror
; swap grid_gfx's column ball_slot / 4 with column 4 (pha: 3 bytes of stack,
; from vblank's jsr or overscan's)
swap_ball_col
            lda ball_slot
            lsr
            lsr
            adc ball_slot                   ; carry clear: ball_slot & 3 = 0
            tax                             ; the column * 5
            ldy #0
._swap_ball_col_loop
            lda grid_gfx,x
            pha
            lda grid_gfx_4,y
            sta grid_gfx,x
            pla
            sta grid_gfx_4,y
            inx
            iny
            cpy #NUM_COLUMNS
            bne ._swap_ball_col_loop
._board_header_done
            rts

HM_VALUES
    byte $10, $20, $30, $40, $50    ; hm_vars+k = (k + 1) << 4
    byte $f0, $e0, $d0, $c0, $b0    ; negated, mirrored

; swap grid_gfx columns 0<->4 and 1<->3
swap_gfx_cols
            ldx #NUM_COLUMNS-1
._swap_gfx_cols_loop
            lda grid_gfx_0,x
            ldy grid_gfx_4,x
            sty grid_gfx_0,x
            sta grid_gfx_4,x
            lda grid_gfx_1,x
            ldy grid_gfx_3,x
            sty grid_gfx_1,x
            sta grid_gfx_3,x
            dex
            bpl ._swap_gfx_cols_loop
            rts

GRID_BITS
    byte %01111111
    byte %10111111
    byte %11011111
    byte %11101111
    byte %11110111



; object (0-4 = P0,P1,M0,M1,BL) drawing each board column, indexed by
; ball_slot (4 * the column the ball draws, 16 = none): column c < 4 at
; OBJ_BY_SLOT + c + ball_slot, column 4 at OBJ_BY_SLOT_4 + ball_slot. The
; ball draws its own column; the object that column had draws column 4.
OBJ_BY_SLOT
    byte 4, 1, 2, 3     ; ball on column 0
    byte 0, 4, 2, 3     ; column 1
    byte 0, 1, 4, 3     ; column 2
    byte 0, 1, 2, 4     ; column 3
    byte 0, 1, 2, 3     ; column 4 (no swap)
    ds 5, 0             ; (OBJ_FOR_COL's 25 bytes: DRAW_BOARD_0 stays put)

        MAC SET_COL
          IF {1} < 4
            ldx OBJ_BY_SLOT+{1},y
          ELSE
            ldx OBJ_BY_SLOT_4,y
          ENDIF
            lda #({2} + CENTER_X)
            jsr resp_obj
        ENDM

    TIMED_AT $7c9
DRAW_BOARD_0
        jmp draw_board_0_top    ; (below the kernel, so changes there move nothing timed)

;; a stream row with easy mode's blinds (from ._stream_row: X the row, Y = 13,
;; HMBL set): line 1 here, which keeps the row in blind_row and its blind
;; values for P0, P1 and M0 in blind_tc, blind_t and blind_bc; lines 2-12 in
;; stream_blind_loop (_blinds_kernel.asm), line 13 in stream_blind_last.
;; No branches: these may cross a page
stream_blind
        sta WSYNC
        ; line 1
        sta HMOVE               ; 3  3
        lda board_color         ; 3  6
        sta COLUP0              ; 3  9
        sta COLUP1              ; 3 12
        lda (stream_ptr),y      ; 5 17
        sta ENABL               ; 3 20  the ball from pixel 8 at the least: cycle 25
        stx blind_row           ; 3 23
        dey                     ; 2 25
        nop                     ; 2 27
        sta HMBL                ; 3 30  HMOVE_SAFE
        lda blind_rows,x        ; 4 34
        tax                     ; 2 36
        lda BLIND_T0,x          ; 4 40
        sta blind_tc            ; 3 43
        lda BLIND_T1,x          ; 4 47
        sta blind_t             ; 3 50
        lda BLIND_T2,x          ; 4 54
        sta blind_bc            ; 3 57
        lda BLIND_T3,x          ; 4 61
        sta ENAM1               ; 3 64  past M1: blind from line 2
        jmp stream_blind_loop   ; 3 67
;; a stream line with no object changes (lines 3, 5, 7, 9, 11): jsr'd from
;; stream_blind_loop by cycle 70
stream_blind_plain
        sta WSYNC
        sta HMOVE               ; 3  3
        lda (stream_ptr),y      ; 5  8
        sta ENABL               ; 3 11
        jsr BLIND_DELAY_16      ;16 27
        sta HMBL                ; 3 30  HMOVE_SAFE
        dey                     ; 2 32
        rts                     ; 6 38
;; line 13: the blocks' bottom, as ._stream_line_loop's last
stream_blind_last
        sta WSYNC
        sta HMOVE               ; 3  3
        lda board_lo            ; 3  6
        sta COLUP0              ; 3  9
        sta COLUP1              ; 3 12
        lda (stream_ptr),y      ; 5 17
        sta ENABL               ; 3 20
        ldx blind_row           ; 3 23  the row again
        SLEEP 3                 ; 3 26
        sta HMBL                ; 3 29  HMOVE_SAFE
        SLEEP 2                 ; 2 31
        jmp ._stream_last       ; 3 34

    ; ._stream_row ends where _grid_draw_loop has always started ($843)
    TIMED_AT $82b
;; a stream row's line 0, from _grid_draw_loop below (in its page). With
;; easy mode's blinds (blind_ptr_n on blind_loop_n: its low byte's bit 7
;; clear, _grid_draw_line_loop's set), stream_blind draws lines 1-13
._stream_row                    ;   46 (the cpx there: Z on the stream's first row)
        bne ._stream_row_on     ; 2 48
        lda stream_hmbl         ; 3 51  a drip starts: the ball to its first offset
        bcs ._stream_row_hmbl   ; 3 54  always (the bcs there)
._stream_row_on                 ;   49
        ldy #14                 ; 2 51  line 0's entry: its move, for line 1's HMOVE
        lda (stream_ptr),y      ; 5 56  (line 0 has cleared HMBL)
._stream_row_hmbl
        sta HMBL                ; 3 57-59
        ldy #13                 ; 2 59-61
        bit blind_ptr_n         ; 3 62-64
        bpl ._stream_row_blind  ; 2 64-66 (3 63-65)
        jmp ._stream_line_loop  ; 3 67-69
._stream_row_blind
        jmp stream_blind        ; 3 66-68

;; a row: line 0, lines 1-13, gap lines 1 and 2, line 16. The next row's
;; graphics are copied into board_obj on gap line 2 (a
;; row of blocks) or a stream row's last line and gap line 1.
_grid_draw_loop
        sta WSYNC
        ; line 0: the row's objects. The ball first: it may draw column 0 (at
        ; pixel 8 at the least); M1 draws column 3 or 4 (pixel 35 on), M0
        ; column 2 or 4 (26 on), and so on, so each lands before its object
        sta HMOVE               ; 3  3
        lda board_obj_4         ; 3  6
        sta ENABL               ; 3  9
        lda board_obj_0         ; 3 12
        sta GRP0                ; 3 15
        lda board_obj_1         ; 3 18
        sta GRP1                ; 3 21
        lda board_obj_2         ; 3 24
        sta ENAM0               ; 3 27
        lda board_obj_3         ; 3 30
        sta ENAM1               ; 3 33  pixel 31
        sta HMCLR               ; 3 36
        SLEEP 4                 ; 4 40
        cpx stream_row          ; 3 43
        bcs ._stream_row        ; 2 45

;; a row of blocks: the target and the rows above it. The target's HMBL now
;; (applied with the clock change on gap line 1), and its gap's ENABL: the
;; beam under the target, or none
        cpx target_row          ; 3 48
        bne ._grid_draw_l0_off  ; 2 50
        lda beam_hmbl           ; 3 53
        sta HMBL                ; 3 56
        lda beam_fire           ; 3 59
        sta beam_enabl          ; 3 62
        lda board_color         ; 3 65  line 1's colour
        ldy #13                 ; 2 67
        jmp (blind_ptr_t)       ; 5 72  _grid_draw_line_loop, or easy's blinds
._grid_draw_l0_off              ;   51
        lda #0                  ; 2 53
        sta beam_enabl          ; 3 56
        lda board_color         ; 3 59
        ldy #13                 ; 2 61
        jmp (blind_ptr_n)       ; 5 66  (_blinds.asm)
;; lines 1-13: A the line's colour (board_color, board_lo on the last)
_grid_draw_line_loop:
        sta WSYNC
        sta COLUP0              ; 3  3
        sta COLUP1              ; 3  6
        ; the target block melts from the bottom up: ENERGY_COLOR from the
        ; line where Y < melt_y (the ball draws it, so COLUPF is its colour);
        ; above the melt, easy mode's tint (game_opts: 0, none, in normal mode)
        cpx target_row          ; 3  9
        bne ._grid_draw_ball    ; 2 11 (3 12)
        eor game_opts           ; 3 14
        cpy melt_y              ; 3 17
        bcs ._grid_draw_ball    ; 2 19 (3 20)
        lda #ENERGY_COLOR       ; 2 21
._grid_draw_ball
        sta COLUPF              ; 3 15-24  the ball from pixel 8 at the least: cycle 25
        lda board_color         ; 3 24  the next line's colour
        dey                     ; 2 26
        beq ._grid_draw_gap     ; 2 28
        cpy #1                  ; 2 30
        bne _grid_draw_line_loop; 2 32 (3 33)
        lda board_lo            ; 3 35  the block's bottom line
        jmp _grid_draw_line_loop; 3 38
._grid_draw_gap
        sta WSYNC
        ; gap line 1: the row's objects off; under the target the beam's
        ; solid (beam_enabl), to the next row
        sta HMOVE               ; 3  3
        lda #0                  ; 2  5
        SLEEP 3                 ; 3  8
        sta GRP0                ; 3 11
        sta GRP1                ; 3 14
        lda beam_enabl          ; 3 17
        sta ENABL               ; 3 20
        sta ball_l0             ; 3 23
        beq ._grid_draw_gap_off ; 2 25
        sty CTRLPF              ; 3 28  ball -> 1 clock (Y = 0 from the line loop)
        ldy #ENERGY_COLOR       ; 2 30  the beam's colour: the melt may not reach the bottom
        sty COLUPF              ; 3 33
        lda #0                  ; 2 35
        beq ._grid_draw_gap_ena ; 3 38  always
._grid_draw_gap_off             ;   26
        SLEEP 12                ;12 38
._grid_draw_gap_ena
        sta ENAM0               ; 3 41  M0 from pixel 58: cycle 42
        sta ENAM1               ; 3 44
        lda stream_ptr          ; 3 47  every row moves the stream on 16 entries
        sec                     ; 2 49
        sbc #16                 ; 2 51
        sta stream_ptr          ; 3 54
        inx                     ; 2 56
        sta WSYNC
        ; gap line 2: the next row's graphics
        SLEEP 5                 ; 5  5
        sta HMCLR               ; 3  8
        lda grid_gfx_0,x        ; 4 12
        sta board_obj_0         ; 3 15
        lda grid_gfx_1,x        ; 4 19
        sta board_obj_1         ; 3 22
        lda grid_gfx_2,x        ; 4 26
        sta board_obj_2         ; 3 29
        lda grid_gfx_3,x        ; 4 33
        sta board_obj_3         ; 3 36
        lda grid_gfx_4,x        ; 4 40
        sta board_obj_4         ; 3 43
._grid_draw_line_16
        sta WSYNC
        ; line 16: the beam (or the stream's gap line 2) again; below the
        ; target the ball's slot carries the beam or a drip on the next row's
        ; line 0 (those cells are empty, so or-ing is safe). The next row's
        ; line 0 is its blocks' top: board_hi (the objects are off here)
        lda beam_enabl          ; 3  3
        sta ENABL               ; 3  6
        lda board_hi            ; 3  9
        sta COLUP0              ; 3 12
        sta COLUP1              ; 3 15
        cpx #5                  ; 2 17
        bne ._grid_draw_l16_row ; 3 20
        jmp ._grid_draw_rows_done ; 3 21
._grid_draw_l16_row
        lda board_obj_4         ; 3 23  the ball's
        ora ball_l0             ; 3 26
        sta board_obj_4         ; 3 29
        SLEEP 6                 ; 6 35
        ; (the next WSYNC is line 0's, at _grid_draw_loop: any path here
        ; does, the two taken branches a cycle more if they cross a page)
        cpx stream_row          ; 3 38
        bcc ._grid_draw_l16_above ; 2 40 (3-4 41-42)
        lda beam_fire           ; 3 43  a drip's first row next: a wider ball, its colour
        bne ._grid_draw_l16_beam; 2 45 (3-4 46-47)
        lda DRIP_ROW_COLOR,x    ; 4 49
        sta COLUPF              ; 3 52
        lda #DRIP_CTRLPF        ; 2 54
        sta CTRLPF              ; 3 57
        jmp _grid_draw_loop     ; 3 60  (its WSYNC by 63)
._grid_draw_l16_above           ;   41  a row of blocks next: the ball's column
        lda board_hi            ; 3 44  too (no beam here: that's under the
        sta COLUPF              ; 3 47  target, and the stream starts there)
        SLEEP 10                ;10 57-58
        jmp _grid_draw_loop     ; 3 60-61  (WSYNC by 64)
._grid_draw_l16_beam            ;   46-47
        SLEEP 11                ;11 57-58
        jmp _grid_draw_loop     ; 3 60-61

;; a stream row, under the target: every line's ENABL and next HMBL from the
;; stream table (the beam's dots or a drip's sparks), across the gap lines too.
;; HMOVE_SAFE: an HMBL write lands 24+ cycles after the line's HMOVE. The TIA
;; is still moving the ball for that long, and a new HMBL changes the move
;; under way (one written past its count gets all 15 clocks): the drip would
;; creep left a few pixels a line instead of keeping under the block
;; (lines 1-12; line 13, the last, has the blocks' bottom colour)
._stream_line_loop
        sta WSYNC
        sta HMOVE               ; 3  3  the comb is lost on the black background
        lda board_color         ; 3  6
        sta COLUP0              ; 3  9
        sta COLUP1              ; 3 12
        lda (stream_ptr),y      ; 5 17
        sta ENABL               ; 3 20  the ball from pixel 8 at the least: cycle 25
        SLEEP 6                 ; 6 26
        sta HMBL                ; 3 29  HMOVE_SAFE
        dey                     ; 2 31
        cpy #1                  ; 2 33
        bne ._stream_line_loop  ; 3 36
        sta WSYNC
        sta HMOVE               ; 3  3
        lda board_lo            ; 3  6
        sta COLUP0              ; 3  9
        sta COLUP1              ; 3 12
        lda (stream_ptr),y      ; 5 17
        sta ENABL               ; 3 20
        SLEEP 6                 ; 6 26
        sta HMBL                ; 3 29  HMOVE_SAFE
        SLEEP 5                 ; 5 34
._stream_last                   ;   34  the row's last line: the next row's columns 0-2
        lda grid_gfx_0+1,x      ; 4 38
        sta board_obj_0         ; 3 41
        lda grid_gfx_1+1,x      ; 4 45
        sta board_obj_1         ; 3 48
        lda grid_gfx_2+1,x      ; 4 52
        sta board_obj_2         ; 3 55
        dey                     ; 2 57  Y = 0
        sta WSYNC
        ; gap line 1: and columns 3-4
        sta HMOVE               ; 3  3
        SLEEP 3                 ; 3  6
        lda (stream_ptr),y      ; 5 11  (Y = 0)
        sta ENABL               ; 3 14
        sty GRP0                ; 3 17
        sty GRP1                ; 3 20
        sty ENAM0               ; 3 23
        sty ENAM1               ; 3 26
        sta HMBL                ; 3 29  HMOVE_SAFE
        lda stream_ptr          ; 3 32  the next row's 16 entries
        sec                     ; 2 34
        sbc #16                 ; 2 36
        sta stream_ptr          ; 3 39
        inx                     ; 2 41
        lda grid_gfx_3,x        ; 4 45
        sta board_obj_3         ; 3 48
        lda grid_gfx_4,x        ; 4 52
        sta board_obj_4         ; 3 55
        sta WSYNC
        ; gap line 2 (and the line after, which has no time to change it)
        sta HMOVE               ; 3  3
        SLEEP 5                 ; 5  8
        lda beam_fire           ; 3 11  a drip's rows darken down the screen
        bne ._stream_gap_2_beam ; 2 13
        lda DRIP_ROW_COLOR,x    ; 4 17
        sta COLUPF              ; 3 20  before the ball (cycle 36)
        bne ._stream_gap_2_ena  ; 3 23  always (no colour is black)
._stream_gap_2_beam             ;   14
        SLEEP 9                 ; 9 23
._stream_gap_2_ena
        ldy #15                 ; 2 25
        lda (stream_ptr),y      ; 5 30
        sta ENABL               ; 3 33
        sta beam_enabl          ; 3 36  the next line's ENABL
        dey                     ; 2 38
        lda (stream_ptr),y      ; 5 43  line 0's, or'd into the ball's slot
        sta ball_l0             ; 3 46
        lda beam_enabl          ; 3 49
        sta HMBL                ; 3 52  HMOVE_SAFE; for line 0's HMOVE
        jmp ._grid_draw_line_16 ; 3 55

    ALIGN 128                   ; reached by jmp: its branches stay in one page
._grid_draw_rows_done           ;   18 (line 16 of row 4)
        ; past the board the stream runs STREAM_BELOW - 1 more lines (the
        ; last of the 21 is draw_return's); a drip darkens as it falls
        lda stream_row          ; 3 21
        bpl ._grid_draw_stream_below ; 2 23
        ldx.w hm_vars+2         ; 4 27  19 - board_y lines (from the top)
        jsr sidebar_skip        ; 6 33  lines 157-175; 176 from cycle 16
        jmp draw_return         ; 3 19
._grid_draw_stream_below        ;   24
        cmp #5                  ; 2 26
        bne ._grid_draw_below_ptr ; 2 28
        lda stream_hmbl         ; 3 31  a drip from row 4's block starts here
        sta HMBL                ; 3 34
        jmp ._grid_draw_below_ptr_2 ; 3 37
._grid_draw_below_ptr           ;   29
        SLEEP 8                 ; 8 37
._grid_draw_below_ptr_2
        lda.w hm_vars+3         ; 4 41  the pointer below the board, from the top
        sta.w stream_ptr        ; 4 45  (as STREAM_BELOW - 15 less, board_y more)
        ldy.w hm_vars+4         ; 4 49  STREAM_BELOW - 1 - board_y lines
        lda beam_fire           ; 3 52
        bne ._grid_draw_beam_below ; 2 54
        lda #DRIP_CTRLPF        ; 2 56  a drip's width (from row 4's block: line 16
        sta CTRLPF              ; 3 59  didn't set it)
._grid_draw_drip_below_loop
        sta WSYNC
        sta HMOVE               ; 3  3
        SLEEP 5                 ; 5  8
        lda (stream_ptr),y      ; 5 13
        sta ENABL               ; 3 16
        tya                     ; 2 18  the darkening: from the line, Y + 1
        clc                     ; 2 20
        adc #1                  ; 2 22
        lsr                     ; 2 24
        lsr                     ; 2 26
        and #$0e                ; 2 28
        ora #ENERGY_HUE         ; 2 30
        sta COLUPF              ; 3 33  the drip from pixel 40: cycle 36
        lda (stream_ptr),y      ; 5 38
        sta HMBL                ; 3 41  HMOVE_SAFE
        dey                     ; 2 43
        bne ._grid_draw_drip_below_loop ; 3 46
        jmp draw_return         ; 3 48
._grid_draw_beam_below          ;   55
._grid_draw_beam_below_loop
        sta WSYNC
        SLEEP 5                 ; 5  5
        lda (stream_ptr),y      ; 5 10
        sta ENABL               ; 3 13
        dey                     ; 2 15
        bne ._grid_draw_beam_below_loop ; 3 18
        jmp draw_return         ; 3 20

; DRAW_BOARD_0's top: the objects to their columns' places, then the board
; moved board_x pixels on BOARD_SHIFT_LINES HMOVE lines, and board_y lines
; down. hm_vars are free in this kernel (only the rotated ones use them):
;   hm_vars    the shift still to make (board_shift_step)
;   hm_vars+1  (board_shift_step's)
;   hm_vars+2  sidebar lines below the board, for the bottom (19 - board_y)
;   hm_vars+3  stream_ptr for the stream's lines below the board
;   hm_vars+4  and how many (STREAM_BELOW - 1 - board_y)
draw_board_0_top
        ; position in column order so each resp_obj stays on one line
        ldy ball_slot
        SET_COL 0, -22
        SET_COL 1, -13
        SET_COL 2, -4
        SET_COL 3, 5
        SET_COL 4, 14
        ; the ball again: its column (with board_x), or the beam on a clear shot
        ldx #4
        lda board_ball_x
        jsr resp_obj
        sta WSYNC
        sta HMOVE
        lda board_x             ; the shift to make
        sta hm_vars
        sta WSYNC
        sta HMCLR               ; 3  3
        jsr board_shift_step    ;69 72  the first shift line's moves (63-67 cycles
                                ;       with the jsr: the next WSYNC by 74)
        sta WSYNC               ; (the resp_obj calls above never run into
                                ; another line, board x <= 89: a line for that)
        lda beam_enabl          ; clear shot: beam from the top of the board
        sta ENABL
        lda #19                 ; the bottom's numbers
        sec
        sbc board_y
        sta hm_vars+2
        clc
        adc #STREAM_BELOW - 1 - 19
        sta hm_vars+4
        lda stream_ptr          ; (5 rows take 16 each off it)
        sec
        sbc #5 * 16 + STREAM_BELOW - 14 - 1
        clc
        adc board_y
        sta hm_vars+3
    REPEAT BOARD_SHIFT_LINES - 1
        sta WSYNC
        sta HMOVE
        jsr board_shift_step
    REPEND
        sta WSYNC
        sta HMOVE               ; 3  3  the last shift
        lda board_y             ; 3  6
        clc                     ; 2  8
        adc #18 - BOARD_SHIFT_LINES ; 2 10  the lines above the board
        tax                     ; 2 12
        SLEEP 14                ;14 26
        sta HMCLR               ; 3 29  past the HMOVE's 24 cycles
        jsr sidebar_on          ;   16
        lda grid_gfx_0          ; 3 19
        sta board_obj_0         ; 3 22
        lda grid_gfx_1          ; 3 25
        sta board_obj_1         ; 3 28
        lda grid_gfx_2          ; 3 31
        sta board_obj_2         ; 3 34
        lda grid_gfx_3          ; 3 37
        sta board_obj_3         ; 3 40
        lda grid_gfx_4          ; 3 43
        sta board_obj_4         ; 3 46
        ldx #0                  ; 2 48
        jmp ._grid_draw_line_16 ; 3 51  row 0's line 16: its ball slot, then row 0


; one of DRAW_BOARD_0's shift lines: HMP0, HMP1, HMM0, HMM1 for the next
; HMOVE, as much of what's left (hm_vars, signed) as one can move: 8 right
; or 7 left. Writes them 30+ cycles into a line that HMOVEs at cycle 3, and
; returns 63-67 cycles after the jsr starts: called by cycle 3 of a line,
; the next WSYNC is written by cycle 72.
board_shift_step
        lda hm_vars             ; 3  (from the jsr: 6)
        bmi ._shift_left        ; 2
        cmp #8 + 1              ; 2
        bcc ._shift_move        ; 3
        lda #8
        bne ._shift_move        ;    always
._shift_left
        cmp #-7
        bcs ._shift_move
        lda #-7
._shift_move                    ;   (16-21 in)
        sta hm_vars+1           ; this line's move, pixels right
        lda hm_vars
        sec
        sbc hm_vars+1
        sta hm_vars             ; what's left
        lda #0
        sec
        sbc hm_vars+1           ; HMxx: the move left, in the top nibble
        asl
        asl
        asl
        asl
        sta HMP0                ;   (45-50 in)
        sta HMP1
        sta HMM0
        sta HMM1
        rts

; vblank: pick the kernel's mirroring and object positions.
; A mirrored kernel draws angle A as 90-A: x positions mirror about the board
; center, hmove amounts negate (hm_vars), and grid_gfx columns 0<->4 and 1<->3
; are swapped from the header until overscan, so it draws the cells the
; unmirrored 90-A kernel would.
board_setup
            lda shape_rot
            lsr
            lsr
            tax
            lda BOARD_MIRROR,x
            sta board_mirror
            txa
            beq ._board_setup_done      ; 0 degrees: DRAW_BOARD_0 positions its own
            lda board_x                 ; the board's offset, clamped to this kernel's
            bmi ._board_setup_dx_neg    ; positioning (power_a: vblank scratch)
            cmp BOARD_DX_MAX,x
            bcc ._board_setup_dx
            lda BOARD_DX_MAX,x
            bcs ._board_setup_dx        ; always
._board_setup_dx_neg
            cmp BOARD_DX_MIN,x
            bcs ._board_setup_dx
            lda BOARD_DX_MIN,x
._board_setup_dx
            sta power_a
            ldy BOARD_XPOS_LAST,x
            ldx #4
._board_setup_pos_loop
            lda BOARD_XPOS,y
            bit board_mirror
            bpl ._board_setup_pos_save
            eor #$ff
            sec
            adc #MIRROR_X               ; MIRROR_X - x
._board_setup_pos_save
            clc
            adc power_a
            sta board_pos,x
            dey
            dex
            bpl ._board_setup_pos_loop
._board_setup_done
            rts

; power rail: Y = pixel a, X = power_pf byte: that byte's pixels >= a (one
; page: vblank calls it 8 times a frame)
    IN_ONE_PAGE power_ge_end - power_ge
power_ge
        tya
        sec
        sbc POWER_PF_START,x
        bcc ._power_ge_all      ; a is left of the byte
        cmp POWER_PF_WIDTH,x
        bcs ._power_ge_none     ; a is right of it
        lda POWER_GE_SELF-4,y
        rts
._power_ge_all
        lda #$ff
        rts
._power_ge_none
        lda #0
        rts
power_ge_end
