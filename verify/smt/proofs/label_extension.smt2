; The extension rule accesses slots 2 and 3 only when present. Compare
; its short-circuit check to the pattern expressed as an exclusive end.
(set-logic QF_BV)
(declare-const length (_ BitVec 64))
(declare-const third (_ BitVec 21))
(declare-const fourth (_ BitVec 21))
(define-fun read-third () Bool (bvuge length (_ bv4 64)))
(define-fun read-fourth () Bool (and read-third (= third (_ bv45 21))))
(define-fun reject () Bool (and read-fourth (= fourth (_ bv45 21))))
(check-sat)
(assert (not (and
  (=> read-third (bvult (_ bv2 64) length))
  (=> read-fourth (bvult (_ bv3 64) length))
  (= reject (and (bvugt length (_ bv3 64)) (= third fourth) (= fourth (_ bv45 21)))))))
(check-sat)
