// SPDX-License-Identifier: Apache-2.0
package nqon

import java.nio.file.{Files, Paths}

object TestNqon {
  def main(args: Array[String]): Unit = {
    val text = new String(Files.readAllBytes(Paths.get("examples/project-latest.nqon")), "UTF-8")
    val doc = Nqon.parse(text)
    assert(doc("name") == "demo" && doc("version") == ">" && doc("private") == true)
    val pkgs = doc("packages").asInstanceOf[Map[String, Any]]
    assert(pkgs("forge") == ">")
    println("SCALA_BINDINGS_OK")
  }
}
