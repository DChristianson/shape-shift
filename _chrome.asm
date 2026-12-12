; The chrome: the part of a board screen below the board, drawn the way the
; game bank draws it (draw_return) but without the beam's dots and with the
; power rail empty: the positioning lines, the target image in the sidebar
; and the ship on its track. A bank that draws its own board screen (a
; transition, a text screen) puts these after its last line. The game bank
; keeps its own copy, with the beam and the power rail.
;
; The target image shows the tank as the game bank does: a teal square with
; the shape's shadow below the waterline (tank_dry), the shape lit in
; IMAGE_DRY above, counted down in hm_vars (free once
; the board's lines are drawn). Here every line takes its colour; the game
; bank's can't on a row's last line, which shows the one above's.
;
; The sidebar on the bank's own lines is its business: as the entrance does
; it, the reflected playfield (SIDEBAR_PF0, SIDEBAR_PF1) in COLUPF, black
; by cycle 22 for the left copy, SIDEBAR_COLOR from cycle 35 to 64.

; CHROME_TREAD tread: in vblank, the ship's tread frame * 8 (as the game
; bank picks it: player_x & 3) into RAM for CHROME_TAIL
  MAC CHROME_TREAD
            lda player_x                    ; the ship's treads, as bank 0 picks them
            and #3
            asl
            asl
            asl
            sta {1}
  ENDM

; CHROME_RESP label: the positioning routine CHROME_TAIL calls (A = x,
; X = object: 0 P0, 1 P1, 2 M0, 3 M1, 4 BL), as the game's resp_obj. Its
; loop must not cross a page (checked)
  MAC CHROME_RESP
{1}
            cpx #2 ; ball/missile carry
            adc #0 ;
            sec
            sta WSYNC               ;-- --
.loop
            sbc #15                 ;2   2
            bcs .loop               ;2*  4+
            eor #$07                ;2   6
            asl                     ;2   8
            asl                     ;2  10
            asl                     ;2  12
            asl                     ;2  14
            sta.w HMP0,x            ;5  19
            sta RESP0,x             ;4  23
            rts
    IF (.loop & $ff00) != ((. - 1) & $ff00)
        ECHO "CHROME_RESP: its loop crosses a page"
        ERR
    ENDIF
  ENDM

; CHROME_TAIL entry, resp, tread, gfx, color, rail, image
;   entry: a label to jump (or fall) to after the bank's last board line's
;     code; that line's WSYNC is the first thing here
;   resp: the bank's CHROME_RESP; tread: its CHROME_TREAD RAM
;   gfx, color, rail: the bank's SHIP_TABLES
;   image: the target image's 5 rows in zero page (target_shape, or a copy)
; Ends at the game bank's far_footer, as a transition's screen does.
  MAC CHROME_TAIL
;; the line after: on to the target image's positioning lines (as the
;; game's draw_return), in score mode
{1}
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            sta COLUP0                      ; 3  8  the playfield's left half: black
            lda #SIDEBAR_COLOR              ; 2 10
            sta COLUP1                      ; 3 13  and its right half the sidebar
            lda #3                          ; 2 15
            sta CTRLPF                      ; 3 18  reflected, score mode: by cycle 22
            lda #0                          ; 2 20
            sta GRP0                        ; 3 23
            sta GRP1                        ; 3 26
            sta ENAM0                       ; 3 29
            sta ENAM1                       ; 3 32
            sta ENABL                       ; 3 35
            ldx #1                          ; the target image
            lda #IMAGE_X
            jsr {2}                         ; out at cycle 69, so the
            ldx #0                          ; next call runs into line 179, and
            lda player_x                    ; its WSYNC ends it: the ship on
            jsr {2}                         ; the ship's line
            sta WSYNC                       ; the HMOVE line
            sta HMOVE                       ; 3  3
            lda #0                          ; 2  5
            sta NUSIZ0                      ; 3  8  the ship
            lda #7                          ; 2 10
            sta NUSIZ1                      ; 3 13  the image: quad width
            lda #TANK_COLOR                 ; 2 15
            sta COLUPF                      ; 3 18  (score mode: not drawn yet)
            SLEEP 14                        ;14 32
            sta HMCLR                       ; 3 35
            lda #1                          ; 2 37
            sta CTRLPF                      ; 3 40  past the left copy: no score mode
            lda tank_lines                  ; 3 43  the tank: lines dry from the top
            sta hm_vars                     ; 3 46

;; the target image, 36 lines, as the game draws it (without the beam's
;; dots): the top border row (blank), then target_shape 4..0. Above the
;; waterline the shape is lit in IMAGE_DRY; below it, it is a shadow cut
;; out of a teal square (the border cells on)
            ldx #NUM_COLUMNS
.img_row
            ldy #IMAGE_CELL_LINES
.img_line
            sta WSYNC
            lda #0                          ; 2  2
            sta COLUPF                      ; 3  5
            cpy #IMAGE_CELL_LINES           ; 2  7  the row's first line: its graphics
            bne .img_side                   ; 2  9  (A = 0: the top border row)
            cpx #NUM_COLUMNS                ; 2 11
            beq .img_gfx                    ; 2 13
            lda {7},x                       ; 4 17
            lsr                             ; 2 19  the shape's bits 7-3: the image's 6-2
.img_gfx
            sta hm_vars+1                   ; 3 22  the row's graphics, lit
