# GW-BASIC: the printer, LPRINT, LLIST and LPOS

LPRINT prints to the printer, LPT1, as PRINT prints to the screen
(GIO86.ASM's LPRINT), and LLIST lists the program there (GWLIST.ASM's
LLIST).  The printer's bytes go to the OEM's SNDLPT, which is not in
the source; here they are added to the host file LPT1 in the current
directory.  The printer is 80 wide until WIDTH LPRINT changes it, and
its lines are broken at the width (CRIFEL), 255 a line with no end.
Each carriage return is followed by a line feed, and a line feed that
follows one is passed over (LPOUT1).  LPOS(N) is the printer's column,
1 at the start of a line (LPOS).  An end or a stop, of a program or of a
line typed, ends the printer's line when it is not at its start
(ENDCON's FINLPT).

## LPRINT

### LPRINT prints as PRINT does, and an end ends its line

```x
(do (%gw-files-remove! (list "LPT1"))
    (%gw-typed "10 LPRINT \"AB\";12;-3\n20 LPRINT \"X\",\"Y\"\n30 LPRINT \"C\";\n40 PRINT LPOS(0)\nRUN\nLPRINT \"Q\";\nPRINT LPOS(1)")
    (basic-term-out (%gw-file-shown "LPT1"))
    (%gw-files-remove! (list "LPT1"))
    ())
```
---
```output
10 LPRINT "AB";12;-3
20 LPRINT "X","Y"
30 LPRINT "C";
40 PRINT LPOS(0)
RUN
 2 
Ok
LPRINT "Q";
Ok
PRINT LPOS(1)
 1 
Ok
AB 12 -3 <CR><LF>
X             Y<CR><LF>
C<CR><LF>
Q<CR><LF>
```

### a carriage return is followed by a line feed, and one after it passed over

```x
(do (%gw-files-remove! (list "LPT1"))
    (%gw-typed "LPRINT \"A\";CHR$(13);\"B\";CHR$(10);\"C\"\nLPRINT \"D\";CHR$(13);CHR$(10);\"E\"\nLPRINT USING \"##.#\";3.14159")
    (basic-term-out (%gw-file-shown "LPT1"))
    (%gw-files-remove! (list "LPT1"))
    ())
```
---
```output
LPRINT "A";CHR$(13);"B";CHR$(10);"C"
Ok
LPRINT "D";CHR$(13);CHR$(10);"E"
Ok
LPRINT USING "##.#";3.14159
Ok
A<CR><LF>
B<LF>
C<CR><LF>
D<CR><LF>
E<CR><LF>
 3.1<CR><LF>
```

## WIDTH LPRINT

### lines broken at the printer's width, an item that will not fit on the next, 255 no end

```x
(do (%gw-files-remove! (list "LPT1"))
    (%gw-typed "WIDTH LPRINT 10\nLPRINT \"ABCDEFGHIJKLMNO\"\nLPRINT \"ABCDEFGH\";\"XYZ\"\nWIDTH \"lpt1:\",255\nLPRINT STRING$(85,\"A\")\nWIDTH LPRINT 0")
    (basic-term-out (%gw-file-shown "LPT1"))
    (%gw-files-remove! (list "LPT1"))
    ())
```
---
```output
WIDTH LPRINT 10
Ok
LPRINT "ABCDEFGHIJKLMNO"
Ok
LPRINT "ABCDEFGH";"XYZ"
Ok
WIDTH "lpt1:",255
Ok
LPRINT STRING$(85,"A")
Ok
WIDTH LPRINT 0
Illegal function call
Ok
ABCDEFGHIJ<CR><LF>
KLMNO<CR><LF>
ABCDEFGH<CR><LF>
XYZ<CR><LF>
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA<CR><LF>
```

## LLIST

### the program, or its lines in a range, listed to the printer

```x
(do (%gw-files-remove! (list "LPT1"))
    (%gw-typed "10 REM HI\n20 PRINT 1\nLLIST\nLLIST 20\nLLIST -10")
    (basic-term-out (%gw-file-shown "LPT1"))
    (%gw-files-remove! (list "LPT1"))
    ())
```
---
```output
10 REM HI
20 PRINT 1
LLIST
Ok
LLIST 20
Ok
LLIST -10
Ok
10 REM HI<CR><LF>
20 PRINT 1<CR><LF>
20 PRINT 1<CR><LF>
10 REM HI<CR><LF>
```

## errors

### LPOS takes a byte

```x
(do (%gw-typed "PRINT LPOS(256)\nPRINT LPOS(\"A\")")
    ())
```
---
```output
PRINT LPOS(256)
Illegal function call
Ok
PRINT LPOS("A")
Type mismatch
Ok
```
