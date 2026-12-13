; ===== Bit-Level Data Compression Simulator (RLE) - EMU8086 =====
.model small
.stack 100h

.data
inBuf    db 81, 0, 81 dup(0)      ; DOS input buffer: max 80 chars
origBuf  db 80 dup(0)             ; original data
compBuf  db 160 dup(0)            ; compressed data: [count][char] pairs
decBuf   db 80 dup(0)             ; decompressed data
origLen  dw 0
compLen  dw 0
decLen   dw 0
runs     dw 0                     ; number of runs (pairs)

msgIn    db 'Enter text (max 80 chars): $'
msgEmpty db 13,10,'Error: no input entered.$'
msgBad   db 13,10,'Error: only printable ASCII (20h-7Eh) allowed.$'
msgComp  db 13,10,'Compressed   : $'
msgDec   db 13,10,'Decompressed : $'
msgVer   db 13,10,'Verification : $'
msgOk    db 'SUCCESS$'
msgFail  db 'FAILED$'
msgOrig  db 13,10,'Original size    : $'
msgCSize db 13,10,'Compressed size  : $'
msgRatio db 13,10,'Compression ratio: $'
msgSave  db 13,10,'Space saving     : $'
msgBytes db ' byte(s)$'
msgNoSav db '0.00% (no saving - data expanded)$'

.code
main proc
    MOV AX, @data
    MOV DS, AX

    LEA DX, msgIn
    CALL PrintStr
    LEA DX, inBuf
    MOV AH, 0Ah               ; read a line (max 80 chars)
    INT 21h

    CALL StoreInput           ; validate + copy to origBuf
    CMP AL, 0
    JE Go
    MOV AH, 4Ch               ; error: exit
    INT 21h
Go:
    CALL Compress
    LEA DX, msgComp
    CALL PrintStr
    CALL ShowComp

    CALL Decompress
    LEA DX, msgDec
    CALL PrintStr
    LEA SI, decBuf
    MOV CX, decLen
    CALL ShowText

    CALL Verify
    CALL ShowStats

    MOV AH, 4Ch
    INT 21h
main endp

; ---- StoreInput: AL = 0 if OK, 1 if error ----
StoreInput:
    LEA SI, inBuf
    INC SI
    MOV CL, [SI]              ; number of characters typed
    MOV CH, 0
    INC SI                    ; SI -> first character
    CMP CX, 0
    JNE HasText
    LEA DX, msgEmpty
    CALL PrintStr
    MOV AL, 1
    RET
HasText:
    MOV origLen, CX
    LEA DI, origBuf
CopyLoop:
    MOV AL, [SI]
    CMP AL, 20h
    JB BadChar
    CMP AL, 7Eh
    JA BadChar
    MOV [DI], AL
    INC SI
    INC DI
    LOOP CopyLoop
    MOV AL, 0
    RET
BadChar:
    LEA DX, msgBad
    CALL PrintStr
    MOV AL, 1
    RET

; ---- Compress: origBuf -> compBuf as [count][char] pairs ----
Compress:
    LEA SI, origBuf
    LEA DI, compBuf
    MOV CX, origLen           ; characters left
    MOV runs, 0
NextRun:
    MOV AL, [SI]              ; AL = run character
    MOV BL, 0                 ; BL = run count
Scan:
    INC BL
    INC SI
    DEC CX
    JE EndRun                 ; no characters left
    CMP AL, [SI]
    JE Scan                   ; same character: keep counting
EndRun:
    MOV [DI], BL              ; store count
    MOV [DI+1], AL            ; store character
    ADD DI, 2
    INC runs
    CMP CX, 0
    JNE NextRun
    MOV AX, runs
    SHL AX, 1                 ; compressed size = runs x 2
    MOV compLen, AX
    RET

; ---- ShowComp: prints pairs like [5]A[3]B ----
ShowComp:
    LEA SI, compBuf
    MOV CX, runs
ShowLoop:
    MOV DL, '['
    CALL PrintChar
    MOV AL, [SI]
    MOV AH, 0
    CALL PrintNum
    MOV DL, ']'
    CALL PrintChar
    MOV DL, [SI+1]
    CALL PrintChar
    ADD SI, 2
    LOOP ShowLoop
    RET

