// SPDX-License-Identifier: Apache-2.0
import java.nio.file.Path;
import java.util.*;

public final class NqonTest {
    @SuppressWarnings("unchecked")
    public static void main(String[] args) throws Exception {
        Map<String, Object> doc = Nqon.loadFile(Path.of("../../examples/project-latest.nqon"));
        if (!"demo".equals(doc.get("name")) || !">".equals(doc.get("version")) || !Boolean.TRUE.equals(doc.get("private"))) {
            throw new AssertionError("mismatch: " + doc);
        }
        Map<String, Object> pkgs = (Map<String, Object>) doc.get("packages");
        if (!">".equals(pkgs.get("forge"))) throw new AssertionError("forge mismatch");
        boolean dup = false;
        try { Nqon.parse("a=1 a=2"); } catch (Nqon.NqonException e) { dup = true; }
        if (!dup) throw new AssertionError("expected duplicate key error");
        System.out.println("JAVA_BINDINGS_OK");
    }
}
