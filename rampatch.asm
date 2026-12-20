// Cache selection: default = directory; FULL_CYLINDER = both sides + directory;
// CYLINDER_ONLY = both sides without the directory hooks.
#if FULL_CYLINDER && CYLINDER_ONLY
.error "Choose only one cylinder mode"
#endif
#if CYLINDER_ONLY
#define FULL_CYLINDER
#endif

// Supply -define ROM1581_JIFFYDOS to patch a local JiffyDOS drive ROM.
#if !ROM1581_JIFFYDOS
#define ROM1581_318045_02
#endif

#if !NO_RAMBOARD && !UNMODIFIED
#define RAMBOARD
#endif
.var patchSegments = "Base"
#if !UNMODIFIED
.eval patchSegments += ",PatchABBC,PatchAF8B,Signature"
.const signatureStart = $c7e0
#if ROM1581_JIFFYDOS
.eval patchSegments += ",JiffyJobIRQ"
#endif
#if !STOCK_STEP_RATE
.eval patchSegments += ",WD1772Step"
#endif
#if !STOCK_PRECOMP
.eval patchSegments += ",Precomp"
#endif
#if FAT12
#if FULL_CYLINDER
.error "FAT12 requires the single-side controller cache"
#endif
.eval patchSegments += ",PC,PCVectors"
#endif
#if RAMBOARD || FAT12
.eval patchSegments += ",Directory,Lookup,Media,AutoInit,MediaStep"
#if RAMBOARD && !CYLINDER_ONLY
.eval patchSegments += ",Scan,Fill,JobFilter"
#endif
#if FULL_CYLINDER
.eval patchSegments += ",PatchCB92,PatchCF5A,PatchCF15,PatchDispatch,PatchC9exit,PatchC6exit,PatchC129,PatchC571,PatchC59E,PatchFinish,PatchPhysical,PatchBurst,MainPatch"
#endif
#endif
#endif

#if ROM1581_318045_02
.print "Assembling 1581 ROM 318045-02"
.segmentdef Combined  [outBin="1581-318045-02-patched.bin", segments=patchSegments, allowOverlap]
.segment Base [start = $8000, max=$ffff]
	.var data = LoadBinary("rom/1581-rom.318045-02.bin")
	.fill data.getSize(), data.get(i)
#endif

#if ROM1581_JIFFYDOS
.print "Assembling JiffyDOS 1581"
.segmentdef Combined  [outBin="JiffyDOS_1581-patched.bin", segments=patchSegments, allowOverlap]
.segment Base [start = $8000, max=$ffff]
	.var data = LoadBinary("rom/JiffyDOS_1581.bin")
	.fill data.getSize(), data.get(i)
#endif

#if !UNMODIFIED
/////////////////////////////////////
// New code in free area $C865-$C8FF
// Labels defined here, referenced by in-place patches below
/////////////////////////////////////

#if FULL_CYLINDER
.segment MainPatch [min=$C865, max=$C8FF]

		.pc = $C865 "New code"

		// --- JtransTs: JTRANS_TS patch ---
		// Adds +20 page offset for side 1 sectors in cache position table
		// Entry: A = sector_within_side (0-19), X = job number, Y = $99
		// Exit: $9F,X = cache offset | $80, A = sector_within_side, JMP $CF19
JtransTs:
		pha
		lda $0C,y             // original logical sector already spans both sides
		ora #$80
		sta $9F,x
		pla
		jmp $CF19

		// Physical jobs have a side-relative page offset, no conversion flag.
		// $96 is $00 or $10 for burst. Each side has a fixed 5 KiB slot.
PhysicalOffset:
		ldx $96
		beq !store+
		clc
		adc #$14
!store:
		ldx $83               // sector-size loop left X=0
		sta $9F,x
		pla                   // physical sector saved at $CF3A
		jmp $CF4A

		// --- Dispatch: force side 0 before C900 ---
Dispatch:
		lda #$00
		sta $96
		jsr $CFC0
		jmp $C900

		// --- ReadExit: after successful read of one side ---
		// C9D3-C9D9 already executed ($97=side, $95=track)
