    processor 6502
    include "vcs.h"
    include "macro.h"

NTSC = 0
PAL60 = 1

    IFNCONST SYSTEM
SYSTEM = NTSC
    ENDIF

; rotation debugging: make -B ROT_DEBUG=1 (or 2)
;   0 normal
;   1 slow: one rotation step every ROT_SLOW_MASK+1 frames (each angle shows for 4 steps)
;   2 manual: each up/down press advances exactly one angle, then holds
    IFNCONST ROT_DEBUG
ROT_DEBUG = 0
    ENDIF
ROT_SLOW_MASK = $1f

; ----------------------------------
; constants


#if SYSTEM = NTSC
; NTSC Colors
SKY_BLUE = $A0
SKY_YELLOW = $FA
DARK_WATER = $A0
SUN_RED = $30
CLOUD_ORANGE = $22
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $F1
TIMER_RED = $4f
GREEN = $B3
RED = $43
YELLOW = $1f
WHITE = $0f
BLACK = 0
BROWN = $F1
SCANLINES = 262
#else
; PAL Colors
; Mapped by Al_Nafuur @ AtariAge
SKY_BLUE = $92
SKY_YELLOW = $2A
DARK_WATER = $92
SUN_RED = $42
CLOUD_ORANGE = $44
GREY_SCALE = $02 
WHITE_WATER = $0A
EARTH_BROWN = $21
TIMER_RED = $6f
GREEN = $72
RED = $65
YELLOW = $2E
WHITE = $0E
BLACK = 0
BROWN = $21
SCANLINES = 262
#endif

TARGET_COLOR = YELLOW
PLAYER_CENTER = 4 ; beam pixel offset from player_x

MIN_PLAYER_X = 5
MAX_PLAYER_X = 140
AUDIO_VOLUME = 8
SHAPE_ROT_MAX = 5 << 2
SHAPE_ROT_MID = 3 << 2
NUM_COLUMNS = 5
BLOCK_FIRE_THRESHOLD = 60
MATCH_UNKNOWN = $7f ; target_match slot not tested (board was rotating)

; ----------------------------------
; vars

  SEG.U VARS

    ORG $80

frame            ds 1
countdown_timer  ds 2 ; game time
level_counter    ds 1
shapes_completed ds 1


jx_player_input ds 1 ; copy of controller position read from INPT4 | SWCHA
player_input    ds 1 ; debounced input

; game mode behaviors
jx_move_addr      ds 2
jx_fire_down_addr ds 2
jx_fire_up_addr   ds 2

player_x      ds 1
player_fire   ds 1
shape_rot_dir ds 1
shape_rot     ds 1

target_row    ds 1
target_col    ds 1
swap_col      ds 1 ; board column drawn by the ball (4 = no swap)
ball_slot     ds 1 ; swap_col * 4, offset of the ball's slot in grid_draw_line
board_color   ds 1
beam_fire     ds 1 ; 2 if fire is held, else 0
beam_enabl    ds 1 ; ENABL value below the target row
beam_hmbl     ds 1 ; HMBL that moves the beam under the player's center (0 when not firing)
target_color  ds 1 ; COLUPF for the target block: TARGET_COLOR when firing, else board_color
bar_row       ds 1 ; DRAW_BOARD_0 row (5 = below the board) whose first lines carry the bar, $ff = none
target_shape  ds NUM_COLUMNS
target_match  ds 4

grid ds NUM_COLUMNS

grid_copy
grid_copy_0 ds 1
grid_copy_1 ds 1
grid_copy_2 ds 1
grid_copy_3 ds 1
grid_copy_4 ds 1

grid_test
grid_test_0 ds 1
grid_test_1 ds 1
grid_test_2 ds 1
grid_test_3 ds 1
grid_test_4 ds 1

grid_gfx
grid_gfx_0 ds NUM_COLUMNS
grid_gfx_1 ds NUM_COLUMNS
grid_gfx_2 ds NUM_COLUMNS
grid_gfx_3 ds NUM_COLUMNS
grid_gfx_4 ds NUM_COLUMNS

board_mirror  ds 1 ; bit 7 set: kernel is drawn mirrored left-right
board_pos     ds 5 ; resp_obj x per board object
hm_vars       ds 5 ; hmove amounts for the mirrorable kernels, (k + 1) << 4 or negated
board_ball_x  ds 1 ; DRAW_BOARD_0 ball x: its column, or the beam on a clear shot

CODE_RAM = .

    ORG CODE_RAM


    ORG CODE_RAM

