# GW-BASIC: DELETE

DELETE removes a range of lines, as GWLIST.ASM runs it.  The range is
scanned as LIST's is (SCNLIN): N, N-M, -M or N-; a start not given is 0
and an end not given is 65530.  The end must be a line of the program
(FNDLIN) and the start no later than it, or it is an Illegal function
call, so DELETE alone and N- are one.  Ok is printed before the lines
go; then FINI fixes the links, clears the variables (RUNC) and goes on
to MAIN, which prints no Ok.  In a program nothing runs after it.

## deleting

### a range, a line and everything up to a line

```x
(do (%gw-typed "10 PRINT 1\n20 PRINT 2\n30 PRINT 3\n40 PRINT 4\n50 PRINT 5\n60 PRINT 6\nDELETE 20-30\nLIST\nDELETE 50\nLIST\nDELETE -40\nLIST")
    ())
```
---
```output
10 PRINT 1
20 PRINT 2
30 PRINT 3
40 PRINT 4
50 PRINT 5
60 PRINT 6
DELETE 20-30
Ok
LIST
10 PRINT 1
40 PRINT 4
50 PRINT 5
60 PRINT 6
Ok
DELETE 50
Ok
LIST
10 PRINT 1
40 PRINT 4
60 PRINT 6
Ok
DELETE -40
Ok
LIST
60 PRINT 6
Ok
```

### an end that is not a line, an end before the start, and no end: Illegal function call

```x
(do (%gw-typed "10 PRINT 1\n20 PRINT 2\n30 PRINT 3\nDELETE 25\nDELETE 10-25\nDELETE 30-10\nDELETE 10-\nDELETE\nDELETE 15-20\nLIST")
    ())
```
---
```output
10 PRINT 1
20 PRINT 2
30 PRINT 3
DELETE 25
Illegal function call
Ok
DELETE 10-25
Illegal function call
Ok
DELETE 30-10
Illegal function call
Ok
DELETE 10-
Illegal function call
Ok
DELETE
Illegal function call
Ok
DELETE 15-20
Ok
LIST
10 PRINT 1
30 PRINT 3
Ok
```

### in a program it ends the run with its own Ok; the variables are cleared

```x
(do (%gw-typed "10 PRINT \"A\"\n20 DELETE 30\n30 PRINT \"B\"\n40 PRINT \"C\"\nRUN\nLIST\nX=7\nDELETE 40\nPRINT X")
    ())
```
---
```output
10 PRINT "A"
20 DELETE 30
30 PRINT "B"
40 PRINT "C"
RUN
A
Ok
LIST
10 PRINT "A"
20 DELETE 30
40 PRINT "C"
Ok
X=7
Ok
DELETE 40
Ok
PRINT X
 0 
Ok
```
