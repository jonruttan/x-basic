# GW-BASIC: TRON and TROFF

TRON sets the trace flag and TROFF clears it, as BIMISC.ASM runs them.
While it is set, NEWSTT prints each program line's number in brackets as
the line begins (GONE4): a run onto the line or a jump to it.  A return
to the middle of a line, as RETURN, NEXT or the statement after TRON
give, prints none, and a typed line has no number to print.  NEW and
LOAD clear the flag, as SCRTCH calls TOFF; RUN keeps it.  With anything
after the word, NEWSTT finds the statement not ended: a syntax error.
The files are in the temporary directory, named for the suite's process.

## the trace

### each line begun prints its number; NEXT and RETURN back into a line print none

```x
(do (%gw-typed "10 PRINT \"A\";\n20 GOTO 40\n30 PRINT \"B\"\n40 FOR I=1 TO 2:PRINT I;:NEXT:GOSUB 70:PRINT \"C\"\n50 END\n70 RETURN\nTRON\nRUN\nTROFF\nRUN")
    ())
```
---
```output
10 PRINT "A";
20 GOTO 40
30 PRINT "B"
40 FOR I=1 TO 2:PRINT I;:NEXT:GOSUB 70:PRINT "C"
50 END
70 RETURN
TRON
Ok
RUN
[10]A[20][40] 1  2 [70]C
[50]
Ok
TROFF
Ok
RUN
A 1  2 C
Ok
```

### TRON in a program traces from the next line; RUN keeps it, NEW and LOAD end it

```x
(do (%gw-files-remove! (list "T1.BAS"))
    (%gw-typed "10 TRON:PRINT 5\n20 PRINT 6\nRUN\nRUN\nSAVE \"T1\"\nLOAD \"T1\"\nRUN\nTRON\nNEW\n10 PRINT 7\nRUN")
    (%gw-files-remove! (list "T1.BAS"))
    ())
```
---
```output
10 TRON:PRINT 5
20 PRINT 6
RUN
 5 
[20] 6 
Ok
RUN
[10] 5 
[20] 6 
Ok
SAVE "T1"
Ok
LOAD "T1"
Ok
RUN
 5 
[20] 6 
Ok
TRON
Ok
NEW
Ok
10 PRINT 7
RUN
 7 
Ok
```

### TRON or TROFF with something after it is a syntax error

```x
(do (%gw-typed "TRON 1\nTROFF X\nPRINT 2")
    ())
```
---
```output
TRON 1
Syntax error
Ok
TROFF X
Syntax error
Ok
PRINT 2
 2 
Ok
```
