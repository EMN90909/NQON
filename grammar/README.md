# Grammars

- nqon.ebnf: normative structural and lexical EBNF.
- nqon.abnf: equivalent UTF-8 byte-oriented ABNF with semantic predicates.
- SPEC.md: lexical precedence, Unicode, duplicate keys, number range and conformance requirements.

Neither grammar alone expresses semantic validation. The reference parser is handwritten recursive descent in Noqeri; no parser generator is required.
