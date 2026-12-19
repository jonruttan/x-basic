# GW-BASIC: RENUM

RENUM NN,MM,INC numbers the lines from MM on, NN the first and INC
between them, as GWMAIN.ASM's RESEQ runs it; not given, they are 10, 0
and 10.  An increment of 0, a line before MM numbered NN or after, and a
number past 65529 are an Illegal function call, and nothing changes.
Each line number CRUNCH stored (LINCON, after GOTO, GOSUB, THEN, ELSE
and the like, a comma list included) changes with its line; one that is
not a line of the program prints Undefined line with the old numbers and
stays as it was.  The 0 of ON ERROR GOTO 0 is left alone.  The program
keeps its size, so the variables are kept.

## renumbering

### every line by 10, the line numbers in the program changed with them

```x
(do (%gw-typed "5 PRINT \"A\"\n7 GOTO 20\n20 GOSUB 30:END\n30 PRINT \"B\":RETURN\nRENUM\nLIST\nRUN")
    ())
```
---
```output
5 PRINT "A"
7 GOTO 20
20 GOSUB 30:END
30 PRINT "B":RETURN
RENUM
Ok
LIST
10 PRINT "A"
20 GOTO 30
30 GOSUB 40:END
40 PRINT "B":RETURN
Ok
RUN
A
B
Ok
```

### from a line on, with a start and an increment; a line not in the program stays

```x
(do (%gw-typed "10 ON ERROR GOTO 0\n20 GOTO 99\n30 IF X THEN 10 ELSE 20\n40 ON X GOTO 10,30\nRENUM 100,20,5\nLIST")
    ())
```
---
```output
10 ON ERROR GOTO 0
20 GOTO 99
30 IF X THEN 10 ELSE 20
40 ON X GOTO 10,30
RENUM 100,20,5
Undefined line 99 in 20
Ok
LIST
10 ON ERROR GOTO 0
100 GOTO 99
105 IF X THEN 10 ELSE 100
110 ON X GOTO 10,105
Ok
```

### Illegal function call and Syntax error leave the program; the variables are kept

```x
(do (%gw-typed "10 PRINT 1\n20 PRINT 2\n30 PRINT 3\nX=5\nRENUM 15,30\nRENUM 10,20,0\nRENUM 65000,10,300\nRENUM 10,20,\nRENUM 10,20,X\nLIST\nRENUM 1,1,1\nLIST\nPRINT X")
    ())
```
---
```output
10 PRINT 1
20 PRINT 2
30 PRINT 3
X=5
Ok
RENUM 15,30
Illegal function call
Ok
RENUM 10,20,0
Illegal function call
Ok
RENUM 65000,10,300
Illegal function call
Ok
RENUM 10,20,
Illegal function call
Ok
RENUM 10,20,X
Syntax error
Ok
LIST
10 PRINT 1
20 PRINT 2
30 PRINT 3
Ok
RENUM 1,1,1
Ok
LIST
1 PRINT 1
2 PRINT 2
3 PRINT 3
Ok
PRINT X
 5 
Ok
```
