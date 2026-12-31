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
song_audf_mid = audio_ptr + 1   ; then, once the table's read: AUDF0 for the
                                ; text kernel to write mid-screen (its first
                                ; text line's setup line, before the chrome
                                ; takes hm_vars): a song's ring tuning's
                                ; second step, else the same AUDF0 again

;; TITLE_BAR past: the title's bar, from its idle count c (a quarter speed:
;; 4 frames each; -1 on its first frames): C set and A = c in the intro
;; (DRUM_INTRO_COUNTS), or C clear, X = the bar and A = its counts in. Past
;; the last bar (or c -1), to past. No jsr: the stack
  MAC TITLE_BAR
            lda #TITLE_IDLE_FRAMES
            sec
            sbc mode_timer                  ; c
            cmp #DRUM_INTRO_COUNTS
            bcc .intro
            sbc #DRUM_INTRO_COUNTS
            ldx #0
.bar
            cmp #DRUM_BAR_COUNTS
            bcc .in
            sbc #DRUM_BAR_COUNTS
            inx
            cpx #DRUM_BARS_N
            bne .bar
            beq {1}                         ; (always)
.intro
            sec
            bcs .done                       ; (always)
.in
            clc
.done
  ENDM

    DEF_LBL audio_tick
;; channel 0: the first sounding source's effect, at its frame
            jsr audio_sources               ; X = SFX_* + 1, A = t; X = 0: none;
            cpx #$80                        ; X = SONG_* ($80 on): a song, from
                                            ; its event at offset Y
            bcs audio_song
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
            sta song_audf_mid               ; the text kernel's: the same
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
._audio_back
            pla                             ; the calling bank
            tax
            lda TICK_RETURN_HI,x
            pha
            lda TICK_RETURN_LO,x
            pha
            txa
            tay
            jmp SWITCH_BANKS

;-----------------------------------------------------------------------
; a song (scripts/songs.py) on channel 0: X = SONG_*, A = t, in its
; clock's counts, from its event at offset Y (the title's: its bar's
; first, t the frames into the bar). Walk its events to the note at t: the
; counts since it began, >> its shift, are its envelope's step (the
; envelope's quiet half for a quiet note). Its pitch rings (ring tuning) by
; RING_BITS at update u = 2 * (frame & 3): AUDF0 now (u), and mid-screen
; (u + 1, song_audf_mid). Then on the title, its drums on channel 1. No jsr
; in here: the stack.
song_t = hm_vars                    ; (2) t, then the counts since the note
                                    ; began; the drums' pointer
audio_song
            sta song_t
            lda SONG_LO - $80,x
            sta audio_ptr
            lda SONG_HI - $80,x
            sta audio_ptr + 1
._song_walk
            lda (audio_ptr),y               ; its length; 0: the end
            beq ._song_off
            lda song_t
            sec
            sbc (audio_ptr),y
            bcc ._song_at
            sta song_t
            iny
            iny
            bne ._song_walk                 ; (always: 127 events at most)
._song_at                                   ; song_t: the counts since it began
            iny
            lda (audio_ptr),y               ; shift << 6 | quiet << 5 | pitch
            and #$1f
            beq ._song_off                  ; a rest
            tax                             ; X = the pitch
            lda (audio_ptr),y
            and #$20                        ; quiet: the envelope's second half
            lsr
            sta song_t + 1
            lda (audio_ptr),y
            rol
            rol
            rol
            and #3
            tay                             ; Y = the shift
            lda song_t
._song_shift
            dey
            bmi ._song_step
            lsr
            bpl ._song_shift                ; (always)
._song_step
            cmp #SONG_ENV_LEN
            bcs ._song_off                  ; the note has died away
            ora song_t + 1
            tay
            lda SONG_ENV,y
            sta AUDV0
            lda SONG_PITCH_C,x
            sta AUDC0
            ldy SONG_PITCH_Q,x
            lda RING_BITS,y
            sta song_t
            lda frame
            and #3
            asl
            tay                             ; u
            lda song_t
._song_ring
            dey
            bmi ._song_ring_at
            lsr
            bpl ._song_ring                 ; (always)
._song_ring_at
            lsr                             ; C: update u carries
            sta song_t                      ; bit 0: update u + 1 does
            lda SONG_PITCH_F,x
            adc #0
            sta AUDF0
            lda song_t
            and #1
            clc
            adc SONG_PITCH_F,x
            sta song_audf_mid
            jmp ._song_drums
._song_off
            lda #0
            sta AUDV0
