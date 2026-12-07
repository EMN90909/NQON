# Contributing

Read SPEC.md and grammar/nqon.ebnf before changing syntax. Keep parser and writer in Noqeri; generated C may be used for compilation tests but must not become the reference source. Add native tests for accepted and rejected inputs, including conversion round trips. Update examples and specification together for semantic changes.

Run all suites in the README at O0 and O3. Submit changes under Apache-2.0. Do not claim a new grammar feature until it is specified and covered by tests.
