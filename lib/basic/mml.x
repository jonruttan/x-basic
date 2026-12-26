; # x-basic -- BASIC on x-lang
;
; ## lib/basic/mml.x -- the macro language PLAY and DRAW read
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A string of commands read as MACLNG.ASM reads one, a byte at a time:
; blanks are passed over and a byte from 96 has 32 taken off it (FETCHR).
; Each command is a byte the table names; one the table does not is ?FC.
; A command that takes a number reads one after it when one follows, 1
; when the string ends or a letter follows (MISCMD).  A number is its
; digits, up to a comma, which is left, a semicolon, which is passed
; over, or any other byte, which is left (VALSC2); ?FC past 65535.  A +
; before it is passed over, a - negates it, and =NAME; is the variable
; NAME's value (VALSC3, VARGET).  X NAME; reads the string variable NAME
; as commands, then goes on after it (MCLXEQ).

(module basic/mml)
(import x/type/list)
(import x/type/dict)
(import x/type/err)
(import x/core/doors int+ int- int* int< int= int& str-byte-ref str-byte-len)

(def %mml-fail (fn (_) (Err raise (lit basic) "FC")))

; The reader of BYTES: NUMBER and STRING give a variable's value from its
; name's bytes, an integer and a string's bytes
(def %mml-reader
  (fn (_ bytes number string)
    (let ((st (Dict make)))
      (st set! (lit bytes) bytes)
      (st set! (lit stack) ())
      (st set! (lit last) ())
      (st set! (lit number) number)
      (st set! (lit string) string)
      st)))

; The next byte, nil at the string's end (FETCHR)
(def mml-fetch
  (fn (self st)
    (let ((bytes (st get (lit bytes))))
      (if (null? bytes) ()
        (let ((b (first bytes)))
          (st set! (lit bytes) (rest bytes))
          (st set! (lit last) b)
          (match
            ((int= b 32) (self st))
            ((int< b 96) b)
            (#t (int- b 32))))))))

; The next byte, ?FC at the string's end (FETCHZ)
(def mml-fetchz (fn (_ st) (let ((b (mml-fetch st))) (if (null? b) (%mml-fail) b))))

; The last byte read put back (DECFET)
(def mml-back! (fn (_ st) (st set! (lit bytes) (pair (st get (lit last)) (st get (lit bytes))))))

(def %mml-digit? (fn (_ b) (and (not (int< b 48)) (int< b 58))))

; The number whose first byte is B (VALSC2)
(def mml-number
  (fn (_ st b)
    (let ((go (fn (self b n)
                (match
                  ((int= b 44) (do (mml-back! st) n))
                  ((int= b 59) n)
                  ((not (%mml-digit? b)) (do (mml-back! st) n))
                  (#t (let ((n (int+ (int* n 10) (int- b 48))))
                        (when (int< 65535 n) (%mml-fail))
                        (let ((next (mml-fetch st))) (if (null? next) n (self next n)))))))))
      (go b 0))))

; A variable's name, its bytes up to a semicolon, first a letter, no more
; than 40 (SCNVAR)
(def %mml-name
  (fn (_ st)
    (let ((b (mml-fetchz st)))
      (unless (and (not (int< b 65)) (int< b 91)) (%mml-fail))
      (let ((go (fn (self b k acc)
                  (if (int= b 59) (List reverse acc)
                    (if (int= k 1) (%mml-fail)
                      (self (mml-fetchz st) (int- k 1) (pair b acc)))))))
        (go b 40 ())))))

; The value whose first byte is B, as 16 bits (VALSC3)
(def %mml-value
  (fn (self st b)
    (match
      ((int= b 61) (int& ((st get (lit number)) (%mml-name st)) 65535))
      ((int= b 43) (self st (mml-fetchz st)))
      ((int= b 45) (int& (int- 65536 (self st (mml-fetchz st))) 65535))
      (#t (mml-number st b)))))

; The next value (VALSCN)
(def mml-scan (fn (_ st) (%mml-value st (mml-fetchz st))))

; X NAME;: the string variable NAME's bytes read next, then the rest of
; this string (MCLXEQ)
(def mml-execute!
  (fn (_ st c n given)
    (let ((bytes ((st get (lit string)) (%mml-name st))))
      (st set! (lit stack) (pair (st get (lit bytes)) (st get (lit stack))))
      (st set! (lit bytes) bytes))))

; BYTES run as commands, TABLE's: each entry (BYTE ARG? . RUN), RUN called
; with the reader, the byte, the number and whether one was given
(def mml-run
  (fn (_ bytes table number string)
    (let ((st (%mml-reader bytes number string)))
      (let ((go (fn (self)
                  (let ((c (mml-fetch st)))
                    (if (null? c)
                      (let ((stack (st get (lit stack))))
                        (unless (null? stack)
                          (st set! (lit bytes) (first stack))
                          (st set! (lit stack) (rest stack))
                          (self)))
                      (let ((entry (List find (fn (_ e) (int= (first e) c)) table)))
                        (when (null? entry) (%mml-fail))
                        (let ((run (rest (rest entry))))
                          (if (not (List second entry)) (run st c 1 #f)
                            (let ((b (mml-fetch st)))
                              (match
                                ((null? b) (run st c 1 #f))
                                ((and (not (int< b 65)) (int< b 91)) (do (mml-back! st) (run st c 1 #f)))
                                (#t (run st c (%mml-value st b) #t))))))
                        (self)))))))
        (go)))))

(provide basic/mml mml-run mml-fetch mml-fetchz mml-back! mml-number mml-execute! mml-scan)
