; bank 7: audio. audio_tick runs once a frame, after logic_tick (bank 6),
; in overscan, and returns to the bank that called logic_tick: its number
; is on the stack.
;
; The driver keeps no state: RAM is full. Every sound is a function of a
; source the game already keeps and that source's own clock:
;
; - channel 0, effects: the first source in audio_sources that is
;   sounding gives an effect (SFX_*) and t, its frames since it began (a
;   mode's from its timer, a turn's from shape_rot...). The effect is a
;   table of frames, played at t >> its rate; past its end, silence. A
;   source that stops (the mode moves on) stops its sound; one that comes
;   back from t = 0 starts it again. No queue, no overlap: the first
;   source wins, so the list is in priority order.
; - channel 1, drones: a level the game's state sets this frame (the
;   beam's hum from player_fire...), with no clock of its own but frame.
;
; The sounds are scripts/sfx.py's; their sources, AUDIO_BY_MODE.
;
; Effect frames are two bytes, (volume << 4 | control), frequency, at a
; rate of 1, 2, 4 or 8 frames each, up to 127 of them: _sfx.asm, from
; scripts/sfx.py.

audio_ptr = hm_vars + 2         ; (2) the effect's table. hm_vars are the
                                ; kernels' and vblank's scratch: free in
                                ; overscan in every mode (the title's
                                ; masks end at hm_vars + 1)

    DEF_LBL audio_tick
;; channel 0: the first sounding source's effect, at its frame
            jsr audio_sources               ; X = SFX_* + 1, A = t; X = 0: none
            dex
            bmi ._audio_0_off
            ldy SFX_RATE,x                  ; t >> rate
            beq ._audio_0_at
._audio_0_rate
            lsr
            dey
            bne ._audio_0_rate
._audio_0_at
            cmp SFX_LEN,x
            bcs ._audio_0_off               ; past its end
            asl                             ; two bytes a frame
            tay
            lda SFX_LO,x
            sta audio_ptr
            lda SFX_HI,x
            sta audio_ptr + 1
            lda (audio_ptr),y               ; volume << 4 | control
            sta AUDC0                       ; (AUDC takes the low 4 bits)
            lsr
            lsr
            lsr
            lsr
            sta AUDV0
            iny
            lda (audio_ptr),y
            sta AUDF0
            jmp ._audio_1
._audio_0_off
            lda #0
            sta AUDV0

;; channel 1: the drone the game's state sets
._audio_1
            jsr audio_drone                 ; A = volume, X = control, Y = frequency
            sta AUDV1
            stx AUDC1
            sty AUDF1

;; back to the calling bank
            pla                             ; the calling bank
            tax
            lda TICK_RETURN_HI,x
            pha
            lda TICK_RETURN_LO,x
            pha
            txa
            tay
            jmp SWITCH_BANKS

; where each frame loop's tick returns to, by bank
TICK_RETURN_LO
    byte <(tick_return_0 - 1), <(tick_return_1 - 1)
TICK_RETURN_HI
    byte >(tick_return_0 - 1), >(tick_return_1 - 1)

;-----------------------------------------------------------------------
; the effects' sources: return X = SFX_* + 1 and A = t (its frames since it
; began), or X = 0 for silence. A handler a mode (AUDIO_BY_MODE), jumped to
; through audio_ptr (free until the effect's table is read: the stack has
; no room for an rts jump). No jsr in here: the stack.
;
; t, by where the mode's clock is counted: the game bank counts mode_timer
; down before the audio runs (a hold, set in vblank: t = MODE_FRAMES - 1 -
; mode_timer; a transition, set in that overscan: t = its frames -
; mode_timer); the screens bank after it (t = its frames - mode_timer);
; the text screens' timer runs at half speed (t = 2 * (frames - timer)).
audio_sources
            ldx game_mode
            lda AUDIO_BY_MODE_LO,x
            sta audio_ptr
            lda AUDIO_BY_MODE_HI,x
            sta audio_ptr + 1
            jmp (audio_ptr)
src_none                                    ; (here: the branches reach it)
            ldx #0
            rts

;; play, in priority: a turn, a turn refused, a charge from nothing (the
;; beam biting: after each block, or a fresh press), drips falling
src_play
            lda shape_rot_dir
            bne ._src_turn
            lda rail_hue
            cmp #TURN_NO_HUE
            bne ._src_shot
            lda power_level                 ; the red flash fades: its steps
            beq ._src_shot
            eor #$ff                        ; (TURN_FLASH_LEVEL - level) * 2
            sec
            adc #TURN_FLASH_LEVEL
            asl
            ldx #SFX_REFUSED + 1
            rts
._src_shot
            bit player_input
            bmi ._src_drip                  ; fire up
            ldx player_fire
            beq ._src_drip
            dex                             ; t = charge - 1
            txa
            ldx #SFX_SHOT + 1
            rts