ReadExit:
		lda $96
		bne ReadBothDone
		lda #$20
		sta $8C
		lda #$01
		sta $96
		jsr $CFC0
		jmp $C900
ReadBothDone:
		lda #$0C
		sta $8C
		lda #$FF
		sta $97
		jmp $CDE2

		// Restore the base even on early header errors ($CFB4, $CB88).
FinishJob:
		ldy #$0C
		sty $8C
		ldy $83
		sta $0002,y
		jmp $CDD1

		// --- WriteExit: after successful write of one side ---
WriteExit:
		lda $96
		bne WriteBothDone
		lda #$20
		sta $8C
		lda #$01
		sta $96
		jsr $CFC0
		jmp $C600
WriteBothDone:
		lda #$0C
		sta $8C
		lda #$00
		sta $96
		jsr $CFC0
		jmp VerifyBoth

		// --- CacheWritePrep: force side 0 before C600 ---
CacheWritePrep:
		lda #$00
		sta $96
		jsr $CFC0
		jmp $C600

		// --- VerifyBoth: verify both sides after write ---
		// Entry: $96=0, $8C=$0C, side 0 selected (from WriteBothDone)
VerifyBoth:
		bit $8D
		bpl !noVerify+
		jsr $CBDC
		jsr $CA00
		lda #$20
		sta $8C
		lda #$01
		sta $96
		jsr $CFC0
		jsr $CBDC
		jsr $CA00
		lda #$0C
		sta $8C
!noVerify:
		jmp $C9EB

/////////////////////////////////////
// In-place ROM patches (overwrite specific ROM locations)
/////////////////////////////////////

// 1. CB92 -- cache boundary: CMP #$20 -> CMP #$34
.segment PatchCB92 []
		.pc = $CB92 "Cache boundary"
		cmp #$34

// 2. CF5A -- skip side compare in cache-hit check
.segment PatchCF5A []
		.pc = $CF5A "Cache hit: skip side compare"
		jmp $CF64

// 3. CF15 -- JTRANS_TS: redirect to new code
.segment PatchCF15 []
		.pc = $CF15 "JTRANS_TS redirect"
		jmp JtransTs

// 4. All jobs sharing the cylinder cache must fill both sides.
.segment PatchDispatch []
		.pc = $C1A5 "READ_DV -> wrapper"
		.word Dispatch
		.pc = $C1B5 "WRITE_DV -> wrapper"
		.word Dispatch
		.pc = $C1DB "TREAD_DV -> wrapper"
		.word Dispatch
		.pc = $C1DD "TWRT_DV -> wrapper"
		.word Dispatch
		.pc = $C1DF "TPREAD_DV -> wrapper"
		.word Dispatch
		.pc = $C1E1 "TPWRT_DV -> wrapper"
		.word Dispatch

// 5. C9DC -- read exit
.segment PatchC9exit []
		.pc = $C9DC "Read ok -> ReadExit"
		.word ReadExit

// 6. C6D5 -- write exit
.segment PatchC6exit []
		.pc = $C6D5 "Write ok -> WriteExit"
		.word WriteExit

// 7. C129 -- cache write prep redirect
.segment PatchC129 []
		.pc = $C129 "Cache write prep redirect"
		jmp CacheWritePrep

// 10. C571 -- SIDE_DV: prevent STA $97 from overwriting "both sides" marker
//    Original: C571: 85 97  STA $97 -> NOP NOP
.segment PatchC571 []
		.pc = $C571 "SIDE_DV: don't touch $97"
		nop
		nop

// 11. C59E -- BUFMOVE_DV: prevent STA $97 from overwriting "both sides" marker
//    Original: C59E: 85 97  STA $97 -> NOP NOP
.segment PatchC59E []
		.pc = $C59E "BUFMOVE_DV: don't touch $97"
		nop
		nop

// Common controller completion, including read, write and verify errors.
.segment PatchFinish [start=$CDCC]
		jmp FinishJob

.segment PatchPhysical [start=$CF47]
		jmp PhysicalOffset

// TPWRT_DV uses job 0. Reuse its translated page just like READ at $BB46.
.segment PatchBurst [start=$BC9D]
		lda $9F
		jmp $BCAC

