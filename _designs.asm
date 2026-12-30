; bank 2: board designs. The target shapes (_shapes.asm, from
; scripts/shapes.py), and load_shape, which the game bank jumps to for a new
; shape: it sets target_shape to level_counter's shape and the grid to the
; board it starts from (full, but for the tutorial's), and jumps back to
; load_shape_return.
;
; A shift's shapes and its boss: picked from its pools for the game
; (SHAPE_PICK, shape-shift.asm).

    DEF_LBL load_shape
            lda level_counter
            cmp #LEVEL_STEP
            bcs ._load_full                 ; shift 0, the tutorial: the board's
            tay                             ; target and the grid it starts
            lda TUTOR_SHAPE_0,y             ; from (holes and all)
            sta target_shape+0
            lda TUTOR_SHAPE_1,y
            sta target_shape+1
            lda TUTOR_SHAPE_2,y
            sta target_shape+2
            lda TUTOR_SHAPE_3,y
            sta target_shape+3
            lda TUTOR_SHAPE_4,y
            sta target_shape+4
            lda TUTOR_GRID_0,y
            sta grid+0
            lda TUTOR_GRID_1,y
            sta grid+1
            lda TUTOR_GRID_2,y
            sta grid+2
            lda TUTOR_GRID_3,y
            sta grid+3
            lda TUTOR_GRID_4,y
            sta grid+4
            JMP_LBL load_shape_return
._load_full
            lda #$f8                        ; the rest start from a full grid
            sta grid+0                      ; (unrolled: this is the entrance's
            sta grid+1                      ; overscan, and it has the pick)
            sta grid+2
            sta grid+3
            sta grid+4
            lda level_counter
            LEVEL_SHIFT
            tax                             ; the shift
            lda level_counter
            and #LEVEL_POS                  ; the position
            SHAPE_PICK SHIFT_POOL, SHIFT_BOSS, SHIFT_SALT, PICK_STEPS, grid_copy
            cpy #NUM_SHAPES
            bcs ._load_final                ; a final boss (_final_bosses.asm)
._load_shape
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
._load_final
            tya
            sbc #NUM_SHAPES                 ; carry set
            tay
            lda FINAL_0,y
            sta target_shape+0
            lda FINAL_1,y
            sta target_shape+1
            lda FINAL_2,y
            sta target_shape+2
            lda FINAL_3,y
            sta target_shape+3
            lda FINAL_4,y
            sta target_shape+4
            JMP_LBL load_shape_return

    include "_final_bosses.asm"

    TUTOR_DESIGN_TABLES

    include "_shapes.asm"

; by shift: its pool's first shape, its first boss, its salt (SHAPE_PICK)
SHIFT_POOL
    SHIFT_POOL_TABLE
SHIFT_BOSS
    SHIFT_BOSS_TABLE
SHIFT_SALT
    SHIFT_SALT_TABLE
PICK_STEPS
    PICK_STEPS_TABLE
