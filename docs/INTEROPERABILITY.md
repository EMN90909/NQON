# Interoperability

NQON and JSON use the same six value kinds, with explicit Unicode and number restrictions. The standalone specification is independent of the implementation language. A JavaScript, Python, Rust, C, Java or Go implementation can follow the EBNF and use the examples and negative fixtures. No bindings for these languages are shipped in this release.

| JSON | NQON |
| --- | --- |
| {"name":"Noqeri"} | name=Noqeri |
| {"enabled":true} | enabled=true |
| {"value":"true"} | value="true" |
| {"items":[1,2,3]} | items=[1 2 3] |
| {"server":{"port":8080}} | server { port=8080 } |

Keep strings quoted if they resemble reserved values or numbers, contain spaces, contain comment markers or are empty. Objects may be nested; arrays are ordered. A JSON root scalar or array uses the single-value API, not the object-document API.

NQON is not a subset of JSON and JSON is not generally valid NQON. Convert explicitly. NQONL is intended for record streams; NQSV is intended for tabular data. Noqeri's existing compiler project manifest tooling remains separate until an upstream integration is performed.