._song_drums
            lda game_mode
            cmp #GM_TITLE
            beq ._drums
            jmp ._audio_1

;; the title's drums (scripts/songs.py), by its bar (TITLE_BAR, as
;; src_title's): the intro's pattern, then each bar's (DRUM_BARS), of
;; (frames, SFX_* + 1) events, played a frame a table frame on channel 1.
;; song_t is the pattern's pointer, then the sound's
._drums
            TITLE_BAR drums_off
            ldy #DRUM_INTRO_PAT
            bcs ._drums_at
            ldy DRUM_BARS,x
._drums_at                                  ; A = counts into the bar, Y = its pattern
            asl
            asl
            sta song_t
            lda frame
            and #3
            ora song_t
            tax                             ; X = frames into the bar
            lda DRUM_PAT_LO,y
            sta song_t
            lda DRUM_PAT_HI,y
            sta song_t + 1
            ldy #0
._drums_walk
            lda (song_t),y                  ; its length; 0: the end
            beq drums_off
            txa
            sec
            sbc (song_t),y
            bcc ._drums_hit
            tax
            iny
            iny
            bne ._drums_walk                ; (always)
._drums_hit
            iny
            lda (song_t),y                  ; SFX_* + 1
            tay
            txa                             ; frames into it
            cmp SFX_LEN - 1,y               ; (a frame a table frame)
            bcs drums_off
            asl
            tax
            lda SFX_LO - 1,y
            sta song_t
            lda SFX_HI - 1,y
            sta song_t + 1
            txa
            tay
            lda (song_t),y                  ; volume << 4 | control
            sta AUDC1
            lsr
            lsr
            lsr
            lsr
            sta AUDV1
            iny
            lda (song_t),y
            sta AUDF1
            jmp ._audio_back
drums_off
            lda #0
            sta AUDV1
            jmp ._audio_back

; where each frame loop's tick returns to, by bank
TICK_RETURN_LO
    byte <(tick_return_0 - 1), <(tick_return_1 - 1)
TICK_RETURN_HI
    byte >(tick_return_0 - 1), >(tick_return_1 - 1)