; ---- Decompress: compBuf -> decBuf ----
Decompress:
    MOV decLen, 0
    MOV AX, compLen
    CMP AX, 0
    JE DecDone                ; empty stream
    AND AX, 1
    JNE DecDone               ; odd size = invalid pairs
    LEA SI, compBuf
    LEA DI, decBuf
    MOV CX, runs
DecLoop:
    PUSH CX                   ; save pair counter
    MOV CL, [SI]              ; CX = count
    MOV CH, 0
    MOV AL, [SI+1]            ; AL = character
Expand:
    MOV [DI], AL
    INC DI
    LOOP Expand
    ADD SI, 2
    POP CX
    LOOP DecLoop
    MOV AX, DI
    LEA BX, decBuf
    SUB AX, BX
    MOV decLen, AX
DecDone:
    RET

; ---- Verify: compare original and decompressed ----
Verify:
    LEA DX, msgVer
    CALL PrintStr
    MOV CX, origLen
    CMP CX, decLen
    JNE Failed
    LEA SI, origBuf
    LEA DI, decBuf
CmpLoop:
    MOV AL, [SI]
    CMP AL, [DI]
    JNE Failed
    INC SI
    INC DI
    LOOP CmpLoop
    LEA DX, msgOk
    CALL PrintStr
    RET
Failed:
    LEA DX, msgFail
    CALL PrintStr
    RET

; ---- ShowStats: sizes, ratio, saving ----
ShowStats:
    LEA DX, msgOrig
    CALL PrintStr
    MOV AX, origLen
    CALL PrintNum
    LEA DX, msgBytes
    CALL PrintStr

    LEA DX, msgCSize
    CALL PrintStr
    MOV AX, compLen
    CALL PrintNum
    LEA DX, msgBytes
    CALL PrintStr

    LEA DX, msgRatio          ; ratio = original x 100 / compressed
    CALL PrintStr
    MOV AX, origLen
    MOV BX, 100
    MUL BX
    MOV BX, compLen
    DIV BX
    CALL PrintFixed

    LEA DX, msgSave           ; saving = (orig - comp) x 10000 / orig
    CALL PrintStr
    MOV AX, origLen
    CMP AX, compLen
    JB NoSave                 ; compressed is bigger
    SUB AX, compLen
    MOV BX, 10000
    MUL BX
    MOV BX, origLen
    DIV BX
    CALL PrintFixed
    MOV DL, '%'
    CALL PrintChar
    RET
NoSave:
    LEA DX, msgNoSav
    CALL PrintStr
    RET

; ---- Print helpers ----
PrintStr:                     ; DX = address of '$' string
    MOV AH, 9
    INT 21h
    RET

PrintChar:                    ; DL = character
    MOV AH, 2
    INT 21h
    RET

ShowText:                     ; SI = buffer, CX = length
    CMP CX, 0
    JE TextEnd
TextLoop:
    MOV DL, [SI]
    CALL PrintChar
    INC SI
    LOOP TextLoop
TextEnd:
    RET

PrintNum:                     ; AX = unsigned number
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    MOV CX, 0
    MOV BX, 10
Div10:
    MOV DX, 0
    DIV BX                    ; remainder (digit) in DX
    PUSH DX
    INC CX
    CMP AX, 0
    JNE Div10
Out10:
    POP DX
    ADD DL, 30h               ; digit -> ASCII
    CALL PrintChar
    LOOP Out10
    POP DX
    POP CX
    POP BX
    POP AX
    RET

PrintFixed:                   ; AX = value x 100, prints like 1.75
    PUSH BX
    PUSH DX
    MOV DX, 0
    MOV BX, 100
    DIV BX                    ; AX = whole part, DX = 2 decimals
    CALL PrintNum
    PUSH DX
    MOV DL, '.'
    CALL PrintChar
    POP AX
    MOV BL, 10
    DIV BL                    ; AL = tens digit, AH = ones digit
    ADD AL, 30h
    ADD AH, 30h
    MOV BL, AH
    MOV DL, AL
    CALL PrintChar
    MOV DL, BL
    CALL PrintChar
    POP DX
    POP BX
    RET

end main