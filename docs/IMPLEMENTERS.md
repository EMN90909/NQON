# Implementer's guide

1. Validate UTF-8; scan whitespace and nonnested comments.
2. Use maximal bare atoms and decode quoted strings; preserve source numeric lexemes.
3. Parse implicit/explicit objects and arrays recursively, accepting optional separators as specified.
4. Reject duplicate decoded keys, trailing input, overflow and unpaired surrogates.
5. Preserve the six data kinds; never coerce quoted literals.
6. Apply documented depth, input and memory limits; return explicit errors.
7. Run the examples and invalid corpus before shipping a new implementation.

The EBNF and ABNF in grammar/ describe one language, not different dialects. Lexical predicates and semantic validation in SPEC.md are required in addition to either formal grammar. The native Noqeri core is the reference implementation; other languages can implement it without the compiler. NQON is not JSON syntax, not a programming language and not a registered Internet standard.
