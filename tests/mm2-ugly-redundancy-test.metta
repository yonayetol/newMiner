;; Direct test of the normal MM2 abstract-clause rules, independent of mining.
;; Run from newminer with the normal test runner:
;; ../Pattern-miner-mm2/scripts/run-tests.sh "$PWD/tests/mm2-ugly-redundancy-test.metta"
;; TEST-AUX src/common-utils/utils.metta
;; TEST-AUX src/freq/components/conjunction-expansion-triplet.metta
;; These 13 candidate shapes are the user's rejected Ugly examples. Support
;; labels are deliberately absent: redundancy depends on structure, not count.

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 3) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 3) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 3) (var 2))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) (var 2)) (Inheritance (var 3) (var 2))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) (var 3))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) (var 3))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) man) (Inheritance (var 2) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) man) (Inheritance (var 2) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) man)) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) man)) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) woman) (Inheritance (var 2) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) woman) (Inheritance (var 2) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) woman)) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) woman)) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) ugly) (Inheritance (var 2) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) ugly) (Inheritance (var 2) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) ugly)) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) ugly)) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) sodaDrinker) (Inheritance (var 2) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) sodaDrinker) (Inheritance (var 2) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) sodaDrinker)) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) sodaDrinker)) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) human) (Inheritance (var 2) (var 1))) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 0) human) (Inheritance (var 2) (var 1))) 3)

(ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) human)) 3)
;; TEST-ABSENT (ce-candidate-size 2 ((Inheritance (var 0) (var 1)) (Inheritance (var 2) (var 1)) (Inheritance (var 2) human)) 3)

(ce-candidate-size 2 ((Inheritance (var 0) man) (Inheritance (var 0) ugly) (Inheritance (var 0) sodaDrinker)) 3)
(EXPECTED-RESULT specific-properties-survive (ce-candidate-size 2 ((Inheritance (var 0) man) (Inheritance (var 0) ugly) (Inheritance (var 0) sodaDrinker)) 3))

(exec (freq f500 call-abstract-check)
  (, (DEF ce-schedule-abstract-check-fn $p $t))
  (O (+ (exec (freq f511 run-abstract-check) $p $t))))
