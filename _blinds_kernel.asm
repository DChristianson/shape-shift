; bank 0: easy mode's blinds, DRAW_BOARD_0's loops (see _blinds.asm). In the
; gap before the timed code at $553: reached by jmp, each in one page


;; delays: jsr BLIND_DELAY_n takes n cycles (the jsr and rts 12, a nop 2,
;; the cmp 3: its operand is the next nop, a zero page read). Not in the
;; loops' page: they fill it
blind_delay
BLIND_DELAY_57
    REPEAT 9
        nop
    REPEND
BLIND_DELAY_39
        byte $c5                ; cmp $ea
    REPEAT 13
        nop
    REPEND
        rts

;; lines 1-13 of a row of blocks, with blinds (from line 0's jmp: A the
;; line's colour, X the row, Y = 13). Here X counts the lines (as Y does in
;; _grid_draw_line_loop) and Y holds the row's blind_rows byte. A write
;; lands before its object when it's done by cycle (pixel + 68) / 3: the
;; leftmost the objects can be (board_x -32) is column 0 at pixel 8, so the
;; ball and P0 by 25, P1 by 28, M0 by 31, M1 by 34 (each draws its own
;; column or column 4), and past them all (pixel 118 at most) from cycle 63.
;; The colours of lines 1-12 are line 1's.
    IN_ONE_PAGE blind_loop_n_end - blind_loop_n
blind_loop_n
        sta WSYNC
        ; line 1
        sta COLUP0              ; 3  3
        sta COLUP1              ; 3  6
        sta COLUPF              ; 3  9
        stx blind_row           ; 3 12
        ldy blind_rows,x        ; 4 16
        ldx #3                  ; 2 18  3 runs of 4 lines
        jsr BLIND_DELAY_39      ;39 57
        lda BLIND_T3,y          ; 4 61
        sta ENAM1               ; 3 64  past M1 here: blind from line 2
._bn_blind                      ;       lines 2, 6, 10: blind
        sta WSYNC
        lda BLIND_T4,y          ; 4  4
        sta ENABL               ; 3  7
        lda BLIND_T0,y          ; 4 11
        sta GRP0                ; 3 14
        lda BLIND_T1,y          ; 4 18
        sta GRP1                ; 3 21
        lda BLIND_T2,y          ; 4 25
        sta ENAM0               ; 3 28
        sta WSYNC               ;       lines 3, 7, 11
        sta WSYNC               ;       lines 4, 8, 12: their own
        lda board_obj_4         ; 3  3
        sta ENABL               ; 3  6
        lda board_obj_0         ; 3  9
        sta GRP0                ; 3 12
        lda board_obj_1         ; 3 15
        sta GRP1                ; 3 18
        lda board_obj_2         ; 3 21
        sta ENAM0               ; 3 24
        lda board_obj_3         ; 3 27
        sta ENAM1               ; 3 30
        dex                     ; 2 32
        beq ._bn_last           ; 2 34 (3 35)
        sta WSYNC               ;       lines 5, 9
        jsr BLIND_DELAY_57      ;57 57
        lda BLIND_T3,y          ; 4 61
        sta ENAM1               ; 3 64
        jmp ._bn_blind          ; 3 67
._bn_last                       ;   35
        lda board_lo            ; 3 38
        sta WSYNC
        ; line 13: the blocks' bottom
        sta COLUP0              ; 3  3
        sta COLUP1              ; 3  6
        sta COLUPF              ; 3  9
        ldx blind_row           ; 3 12
        ldy #0                  ; 2 14  (gap line 1's CTRLPF)
        jmp ._grid_draw_gap     ; 3 17
blind_loop_n_end

;; the target's row: the ball (the block above the pod, which melts and is
;; tinted) keeps ENABL, so a blind line has time for the ball's colour and
;; the other four; its blinds are its colour, black like the board (the
;; playfield is off). Each line's COLUPF is ready in A as the line starts:
;; blind_tc (lines 4-5, 8-9, 12), blind_bc (the blind lines), or
;; ENERGY_COLOR where the count is under melt_y (the melt shows whole)
    IN_ONE_PAGE blind_loop_t_end - blind_loop_t