grid_draw_line ds __grid_draw_line_code_size
grid_draw_col_0 = grid_draw_line + __grid_draw_col_0_offset
grid_draw_col_1 = grid_draw_line + __grid_draw_col_1_offset
grid_draw_col_2 = grid_draw_line + __grid_draw_col_2_offset
grid_draw_col_3 = grid_draw_line + __grid_draw_col_3_offset
grid_draw_col_4 = grid_draw_line + __grid_draw_col_4_offset
grid_draw_reg_0 = grid_draw_line + __grid_draw_reg_0_offset
grid_draw_reg_4 = grid_draw_line + __grid_draw_reg_4_offset


; ----------------------------------
; code

  SEG
    ORG $F000

Reset
CleanStart
    ; do the clean start macro
            CLEAN_START

            lda #80
            sta player_x
            lda #0
            jsr load_shape
            jsr test_grid_copy
            jsr load_gfx

            ; setup input
            lda #<jx_game_move
            sta jx_move_addr
            lda #>jx_game_move
            sta jx_move_addr+1
            lda #<jx_game_fire
            sta jx_fire_down_addr
            lda #>jx_game_fire
            sta jx_fire_down_addr+1
            lda #<jx_game_no_fire
            sta jx_fire_up_addr
            lda #>jx_game_no_fire
            sta jx_fire_up_addr+1

newFrame

    ; 3 scanlines of vertical sync signal to follow

            ldx #%00000010
            stx VSYNC               ; turn ON VSYNC bit 1
            ldx #0

            sta WSYNC               ; wait a scanline
            sta WSYNC               ; another
            sta WSYNC               ; another = 3 lines total

            stx VSYNC               ; turn OFF VSYNC bit 1

    ; 37 scanlines of vertical blank to follow

;--------------------
; VBlank start

            lda #%00000010
            sta VBLANK

            lda #42    ; vblank timer will land us ~ on scanline 34
            sta TIM64T

    ; check reset switches
            lda #$01
            bit SWCHB
            bne _end_switches
            jmp CleanStart
_end_switches

            inc frame

;; input
jx_update
            lda SWCHA
            lsr
            lsr
            lsr
            lsr
_jx_update_loop
            sta jx_player_input
            lda #$80
            and INPT4
            ora jx_player_input
            sta jx_player_input
            bmi jx_on_press_fire_up
            eor player_input ; debounce
            jmp (jx_fire_down_addr)
jx_on_press_fire_up            
            jmp (jx_fire_up_addr)
jx_on_press_fire_return
            lda jx_player_input
            and #$0f
            eor #$0f
            and player_input ; debounce
            beq jx_on_move_return
            jmp (jx_move_addr)
jx_on_move_return
            lda jx_player_input
            sta player_input

jx_game_player_move_lr
            ldx #0
            lda player_input
            lsr
            lsr
            lsr
            bcs ._jx_game_skip_left
            dex
._jx_game_skip_left
            lsr
            bcs ._jx_game_skip_right
            inx
._jx_game_skip_right
            txa
            clc
            adc player_x
            cmp #MIN_PLAYER_X
            bcs ._jx_game_move_check_right
            lda #MIN_PLAYER_X
._jx_game_move_check_right
            cmp #MAX_PLAYER_X
            bcc ._jx_game_move_save
            lda #MAX_PLAYER_X
._jx_game_move_save
            sta player_x


;; test 
            ; check grid match. Not while rotating: the board can't be shot then,
            ; and turning the grid doesn't change the answer. Store "unknown"
            ; instead: the colour holds until every result is fresh again.
            lda #MATCH_UNKNOWN
            ldy shape_rot
            bne ._test_save
            jsr test_grid_match
._test_save
            tay
            lda frame
            and #$03
            tax
            sty target_match,x
            lda shape_rot
            ora player_fire
            bne .test_game_skip
            ; check for win condition
            ; check for fail condition
            ldx #3
.test_game_end_loop
            lda target_match,x
            beq .test_game_win
            bmi .test_game_next
            cmp #MATCH_UNKNOWN
            beq .test_game_skip             ; not tested since a rotation: keep the colour
            bne .test_game_continue
.test_game_next
            dex
            bpl .test_game_end_loop
.test_game_fail
            lda #RED
            byte #$2c
.test_game_win
            lda #GREEN
            byte #$2c
.test_game_continue
            lda #$0f
            ;; board colors
            sta board_color
            sta COLUP0
            sta COLUP1
.test_game_skip
            ; the 0 degree kernel changes COLUPF for the target, so reset every frame
            lda board_color
            sta COLUPF