;-----------------------------------------------------------------------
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
;; beam biting: after each block, or a fresh press), a block growing back
;; (its count's first frames: regrow_tick), drips falling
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
            lda level_counter
            cmp #LEVEL_STEP
            bcc ._src_plink                 ; the tutorial (its page's bits)
            lda tutor_flags
            and #TUTOR_REGREW
            beq ._src_plink
            lda move_t
            and #REGROW_FRAMES - 1          ; t
            ldx #SFX_REGROW + 1
            cmp #SFX_REGROW_FRAMES
            bcc ._src_regrow
._src_plink
            lda drip_state
            bmi src_none
            lda frame                       ; a plink each 32 frames
            and #31
            ldx #SFX_DRIP + 1
._src_regrow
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

src_title_off
            ldx #0
            rts
;; the title: its song (with its drums, audio_song) from its idle timer,
;; by bar (TITLE_BAR): from the bar's first event (SONG_LANTERN_BARS; the
;; intro's, the first), t its frames into the bar. Or once fire is pressed
;; and the logo unforms, the start chime (TITLE_UNFORM_FRAMES a step, from
;; TITLE_STEPS - 2)
src_title
            lda title_unform
            bne ._src_start
            lda mode_timer                  ; the idle's last count (its song
            cmp #2                          ; long over): quiet, as that
            bcc src_title_off               ; overscan starts the new game's pages
            TITLE_BAR src_title_off
            ldy #0
            bcs ._src_title_at
            ldy SONG_LANTERN_BARS,x
._src_title_at
            asl                             ; frames: 4 a count, and the
            asl                             ; frames since it stepped (it
            sta audio_ptr                   ; steps on frame & 3 = 0)
            lda frame
            and #3
            ora audio_ptr
            ldx #SONG_LANTERN
            rts
._src_start
            lda #TITLE_STEPS - 2
            sec
            sbc title_step
            bcc src_title_off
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

;; GM_INSTRUCT: a shift's title plays its song (the tutorial's, GM_TUTORIAL,
;; plays it too); the tutorial's pages, the old title fanfare (src_text's
;; clock)
src_instruct
            lda level_counter
            cmp #LEVEL_STEP
            bcs src_timed
            lda #INSTRUCT_FRAMES
            sec
            sbc mode_timer
            asl
            bcs ._src_text_over
            ldx #SFX_SHIFT + 1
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
            ldy #0                          ; (a song's first event)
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
; its effect (SFX_* + 1) or song (SONG_*: src_timed, t its clock's counts)
  MAC AUDIO_MODES ; {1}: < or >
    byte {1}(src_play), {1}(src_win), {1}(src_fail)          ; GM_SHAPE, GM_WIN, GM_FAIL
    byte {1}(src_none), {1}(src_title), {1}(src_intro)       ; GM_STARTUP (quiet), GM_TITLE, GM_INTRO
    byte {1}(src_timed), {1}(src_instruct), {1}(src_text)    ; GM_ENTER, GM_INSTRUCT (its song: counts), GM_BOSS
    byte {1}(src_text)                                       ; GM_GAMEOVER
    byte {1}(src_timed), {1}(src_timed)                      ; GM_ENTER_COLS, GM_ENTER_ROWS
    byte {1}(src_timed), {1}(src_timed)                      ; GM_WIN_COLLAPSE, GM_WIN_ERASE
    byte {1}(src_timed), {1}(src_timed), {1}(src_timed)      ; the fail exits
    byte {1}(src_none), {1}(src_timed), {1}(src_timed)       ; GM_POUR (its drone), GM_FORM, GM_SINK
    byte {1}(src_text)                                       ; GM_VICTORY
    byte {1}(src_text)                                       ; GM_HOWTO
    byte {1}(src_timed)                                      ; GM_SHIFT_OVER (its song: counts)
    byte {1}(src_timed)                                      ; GM_TUTORIAL (its song: counts)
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
    byte SHIFT_OVER_FRAMES
    byte INSTRUCT_FRAMES
AUDIO_SFX
    byte 0, 0, 0, 0, 0, 0
    byte SFX_ENTER + 1, SONG_WESTMINSTER, SFX_BOSS + 1, SFX_GAMEOVER + 1
    byte SFX_ENTER_DROP + 1, SFX_ENTER_SLIDE + 1
    byte SFX_COLLAPSE + 1, SFX_ERASE + 1
    byte SFX_EXIT_DROP + 1, SFX_EXIT_ROWS + 1, SFX_EXIT_COLS + 1
    byte 0, SFX_FORM + 1, SFX_SINK + 1
    byte SFX_VICTORY + 1
    byte SFX_ENTER + 1                                       ; a page: a blip
    byte SONG_YUUYAKE
    byte SONG_WESTMINSTER
AUDIO_SFX_END
    IF AUDIO_BY_MODE_HI - AUDIO_BY_MODE_LO != GM_LAST + 1 || AUDIO_SFX - AUDIO_START != GM_LAST + 1 || AUDIO_SFX_END - AUDIO_SFX != GM_LAST + 1
        ECHO "AUDIO_BY_MODE, AUDIO_START, AUDIO_SFX: a byte for every mode, GM_SHAPE to GM_LAST"
        ERR
    ENDIF
    IF SONG_ENV_LEN != 16
        ECHO "SONG_ENV: audio_song ors in the quiet half's 16"
        ERR
    ENDIF
    IF SONG_LANTERN_COUNTS > 4 * TITLE_IDLE_FRAMES
        ECHO "SONG_LANTERN: longer than the title's idle (TITLE_IDLE_FRAMES)"
        ERR
    ENDIF
    IF SONG_YUUYAKE_COUNTS > SHIFT_OVER_FRAMES
        ECHO "SONG_YUUYAKE: longer than SHIFT n OVER (SHIFT_OVER_FRAMES)"
        ERR
    ENDIF
    IF SONG_WESTMINSTER_COUNTS > INSTRUCT_FRAMES
        ECHO "SONG_WESTMINSTER: longer than SHIFT n (INSTRUCT_FRAMES)"
        ERR
    ENDIF
    IF GM_SHAPE != 0 || GM_WIN != 1 || GM_FAIL != 2 || GM_STARTUP != 3 || GM_TITLE != 4 || GM_INTRO != 5 || GM_ENTER != 6 || GM_INSTRUCT != 7 || GM_BOSS != 8 || GM_GAMEOVER != 9 || GM_ENTER_COLS != 10 || GM_WIN_COLLAPSE != 12 || GM_FAIL_SHAKE != 14 || GM_POUR != 17 || GM_SINK != 19 || GM_VICTORY != 20 || GM_HOWTO != 21 || GM_SHIFT_OVER != 22 || GM_TUTORIAL != 23
        ECHO "AUDIO_BY_MODE: the modes' order changed"
        ERR
    ENDIF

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

;-----------------------------------------------------------------------
; the songs: scripts/songs.py, from assets/songs/ (--wav DIR: previews)
    include "_songs.asm"
