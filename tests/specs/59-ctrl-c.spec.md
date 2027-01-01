# Ctrl-C

Ctrl-C is looked for before each statement (NEWSTT's CHKINT; the 6502's
ISCNTC) and ends the run as a STOP there does (CNTCCN, STPEND): the line in
the message is the one the last statement was on, and CONT goes on with the
statement that had not begun.  The looks each test gives are what each look
finds, #f after the last: one for each statement, the line typed's too, and
more inside one that may run long.

## GW-BASIC

### a loop, and CONT

```x
(%basic-typed-broken gwbasic-dialect "10 N=N+1\n20 IF N<3 THEN 10\n30 PRINT N\nRUN\nPRINT N\nCONT" ()
  (list #f #f #f #t))
```
---
```output
10 N=N+1
20 IF N<3 THEN 10
30 PRINT N
RUN
Break in 20
Ok
PRINT N
 1 
Ok
CONT
 3 
Ok
```

### between two statements of a line

```x
(%basic-typed-broken gwbasic-dialect "10 PRINT \"A\";:PRINT \"B\"\nRUN\nCONT" () (list #f #f #t))
```
---
```output
10 PRINT "A";:PRINT "B"
RUN
A
Break in 10
Ok
CONT
B
Ok
```

### a line typed ends with no Break

```x
(%basic-typed-broken gwbasic-dialect "PRINT \"A\":PRINT \"B\"\nPRINT \"C\"" () (list #f #t))
```
---
```output
PRINT "A":PRINT "B"
A
Ok
PRINT "C"
C
Ok
```

### an ON ERROR line does not take it

```x
(%basic-typed-broken gwbasic-dialect "10 ON ERROR GOTO 30\n20 GOTO 20\n30 PRINT \"TRAP\"\nRUN" () (list #f #f #f #t))
```
---
```output
10 ON ERROR GOTO 30
20 GOTO 20
30 PRINT "TRAP"
RUN
Break in 20
Ok
```

### at INPUT, which CONT asks again

```x
(%basic-typed-broken gwbasic-dialect "10 INPUT \"NAME\";N$:PRINT N$\nRUN\nCONT" (list () "BOB") (list #f #f #t))
```
---
```output
10 INPUT "NAME";N$:PRINT N$
RUN
NAME? 
Break in 10
Ok
CONT
NAME? BOB
BOB
Ok
```

### in a LIST, after the lines already shown

```x
(%basic-typed-broken gwbasic-dialect "10 REM A\n20 REM B\nLIST" () (list #f #f #t))
```
---
```output
10 REM A
20 REM B
LIST
10 REM A
Ok
```

### a PAINT left, and begun again by CONT

```x
(%basic-typed-broken gwbasic-dialect "10 SCREEN 1:LINE (0,0)-(4,4),1,B:PAINT (2,2),2,1:PRINT POINT(2,1)\nRUN\nCONT" () (list #f #f #f #f #t))
```
---
```output
10 SCREEN 1:LINE (0,0)-(4,4),1,B:PAINT (2,2),2,1:PRINT POINT(2,1)
RUN
<ESC>[2J<ESC>[HBreak in 10
Ok
CONT
 2 
Ok
```

## The 6502

### a loop, and CONT

```x
(%basic-typed-broken m6502-dialect "10 N=N+1\n20 IF N<3 THEN 10\n30 PRINT N\nRUN\nCONT" () (list #f #f #f #t))
```
---
```output
10 N=N+1
20 IF N<3 THEN 10
30 PRINT N
RUN

BREAK IN  20
OK
CONT
 3 

OK
```

### a line typed says BREAK

```x
(%basic-typed-broken m6502-dialect "PRINT \"A\":PRINT \"B\"" () (list #f #t))
```
---
```output
PRINT "A":PRINT "B"
A

BREAK
OK
```

### a WAIT that waits

```x
(%basic-typed-broken m6502-dialect "10 POKE 900,0\n20 WAIT 900,1\nRUN" () (list #f #f #f #f #f #t))
```
---
```output
10 POKE 900,0
20 WAIT 900,1
RUN

BREAK IN  20
OK
```
