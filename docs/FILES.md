# Native file API

Import src/file.noqeri on a Noqeri target with fileOpen, fileRead, fileWrite and fileClose runtime support. All grammar handling stays in the pure Noqeri core.

- nqon_read_file(path, buffer): read all bytes, return length; -2 if too small, -6 I/O error. Does not validate.
- nqon_load_json(path, buffer, json): read then parse object document, return JSON byte count or negative error.
- nqon_write_file(path, data): validate before opening/truncating; return bytes written or negative error. Writes are not atomic; an I/O failure can leave a partial file. Use a temporary file and platform rename for transactional updates.
- Buffers must not overlap. The parser still applies its documented input limits.

See tests/file.noqeri. This optional file module is separate from the host-independent parser.
