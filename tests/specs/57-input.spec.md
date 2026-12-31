# A source on the reader's input

A program is run from the reader's input stack (`basic-eval-input`, the
lang's `%repl-eval-input`): each line of the source is taken off the
descriptor and typed into the session's machine, as a line at the prompt
is, and none is held past its turn. `%basic-in` writes its text to a file
and runs it that way. The lines are not shown: no terminal typed them. The
session's machine is the first dialect's, the KIM's, and the cases share it
in order.

## lines

### a source answers no start-up question, and its lines are typed in order

```x
(%seq (%basic-in "10 PRINT 6*7\nRUN\n") ())
```
---
```output


 32767 BYTES FREE

KIM BASIC V1.1
COPYRIGHT 1978 MICROSOFT

OK
 42 

OK
```

### a later source goes on with the machine as the last left it

```x
(%seq (%basic-in "20 PRINT \"B\"\nRUN") ())
```
---
```output
 42 
B

OK
```

## a block of a larger source

### blocks under a closing fence share the machine, and the reader goes on past each

```x
(%seq
  (def %bi-doc
    (fn (self)
      (let ((l (Reader line)))
        (unless (Reader eof? l)
          (if (str=? l "~~~basic")
            (%seq (Reader with-fence "~~~" (fn (_) (Lang run-input "basic")))
                  (Reader line))
            (%seq (basic-term-out l) (basic-term-out "\n")))
          (self)))))
  (%basic-source "Title\n~~~basic\n10 A=5\n~~~\nBetween.\n~~~basic\n20 PRINT A+1\nRUN\n~~~\nEnd.\n"
    (fn (_) (%bi-doc)))
  ())
```
---
```output
Title
Between.
 6 

OK
End.
```
