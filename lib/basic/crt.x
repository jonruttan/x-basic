; # x-basic -- BASIC on x-lang
;
; ## lib/basic/crt.x -- the screen's characters and their attributes
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The text screen as GW-BASIC's screen driver keeps it, which is OEM code
; and not in the source: ROWS lines of COLS cells, each a byte and its
; attribute, the cursor, the cell the next byte goes in (CSRY, CSRX), and
; the attribute the next byte is written in.  A cell is held as its
; attribute times 256 plus its byte.  What the machine writes to the
; screen is written here as well as to the terminal: a byte from 32 goes
; in the cursor's cell and moves it on, a line feed moves it to the start
; of the next line and a carriage return to the start of its own, a
; backspace back a cell, and other control bytes leave it.  The cursor
; stays past the last column until the next byte, which goes at the start
; of the next line.  Past the last line the lines move up a line and the
; last is blanked.  A blank cell is a blank in the current attribute.

(module basic/crt)
(import x/type/list)
(import x/type/vector)
(import x/type/dict)
(import x/core/doors int+ int- int* int< int= int& int>> str-byte-ref str-byte-len)

; A blank line of C's cells in its current attribute
(def %crt-blank
  (fn (_ c) (Vector make (c get (lit cols)) (int+ (int* (c get (lit attr)) 256) 32))))

; A screen of ROWS lines of COLS blank cells in attribute ATTR, the cursor
; at its top left
(def crt-make
  (fn (_ rows cols attr)
    (let ((c (Dict make)))
      (c set! (lit rows) rows)
      (c set! (lit window) rows)
      (c set! (lit cols) cols)
      (c set! (lit attr) attr)
      (c set! (lit lines) (Vector make rows ()))
      (crt-clear! c)
      c)))

; Every cell of C blank, the cursor at the top left
(def crt-clear!
  (fn (_ c)
    (List for-each (fn (_ r) (Vector set! r (%crt-blank c) (c get (lit lines))))
      (List range 0 (c get (lit rows))))
    (crt-locate! c 0 0)))

; The cursor of C at ROW and COL, each from 0
(def crt-locate!
  (fn (_ c row col)
    (c set! (lit row) row)
    (c set! (lit col) col)))

; The attribute the next byte is written in, and it set to ATTR
(def crt-attr (fn (_ c) (c get (lit attr))))
(def crt-attr! (fn (_ c attr) (c set! (lit attr) attr)))

(def crt-rows (fn (_ c) (c get (lit rows))))
(def crt-cols (fn (_ c) (c get (lit cols))))
(def crt-row (fn (_ c) (c get (lit row))))
(def crt-col (fn (_ c) (c get (lit col))))

(def %crt-cell (fn (_ c row col) (Vector ref col (Vector ref row (c get (lit lines))))))

; The byte in the cell at ROW and COL, and its attribute
(def crt-at (fn (_ c row col) (int& (%crt-cell c row col) 255)))
(def crt-attr-at (fn (_ c row col) (int>> (%crt-cell c row col) 8)))

; How many of C's lines, from the top, text goes on and moves up in
; (WDOBOT); those under them stay
(def crt-window (fn (_ c) (c get (lit window))))
(def crt-window! (fn (_ c rows) (c set! (lit window) rows)))

; The cursor at the start of the next line, the window's lines moved up a
; line past its last (LFEEDX)
(def %crt-line-feed!
  (fn (_ c)
    (c set! (lit col) 0)
    (let ((lines (c get (lit lines))) (last (int- (c get (lit window)) 1)))
      (if (int< (c get (lit row)) last)
        (c set! (lit row) (int+ (c get (lit row)) 1))
        (do (List for-each (fn (_ r) (Vector set! r (Vector ref (int+ r 1) lines) lines)) (List range 0 last))
            (Vector set! last (%crt-blank c) lines)
            (c set! (lit row) last))))))

; Byte B written at the cursor
(def %crt-byte!
  (fn (_ c b)
    (match
      ((int= b 10) (%crt-line-feed! c))
      ((int= b 13) (c set! (lit col) 0))
      ((int= b 8) (unless (int= (c get (lit col)) 0) (c set! (lit col) (int- (c get (lit col)) 1))))
      ((int< b 32) ())
      (#t (do (unless (int< (c get (lit col)) (c get (lit cols))) (%crt-line-feed! c))
              (Vector set! (c get (lit col)) (int+ (int* (c get (lit attr)) 256) b)
                (Vector ref (c get (lit row)) (c get (lit lines))))
              (c set! (lit col) (int+ (c get (lit col)) 1)))))))

; TEXT's bytes written at the cursor
(def crt-write!
  (fn (_ c text)
    (List for-each (fn (_ i) (%crt-byte! c (str-byte-ref text i))) (List range 0 (str-byte-len text)))))

; Line ROW's bytes
(def crt-line-bytes
  (fn (_ c row) (List map (fn (_ cell) (int& cell 255)) (Vector ->list (Vector ref row (c get (lit lines)))))))

(provide basic/crt crt-make crt-window crt-window! crt-clear! crt-locate! crt-attr crt-attr! crt-rows crt-cols crt-row crt-col
  crt-at crt-attr-at crt-write! crt-line-bytes)
