; bank 2: board designs. The target shapes (_shapes.asm, from
; scripts/shapes.py), and load_shape, which the game bank jumps to for a new
; shape: it sets target_shape to shape level_counter and jumps back to
; load_shape_return.

    DEF_LBL load_shape
            ldy level_counter
    IF SHAPES_PACKED
            ; 25 bits into grid_copy (free here: only scratch inside
            ; rotate_grid and test_grid_match), most significant first
            lda SHAPES_0,y
            sta grid_copy+0
            lda SHAPES_1,y
            sta grid_copy+1
            lda SHAPES_2,y
            sta grid_copy+2
            lda SHAPES_3,y
            sta grid_copy+3
            ; 5 bits per column, column 0 first, row 0 first
            ldx #0
._unpack_col_loop
            ldy #NUM_COLUMNS
._unpack_bit_loop
            asl grid_copy+3
            rol grid_copy+2
            rol grid_copy+1
            rol grid_copy+0
            rol                             ; A's old bits leave in the asls below
            dey
            bne ._unpack_bit_loop
            asl                             ; row 0 to bit 7
            asl
            asl
            sta target_shape,x
            inx
            cpx #NUM_COLUMNS
            bne ._unpack_col_loop
    ELSE
            lda SHAPES_0,y
            sta target_shape+0
            lda SHAPES_1,y
            sta target_shape+1
            lda SHAPES_2,y
            sta target_shape+2
            lda SHAPES_3,y
            sta target_shape+3
            lda SHAPES_4,y
            sta target_shape+4
    ENDIF
            JMP_LBL load_shape_return

    include "_shapes.asm"
