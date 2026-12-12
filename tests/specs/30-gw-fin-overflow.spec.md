# GW-BASIC: a number too big to read

FIN reads a number in the once-only overflow mode (MATH1.ASM's FN20 sets
$FLGOV to 1): the first overflow prints "Overflow" and the number goes on
as the largest of its kind; any after it are not told.  CRUNCH reads a
line's constants as the line is entered, so each tells then and not as
the line runs.  VAL and READ tell as they read; INPUT tells and asks again
(GWMAIN.ASM's OVCSTR check).  A double stored in a single rounds by $CSD
through $ROUNM, whose overflow goes on the same way.

## constants

### a constant too big goes on as the largest

```x
(%gw-typed "PRINT 1E40\nPRINT -1E39;2")
```
---
```output
PRINT 1E40
Overflow
 1.701412E+38 
Ok
PRINT -1E39;2
Overflow
-1.701412E+38  2 
Ok
```

### each constant tells as its line is entered, and not as it runs

```x
(%gw-typed "10 B=1E50:C=1E39\nLIST\nRUN\nPRINT B;C")
```
---
```output
10 B=1E50:C=1E39
Overflow
Overflow
LIST
10 B=1.701412E+38:C=1.701412E+38
Ok
RUN
Ok
PRINT B;C
 1.701412E+38  1.701412E+38 
Ok
```

### a double, and digits past the largest, told once

```x
(%gw-typed "PRINT 1D39\nPRINT 123456789012345678901234567890123456789012")
```
---
```output
PRINT 1D39
Overflow
 1.701411834604692D+38 
Ok
PRINT 123456789012345678901234567890123456789012
Overflow
 1.701411834604692D+38 
Ok
```

## reading as the program runs

### VAL and READ tell where they read, and go on

```x
(%gw-typed "10 DATA 1E40\n20 READ X:PRINT X;VAL(\"-1E40\")\nRUN")
```
---
```output
10 DATA 1E40
20 READ X:PRINT X;VAL("-1E40")
RUN
Overflow
 1.701412E+38 Overflow
-1.701412E+38 
Ok
```

### the error trap takes it

```x
(%gw-typed "10 ON ERROR GOTO 100\n20 X=VAL(\"1E40\"):PRINT \"ON\"\n30 END\n100 PRINT \"T\";ERR:RESUME NEXT\nRUN")
```
---
```output
10 ON ERROR GOTO 100
20 X=VAL("1E40"):PRINT "ON"
30 END
100 PRINT "T";ERR:RESUME NEXT
RUN
T 6 
ON
Ok
```

### INPUT tells and asks again

```x
(%gw-typed-input "10 INPUT A:PRINT A\nRUN" (list "1E40" "5"))
```
---
```output
10 INPUT A:PRINT A
RUN
? 1E40
Overflow
?Redo from start
? 5
 5 
Ok
```

## storing

### a double too big for a single goes on as the largest single

```x
(%gw-typed "B#=1.7014118D38:B=B#:PRINT B")
```
---
```output
B#=1.7014118D38:B=B#:PRINT B
Overflow
 1.701412E+38 
Ok
```
