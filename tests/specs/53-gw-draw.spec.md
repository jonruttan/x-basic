# GW-BASIC: DRAW

DRAW E as ADVGRP.ASM's DRAW runs it: the string read as MACLNG.ASM reads
one, each move a line from the last point in the current attribute, the
one the last graphics statement set (ATRBYT).  U D L R E F G H move N, 1
when not given, along an axis or both; B before a move draws nothing, N
leaves the last point.  S N scales a move by N/4, truncated; A 1 and 3
turn it a quarter, X times the mode's aspect and Y over it as fractions
of 256 (213 and 307 in SCREEN 1), A 2 and 3 negate it.  M X,Y moves to
X,Y, or by it with a sign before X.  C sets the attribute; X NAME; runs a
string variable, =NAME; is a variable's value.

## moves

### each direction from the last point PSET left, in PSET's attribute, with B and N

```x
(do (%gw-typed "10 SCREEN 1:PSET (2,2),1:DRAW \"R3D2BL1NU2H1\":PSET STEP (0,0),2\nRUN")
    (%gw-pixels-shown 1 1 6 5)
    ())
```
---
```output
10 SCREEN 1:PSET (2,2),1:DRAW "R3D2BL1NU2H1":PSET STEP (0,0),2
RUN
<ESC>[2J<ESC>[HOk
000000|
011110|
002110|
000110|
000000|
```

### a scale of 8 doubles each move, and each angle turns it

```x
(do (%gw-typed "10 SCREEN 1:DRAW \"BM10,10S8R2A1R2A2R1A3R1\"\nRUN")
    (%gw-pixels-shown 9 6 15 11)
    ())
```
---
```output
10 SCREEN 1:DRAW "BM10,10S8R2A1R2A2R1A3R1"
RUN
<ESC>[2J<ESC>[HOk
0000000|
0003330|
0003030|
0003030|
0333330|
0000000|
```

### a colour, a string variable run, and a relative M by a variable's value

```x
(do (%gw-typed "10 SCREEN 1:A$=\"R2\":N=3:DRAW \"BM1,1C2XA$;M+0,=N;\"\nRUN")
    (%gw-pixels-shown 0 0 4 5)
    ())
```
---
```output
10 SCREEN 1:A$="R2":N=3:DRAW "BM1,1C2XA$;M+0,=N;"
RUN
<ESC>[2J<ESC>[HOk
00000|
02220|
00020|
00020|
00020|
00000|
```

## errors

### text mode, an angle past 3 or not given, a scale past a byte, an unknown command, M with no Y, and a number

```x
(do (%gw-typed "DRAW \"R1\"\nSCREEN 1\nDRAW \"A4\"\nDRAW \"A\"\nDRAW \"S256\"\nDRAW \"Q\"\nDRAW \"M1\"\nDRAW 1")
    ())
```
---
```output
DRAW "R1"
Illegal function call
Ok
SCREEN 1
<ESC>[2J<ESC>[HOk
DRAW "A4"
Illegal function call
Ok
DRAW "A"
Illegal function call
Ok
DRAW "S256"
Illegal function call
Ok
DRAW "Q"
Illegal function call
Ok
DRAW "M1"
Illegal function call
Ok
DRAW 1
Type mismatch
Ok
```
