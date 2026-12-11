GW-BASIC's DEF FN and FN (`lib/basic/parse.x`, `lib/basic/exec.x`) as
GWEVAL.ASM's DEF and FNDOER run them: parameters, none or more and of any
type, whose values FN keeps in a block of PRMSIZ bytes apart from the
variables while the formula runs; the function's own entry, its name's
first byte with the top bit on, among the variables.

## calls

### parameters of any type, and none

```x
(%gw-typed "10 DEF FNA(X,Y)=X*Y+1\n20 DEF FNS$(A$,N)=LEFT$(A$,N)+\"!\"\n30 DEF FNP=3.5\n40 PRINT FNA(3,4);FNS$(\"HELLO\",2);FNP*2\nRUN")
```
---
```output
10 DEF FNA(X,Y)=X*Y+1
20 DEF FNS$(A$,N)=LEFT$(A$,N)+"!"
30 DEF FNP=3.5
40 PRINT FNA(3,4);FNS$("HELLO",2);FNP*2
RUN
 13 HE! 7 
Ok
```

### a parameter is not its variable, and a function it calls does not see it

FNB reads the variable X, not FNA's parameter X, since the block FNB runs
with holds only Y.

```x
(%gw-typed "10 X=5\n20 DEF FNB(Y)=X+Y\n30 DEF FNA(X)=FNB(1)+X\n40 PRINT FNA(100);X\nRUN")
```
---
```output
10 X=5
20 DEF FNB(Y)=X+Y
30 DEF FNA(X)=FNB(1)+X
40 PRINT FNA(100);X
RUN
 106  5 
Ok
```

### an argument made its parameter's type, the answer the function's

```x
(%gw-typed "10 DEF FNI%(A%)=A%*2\n20 DEF FNH%(X)=X*1.3\n30 PRINT FNI%(2.6);FNH%(2)\nRUN")
```
---
```output
10 DEF FNI%(A%)=A%*2
20 DEF FNH%(X)=X*1.3
30 PRINT FNI%(2.6);FNH%(2)
RUN
 6  3 
Ok
```

## memory

### DEF makes the function's entry and each parameter's

A is made before FRE is read; FNAB's entry and X's are four bytes of
header and four of value each.

```x
(%gw-typed "10 A=FRE(0)\n20 DEF FNAB(X)=X\n30 PRINT A-FRE(0)\nRUN")
```
---
```output
10 A=FRE(0)
20 DEF FNAB(X)=X
30 PRINT A-FRE(0)
RUN
 16 
Ok
```

### FN makes the entry of a function with no DEF before it is Undefined

```x
(%gw-typed "10 A=FRE(0)\n20 B=FNQ(1)\nRUN\nPRINT A-FRE(0)")
```
---
```output
10 A=FRE(0)
20 B=FNQ(1)
RUN
Undefined user function in 20
Ok
PRINT A-FRE(0)
 16 
Ok
```

## errors

### arguments that do not end with the parameters, and a string for a number

```x
(%gw-typed "10 DEF FNA(X,Y)=X+Y\n20 PRINT FNA(1)\nRUN\n20 PRINT FNA(1,2,3)\nRUN\n20 PRINT FNA(\"A\",1)\nRUN")
```
---
```output
10 DEF FNA(X,Y)=X+Y
20 PRINT FNA(1)
RUN
Syntax error in 20
Ok
20 PRINT FNA(1)
20 PRINT FNA(1,2,3)
RUN
Syntax error in 20
Ok
20 PRINT FNA(1,2,3)
20 PRINT FNA("A",1)
RUN
Type mismatch in 20
Ok
```

### more parameters than the block holds

Each double parameter takes twelve bytes: eight fill 96 of the block's
100, and a ninth is an Illegal function call.

```x
(%gw-typed "10 DEF FNE(A#,B#,C#,D#,E#,F#,G#,H#)=A#+H#\n20 DEF FNN(A#,B#,C#,D#,E#,F#,G#,H#,I#)=1\n30 PRINT FNE(1,2,3,4,5,6,7,8)\n40 PRINT FNN(1,2,3,4,5,6,7,8,9)\nRUN")
```
---
```output
10 DEF FNE(A#,B#,C#,D#,E#,F#,G#,H#)=A#+H#
20 DEF FNN(A#,B#,C#,D#,E#,F#,G#,H#,I#)=1
30 PRINT FNE(1,2,3,4,5,6,7,8)
40 PRINT FNN(1,2,3,4,5,6,7,8,9)
RUN
 9 
Illegal function call in 40
Ok
```

### DEF typed at the prompt, and a formula with no = is the call's error

```x
(%gw-typed "DEF FNZ(X)=X\n10 DEF FNC(X) X\n20 PRINT \"AT\":PRINT FNC(1)\nRUN")
```
---
```output
DEF FNZ(X)=X
Illegal direct
Ok
10 DEF FNC(X) X
20 PRINT "AT":PRINT FNC(1)
RUN
AT
Syntax error in 20
Ok
20 PRINT "AT":PRINT FNC(1)
```
