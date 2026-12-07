# Parser security and limits

NQON is data, never code. Do not execute embedded text, expand environment variables, or fetch URLs from untrusted input implicitly. Duplicate decoded keys are rejected to avoid last-write-wins ambiguity. Unicode is validated and lone escaped surrogates are rejected.

The reference implementation caps input at 1 MiB, recursive value depth at 32 and simultaneous active object keys at 1024. Duplicate-key comparisons are quadratic per object. Callers should also cap output and token table sizes, treat any negative return as failure and discard partial output. Inputs, outputs and scratch slices must not alias. The tree parser does not allocate heap memory; token table size is caller-controlled.

Numbers with finite binary64 rounding are admitted and their decimal spelling preserved. Downstream consumers must enforce their own exact-integer, decimal and range requirements. No cryptographic canonicalization or security audit is claimed.