.img_side
            dec hm_vars                     ; 5 27 (15) the tank: negative once wet
            lda hm_vars+1                   ; 3 30
            bit hm_vars                     ; 3 33
            bpl .img_dry                    ; 2 35
            eor #IMAGE_BORDER               ; 2 37  wet: the shadow
            sta GRP1                        ; 3 40  image from pixel 128: cycle 65
            lda #ENERGY_COLOR               ; 2 42
            bne .img_color                  ; 3 45  always
.img_dry
            sta GRP1                        ; 3 39  dry: lit
            lda #IMAGE_DRY                  ; 2 41
            SLEEP 4                         ; 4 45
.img_color
            sta COLUP1                      ; 3 48 (36) before the image: cycle 65
            lda #TANK_COLOR                 ; 2 50
            sta COLUPF                      ; 3 53 (41)
            dey
            bne .img_line
            dex
            bpl .img_row
            CHROME_TRACK {3}, {4}, {5}, {6}
  ENDM

; CHROME_TRACK tread, gfx, color, rail: the ship on its track, the last part
; of CHROME_TAIL (from the line after the image's last), for a bank that draws
; the image itself: P0 at the ship (NUSIZ0 0), P1 at the image (quad width).
; Ends at the game bank's far_footer.
  MAC CHROME_TRACK
;; the ship on its track, 9 lines, as the game draws it with the power
;; rail empty (power_level 0, power_pf all clear)
            ldy {1}                         ; Y = frame * 8 + line
            ldx #0                          ; X = the line
            sta WSYNC                       ; the track's setup line
            stx ENABL                       ; 3  3
            stx COLUPF                      ; 3  6  black: the rail is set up below
            lda #1                          ; 2  8  rails and ties reflect
            sta CTRLPF                      ; 3 11
            lda #$c0                        ; 2 13
            sta PF0                         ; 3 16
            lda #$ff                        ; 2 18
            sta PF1                         ; 3 21
            sta PF2                         ; 3 24
            lda #IMAGE_BORDER               ; 2 26  the image's bottom border
            sta GRP1                        ; 3 29
            lda tank_lines                  ; 3 32  its colour: teal while any
            cmp #IMAGE_LINES                ; 2 34  power is left, grey once the
            lda #ENERGY_COLOR               ; 2 36  tank is empty
            bcc .bottom_wet                 ; 2 38
            lda #IMAGE_DRY                  ; 2 40
.bottom_wet
            sta COLUP1                      ; 3 43
.rail_loop                           ;       lines 3-5: the top rail
            sta WSYNC
            lda {2},y            ; 4  4
            sta GRP0                        ; 3  7  ship is at pixel 5+: cycle 24+
            lda {3},x          ; 4 11
            sta COLUP0                      ; 3 14
            lda {4},x          ; 4 18
            sta COLUPF                      ; 3 21  PF0 starts at cycle 22.6
            iny
            inx
            cpx #3
            bne .rail_loop
            sta WSYNC                       ;       line 6: ties
            lda {2},y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+3
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #0                          ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            lda #$20                        ; 2 34
            sta PF0                         ; 3 37  right PF0: 28-49
            lda #$92                        ; 2 39
            sta PF1                         ; 3 42  right PF1: 39-54
            lda #0                          ; 2 44
            sta CTRLPF                      ; 3 47  no reflect: by 49
            lda #$02                        ; 2 49
            sta PF2                         ; 3 52  right PF2: 49-65
            iny                             ; 2 54
            inx                             ; 2 56
            lda #0                          ; 2 58
            sta PF0                         ; 3 61  (right PF0 ends at 54)
.power_loop                          ;       lines 7-8: the power rail, empty
            sta WSYNC
            lda {2},y            ; 4  4
            sta GRP0                        ; 3  7
            lda {3},x          ; 4 11
            sta COLUP0                      ; 3 14
            lda #0                          ; 2 16
            sta PF1                         ; 3 19  left PF1: by 28
            sta PF2                         ; 3 22  left PF2: by 38
            iny
            inx
            cpx #6
            bne .power_loop
            sta WSYNC                       ;       line 9: ties, reflected
            lda {2},y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0e                        ; 2  9  SHIP_COLOR+6
            sta COLUP0                      ; 3 12
            lda #ENERGY_COLOR               ; 2 14
            sta COLUPF                      ; 3 17
            lda #1                          ; 2 19
            sta CTRLPF                      ; 3 22
            lda #$24                        ; 2 24
            sta PF1                         ; 3 27  left PF1: by 28
            lda #$49                        ; 2 29
            sta PF2                         ; 3 32  left PF2: by 38
            iny
            sta WSYNC                       ;       line 10: the bottom rail
            lda {2},y            ; 4  4
            sta GRP0                        ; 3  7
            lda #$0c                        ; 2  9  SHIP_COLOR+7
            sta COLUP0                      ; 3 12
            lda #$02                        ; 2 14
            sta COLUPF                      ; 3 17
            lda #$c0                        ; 2 19
            sta PF0                         ; 3 22  left PF0: by 22.6
            lda #$ff                        ; 2 24
            sta PF1                         ; 3 27
            sta PF2                         ; 3 30
            sta WSYNC                       ;       the line after
            lda #0
            sta GRP0
            sta GRP1
            sta PF0
            sta PF1
            sta PF2
            JMP_LBL far_footer
  ENDM
