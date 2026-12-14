# GW-BASIC: SYSTEM

SYSTEM closes every file (CLSALL) and leaves BASIC, as GIODSK.ASM runs
it; no `Ok` is printed. With anything after it, it returns to NEWSTT,
which finds the statement not ended: a syntax error. The harness types
no line after the one that ends the session. The files are in the
temporary directory, named for the suite's process.

## leaving

### SYSTEM typed ends the session: no Ok, no line after it

```x
(do (%gw-typed "PRINT 1\nSYSTEM\nPRINT 2")
    ())
```
---
```output
PRINT 1
 1 
Ok
SYSTEM
```

### SYSTEM in a program closes the files first: CLOSE's Control-Z is written

```x
(do (%gw-files-remove! (list "Y1"))
    (%gw-typed "10 OPEN \"O\",#1,\"Y1\"\n20 PRINT #1,\"HI\"\n30 SYSTEM\n40 PRINT \"NOT HERE\"\nRUN\nPRINT 2")
    (basic-term-out (%gw-file-shown "Y1"))
    (%gw-files-remove! (list "Y1"))
    ())
```
---
```output
10 OPEN "O",#1,"Y1"
20 PRINT #1,"HI"
30 SYSTEM
40 PRINT "NOT HERE"
RUN
HI<CR><LF>
<^Z>
```

### SYSTEM with something after it is a syntax error

```x
(do (%gw-typed "SYSTEM 1\nPRINT 2")
    ())
```
---
```output
SYSTEM 1
Syntax error
Ok
PRINT 2
 2 
Ok
```
