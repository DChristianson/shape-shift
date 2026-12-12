; bank 2: board designs. The target shapes (_shapes.asm, from
; scripts/shapes.py), and load_shape, which the game bank jumps to for a new
; shape: it sets target_shape to level_counter's shape and jumps back to
; load_shape_return.
;
; A shift's shapes: two shifts a tier, the first SHIFT_SHAPES of the tier's
; for the even shift and the next SHIFT_SHAPES for the odd, in the tier's
; order (easier first). Its boss: one of the next tier's other 4, so a step
; harder. The last tier's two shifts have no next tier: their bosses are
; that tier's last two, until harder ones are made (task 27).

    DEF_LBL load_shape
            lda level_counter
            lsr
            lsr
            lsr
            lsr
            tax                             ; the shift
            lda level_counter
            and #$0f                        ; the position
            cmp #SHIFT_SHAPES
            bcs ._load_boss
            adc SHIFT_FIRST,x               ; carry clear
            tay
            bcc ._load_shape                ; always
._load_boss
            ldy SHIFT_BOSS,x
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

; by shift: its first shape, and its boss
SHIFT_FIRST
.shift SET 0
    REPEAT NUM_SHIFTS
    byte TIER_0_START + (.shift / 2) * (TIER_1_START - TIER_0_START) + (.shift & 1) * SHIFT_SHAPES
.shift SET .shift + 1
    REPEND
SHIFT_BOSS
.shift SET 0
    REPEAT NUM_SHIFTS
      IF .shift / 2 + 1 < NUM_TIERS
    byte TIER_0_START + (.shift / 2 + 1) * (TIER_1_START - TIER_0_START) + 2 * SHIFT_SHAPES + (.shift & 1)
      ELSE
    byte TIER_0_START + (.shift / 2) * (TIER_1_START - TIER_0_START) + 2 * SHIFT_SHAPES + 2 + (.shift & 1)
      ENDIF
.shift SET .shift + 1
    REPEND
    IF TIER_1_START - TIER_0_START < 2 * SHIFT_SHAPES + 4 || (NUM_SHIFTS + 1) / 2 > NUM_TIERS
        ECHO "SHIFT_FIRST, SHIFT_BOSS: a tier is two shifts' shapes and 4 bosses"
        ERR
    ENDIF

    include "_shapes.asm"
