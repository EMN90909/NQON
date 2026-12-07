// SPDX-License-Identifier: Apache-2.0
#include "nqon.hpp"
#include <cassert>
#include <iostream>

int main() {
    auto doc = nqon::load_file("examples/project-latest.nqon");
    assert(doc.at("name").as_string() == "demo");
    assert(doc.at("version").as_string() == ">");
    assert(doc.at("private").as_bool() == true);
    assert(doc.at("packages").at("forge").as_string() == ">");
    assert(doc.at("platforms").at(1).as_string() == "windows");

    bool dup_caught = false;
    try { nqon::parse("a=1 a=2"); } catch (const nqon::Error&) { dup_caught = true; }
    assert(dup_caught);

    assert(nqon::to_json(nqon::parse("a=1 b=[true null]")).find("\"b\":[true,null]") != std::string::npos);
    std::cout << "CPP_BINDINGS_OK\n";
    return 0;
}
