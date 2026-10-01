(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 2)

(Likes alice (Recipe tea (With soda)))
(Owns alice (Cup tea))
(Likes bob (Recipe tea (With soda)))
(Owns bob (Cup tea))

;; This seed uses an arbitrary head, nested n-ary terms, and one variable
;; shared between two clauses.  The generic pipeline must preserve all three.
(newminer-generic-seed nested
 ((Likes (var 0) (Recipe tea (With soda)))
  (Owns (var 0) (Cup tea))))

(run-newminer)

(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
