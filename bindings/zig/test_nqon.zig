// SPDX-License-Identifier: Apache-2.0
const std = @import("std");
const nqon = @import("nqon.zig");

test "project-latest" {
    const src = "name = demo\nversion = >\nprivate = true\npackages {\n    forge = \">\"\n}\nplatforms = [linux windows macos]\n";
    try nqon.validate(src);
    try std.testing.expectError(nqon.NqonError.Syntax, nqon.validate("a="));
}

pub fn main() !void {
    const src = "name = demo\nversion = >\nprivate = true\npackages {\n    forge = \">\"\n}\nplatforms = [linux windows macos]\n";
    try nqon.validate(src);
    std.debug.print("ZIG_BINDINGS_OK\n", .{});
}
