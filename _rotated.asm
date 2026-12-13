; bank 2 (with the board designs): the rotated board kernels, 15 to 75
; degrees (_board_kernels.asm, from scripts/grid.py), and what they need of
; their own: positioning and the sidebar's line routines. The game bank's
; header jumps here (draw_rotated); the kernels end in its draw_return_far.

; from the game bank's header, on its timer: the header's last line, then
; the kernel
    DEF_LBL draw_rotated
._draw_rotated_wait
            lda INTIM
            bne ._draw_rotated_wait
            sta WSYNC
            lda shape_rot
            lsr
            lsr
            tax
            lda ROTATED_HI-1,x
            pha
            lda ROTATED_LO-1,x
            pha
            rts

; per rotation step 1-5: 75, 60, 45, 30, 15 degrees (75 and 60 are the 15 and
; 30 kernels mirrored left-right: see board_setup)
ROTATED_LO
    byte <(DRAW_BOARD_15-1), <(DRAW_BOARD_30-1), <(DRAW_BOARD_45-1)
    byte <(DRAW_BOARD_30-1), <(DRAW_BOARD_15-1)
ROTATED_HI
    byte >(DRAW_BOARD_15-1), >(DRAW_BOARD_30-1), >(DRAW_BOARD_45-1)
    byte >(DRAW_BOARD_30-1), >(DRAW_BOARD_15-1)

    SIDEBAR_LINES sidebar_on_k, sidebar_skip_k

; a kernel's lines above and below the board ({1}, {2}: as drawn in its
; place), moved by board_y, clamped to leave a line above: X = the lines
; above, and the lines below pushed for the kernel's end to pull
        MAC ROTATED_LINES
          IF {1} < 2
            ECHO "ROTATED_LINES: no room above to clamp to"
            ERR
          ENDIF
            lda board_y
            bmi .up
            cmp #{2} + 1
            bcc .moved
            lda #{2}
            bcs .moved              ; always
.up
            cmp #-({1} - 1)
            bcs .moved
            lda #-({1} - 1)
.moved
            eor #$ff                ; {2} - board_y lines below
            sec
            adc #{2}
            pha
            eor #$ff                ; {1} + board_y above: {1} + {2} - below
            sec
            adc #{1} + {2}
            tax
        ENDM

        MAC POSITION_OBJ_K
            ldx #{1}
            lda board_pos+{1}
            jsr resp_obj_k
        ENDM

; position the rotated board's objects, in ascending x so each resp_obj fits
; its line. The forced WSYNC before the last one keeps the line count fixed
; (6 lines + 2 for hmove) whatever the positions. Returns with Y = 0.
; (the sidebar above the tank is black: no playfield)
position_board_k
            bit board_mirror
            bmi ._position_board_rev
            POSITION_OBJ_K 0
            POSITION_OBJ_K 1
            POSITION_OBJ_K 2
            POSITION_OBJ_K 3
            sta WSYNC
            POSITION_OBJ_K 4
            jmp ._position_board_done
._position_board_rev
            POSITION_OBJ_K 4
            POSITION_OBJ_K 3
            POSITION_OBJ_K 2
            POSITION_OBJ_K 1
            sta WSYNC
            POSITION_OBJ_K 0
._position_board_done
            sta WSYNC
            sta HMOVE
            sta WSYNC
            sta HMCLR
            ldy #0
            rts

; A = x, X = object (0 P0, 1 P1, 2 M0, 3 M1, 4 BL): as the game's resp_obj.
; Its loop must stay in one page (a branch across one takes a cycle more)
    ALIGN 32
resp_obj_k
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec
            sta WSYNC               ;-- --
._resp_obj_k_loop
            sbc #15                 ;2   2
            bcs ._resp_obj_k_loop   ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23
            rts
    IF (._resp_obj_k_loop & $ff00) != ((. - 1) & $ff00)
        ECHO "resp_obj_k: its loop crosses a page"
        ERR
    ENDIF

; jsr delay_sled_end - k: 12 + 2k cycles (k <= 24)
delay_sled
    REPEAT 24
            nop
    REPEND
delay_sled_end
            rts

    include "_board_kernels.asm"
