(FACT (Likes alice tea))
(FACT (Likes bob tea))
(FACT (Nested alice (Recipe tea (With soda))))
(FACT (Nested bob (Recipe tea (With soda))))

(exec (newminer fact-count-probe)
  (, (FACT (Likes $who tea)))
  (O (count (fact-count-probe-result $count) $count $who)))

(exec (newminer nested-fact-count-probe)
  (, (FACT (Nested $who (Recipe $drink (With $ingredient)))) )
  (O (count (nested-fact-count-probe-result $count) $count $who)))