._src_drip
            lda drip_state
            bmi src_none
            lda frame                       ; a plink each 32 frames
            and #31
            ldx #SFX_DRIP + 1
            rts

;; a quarter turn: shape_rot 1 to SHAPE_ROT_MAX turning clockwise, back
;; from it the other way
._src_turn
            bmi ._src_turn_ccw
            lda shape_rot
            sec
            sbc #1
            ldx #SFX_TURN + 1
            rts
._src_turn_ccw
            lda #SHAPE_ROT_MAX
            sec
            sbc shape_rot
            ldx #SFX_TURN + 1
            rts

;; the win's hold: it turns to the preview's way (win_align: test_rot bit
;; 7 searching, its low bits the turns left; the timer held), then the
;; match plays as the hold counts down
src_win
            lda shape_rot_dir
            bne ._src_turn
            lda test_rot
            and #$83
            bne src_none                    ; still aligning
            lda #MODE_FRAMES - 2            ; (its first frame counted is
            sec                             ; past the hold's last: one more)
            sbc mode_timer
            ldx #SFX_MATCH + 1
            rts

src_fail
            lda #MODE_FRAMES - 1
            sec
            sbc mode_timer
            ldx #SFX_FAIL + 1
            rts

;; the load screen: static in each blast (as load_update draws them),
;; then the rumble as the logo comes through
src_startup
            lda mode_timer
            sec
            sbc #LOAD_LOGO_FRAMES + 1
            bcc ._src_logo
            tay
            and #LOAD_WINDOW - 1
            sta audio_ptr                   ; frames left in this window
            tya
            lsr
            lsr
            lsr
            lsr
            lsr
            tay                             ; the window, 0 the last
            lda AUDIO_BLAST_LEN,y
            sec
            sbc #1
            sec
            sbc audio_ptr                   ; t = BLAST_LEN - 1 - left
            bcc src_none                    ; not in its blast
            ldx #SFX_STATIC + 1
            rts
._src_logo
            lda #LOAD_LOGO_FRAMES
            sec
            sbc mode_timer
            ldx #SFX_RUMBLE + 1
            rts

._src_title_off
            ldx #0
            rts
;; the title: the rumble runs on (title_tick counts from the title's
;; start and stops at 255), or once fire is pressed and the logo unforms,
;; the start chime (TITLE_UNFORM_FRAMES a step, from TITLE_STEPS - 2)
src_title
            lda title_unform
            bne ._src_start
            lda title_tick
            clc
            adc #LOAD_LOGO_FRAMES - 1
            bcs ._src_title_off
            ldx #SFX_RUMBLE + 1
            rts
._src_start
            lda #TITLE_STEPS - 2
            sec
            sbc title_step
            bcc ._src_title_off
            asl                             ; TITLE_UNFORM_FRAMES 2
            clc
            adc title_tick
            ldx #SFX_START + 1
            rts
;; the intro's black hold: the start chime's end
src_intro
            lda #MODE_FRAMES + (TITLE_STEPS - 1) * TITLE_UNFORM_FRAMES
            sec
            sbc mode_timer
            ldx #SFX_START + 1
            rts

