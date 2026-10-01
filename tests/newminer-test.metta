;; TEST-AUX ../../Pattern-miner-mm2/data/ugly-sodaDrinker.metta
;; TEST-AUX src/newminer.metta
;; TEST-STEPS 200000

(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 3)

;; Same public representation and support as conjunction expansion.
(EXPECTED-RESULT canonical-triple
  (expanded-conjunct 3
    ((Inheritance (var 0) ugly)
     (Inheritance (var 0) human)
     (Inheritance (var 0) sodaDrinker))
    4))

(run-newminer)

(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
