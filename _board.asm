CENTER_X = 80
MIRROR_X = 2 * CENTER_X - 8     ; resp_obj x of an 8 pixel object mirrored about the board center

    ; draw a line, then skip x lines (x > 0)
grid_draw_skip
            jsr grid_draw_line
_skip_lines
._skip_line_loop
            sta WSYNC
            dex
            bne ._skip_line_loop
            rts

        MAC DRAW_END
            ldx #(128 - {1})
            jsr _skip_lines
        ENDM

        MAC DRAW_RETURN
            jmp draw_return
        ENDM

load_shape
            sta target_shape
            asl
            asl
            clc
            adc target_shape
            adc #NUM_COLUMNS-1
            tay
            ldx #NUM_COLUMNS-1
._copy_shape_loop
            lda SHAPES,y
            sta target_shape,x
            dey
            dex
            bpl ._copy_shape_loop
refill_grid
            lda #$f8
            ldx #NUM_COLUMNS-1
.refill_grid_loop            
            sta grid,x
            dex
            bpl .refill_grid_loop  
            rts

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

__grid_draw_line_code
            sta WSYNC
            sta HMOVE           ; 3  3
__grid_draw_col_0_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2  5
__grid_draw_reg_0_offset = . - __grid_draw_line_code + 1
            sta GRP0            ; 3  8
__grid_draw_col_1_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 10
            sta GRP1            ; 3 13
__grid_draw_col_2_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 15
            sta ENAM0           ; 3 18
__grid_draw_col_3_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 20
            sta ENAM1           ; 3 23
__grid_draw_col_4_offset = . - __grid_draw_line_code + 1
            lda #0              ; 2 25
__grid_draw_reg_4_offset = . - __grid_draw_line_code + 1
            sta ENABL           ; 3 28
            sta HMCLR           ; 3 31
            rts                 ; 6 37
__grid_draw_line_code_size = . - __grid_draw_line_code

    ; slots are indexed by column * 4 (ball_slot, swap patch)
    IF (__grid_draw_col_1_offset - __grid_draw_col_0_offset) != 4 || (__grid_draw_reg_4_offset - __grid_draw_reg_0_offset) != 16
        ECHO "grid_draw_line slots must be 4 bytes apart"
        ERR
    ENDIF

        MAC DRAW_LINE
            jsr grid_draw_line
        ENDM

        MAC SKIP_LINES
            ldx #{1}
            jsr _skip_lines
        ENDM

        MAC DRAW_SKIP
            ldx #{1}
            jsr grid_draw_skip
        ENDM

        ; object {1} draws grid cell {2} (grid_gfx index, col * 5 + row)
        MAC UPDATE_GFX
            lda grid_gfx+{2}
            sta grid_draw_col_{1}
        ENDM

; kernel per rotation step: 0, 75, 60, 45, 30, 15 degrees
; 75 and 60 are the 15 and 30 kernels mirrored left-right
DRAW_TABLE_LO
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_15-1)
    byte <(DRAW_BOARD_30-1)
    byte <(DRAW_BOARD_45-1)
    byte <(DRAW_BOARD_30-1)
    byte <(DRAW_BOARD_15-1)
DRAW_TABLE_HI
    byte >(DRAW_BOARD_0-1)
    byte >(DRAW_BOARD_15-1)
    byte >(DRAW_BOARD_30-1)
    byte >(DRAW_BOARD_45-1)
    byte >(DRAW_BOARD_30-1)
    byte >(DRAW_BOARD_15-1)
BOARD_MIRROR
    byte 0, $80, $80, 0, 0, 0
BOARD_XPOS_LAST                     ; index of the kernel's last BOARD_XPOS entry
    byte BOARD_XPOS_15 - BOARD_XPOS + 4
    byte BOARD_XPOS_15 - BOARD_XPOS + 4
    byte BOARD_XPOS_30 - BOARD_XPOS + 4
    byte BOARD_XPOS_45 - BOARD_XPOS + 4
    byte BOARD_XPOS_30 - BOARD_XPOS + 4
    byte BOARD_XPOS_15 - BOARD_XPOS + 4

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
            sta board_pos,x
            dey
            dex
            bpl ._board_setup_pos_loop
            rts

; header (on the timer): hmove amounts, and the column swap if mirrored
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

        MAC POSITION_OBJ
            ldx #{1}
            lda board_pos+{1}
            jsr resp_obj
        ENDM