;; a transition on its own timer: AUDIO_START[mode] frames, counted down
;; by the game bank before the audio runs (t = AUDIO_START - mode_timer),
;; plays AUDIO_SFX[mode]
src_timed
            lda AUDIO_SFX,x
            sta audio_ptr                   ; (the jump's done with it)
            lda AUDIO_START,x
            sec
            sbc mode_timer
            ldx audio_ptr
            rts
;; the text screens: their timer runs at half speed (t = 2 * the count;
;; past 255, silence: the effect is long over)
src_text
            lda AUDIO_SFX,x
            sta audio_ptr
            lda AUDIO_START,x
            sec
            sbc mode_timer
            asl
            bcs ._src_text_over
            ldx audio_ptr
            rts
._src_text_over
            ldx #0
            rts

; by mode (GM_*): its source; for src_timed and src_text, its frames and
; its effect (SFX_* + 1)
  MAC AUDIO_MODES ; {1}: < or >
    byte {1}(src_play), {1}(src_win), {1}(src_fail)          ; GM_SHAPE, GM_WIN, GM_FAIL
    byte {1}(src_startup), {1}(src_title), {1}(src_intro)    ; GM_STARTUP, GM_TITLE, GM_INTRO
    byte {1}(src_timed), {1}(src_text), {1}(src_text)        ; GM_ENTER, GM_INSTRUCT, GM_BOSS
    byte {1}(src_text)                                       ; GM_GAMEOVER
    byte {1}(src_timed), {1}(src_timed)                      ; GM_ENTER_COLS, GM_ENTER_ROWS
    byte {1}(src_timed), {1}(src_timed)                      ; GM_WIN_COLLAPSE, GM_WIN_ERASE
    byte {1}(src_timed), {1}(src_timed), {1}(src_timed)      ; the fail exits
    byte {1}(src_none), {1}(src_timed), {1}(src_timed)       ; GM_POUR (its drone), GM_FORM, GM_SINK
    byte {1}(src_text)                                       ; GM_VICTORY
    byte {1}(src_text)                                       ; GM_HOWTO
  ENDM
AUDIO_BY_MODE_LO
    AUDIO_MODES <
AUDIO_BY_MODE_HI
    AUDIO_MODES >
AUDIO_START
    byte 0, 0, 0, 0, 0, 0                                    ; (their own sources)
    byte ENTER_FRAMES, INSTRUCT_FRAMES, BOSS_FRAMES, GAMEOVER_FRAMES
    byte ENTER_ANIM_FRAMES, ENTER_ANIM_FRAMES
    byte COLLAPSE_FRAMES, EXIT_ERASE_FRAMES
    byte EXIT_DROP_FRAMES, EXIT_ROWS_FRAMES, EXIT_COLS_FRAMES
    byte 0, FORM_FRAMES, POUR_B_AT
    byte VICTORY_FRAMES
    byte HOWTO_FRAMES
AUDIO_SFX
    byte 0, 0, 0, 0, 0, 0
    byte SFX_ENTER + 1, SFX_SHIFT + 1, SFX_BOSS + 1, SFX_GAMEOVER + 1
    byte SFX_ENTER_DROP + 1, SFX_ENTER_SLIDE + 1
    byte SFX_COLLAPSE + 1, SFX_ERASE + 1
    byte SFX_EXIT_DROP + 1, SFX_EXIT_ROWS + 1, SFX_EXIT_COLS + 1
    byte 0, SFX_FORM + 1, SFX_SINK + 1
    byte SFX_VICTORY + 1
    byte SFX_ENTER + 1                                       ; a page: a blip
AUDIO_SFX_END
    IF AUDIO_BY_MODE_HI - AUDIO_BY_MODE_LO != GM_LAST + 1 || AUDIO_SFX - AUDIO_START != GM_LAST + 1 || AUDIO_SFX_END - AUDIO_SFX != GM_LAST + 1
        ECHO "AUDIO_BY_MODE, AUDIO_START, AUDIO_SFX: a byte for every mode, GM_SHAPE to GM_LAST"
        ERR
    ENDIF
    IF GM_SHAPE != 0 || GM_WIN != 1 || GM_FAIL != 2 || GM_STARTUP != 3 || GM_TITLE != 4 || GM_INTRO != 5 || GM_ENTER != 6 || GM_INSTRUCT != 7 || GM_BOSS != 8 || GM_GAMEOVER != 9 || GM_ENTER_COLS != 10 || GM_WIN_COLLAPSE != 12 || GM_FAIL_SHAKE != 14 || GM_POUR != 17 || GM_SINK != 19 || GM_VICTORY != 20 || GM_HOWTO != 21
        ECHO "AUDIO_BY_MODE: the modes' order changed"
        ERR
    ENDIF
; the load screen's blasts, by window (as BLAST_LEN, _screens.asm)
AUDIO_BLAST_LEN
    BLAST_LENS

; channel 1: A = volume, X = control, Y = frequency for this frame. No jsr
; in here. In play, the beam's hum as it charges, lower as the charge
; builds; in the pour, the stream's bubbling while it falls
audio_drone
            lda game_mode
            beq ._drone_play
            cmp #GM_POUR
            bne ._drone_off
            lda #POUR_FRAMES                ; the pour's frames in: the stream
            sec                             ; falls from POUR_START until its
            sbc mode_timer                  ; tail is past the bottom
            cmp #POUR_START
            bcc ._drone_off
            cmp #POUR_STOP + POUR_B_LINES / POUR_SPEED
            bcs ._drone_off
            lda frame
            and #3
            ora #DRONE_POUR_F
            tay
            ldx #DRONE_POUR_C
            lda #DRONE_POUR_V
            rts
._drone_play
            lda player_fire                 ; play: the beam hums as it charges,
            beq ._drone_off                 ; lower as the charge builds
            lsr
            lsr
            eor #DRONE_BEAM_F               ; 31 down to 18
            tay
            ldx #DRONE_BEAM_C
            lda #DRONE_BEAM_V
            rts
._drone_off
            lda #0
            tax
            tay
            rts

;-----------------------------------------------------------------------
; the effects and the drones' settings: scripts/sfx.py, which also writes
; a preview .wav of each (--wav DIR)
    include "_sfx.asm"
