# GW-BASIC: PAINT

PAINT [STEP] (X,Y) [,[ATTR] [,BORDER]] as ADVGRP.ASM's PAINT runs it: the
row through the point painted right and left up to BORDER, then a queue
of the rows above and below each run, the row a run came from scanned
again where the run overhangs it by 2 or more.  A run with no pixel
changed queues nothing, so a row already in ATTR stops the fill.  BORDER
is ATTR when not given.  The point off the screen is ?FC (CHKRNG); the
last point is the point.

## fills

### a box filled to its border, and the last point the start

```x
(do (%gw-typed "10 SCREEN 1:LINE (2,2)-(8,6),1,B:PAINT (5,4),2,1:PSET STEP (0,0),3\nRUN")
    (%gw-pixels-shown 1 1 9 7)
    ())
```
---
```output
10 SCREEN 1:LINE (2,2)-(8,6),1,B:PAINT (5,4),2,1:PSET STEP (0,0),3
RUN
<ESC>[2J<ESC>[HOk
000000000|
011111110|
012222210|
012232210|
012222210|
011111110|
000000000|
```

### a U reached round its wall by the overhang, and a start on the border paints nothing

```x
(do (%gw-typed "10 SCREEN 1:LINE (0,0)-(8,6),,B:LINE (4,0)-(4,4):PAINT (2,1),2,3:PAINT (0,0),1,3\nRUN")
    (%gw-pixels-shown 0 0 8 6)
    ())
```
---
```output
10 SCREEN 1:LINE (0,0)-(8,6),,B:LINE (4,0)-(4,4):PAINT (2,1),2,3:PAINT (0,0),1,3
RUN
<ESC>[2J<ESC>[HOk
333333333|
322232223|
322232223|
322232223|
322232223|
322222223|
333333333|
```

### a row already in the fill's attribute stops it

```x
(do (%gw-typed "10 SCREEN 1:LINE (0,0)-(6,6),1,B:LINE (1,3)-(5,3),2:PAINT (3,1),2,1\nRUN")
    (%gw-pixels-shown 0 0 6 6)
    ())
```
---
```output
10 SCREEN 1:LINE (0,0)-(6,6),1,B:LINE (1,3)-(5,3),2:PAINT (3,1),2,1
RUN
<ESC>[2J<ESC>[HOk
1111111|
1222221|
1222221|
1222221|
1000001|
1000001|
1111111|
```

## errors

### text mode, a point off the screen, a border past a byte, and trailing commas

```x
(do (%gw-typed "PAINT (1,1)\nSCREEN 1\nPAINT (400,1)\nPAINT (1,1),1,256\nPAINT (1,1),1,\nPAINT (1,1),,,")
    ())
```
---
```output
PAINT (1,1)
Illegal function call
Ok
SCREEN 1
<ESC>[2J<ESC>[HOk
PAINT (400,1)
Illegal function call
Ok
PAINT (1,1),1,256
Illegal function call
Ok
PAINT (1,1),1,
Missing operand
Ok
PAINT (1,1),,,
Syntax error
Ok
```
