;; Exercise the real support module on four ground facts. Expected values
;; count clause assignments, including repeated use of the same fact.
(FACT (R a b))
(FACT (R a c))
(FACT (R d b))
(FACT (S a b))

;; Single-clause streaming: three R facts, and no Missing facts.
(expected-support 0 ((R (var 0) (var 1))) 3)
(expected-support 1 ((Missing (var 0))) 0)
;; Independent clauses use the existing exact i128 product: 4 * 4 * 4.
(expected-support 2 ((var 0) (var 1) (var 2)) 64)
;; A shared predicate gives 3^2 + 1^2 and 3^3 + 1^3 assignments.
(expected-support 3 (((var 0) (var 1) (var 2)) ((var 0) (var 3) (var 4))) 10)
(expected-support 4 (((var 0) (var 1) (var 2)) ((var 0) (var 3) (var 4)) ((var 0) (var 5) (var 6))) 28)
;; Shared subject in R: a has two facts, and d has one.
(expected-support 5 ((R (var 0) (var 1)) (R (var 0) (var 2))) 5)
(expected-support 6 ((R (var 0) (var 1)) (R (var 0) (var 2)) (R (var 0) (var 3))) 9)
;; Connected pair and triangle with no assignment must cache explicit zero.
(expected-support 7 ((R (var 0) (var 1)) (Missing (var 0) (var 2))) 0)
(expected-support 8 ((R (var 0) (var 1)) (R (var 1) (var 2)) (R (var 2) (var 0))) 0)
;; Shared R object gives 2^2 + 1^2 = 5; independent R clause gives 3.
(expected-support 9 ((R (var 0) (var 1)) (R (var 2) (var 1)) (R (var 3) (var 4))) 15)

(exec (fd c001 support-test-input)
  (, (expected-support $id $pattern $count))
  (O (+ (fd-work $id $pattern))))
(exec (fd c010 support-test-start)
  (, (DEF fd-count-fn $p $t))
  (O (+ (exec (fd c030 support-test-count) $p $t))))
