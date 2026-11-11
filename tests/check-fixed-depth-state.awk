# Check test-owned raw states, or final conjunctions with output_only=1.
# This tiny parser handles the unquoted regression fixture atoms.
function fail(message) {
    print FILENAME ":" FNR ": " message > "/dev/stderr"
    failed = 1
    exit 1
}
function parse(    node, item) {
    node = ++nodes
    if (tokens[position] != "(") {
        value[node] = tokens[position++]
        return node
    }
    position++
    expression[node] = 1
    while (position <= token_count && tokens[position] != ")") {
        item = parse()
        children[node, ++arity[node]] = item
    }
    if (tokens[position++] != ")") fail("unbalanced test expression")
    return node
}
function marker(node) {
    return expression[node] && arity[node] == 2 && value[children[node, 1]] == "var"
}
function contains_variable(node,    i) {
    if (marker(node)) return 1
    for (i = 1; i <= arity[node]; i++)
        if (contains_variable(children[node, i])) return 1
    return 0
}
function grounded_heads(node,    i, head) {
    # Unexpanded slots remain legal variables; they are not expression heads.
    if (!expression[node] || marker(node) || !arity[node]) return
    head = children[node, 1]
    if (contains_variable(head)) fail("non-ground expression head in grounded mode: " $0)
    for (i = 1; i <= arity[node]; i++) grounded_heads(children[node, i])
}
(output_only && /^\(expanded-conjunct /) || (!output_only && /^\(fd-seen /) {
    delete tokens
    delete value
    delete expression
    delete children
    delete arity
    line = $0
    gsub(/\(/, " ( ", line)
    gsub(/\)/, " ) ", line)
    sub(/^ +/, "", line)
    sub(/ +$/, "", line)
    token_count = split(line, tokens, / +/)
    position = 1
    nodes = 0
    record = parse()
    if (!output_only) {
        depth = value[children[record, 2]] + 0
        if (depth > cap) fail("state exceeds depth ceiling " cap ": " $0)
        if (depth > maximum) maximum = depth
        states++
    }
    if (grounded) {
        pattern = children[record, 3]
        for (clause = 1; clause <= arity[pattern]; clause++)
            grounded_heads(children[pattern, clause])
    }
}
output_only && !/^\(expanded-conjunct / { fail("unexpected record in conjunction output") }
END {
    if (failed) exit 1
    if (!output_only) {
        if (!states) fail("no evaluated search states")
        if (maximum > cap) fail("test fixture exceeded depth ceiling " cap)
    }
}
