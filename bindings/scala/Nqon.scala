// SPDX-License-Identifier: Apache-2.0
package nqon

import scala.collection.mutable

class NqonException(msg: String) extends RuntimeException(msg)

object Nqon {
  def parse(s: String): Map[String, Any] = {
    var i = 0
    val n = s.length
    def skip(): Unit = {
      while (i < n) {
        val c = s.charAt(i)
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') i += 1
        else if (c == '/' && i + 1 < n && s.charAt(i + 1) == '/') {
          i += 2; while (i < n && s.charAt(i) != '\n') i += 1
        } else return
      }
    }
    def parseStr(): String = {
      i += 1
      val sb = new StringBuilder
      while (i < n) {
        val c = s.charAt(i); i += 1
        if (c == '"') return sb.toString()
        if (c == '\\') { sb.append(s.charAt(i)); i += 1 }
        else sb.append(c)
      }
      throw new NqonException("unterminated string")
    }
    def parseKey(): String = {
      if (s.charAt(i) == '"') parseStr()
      else {
        val start = i
        while (i < n && (s.charAt(i).isLetterOrDigit || s.charAt(i) == '_' || s.charAt(i) == '-')) i += 1
        s.substring(start, i)
      }
    }
    def parseEntries(exp: Boolean): Map[String, Any] = {
      val m = mutable.LinkedHashMap[String, Any]()
      var loop = true
      while (loop) {
        skip()
        if (!exp && i >= n) loop = false
        else if (exp && i < n && s.charAt(i) == '}') { i += 1; loop = false }
        else {
          val k = parseKey(); skip()
          val v = if (s.charAt(i) == '=') { i += 1; parseVal() }
                  else if (s.charAt(i) == '{') { i += 1; parseEntries(true) }
                  else throw new NqonException("expected '=' or '{'")
          if (m.contains(k)) throw new NqonException("duplicate key")
          m(k) = v
          skip()
          if (i < n && s.charAt(i) == ',') i += 1
        }
      }
      m.toMap
    }
    def parseVal(): Any = {
      skip()
      s.charAt(i) match {
        case '"' => parseStr()
        case '{' => i += 1; parseEntries(true)
        case '[' =>
          i += 1
          val buf = mutable.ArrayBuffer[Any]()
          while ({ skip(); i < n && s.charAt(i) != ']' }) {
            buf += parseVal(); skip(); if (i < n && s.charAt(i) == ',') i += 1
          }
          i += 1; buf.toList
        case _ =>
          val start = i
          while (i < n && s.charAt(i) > ' ' && !",={}[]\"".contains(s.charAt(i))) i += 1
          s.substring(start, i) match {
            case "true" => true
            case "false" => false
            case "null" => null
            case tok => tok
          }
      }
    }
    skip()
    if (i < n && s.charAt(i) == '{') { i += 1; parseEntries(true) } else parseEntries(false)
  }
}