#endif

// 12. ABBC -- disable CRC-16 ROM checksum (called from $FF5D -> $AB1D)
.segment PatchABBC []
		.pc = $ABBC "Disable ROM CRC checksum"
		plp
		rts

// 13. AF8B -- disable additive ROM checksum in reset routine
//    Stock 318045-02 already has BNE $AF8D (offset $00 = no-op, error ignored).
//    JiffyDOS restores BNE $AFC7 (offset $3A = jump to error/lockup).
//    With offset $00 both paths continue at $AF8D.
.segment PatchAF8B []
		.pc = $AF8B "Disable additive ROM checksum"
		bne *+2

#if ROM1581_JIFFYDOS
// Match 318045-02 at the final controller job dispatch.
.segment JiffyJobIRQ []
    .pc = $c160 "Redirect JiffyDOS job dispatch"
    jmp $c5af
    .pc = $c5af "Mask IRQs before entering the job"
    sei
    jmp ($0048)
#endif

#if !STOCK_STEP_RATE
// J1 open: replace the five INCs with rate bits 11 (3 ms on WD1772).
// J1 closed: the original BNE at $C375 skips this block (6 ms).
.segment WD1772Step [start=$c377, max=$c385]
    ldy #5
!loop:
    lda $01d9,y       // RESTORE through STEP OUT at $01da-$01de
    ora #$03
    sta $01d9,y
    dey
    bne !loop-
    beq $c38b         // okdone (Z set, so bypass BNE at $c386)
#endif

#if !STOCK_PRECOMP
.segment Precomp []
    // SP_WRITE bypasses the track cache. Use the last five NOPs before
    // LDA $01e0 to set P for the cylinder verified at $c703.
    .pc = $c72e "SP_WRITE precompensation"
    lda $88
    jsr $cfe3

    // SEC at $cfe3. Count cylinders from the first track ID, not sector ID.
    .pc = $cfe4 "Subtract pstartrk"
    sbc $8e
    // CMP #43 at $cfe6. P=0 enables precompensation on both WD177x chips.
    .pc = $cfe8 "Clear P on inner cylinders"
    bcs $cffc
    .pc = $cffa "Return after setting P on outer cylinders"
    bcc $d00c         // ORA and STA preserve carry from CMP
#endif

#if RAMBOARD || FAT12
#if RAMBOARD && !CYLINDER_ONLY
#if FULL_CYLINDER
.const FirstPage = $34
#else
.const FirstPage = $20
#endif
.const Tags = $3f00
.const Slots = $3f - FirstPage

.segment Scan [start=$c0de]
    jmp scanJob
// $C0CA accepts only jobs with bit 7 set. The lookup at $C0E5
// therefore starts at $C267, leaving the low half of cmdindex unused.
.segment JobFilter [start=$c1e7, max=$c266]
scanJob:
    sty $83
    tax
    cmp #$80
    beq dispatchJob
    cmp #$aa             // TREAD for JiffyDOS and burst LOAD
    beq dispatchJob
    cmp #$90
    beq logicalWrite
    cmp #$a2
    beq flushTrack
    cmp #$c0             // RESTORE, execute buffer or format
    bcs clearTags
    // Motor controls and SEEK, then DISKIN, LEDs and SIDE.
    cmp #$84
    bcc clearTags
    cmp #$8e
    bcc dispatchJob
    cmp #$92
    bcc clearTags
    cmp #$9e
    bcc dispatchJob
    // Physical reads, seeks and DETWP.
    cmp #$a4
    beq dispatchJob
    cmp #$a8
    beq dispatchJob
    cmp #$b0
    beq dispatchJob
    cmp #$b2
    beq dispatchJob
    cmp #$b6
    beq dispatchJob
    cmp #$b8
    beq dispatchJob
clearTags:
    jsr invalidate
dispatchJob:
    jmp $c0e1

logicalWrite:
    // $99 is set later at $C0E3. Match both logical track and sector.
    tya
    asl
    tay
    lda $0c,y
    cmp #Slots
    bcs restoreJob
    tax
    lda $0b,y
    cmp Tags,x
    bne restoreJob
    lda #0
    sta Tags,x
