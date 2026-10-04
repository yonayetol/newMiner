(INPUT MIN-SUPPORT 2)
(INPUT MAX-SIZE 2)

(Likes alice (Recipe tea (With soda)))
(Owns alice (Cup tea))
(Likes bob (Recipe tea (With soda)))
(Owns bob (Cup tea))
(database fixed-regulation GTRD)
(regulates (gene a) (gene b))
(regulates (gene c) (gene d))
(Likes alice tea)
(Likes bob tea)
(Envelope (Payload alice))
(Envelope (Payload bob))
(Payload alice)
(Payload bob)
(Inheritance alice pet)
(Inheritance cat bob)
(Inheritance alice bob)
(Inheritance carol pet)
(Inheritance cat dave)
(Inheritance carol dave)

;; This seed uses an arbitrary head, nested n-ary terms, and one variable
;; shared between two clauses.  The generic pipeline must preserve all three.
(newminer-generic-seed nested
 ((Likes (var 0) (Recipe tea (With soda)))
  (Owns (var 0) (Cup tea))))
(newminer-generic-seed constant ((database fixed-regulation GTRD) (regulates (gene (var 0)) (gene (var 1)))))
(newminer-generic-seed duplicate ((Likes (var 0) tea) (Likes (var 0) tea)))
(newminer-generic-seed subtree ((Envelope (Payload (var 0))) (Payload (var 0))))
(newminer-generic-seed abstract ((Inheritance (var 0) pet) (Inheritance cat (var 1)) (Inheritance (var 0) (var 1))))

(run-newminer)

(exec (newminer n000 call-newminer)
  (, (run-newminer)
     (DEF newminer-fn $source $sink))
  (O (+ (exec (newminer n001 run-newminer) $source $sink))))
