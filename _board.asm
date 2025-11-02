CENTER_X = 80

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

        MAC SET_X
.OBJECT SET {1}
.XPOS   SET {2}
            ldx #(.OBJECT)
            lda #(.XPOS + CENTER_X)
            jsr resp_obj
        ENDM


copy_shape
            ldx #NUM_COLUMNS-1
            ldy #NUM_COLUMNS-1
._copy_shape_loop
            lda SHAPES,y
            sta grid,x
            dey
            dex
            bpl ._copy_shape_loop
            rts


__grid_rotate_row_code
            ldy #NUM_COLUMNS-1
._grid_rotate_row_inner_loop
            asl grid,x
__grid_rotate_row_copy_offset = . - __grid_rotate_row_code + 1
            rol 0 ; will be replaced
__grid_rotate_row_dec_offset = . - __grid_rotate_row_code
            inc grid_rotate_row_copy_addr
            dey 
            bpl ._grid_rotate_row_inner_loop
            rts
__grid_rotate_row_code_size = . - __grid_rotate_row_code

rotate_grid
.rotate_grid_copy
            ldx #(__grid_rotate_row_code_size - 1)
.rotate_grid_copy_loop
            lda __grid_rotate_row_code,x
            sta grid_rotate_row,x
            dex 
            bpl .rotate_grid_copy_loop
.rotate_grid_dir
            bit shape_rot_dir
            bmi ._rotate_ccw
._rotate_cw
            ldx #NUM_COLUMNS-1
._rotate_cw_outer_loop
            lda #tmp_grid_copy
            sta grid_rotate_row_copy_addr
            jsr grid_rotate_row
            dex 
            bpl ._rotate_cw_outer_loop
            bmi ._rotate_grid_swap
._rotate_ccw 
            ldx #0
            lda #$c6
            sta grid_rotate_row_dec_addr
._rotate_ccw_outer_loop
            lda #(tmp_grid_copy + NUM_COLUMNS - 1)
            sta grid_rotate_row_copy_addr
            jsr grid_rotate_row
            inx 
            cpx #NUM_COLUMNS
            bne ._rotate_ccw_outer_loop
            ;jmp ._rotate_grid_swap ; fallthrough
._rotate_grid_swap
            ldx #NUM_COLUMNS-1
._grid_copy_swap_loop
            lda tmp_grid_copy,x
            asl
            asl
            asl
            sta grid,x
            dex 
            bpl ._grid_copy_swap_loop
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
            ora #%00000100 ; signal bit
._carve_shape_loop
            asl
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
            sta ENABL           ; 3 28
            sta HMCLR           ; 3 31
            rts                 ; 6 37
__grid_draw_line_code_size = . - __grid_draw_line_code

        MAC DRAW_LINE
            jsr grid_draw_line
        ENDM

        MAC SKIP_LINES
            ldx #{1}
            jsr _skip_lines
        ENDM

        MAC UPDATE_GFX
            lda grid_gfx_{1}+{2}
            sta grid_draw_col_{1}
        ENDM

DRAW_TABLE_LO
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_15-1)
    byte <(DRAW_BOARD_30-1)
    byte <(DRAW_BOARD_45-1)
    byte <(DRAW_BOARD_60-1)
    byte <(DRAW_BOARD_75-1)
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_15-1)
    byte <(DRAW_BOARD_30-1)
    byte <(DRAW_BOARD_45-1)
    byte <(DRAW_BOARD_60-1)
    byte <(DRAW_BOARD_75-1)
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_0-1)
    byte <(DRAW_BOARD_0-1)
DRAW_TABLE_HI
    byte >(DRAW_BOARD_0-1)  ; 63 - 111 48 +4-5 (43-44)  
    byte >(DRAW_BOARD_15-1) ; 63 - 116 53 +1-2 (51-52) +5 +8  -3
    byte >(DRAW_BOARD_30-1)
    byte >(DRAW_BOARD_45-1)
    byte >(DRAW_BOARD_60-1)
    byte >(DRAW_BOARD_75-1)
    byte >(DRAW_BOARD_0-1)
    byte >(DRAW_BOARD_15-1)
    byte >(DRAW_BOARD_30-1)
    byte >(DRAW_BOARD_45-1) ; 63 - 124 61 +5-6 (55-56) +12 +11 -1
    byte >(DRAW_BOARD_60-1)
    byte >(DRAW_BOARD_75-1)
    byte >(DRAW_BOARD_0-1)
    byte >(DRAW_BOARD_0-1)
    byte >(DRAW_BOARD_0-1)
    byte >(DRAW_BOARD_0-1)