; position the rotated board's objects, in ascending x so each resp_obj fits
; its line. The forced WSYNC before the last one keeps the line count fixed
; (6 lines + 2 for hmove) whatever the positions. Returns with Y = 0.
position_board
            bit board_mirror
            bmi ._position_board_rev
            POSITION_OBJ 0
            POSITION_OBJ 1
            POSITION_OBJ 2
            POSITION_OBJ 3
            sta WSYNC
            POSITION_OBJ 4
            jmp ._position_board_done
._position_board_rev
            POSITION_OBJ 4
            POSITION_OBJ 3
            POSITION_OBJ 2
            POSITION_OBJ 1
            sta WSYNC
            POSITION_OBJ 0
._position_board_done
            sta WSYNC
            sta HMOVE
            sta WSYNC
            sta HMCLR
            ldy #0
            rts

GRID_BITS
    byte %01111111
    byte %10111111
    byte %11011111
    byte %11101111
    byte %11110111



; object (0-4 = P0,P1,M0,M1,BL) drawing each board column, indexed by swap_col
OBJ_FOR_COL
    byte 4, 0, 0, 0, 0 ; column 0
    byte 1, 4, 1, 1, 1 ; column 1
    byte 2, 2, 4, 2, 2 ; column 2
    byte 3, 3, 3, 4, 3 ; column 3
    byte 0, 1, 2, 3, 4 ; column 4

        MAC SET_COL
            ldx OBJ_FOR_COL+{1}*5,y
            lda #({2} + CENTER_X)
            jsr resp_obj
        ENDM

DRAW_BOARD_0
        ; position in column order so each resp_obj stays on one line
        ldy swap_col
        SET_COL 0, -22
        SET_COL 1, -13
        SET_COL 2, -4
        SET_COL 3, 5
        SET_COL 4, 14
        ; the ball again: its column, or the beam on a clear shot
        ldx #4
        lda board_ball_x
        jsr resp_obj
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        lda beam_enabl          ; clear shot: beam from the top of the board
        sta ENABL
        lda target_row
        bne ._grid_draw_row0_color
        lda target_color
        sta COLUPF
._grid_draw_row0_color
        SKIP_LINES 20           ; 22 less the 2 lines the ball's resp_obj takes
        ldx #0
_grid_draw_loop:
        lda grid_gfx_0,x
        sta grid_draw_col_0
        lda grid_gfx_1,x
        sta grid_draw_col_1
        lda grid_gfx_2,x
        sta grid_draw_col_2
        lda grid_gfx_3,x
        sta grid_draw_col_3
        lda grid_gfx_4,x
        sta grid_draw_col_4
        ; below the target row the ball's slot carries the beam
        ; (those cells are empty, so or-ing is safe)
        ldy ball_slot
        lda.w grid_draw_col_0,y
        ora beam_enabl
        sta.w grid_draw_col_0,y
        jsr grid_draw_line
        cpx target_row
        bne ._grid_draw_not_target
        lda beam_hmbl
        sta HMBL            ; applied with the clock change on the first gap line
._grid_draw_not_target
        ldy #13
_grid_draw_line_loop:
        sta WSYNC
        cpy #12             ; 3rd line of the bar's row: the bar ends
        bne ._grid_draw_bar_on
        cpx bar_row
        bne ._grid_draw_bar_on
        lda #0
        sta beam_enabl
        sta ENABL
._grid_draw_bar_on
        dey
        bne _grid_draw_line_loop
        sta WSYNC
        ; gap line 1
        sta HMOVE
        lda #0
        sta GRP0
        sta GRP1
        sta ENAM0
        sta ENAM1
        cpx target_row
        bne ._grid_draw_gap_beam
        lda beam_fire
        beq ._grid_draw_gap_beam    ; not firing: the ball stays 8 wide for the bar
        sta beam_enabl
        sty CTRLPF          ; ball -> 1 clock (Y = 0 from the line loop)
._grid_draw_gap_beam
        lda beam_enabl
        sta ENABL
        inx
        sta WSYNC
        ; gap line 2
        sta HMCLR
        cpx target_row
        bne ._grid_draw_gap_color
        lda target_color
        sta COLUPF
._grid_draw_gap_color
        cpx bar_row
        bne ._grid_draw_gap_bar
        lda #TARGET_COLOR   ; the bar under the target block, from the next line
        sta COLUPF
        lda #2
        sta beam_enabl
._grid_draw_gap_bar
        sta WSYNC
        lda beam_enabl      ; a bar starts on the line before its row
        sta ENABL
        cpx #5
        bne _grid_draw_loop
        SKIP_LINES 3            ; the bar under row 4
        lda beam_enabl          ; and ends; a beam stays on
        and beam_fire
        sta beam_enabl
        sta ENABL
        SKIP_LINES 18
        DRAW_RETURN