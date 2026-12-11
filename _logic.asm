; bank 6: the game's logic, once a frame. Both frame loops call logic_tick
; in their overscan (the game bank's and the screens bank's), with X = their
; bank. It runs the rules (power, shifts, movement: none yet), then chains
; to audio_tick (bank 7), which returns to that bank. The bank number waits
; on the stack meanwhile: with the call, 3 bytes at most.

    DEF_LBL logic_tick
            txa
            pha                             ; the bank to come back to
            ; (the rules go here)
            JMP_LBL audio_tick
