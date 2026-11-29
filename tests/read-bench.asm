// C64 KERNAL LOAD. The monitor times each call at $c000-$c003.
.pc = $c000
    jmp loadFile
    rts                 // breakpoint on successful return
loadFile:
    lda #8
    ldx #8
    ldy #0
    jsr $ffba
    lda nameLen
    ldx #<name
    ldy #>name
    jsr $ffbd
    lda #0
    ldx #0
    ldy #$40
    jsr $ffd5
    bcs failed
    jmp $c003
failed:
    jmp failed
.pc = $c100
nameLen: .byte 1
name: .text "$"
