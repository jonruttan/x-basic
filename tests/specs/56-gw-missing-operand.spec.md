# GW-BASIC: Missing operand

GWEVAL.ASM's EVAL is where a value is read, and a statement that ends
there, at the line's end, a : or an ELSE, is Missing operand, ERR 22.  A
mark that is missing is still Syntax error, as SYNCHR has it.  The 6502's
EVAL has only the syntax error.

## a value missing

### after a statement's word, an =, an operator, a comma, a ( and a sign

```x
(%gw-typed "POKE\nA=\nPRINT 1+\nPOKE 1,\nPRINT (\nPRINT -:PRINT 2\nA(\nPRINT SIN(\nIF 1 THEN A= ELSE PRINT 2")
```
---
```output
POKE
Missing operand
Ok
A=
Missing operand
Ok
PRINT 1+
Missing operand
Ok
POKE 1,
Missing operand
Ok
PRINT (
Missing operand
Ok
PRINT -:PRINT 2
Missing operand
Ok
A(
Missing operand
Ok
PRINT SIN(
Missing operand
Ok
IF 1 THEN A= ELSE PRINT 2
Missing operand
Ok
```

### a mark missing, or something else where the value starts

```x
(%gw-typed "POKE 1\nPRINT SIN\nPRINT (1\nPRINT ()\nPRINT 1+*2\nA")
```
---
```output
POKE 1
Syntax error
Ok
PRINT SIN
Syntax error
Ok
PRINT (1
Syntax error
Ok
PRINT ()
Syntax error
Ok
PRINT 1+*2
Syntax error
Ok
A
Syntax error
Ok
```

### in a program it is ERR 22, and its line is not put back to be corrected

ERREDT puts a line back for a syntax error only.

```x
(%gw-typed "10 ON ERROR GOTO 30\n20 A=\n30 PRINT ERR;ERL:ON ERROR GOTO 0\nRUN")
```
---
```output
10 ON ERROR GOTO 30
20 A=
30 PRINT ERR;ERL:ON ERROR GOTO 0
RUN
 22  20 
Missing operand in 20
Ok
```

### a DEF with no formula is the call's error

```x
(%gw-typed "10 DEF FNA(X)=\n20 PRINT \"AT\":PRINT FNA(1)\nRUN")
```
---
```output
10 DEF FNA(X)=
20 PRINT "AT":PRINT FNA(1)
RUN
AT
Missing operand in 20
Ok
```

## the 6502's

### the same statements are a syntax error

```x
(%basic-typed "A=\nPRINT 1+\nPOKE 1,")
```
---
```output
A=

?SN ERROR
OK
PRINT 1+

?SN ERROR
OK
POKE 1,

?SN ERROR
OK
```
