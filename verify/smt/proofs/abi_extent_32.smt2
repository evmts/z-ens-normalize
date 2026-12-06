; zens_alloc and zens_dealloc on a matching pointer/length pair.
; The host may write length bytes and free even a zero-length request.
(set-logic QF_BV)
(declare-const length (_ BitVec 32))
(define-fun extent () (_ BitVec 32) (ite (bvugt length (_ bv1 32)) length (_ bv1 32)))
(define-fun freed () (_ BitVec 32) (ite (bvult length (_ bv1 32)) (_ bv1 32) length))
(check-sat)
(assert (not (and (= extent freed) (bvuge extent length) (bvugt extent (_ bv0 32))
                  (=> (bvugt length (_ bv0 32)) (= extent length)))))
(check-sat)
