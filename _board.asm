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

match_grid  
            ldx #NUM_COLUMNS-1
.match_grid_loop
            lda grid,x
            eor target_shape,x
            bne .match_no_match
            dex
            bpl .match_grid_loop
.match_no_match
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
    byte <(DRAW_BOARD_X-1)
    byte <(DRAW_BOARD_15-1)
    byte <(DRAW_BOARD_30-1)
    byte <(DRAW_BOARD_45-1)
    byte <(DRAW_BOARD_60-1)
    byte <(DRAW_BOARD_75-1)
DRAW_TABLE_HI
    byte >(DRAW_BOARD_X-1)  ; 63 - 111 48 +4-5 (43-44)  
    byte >(DRAW_BOARD_15-1) ; 63 - 116 53 +1-2 (51-52) +5 +8  -3
    byte >(DRAW_BOARD_30-1)
    byte >(DRAW_BOARD_45-1)
    byte >(DRAW_BOARD_60-1)
    byte >(DRAW_BOARD_75-1)

GRID_BITS
    byte %11110111
    byte %11101111
    byte %11011111
    byte %10111111
    byte %01111111
BLIT_COLUMNS_LO
    byte %11111111
    byte %01111111
    byte %00111111
    byte %00011111
    byte %00001111



    
setup_blit
        ldy #0
        ldx #NUM_COLUMNS
.blit_init_loop
        dex
        sty blit_0,x
        bne .blit_init_loop
.blit_outer_loop
        txa
        clc
        adc #NUM_COLUMNS
        sta blit_count
.blit_inner_loop
        lda BLIT_COLUMNS_LO,y
        and grid_gfx,x
        ora blit_0,x
        sta blit_0,x
        lda BLIT_COLUMNS_LO,y
        eor #$ff
        and grid_gfx,x
        sta blit_1,x
        inx
        cpx blit_count
        bne .blit_inner_loop
        iny
        cpy #NUM_COLUMNS
        bne .blit_outer_loop
        jmp setup_gfx_return     
    

DRAW_BOARD_X
        SET_X 0, -22
        SET_X 1, -14
        ldx #4
        lda target_col
        asl
        asl
        asl
        clc
        adc target_col
        adc #(CENTER_X - 21)
        jsr resp_obj
        sta WSYNC
        sta HMOVE
        sta WSYNC
        sta HMCLR
        lda #3
        sta NUSIZ0
        sta NUSIZ1
        sta VDELP0
        sta VDELP1
        lda #SKY_BLUE
        sta COLUPF
        lda #$34
        sta CTRLPF

        SKIP_LINES 21

        ldx #0
.draw_board_rows_loop
        stx blit_rows_count
        cpx target_row
        bne ._draw_board_skip_target
        lda #2
        sta ENABL
._draw_board_skip_target       
        lda #14
        sta blit_count
.draw_board_blit_loop
        ldx blit_rows_count         ;3    3
        lda blit_0,x                ;4    7
        sta WSYNC                   ;----
        SLEEP 2
        sta GRP0                    ;3    3
        lda blit_1,x              ;4    7
        sta GRP1                    ;3   10
        lda blit_2,x              ;4   14
        sta GRP0                    ;3   17
        ldy blit_3,x              ;4   21
        lda blit_5,x              ;4   25
        pha                         ;3   28
        lda blit_4,x              ;4   32   
        tax                         ;2   34
        pla                         ;4   38

        sty GRP1                    ;3   41
        stx GRP0                    ;3   33
        sta GRP1                    ;3   36
        sta GRP0                    ;3   39
        dec blit_count              ;5   44
        bpl .draw_board_blit_loop   ;2*  46
        sta WSYNC
        lda #0
        sta GRP0                    ;3   33
        sta GRP1                    ;3   36
        sta GRP0                    ;3   39
        sta ENABL
        sta WSYNC
        sta WSYNC
        ldx blit_rows_count         ;5   51
        inx
        cpx #NUM_COLUMNS
        bne .draw_board_rows_loop   ;2*  53
        


        lda #0
        sta NUSIZ0
        sta NUSIZ1
        sta VDELP0
        sta VDELP1
        sta GRP0
        sta GRP1
        SKIP_LINES 19
        DRAW_RETURN