restoreJob:
    ldy $83
    ldx $02,y
    jmp $c0e1

flushTrack:
    // TRKWRT uses cachetrk, including forced burst dumps. Tags are
    // one-based and can belong to different partitions.
    bit $87              // No dirty buffer left on the second scan.
    bpl dispatchJob
    ldx #Slots-1
!loop:
    lda Tags,x
    sec
    sbc #1
    cmp $95
    bne !next+
    lda #0
    sta Tags,x
!next:
    dex
    bpl !loop-
    bmi restoreJob

.segment Fill [start=$cf84]
    jsr copyRead
#endif
.segment Lookup [start=$c0fc]
    jsr cacheRead
.segment Media [start=$ce40]
    jsr mediaChanged
    nop

.segment AutoInit [start=$84ae]
    jmp checkMedia

.segment MediaStep [start=$cd8a]
    jsr beforeStep

.const DirectoryStart = $dcfd
.segment Directory [start=DirectoryStart, max=$ddef]
// DOS can start OPEN before the next periodic controller poll. Sample the
// media line before auto-init can reuse the previous disk header or BAM.
checkMedia:
    bit $4000
    bmi !mode+
    php
    sei
    jsr discardDisk
    plp
!mode:
    lda $2d
    bne !disabled+
    jmp $84b2
!disabled:
    jmp $84e3

// A controller job can also acknowledge disk change by stepping the head
// before the periodic poll. Drop both caches while the line is still low.
beforeStep:
    jsr discardDisk
    lda $01dd
    rts
discardDisk:
    lda #0
    jsr mediaChanged
    sta $95
    lda #1
    sta $25
    rts

#if RAMBOARD && !CYLINDER_ONLY
invalidate:
    tya
    pha
    lda #0
    ldy #Slots-1
!loop:
    sta Tags,y
    dey
    bpl !loop-
    pla
    tay
    rts
#endif
mediaChanged:
    sta $87              // original media-change path, A=0
#if RAMBOARD && !CYLINDER_ONLY
    jsr invalidate
#endif
    lda #$80
    rts

#if RAMBOARD && !CYLINDER_ONLY
// Return carry set and X=sector only for a logical READ on the active
// directory track. $99 indexes the original logical T/S pair.
candidate:
    ldx $83
    lda $02,x
    cmp #$80
    bne miss
    ldy $99
    lda $0b,y
    beq miss
    cmp $022b
    bne miss
    lda $0c,y
    cmp #Slots
    bcs miss
    tax
    bit $4000            // active low disk-change line
    bpl miss
    sec
    rts
miss:
    clc
    rts

#endif
cacheRead:
    bit $4000
    bmi !present+
    jmp discardDisk      // Controller miss. Let the ROM handle the medium.
!present:
#if RAMBOARD && !CYLINDER_ONLY
    jsr candidate
    bcc normal
    lda Tags,x
    cmp $022b
    bne normal
    txa
    clc
    adc #FirstPage
    sta $4b
    ldx $83
    lda $01f1,x
    sta $49
    lda #0
    sta $48
    sta $4a
    tay
    ldx #1
    jsr $d558
    jmp $c399
normal:
#endif
    jmp $cf51

#if RAMBOARD && !CYLINDER_ONLY
// Stock controller accepted this read and prepared its copy pointers.
// Preserve its buffer destination and let DOS finish the job normally.
copyRead:
    jsr candidate
    bcc originalCopy
    lda $49
    pha
    txa
    clc
    adc #FirstPage
    sta $49
    ldy #0
    ldx #1
    jsr $d558
    pla
    sta $49
    ldy $99
    ldx $0c,y
    lda $0b,y
    sta Tags,x
originalCopy:
    ldy #0
    ldx #1
    jmp $d558
#endif
#endif

#if FAT12
#import "fat12.asm"
#endif

.segment Signature [start=signatureStart, max=$c7ff]
.encoding "ascii"
    .text "ENHANCED BY YTM/ELYSIUM 2026"
#endif
