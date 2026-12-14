# GW-BASIC: protected programs

SAVE with `,P` writes 254 and the program's bytes from TXTTAB to VARTAB
encoded (GIODSK.ASM's PROSAV and PENCOD), then decodes them again, so the
program in memory is as it was. LOAD of a file starting 254 sets PROFLG
and decodes the bytes (DSKCOM.ASM, PROLOD). While PROFLG is set PROCHK
is `Illegal function call` for LIST, for each line put back to be edited,
for a line typed with a number, and for a SAVE that is not protected;
PRODIR is the same for PEEK, POKE and USR in the line typed. NEW clears
PROFLG (SCRTCH). The files are in the temporary directory, named for the
suite's process.

## the file

### SAVE ,P writes 254 and the encoded bytes; the program is unchanged

`10 END` is at TXTTAB, 4096: its link, 4102, its number, END's token
129, the zero that ends it and the zero link: 6 16 10 0 129 0 0 0. PENCOD
runs one counter down from 11 through $EXPCN and one from 13 through
$LOGP. The first byte: 6 less 13 is 249; XOR $EXPCN's 11th byte, octal
036, is 231; XOR $LOGP's 13th, octal 251, is 78; and 11 more is 89. The
rest go the same way to 167 191 84 50 242 95 241. CLOSE writes the
Control-Z.

```x
(do (%gw-files-remove! (list "P1.BAS"))
    (%gw-typed "10 END\nSAVE \"P1\",P\nLIST")
    (basic-term-out (Str8 append (%gw-file-bytes "P1.BAS") "\n"))
    (%gw-files-remove! (list "P1.BAS"))
    ())
```
---
```output
10 END
SAVE "P1",P
Ok
LIST
10 END
Ok
254 89 167 191 84 50 242 95 241 26
```

## a protected program

### LOAD decodes it and RUN runs it; LIST, a line typed, EDIT, SAVE, PEEK and POKE are refused

The line's link is 4110: two bytes of link, two of number, PRINT, a
blank, PEEK's two bytes, the parenthesis, INTCON's three bytes for 4096,
the parenthesis and the zero. PEEK(4096) in the program is its low byte,
14. EDIT prints the line's number and a blank before BUFLIN's PROCHK.

```x
(do (%gw-files-remove! (list "P2.BAS" "P3.BAS" "P4.BAS"))
    (%gw-typed "10 PRINT PEEK(4096)\nSAVE \"P2\",P\nNEW\nLOAD \"P2\"\nRUN\nLIST\n20 PRINT 8\nEDIT 10\nSAVE \"P3\"\nSAVE \"P3\",A\nPRINT PEEK(0)\nPOKE 0,0\nSAVE \"P4\",P\nNEW\nLIST\nLOAD \"P4\"\nRUN")
    (%gw-files-remove! (list "P2.BAS" "P3.BAS" "P4.BAS"))
    ())
```
---
```output
10 PRINT PEEK(4096)
SAVE "P2",P
Ok
NEW
Ok
LOAD "P2"
Ok
RUN
 14 
Ok
LIST
Illegal function call
Ok
20 PRINT 8
Illegal function call
Ok
EDIT 10
10 
Illegal function call
Ok
SAVE "P3"
Illegal function call
Ok
SAVE "P3",A
Illegal function call
Ok
PRINT PEEK(0)
Illegal function call
Ok
POKE 0,0
Illegal function call
Ok
SAVE "P4",P
Ok
NEW
Ok
LIST
Ok
LOAD "P4"
Ok
RUN
 14 
Ok
```

### a syntax error in a protected line prints its number, then Illegal function call

READY calls ERREDT after the `Ok`, and EREDIT prints the number and a
blank before BUFLIN's PROCHK. MAIN has not yet made CURLIN the direct
line's, so the error is in line 10.

```x
(do (%gw-files-remove! (list "P5.BAS"))
    (%gw-typed "10 PRINT (\nSAVE \"P5\",P\nNEW\nLOAD \"P5\"\nRUN")
    (%gw-files-remove! (list "P5.BAS"))
    ())
```
---
```output
10 PRINT (
SAVE "P5",P
Ok
NEW
Ok
LOAD "P5"
Ok
RUN
Syntax error in 10
Ok
10 
Illegal function call in 10
Ok
```
