;; Generic ground input: atoms, empty expressions, several arities, nested
;; terms, and a compound predicate. Inner's arity 5 never occurs at top level.
bare
()
(Signal)
(R a b)
(R a c)
(S a b)
(Wrap (Inner a b c d))
(Wrap (Inner b b c d))
((Rel kind) a b)