;; board rotation
            lda shape_rot_dir
            beq ._skip_shape_rot
    IF ROT_DEBUG = 1
            lda frame
            and #ROT_SLOW_MASK
            bne ._skip_shape_rot
            lda shape_rot_dir
    ENDIF
            clc
            adc shape_rot
            beq ._shape_rot_lock
            bpl ._shape_rot_max_skip
            lda #SHAPE_ROT_MAX
._shape_rot_max_skip
            cmp #(SHAPE_ROT_MAX+1)
            bcc ._shape_rot_save
            lda #0
._shape_rot_lock
            sta shape_rot_dir
._shape_rot_save
            sta shape_rot
            bit shape_rot_dir
            bpl ._shape_rot_flip_cc
            clc
            adc #1
._shape_rot_flip_cc
            cmp #(SHAPE_ROT_MID)
            bne ._skip_shape_rot
            jsr rotate_grid
            jsr load_gfx
._skip_shape_rot
    IF ROT_DEBUG = 2
            ; hold once shape_rot lands on an angle (a multiple of 4)
            lda shape_rot
            and #3
            bne ._rot_debug_keep
            sta shape_rot_dir
._rot_debug_keep
    ENDIF

;; target col: board column under the player's center, using the same
;; 9 pixel pitch as DRAW_BOARD_0. The remainder (0-8) is how far the beam
;; must move right from the column's left edge to line up with the player.
            ldy #-1
            ldx #-1
            lda player_x
            sec
            sbc #(CENTER_X - 22 - PLAYER_CENTER)
            bcc ._skip_target_row_calc      ; left of the board
._target_col_loop
            inx
            sbc #9
            bcs ._target_col_loop
            ; carry clear, A = remainder - 9  ->  A = -remainder
            eor #$ff
            sec
            sbc #8
            asl
            asl
            asl
            asl
            sta beam_hmbl                   ; HMBL: right by remainder
            cpx #NUM_COLUMNS
            bcc ._target_col_on_board
            ldx #-1                         ; right of the board
            bcs ._skip_target_row_calc
._target_col_on_board
            lda grid,x
            beq ._skip_target_row_calc
            lsr
            lsr
            lsr
            ldy #NUM_COLUMNS
._target_row_calc_loop
            dey
            bmi ._skip_target_row_calc
            lsr
            bcc ._target_row_calc_loop
._skip_target_row_calc
            stx target_col
            sty target_row

; board sizing
            lda #$30
            sta NUSIZ0
            sta NUSIZ1
            sta CTRLPF

; setup board
            jsr draw_line_copy

; target column is drawn by the ball (0 degree board only)
; swap the store registers of the target column's slot and slot 4
; (draw_line_copy restores the routine every frame)
            ldx #4
            lda shape_rot
            and #$fc
            bne ._swap_save
            lda target_col
            bmi ._swap_save
            tax
._swap_save
            stx swap_col
            txa
            asl
            asl
            sta ball_slot
            tay
            lda #ENABL
            sta.w grid_draw_reg_0,y
            txa
            clc
            adc #GRP0
            sta grid_draw_reg_4

; beam: fire held and the board not rotating. Firing lights up the target
; block; otherwise the block keeps the board colour and the ball draws a bar
; under it, so it must not move off the column (beam_hmbl = 0)
            ldy #0
            sty beam_enabl
            ldx board_color
            bit player_input
            bmi ._beam_off
            lda shape_rot
            ora shape_rot_dir
            bne ._beam_off
            ldy #2
            ldx #TARGET_COLOR
            lda #$ff                        ; firing: no bar
            bne ._beam_save
._beam_off
            sty beam_hmbl
            lda target_row                  ; the bar is on the row under the target
            bmi ._beam_save                 ; no target: $ff, no bar
            clc
            adc #1
._beam_save
            sty beam_fire
            stx target_color
            sta bar_row

; ball x: the column it draws, or under the player's center on a clear shot
; (0 degree board, column under the player empty: the beam runs to the top)
            lda swap_col
            asl
            asl
            asl
            adc swap_col                    ; carry clear: swap_col <= 4
            adc #(CENTER_X - 22)            ; DRAW_BOARD_0 column pitch is 9
            ldx shape_rot
            cpx #4
            bcs ._ball_x_save               ; rotated board
            ldx target_col
            bmi ._ball_x_save               ; off the board
            ldx target_row
            bpl ._ball_x_save               ; a block stops the beam
            ldy beam_fire
            sty beam_enabl
            ldy #0
            sty CTRLPF                      ; ball -> 1 clock
            ldy #TARGET_COLOR
            sty COLUPF
            lda player_x
            clc
            adc #PLAYER_CENTER
