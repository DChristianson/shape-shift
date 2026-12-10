; bank 1: power on, and the screens before play: startup, title and intro
; (placeholders: a colour each). F6 carts start in this bank. The screens
; have their own frame loop, timed like the game's; when the intro runs out
; its overscan jumps to the game bank (game_start), which loads the shape.

    DEF_LBL CleanStart
            CLEAN_START
            lda #80
            sta player_x
            lda #GM_STARTUP
            jsr screen_set_mode

screen_frame
            ; 3 lines of vertical sync
            ldx #%00000010
            stx VSYNC
            ldx #0
            sta WSYNC
            sta WSYNC
            sta WSYNC
            stx VSYNC

            ; vertical blank, on the same timer as the game's
            lda #%00000010
            sta VBLANK
            lda #42
            sta TIM64T

            lda #$01                        ; reset switch
            bit SWCHB
            bne ._screen_switches
            jmp CleanStart
._screen_switches
            inc frame

            ; input, as the game reads it: fire (bit 7, 0 = pressed) | stick
            lda SWCHA
            lsr
            lsr
            lsr
            lsr
            sta jx_player_input
            lda #$80
            and INPT4
            ora jx_player_input
            tay
            ; the title starts on a fresh fire press, not one held over
            bmi ._screen_input_save
            lda game_mode
            cmp #GM_TITLE
            bne ._screen_input_save
            bit player_input
            bpl ._screen_input_save
            lda #GM_INTRO
            jsr screen_set_mode
._screen_input_save
            sty jx_player_input
            sty player_input

            ldx #0
._screen_vblank_wait
            cpx INTIM
            bmi ._screen_vblank_wait
            sta WSYNC
            stx VBLANK

            ; the screen: a colour per mode
            ldy game_mode
            lda SCREEN_COLOR-GM_STARTUP,y
            sta COLUBK
            ldy #SCREEN_LINES
._screen_loop
            sta WSYNC
            dey
            bne ._screen_loop
            sty COLUBK

            ; overscan, on the game's timer: startup times out to the title,
            ; the intro to the game
            lda #36
            sta TIM64T
            lda mode_timer
            beq ._screen_overscan_wait
            dec mode_timer
            bne ._screen_overscan_wait
            lda game_mode
            cmp #GM_INTRO
            bne ._screen_to_title
            JMP_LBL game_start              ; loads the shape, finishes this overscan
._screen_to_title
            lda #GM_TITLE
            jsr screen_set_mode
._screen_overscan_wait
            lda INTIM
            bne ._screen_overscan_wait
            sta WSYNC
            jmp screen_frame

; A = screen mode: start its timer
screen_set_mode
            sta game_mode
            tax
            lda SCREEN_TIMER-GM_STARTUP,x
            sta mode_timer
            rts

; per screen mode, from GM_STARTUP
SCREEN_TIMER
    byte MODE_FRAMES, 0, MODE_FRAMES
SCREEN_COLOR ; placeholders
    byte BLACK, SKY_BLUE, DARK_WATER+4