blind_loop_t
        sta WSYNC
        ; line 1
        sta COLUP0              ; 3  3
        sta COLUP1              ; 3  6
        eor game_opts           ; 3  9  the tint (see _grid_draw_line_loop)
        sta blind_tc            ; 3 12
        cpy melt_y              ; 3 15  (Y = 13)
        bcs ._bt_1              ; 2 17 (3 18)
        lda #ENERGY_COLOR       ; 2 19
._bt_1
        sta COLUPF              ; 3 21-22
        stx blind_row           ; 3 25
        ldy blind_rows,x        ; 4 29
        ldx #12                 ; 2 31  line 2's count
        lda BLIND_T4,y          ; 4 35  the blind lines' COLUPF: the tint if
        and blind_tc            ; 3 38  the ball shows ($ff), else black
        sta blind_bc            ; 3 41  like the board (0): striped
._bt_next_blind                 ;       A: the next (blind) line's COLUPF
        lda blind_bc            ; 3
        cpx melt_y              ; 3
        bcs ._bt_blind          ; 2 (3)
        lda #ENERGY_COLOR       ; 2
._bt_blind                      ;       lines 2, 6, 10: blind
        sta WSYNC
        sta COLUPF              ; 3  3
        lda BLIND_T0,y          ; 4  7
        sta GRP0                ; 3 10
        lda BLIND_T1,y          ; 4 14
        sta GRP1                ; 3 17
        lda BLIND_T2,y          ; 4 21
        sta ENAM0               ; 3 24
        lda BLIND_T3,y          ; 4 28
        sta ENAM1               ; 3 31
        dex                     ; 2 33
        lda blind_bc            ; 3 36
        cpx melt_y              ; 3 39
        bcs ._bt_3              ; 2 41 (3 42)
        lda #ENERGY_COLOR       ; 2 43
._bt_3
        sta WSYNC               ;       lines 3, 7, 11
        sta COLUPF              ; 3  3
        dex                     ; 2  5
        lda blind_tc            ; 3  8
        cpx melt_y              ; 3 11
        bcs ._bt_4              ; 2 13 (3 14)
        lda #ENERGY_COLOR       ; 2 15
._bt_4
        sta WSYNC               ;       lines 4, 8, 12: their own
        sta COLUPF              ; 3  3
        lda board_obj_0         ; 3  6
        sta GRP0                ; 3  9
        lda board_obj_1         ; 3 12
        sta GRP1                ; 3 15
        lda board_obj_2         ; 3 18
        sta ENAM0               ; 3 21
        lda board_obj_3         ; 3 24
        sta ENAM1               ; 3 27
        dex                     ; 2 29
        cpx #1                  ; 2 31
        beq ._bt_last           ; 2 33 (3 34)
        lda blind_tc            ; 3 36
        cpx melt_y              ; 3 39
        bcs ._bt_5              ; 2 41 (3 42)
        lda #ENERGY_COLOR       ; 2 43
._bt_5
        sta WSYNC               ;       lines 5, 9
        sta COLUPF              ; 3  3
        dex                     ; 2  5
        jmp ._bt_next_blind     ; 3  8  (its WSYNC by 21)
._bt_last                       ;   34  line 13: the blocks' bottom
        lda board_lo            ; 3 37
        eor game_opts           ; 3 40
        cpx melt_y              ; 3 43  (X = 1)
        bcs ._bt_13             ; 2 45 (3 46)
        lda #ENERGY_COLOR       ; 2 47
._bt_13
        sta WSYNC
        sta COLUPF              ; 3  3
        lda board_lo            ; 3  6
        sta COLUP0              ; 3  9
        sta COLUP1              ; 3 12
        ldx blind_row           ; 3 15
        ldy #0                  ; 2 17  (gap line 1's CTRLPF)
        jmp ._grid_draw_gap     ; 3 20
blind_loop_t_end