._ball_x_save
            sta board_ball_x

            jsr board_setup
;             lda frame
;             ldx #4
; .grid_update_loop
;             sta grid_cols,x
;             dex
;             bpl .grid_update_loop

;;;

vblankEnd
            ldx #$00
waitOnVBlank            
            cpx INTIM
            bmi waitOnVBlank
            sta WSYNC
            stx VBLANK
            

            ; 5 header lines: mirrored board setup runs on the timer
            lda #6
            sta TIM64T
            jsr board_header
_header_wait
            lda INTIM
            bne _header_wait
            sta WSYNC

            lda shape_rot
            lsr
            lsr
            tax
            lda DRAW_TABLE_HI,x
            pha
            lda DRAW_TABLE_LO,x
            pha
            rts
draw_return
            lda #0
            sta GRP0
            sta GRP1
            sta ENAM0
            sta ENAM1
            lda beam_enabl ; beam continues down to the player
            sta ENABL

            ldx #20
_mid_loop
            sta WSYNC
            dex
            bpl _mid_loop


            ldx #1
            lda #150
            jsr resp_obj
            sta WSYNC
            sta HMOVE
            ldx #NUM_COLUMNS-1
_target_shape_loop
            sta WSYNC
            lda target_shape,x
            sta GRP1
            sta WSYNC
            dex
            bpl _target_shape_loop

            ldx #0
            stx GRP1
            stx ENABL
            lda player_x
            jsr resp_obj
            sta WSYNC
            sta HMOVE
            ldx #12
_player_loop
            sta WSYNC
            lda PLAYER_GFX,x
            sta GRP0
            dex
            bpl _player_loop


            ldx #4
_footer_loop
            sta WSYNC
            dex
            bpl _footer_loop

overscanStart
            ; 30 lines, timed so the column swap fits
            lda #36
            sta TIM64T
            ; undo the mirrored column swap so grid_gfx is in board order
            bit board_mirror
            bpl waitOnOverscan
            jsr swap_gfx_cols
waitOnOverscan
            lda INTIM
            bne waitOnOverscan
            sta WSYNC

            jmp newFrame


jx_game_fire
            ; HANDLE shooting, but not while the board is rotating
            lda shape_rot
            ora shape_rot_dir
            bne .game_fire_return
            ; player_fire counts frames held, and stops at the threshold so a
            ; charged beam shoots the moment it is under a block
            ldx player_fire
            cpx #BLOCK_FIRE_THRESHOLD
            bcs .game_fire_charged
            inx
            stx player_fire
            cpx #BLOCK_FIRE_THRESHOLD
            bne .game_fire_return
.game_fire_charged
            ldx target_col
            bmi .game_fire_return
            ldy target_row
            bmi .game_fire_return           ; empty column: nothing to hit
            lda GRID_BITS,y
            and grid,x
            sta grid,x
            ; update graphics
            txa
            asl
            asl
            clc
            adc target_col
            adc target_row
            tax
            ldy #0
            sty grid_gfx,x
            sty player_fire                 ; next block needs a full charge
.game_fire_return
            jmp jx_on_press_fire_return

jx_game_no_fire
            ; HANDLE shooting
            lsr player_fire
            jmp jx_on_press_fire_return            

jx_game_move
            ; no rotating while fire is held
            bit jx_player_input
            bpl ._jx_game_skip_down
            ldx #0
            lsr 
            bcc ._jx_game_skip_up
            lda #1
            bcs .jx_game_rot_board
._jx_game_skip_up
            lsr 
            bcc ._jx_game_skip_down
            lda #-1
.jx_game_rot_board
            sta shape_rot_dir
            jmp jx_on_move_return
._jx_game_skip_down
            jmp jx_on_move_return

    ; position object (x) at position (a)
    ; https://forums.atariage.com/topic/308513-a-working-horizontal-positioning-routine/
resp_obj
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec   
            sta WSYNC               ;-- --
_resp_obj_loop
            sbc #15                 ;2   2
            bcs _resp_obj_loop      ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23    
            rts

    include "_board.asm"
    include "_board_data.asm"
    include "_shapes.asm"

    ;
    ; Lookup tables for graphics
    ;

PLAYER_GFX
    byte $00, $24, $ff, $ff, $ff, $ff, $e7, $e7, $c3, $c3, $c3, $c3, $00 ; 13 lines, read from index 12 down


;-----------------------------------------------------------------------------------
; the CPU reset vectors

    ORG $FFFA

    .word Reset          ; NMI
    .word Reset          ; RESET
    .word Reset          ; IRQ

    END