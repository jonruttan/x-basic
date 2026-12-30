# GW-BASIC: the graphics GET and PUT

GET (X1,Y1)-(X2,Y2),ARRAY and PUT (X,Y),ARRAY [,ACTION] as ADVGRP.ASM's
GPUTG runs them.  GET writes the box into the array's bytes: the width in
bits, the rows, a word each, then each row's pixels from a byte's high
bits down, filled to a byte.  PUT puts them back from (X,Y) by OR, AND,
PRESET, PSET or XOR, XOR when not given.  An array too small, one that is
not there, or a pixel off the screen is ?FC.  A @ before the first point
is passed over (SCAN1).

## GET

### five pixels by two in SCREEN 1, just filling four integers

Row 0 is 1 2 3 0 0, the bytes 108 and 0; row 1 is 0 0 0 0 1, 0 and 64.

```x
(do (%gw-typed "10 SCREEN 1:DIM A%(3)\n20 PSET (0,0),1:PSET (1,0),2:PSET (2,0),3:PSET (4,1),1\n30 GET (0,0)-(4,1),A%:PRINT A%(0);A%(1);A%(2);A%(3)\nRUN")
    ())
```
---
```output
10 SCREEN 1:DIM A%(3)
20 PSET (0,0),1:PSET (1,0),2:PSET (2,0),3:PSET (4,1),1
30 GET (0,0)-(4,1),A%:PRINT A%(0);A%(1);A%(2);A%(3)
RUN
<ESC>[2J<ESC>[H 10  2  108  16384 
Ok
```

### ten pixels in SCREEN 2, a bit each, from the last point

Pixels 0 and 9 are the bytes 128 and 64.

```x
(do (%gw-typed "10 SCREEN 2:DIM A%(2):PSET (9,0):PSET (0,0)\n20 GET @-STEP (9,0),A%:PRINT A%(0);A%(1);A%(2)\nRUN")
    ())
```
---
```output
10 SCREEN 2:DIM A%(2):PSET (9,0):PSET (0,0)
20 GET @-STEP (9,0),A%:PRINT A%(0);A%(1);A%(2)
RUN
<ESC>[2J<ESC>[H 10  1  16512 
Ok
```

## PUT

### PSET, XOR when no action is given, and XOR twice, which leaves nothing

```x
(do (%gw-typed "10 SCREEN 1:DIM A%(3)\n20 PSET (0,0),1:PSET (1,0),2:PSET (2,0),3:PSET (4,1),1:GET (0,0)-(4,1),A%\n30 PUT (10,0),A%,PSET:PUT @(10,3),A%:PUT (10,6),A%:PUT (10,6),A%\nRUN")
    (%gw-pixels-shown 9 0 15 7)
    ())
```
---
```output
10 SCREEN 1:DIM A%(3)
20 PSET (0,0),1:PSET (1,0),2:PSET (2,0),3:PSET (4,1),1:GET (0,0)-(4,1),A%
30 PUT (10,0),A%,PSET:PUT @(10,3),A%:PUT (10,6),A%:PUT (10,6),A%
RUN
<ESC>[2J<ESC>[HOk
0123000|
0000010|
0000000|
0123000|
0000010|
0000000|
0000000|
0000000|
```

### each action, 0 1 2 3 put on rows of 2, and the last point PUT's

```x
(do (%gw-typed "10 SCREEN 1:DIM A(1):PSET (1,0),1:PSET (2,0),2:PSET (3,0),3\n20 GET (3,0)-(0,0),A:LINE (0,2)-(3,6),2,BF\n30 PUT (0,2),A,OR:PUT (0,3),A,AND:PUT (0,4),A,PRESET\n40 PUT (0,5),A,PSET:PUT (0,6),A,XOR:PSET STEP (5,0),1\nRUN")
    (%gw-pixels-shown 0 2 5 6)
    ())
```
---
```output
10 SCREEN 1:DIM A(1):PSET (1,0),1:PSET (2,0),2:PSET (3,0),3
20 GET (3,0)-(0,0),A:LINE (0,2)-(3,6),2,BF
30 PUT (0,2),A,OR:PUT (0,3),A,AND:PUT (0,4),A,PRESET
40 PUT (0,5),A,PSET:PUT (0,6),A,XOR:PSET STEP (5,0),1
RUN
<ESC>[2J<ESC>[HOk
232300|
002200|
321000|
012300|
230101|
```

### a @ before the first point of LINE, PAINT and CIRCLE

```x
(do (%gw-typed "10 SCREEN 1:LINE @(0,0)-(4,4),1,B:PAINT @(2,2),2,1:CIRCLE @(2,2),0,3\nRUN")
    (%gw-pixels-shown 0 0 4 4)
    ())
```
---
```output
10 SCREEN 1:LINE @(0,0)-(4,4),1,B:PAINT @(2,2),2,1:CIRCLE @(2,2),0,3
RUN
<ESC>[2J<ESC>[HOk
11111|
12221|
12321|
12221|
11111|
```

## errors

### text mode, a small, missing, string or empty array, the screen's edge, and no such action

```x
(do (%gw-typed "DIM A%(1),B%(9),S$(9)\nGET (0,0)-(1,1),A%\nSCREEN 1\nGET (0,0)-(4,1),A%\nGET (0,0)-(1,1),C%\nGET (0,0)-(1,1),S$\nPUT (0,0),B%\nGET (0,0)-(320,0),B%\nGET (0,0)-(3,0),B%\nPUT (317,0),B%\nPUT (0,0),B%,B")
    ())
```
---
```output
DIM A%(1),B%(9),S$(9)
Ok
GET (0,0)-(1,1),A%
Illegal function call
Ok
SCREEN 1
<ESC>[2J<ESC>[HOk
GET (0,0)-(4,1),A%
Illegal function call
Ok
GET (0,0)-(1,1),C%
Illegal function call
Ok
GET (0,0)-(1,1),S$
Type mismatch
Ok
PUT (0,0),B%
Illegal function call
Ok
GET (0,0)-(320,0),B%
Illegal function call
Ok
GET (0,0)-(3,0),B%
Ok
PUT (317,0),B%
Illegal function call
Ok
PUT (0,0),B%,B
Syntax error
Ok
```
