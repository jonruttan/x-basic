# GW-BASIC: LINE

LINE [[STEP] (X1,Y1)] - [STEP] (X2,Y2) [,[ATTR] [,B[F]]] as GENGRP.ASM's
GLINE runs it: from the last point when the first is not given, the
second's STEP from the first.  A line is drawn from its end with the
smaller Y, a step each point along the axis that changes more and along
the other when the sum of its change, begun at half the larger, reaches
the larger (DOGRPH, LINLP3).  B draws the box with those corners, BF the
box filled.  Each end past an edge is taken to it (SCALXY).  The
attribute is the mode's highest when not given; the last point is the
second.  CLEAR puts the last point at the screen's middle (GRPRST).  The
pixels are shown a row each, an attribute a digit.

## lines

### a shallow line, then one from the last point that overwrites its end

```x
(do (%gw-typed "10 SCREEN 1:LINE (0,0)-(5,2):LINE -(5,5),1:PSET STEP (1,0),2\nRUN")
    (%gw-pixels-shown 0 0 6 5)
    ())
```
---
```output
10 SCREEN 1:LINE (0,0)-(5,2):LINE -(5,5),1:PSET STEP (1,0),2
RUN
<ESC>[2J<ESC>[HOk
3300000|
0033000|
0000310|
0000010|
0000010|
0000012|
```

### a line drawn right to left, either way round, and one clipped at the corner

```x
(do (%gw-typed "10 SCREEN 1:LINE (9,6)-(4,8):LINE (4,12)-(9,10),2:LINE (318,198)-(400,250),1\nRUN")
    (%gw-pixels-shown 4 6 9 12)
    (%gw-pixels-shown 317 198 319 199)
    ())
```
---
```output
10 SCREEN 1:LINE (9,6)-(4,8):LINE (4,12)-(9,10),2:LINE (318,198)-(400,250),1
RUN
<ESC>[2J<ESC>[HOk
000033|
003300|
330000|
000000|
000022|
002200|
220000|
010|
001|
```

## boxes

### a box to a STEP corner, and a filled box from its corners either way round

```x
(do (%gw-typed "10 SCREEN 1:LINE (1,1)-STEP (3,2),2,B:LINE (8,1)-(6,2),,BF\nRUN")
    (%gw-pixels-shown 0 0 9 4)
    ())
```
---
```output
10 SCREEN 1:LINE (1,1)-STEP (3,2),2,B:LINE (8,1)-(6,2),,BF
RUN
<ESC>[2J<ESC>[HOk
0000000000|
0222203330|
0200203330|
0222200000|
0000000000|
```

### the last point: the middle after CLEAR, the second corner after LINE

```x
(do (%gw-typed "10 SCREEN 1:PSET (5,5):CLEAR:PSET STEP (0,0),1\n20 LINE (0,0)-(10,10),,B:PSET STEP (1,1),2\n30 PRINT POINT(160,100);POINT(11,11)\nRUN")
    ())
```
---
```output
10 SCREEN 1:PSET (5,5):CLEAR:PSET STEP (0,0),1
20 LINE (0,0)-(10,10),,B:PSET STEP (1,1),2
30 PRINT POINT(160,100);POINT(11,11)
RUN
<ESC>[2J<ESC>[H 1  2 
Ok
```

## errors

### text mode, a missing -, a trailing comma, and what may follow the attribute

```x
(do (%gw-typed "LINE (0,0)-(1,1)\nLINE (0,0)(1,1)\nLINE (0,0)-(1,1),\nLINE (0,0)-(1,1),1,C\nLINE (0,0)-(1,1),1,B,2\nLINE (0,0)-(1,1),256")
    ())
```
---
```output
LINE (0,0)-(1,1)
Illegal function call
Ok
LINE (0,0)(1,1)
Syntax error
Ok
LINE (0,0)-(1,1),
Missing operand
Ok
LINE (0,0)-(1,1),1,C
Syntax error
Ok
LINE (0,0)-(1,1),1,B,2
Syntax error
Ok
LINE (0,0)-(1,1),256
Illegal function call
Ok
```
