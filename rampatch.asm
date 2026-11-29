// 1581 ROM patch for drives with RAM expanded into $2000-$3FFF (and cache into $2000-$33FF)
// Full track cache: both sides of cylinder in cache (see doc/TECHNICAL.md)
// Same KickAss + Makefile structure as 1551-RAMBOard-FirstBank and 1541-RAMBOard-FirstBank

// Configuration: which ROM to patch (uncomment exactly one)
#define ROM1581_318045_02
// #define ROM1581_JIFFYDOS

/////////////////////////////////////

#if !ROM1581_318045_02 && !ROM1581_JIFFYDOS
.error "Define ROM1581_318045_02, ROM1581_318045_01, or ROM1581_JIFFYDOS"
#endif

#if ROM1581_318045_02
.print "Assembling 1581 ROM 318045-02"
.segmentdef Combined  [outBin="1581-318045-02-patched.bin", segments="Base,PatchCB92,PatchCF5A,PatchCF15,PatchDispatch,PatchC9exit,PatchC6exit,PatchC129,PatchC571,PatchC59E,PatchCAE1,PatchABBC,PatchAF8B,MainPatch", allowOverlap]
.segment Base [start = $8000, max=$ffff]
	.var data = LoadBinary("rom/1581-rom.318045-02.bin")
	.fill data.getSize(), data.get(i)
#endif

#if ROM1581_JIFFYDOS
.print "Assembling JiffyDOS 1581"
.segmentdef Combined  [outBin="JiffyDOS_1581-patched.bin", segments="Base,PatchCB92,PatchCF5A,PatchCF15,PatchDispatch,PatchC9exit,PatchC6exit,PatchC129,PatchC571,PatchC59E,PatchCAE1,PatchABBC,PatchAF8B,MainPatch", allowOverlap]
.segment Base [start = $8000, max=$ffff]
	.var data = LoadBinary("rom/JiffyDOS_1581.bin")
	.fill data.getSize(), data.get(i)
#endif

/////////////////////////////////////
// New code in free area $C865-$C8FF
// Labels defined here, referenced by in-place patches below
/////////////////////////////////////

.segment MainPatch [min=$C865, max=$C8FF]

		.pc = $C865 "New code"

		// --- JtransTs: JTRANS_TS patch ---
		// Adds +20 page offset for side 1 sectors in cache position table
		// Entry: A = sector_within_side (0-19), X = job number, Y = $99
		// Exit: $9F,X = cache offset | $80, A = sector_within_side, JMP $CF19
JtransTs:
		sta $39
		lda $96
		beq !side0+
		lda $39
		clc
		adc #$14
		bne !store+
!side0:
		lda $39
!store:
		ora #$80
		sta $9F,x
		lda $39
		jmp $CF19

		// --- Dispatch: force side 0 before C900 ---
Dispatch:
		lda #$00
		sta $96
		jsr $CFC0
		jmp $C900

		// --- ReadExit: after successful read of one side ---
		// C9D3-C9D9 already executed ($97=side, $95=track)
ReadExit:
		ldx $83
		lda $9F,x
		bpl ReadDone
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
ReadDone:
		jmp $CDE2

		// --- ErrorExit: restore $8C before error handling ---
ErrorExit:
		pha
		lda #$0C
		sta $8C
		pla
		jmp $CDCC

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

// 4. Dispatch table -- redirect READ/WRITE/TREAD/TWRT to wrapper
.segment PatchDispatch []
		.pc = $C1A5 "READ_DV -> wrapper"
		.word Dispatch
		.pc = $C1B5 "WRITE_DV -> wrapper"
		.word Dispatch
		.pc = $C1DB "TREAD_DV -> wrapper"
		.word Dispatch
		.pc = $C1DD "TWRT_DV -> wrapper"
		.word Dispatch

// 5. C9DC/C9DF -- read exit: redirect success and error
.segment PatchC9exit []
		.pc = $C9DC "Read ok -> ReadExit"
		.word ReadExit
		.pc = $C9DF "Read err -> ErrorExit"
		.word ErrorExit

// 6. C6D2/C6D5 -- write exit: redirect error and success
.segment PatchC6exit []
		.pc = $C6D2 "Write err -> ErrorExit"
		.word ErrorExit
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

// 9b. CAE1 -- verify error: route through ErrorExit to restore $8C
.segment PatchCAE1 []
		.pc = $CAE1 "Verify error -> ErrorExit"
		jmp ErrorExit

// 12. ABBC -- disable CRC-16 ROM checksum (called from $FF5D -> $AB1D)
.segment PatchABBC []
		.pc = $ABBC "Disable ROM CRC checksum"
		plp
		rts

// 13. AF8B -- disable additive ROM checksum in reset routine
//    Stock 318045-02 already has BNE $AF8D (offset $00 = no-op, error ignored).
//    JiffyDOS restores BNE $AFC7 (offset $3A = jump to error/lockup).
//    Force offset to $00 so the branch is never taken regardless of ROM contents.
.segment PatchAF8B []
		.pc = $AF8B "Disable additive ROM checksum"
		bne *+2
