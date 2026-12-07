# frozen_string_literal: true
# SPDX-License-Identifier: Apache-2.0
require 'json'

module NQON
  class ParseError < StandardError; end

  class Parser
    NUMBER_RX = /\A-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?\z/.freeze

    def initialize(text)
      @s = text
      @n = text.length
      @i = 0
      @depth = 0
    end

    def parse
      skip_trivia
      res = (@i < @n && @s[@i] == '{') ? parse_object(true) : parse_entries(false)
      skip_trivia
      raise ParseError, 'trailing input' if @i != @n
      res
    end

    private

    def bare_stop?(c, nxt)
      o = c.ord
      return true if o <= 0x20 || o == 0x7f
      return true if ['"', '\\', ',', '=', '{', '}', '[', ']'].include?(c)
      c == '/' && (nxt == '/' || nxt == '*')
    end

    def skip_trivia
      while @i < @n
        c = @s[@i]
        if [' ', "\t", "\n", "\r", "\v", "\f"].include?(c)
          @i += 1
          next
        end
        if c == '/' && @i + 1 < @n
          nxt = @s[@i + 1]
          if nxt == '/'
            @i += 2
            @i += 1 while @i < @n && @s[@i] != "\n"
            next
          elsif nxt == '*'
            @i += 2
            closed = false
            while @i + 1 < @n
              if @s[@i] == '*' && @s[@i + 1] == '/'
                @i += 2
                closed = true
                break
              end
              @i += 1
            end
            raise ParseError, 'unterminated block comment' unless closed
            next
          end
        end
        break
      end
    end

    def parse_string
      @i += 1
      out = +''
      while @i < @n
        c = @s[@i]
        @i += 1
        return out if c == '"'
        raise ParseError, 'control char' if c.ord < 0x20
        if c == '\\'
          raise ParseError, 'unterminated escape' if @i >= @n
          e = @s[@i]
          @i += 1
          case e
          when '"' then out << '"'
          when '\\' then out << '\\'
          when '/' then out << '/'
          when 'b' then out << "\b"
          when 'f' then out << "\f"
          when 'n' then out << "\n"
          when 'r' then out << "\r"
          when 't' then out << "\t"
          when 'u'
            raise ParseError, 'incomplete \\u' if @i + 4 > @n
            out << @s[@i, 4].to_i(16).chr('UTF-8')
            @i += 4
          else
            raise ParseError, "invalid escape \\#{e}"
          end
        else
          out << c
        end
      end
      raise ParseError, 'unterminated string'
    end

    def parse_key
      return parse_string if @s[@i] == '"'
      start = @i
      raise ParseError, 'expected key' unless @s[@i].match?(/[A-Za-z_]/)
      @i += 1
      @i += 1 while @i < @n && @s[@i].match?(/[A-Za-z0-9_-]/)
      @s[start...@i]
    end

    def parse_object(exp)
      @i += 1 if exp
      parse_entries(exp)
    end

    def parse_entries(exp)
      @depth += 1
      raise ParseError, 'max depth' if @depth > 32
      out = {}
      loop do
        skip_trivia
        break if !exp && @i >= @n
        if exp && @i < @n && @s[@i] == '}'
          @i += 1
          break
        end
        raise ParseError, "expected '}'" if @i >= @n
        k = parse_key
        skip_trivia
        raise ParseError, "expected '=' or '{'" if @i >= @n
        v = if @s[@i] == '='
              @i += 1
              parse_value
            elsif @s[@i] == '{'
              parse_object(true)
            else
              raise ParseError, "expected '=' or '{'"
            end
        raise ParseError, "duplicate key #{k}" if out.key?(k)
        out[k] = v
        before = @i
        skip_trivia
        if @i < @n && @s[@i] == ','
          @i += 1
          next
        end
        break if !exp && @i >= @n
        if exp && @i < @n && @s[@i] == '}'
          @i += 1
          break
        end
        raise ParseError, 'expected separator' if @i >= @n || @i == before
      end
      @depth -= 1
      out
    end

    def parse_array
      @depth += 1
      raise ParseError, 'max depth' if @depth > 32
      @i += 1
      out = []
      loop do
        skip_trivia
        if @i < @n && @s[@i] == ']'
          @i += 1
          break
        end
        raise ParseError, "expected ']'" if @i >= @n
        out << parse_value
        before = @i
        skip_trivia
        if @i < @n && @s[@i] == ','
          @i += 1
          next
        end
        if @i < @n && @s[@i] == ']'
          @i += 1
          break
        end
        raise ParseError, 'expected separator' if @i >= @n || @i == before
      end
      @depth -= 1
      out
    end

    def parse_value
      skip_trivia
      raise ParseError, 'expected value' if @i >= @n
      c = @s[@i]
      return parse_string if c == '"'
      return parse_object(true) if c == '{'
      return parse_array if c == '['
      start = @i
      while @i < @n
        nxt = @i + 1 < @n ? @s[@i + 1] : ''
        break if bare_stop?(@s[@i], nxt)
        @i += 1
      end
      raise ParseError, 'expected value' if @i == start
      tok = @s[start...@i]
      return true if tok == 'true'
      return false if tok == 'false'
      return nil if tok == 'null'
      if NUMBER_RX.match?(tok)
        return (tok.include?('.') || tok.include?('e') || tok.include?('E') || tok == '-0') ? tok.to_f : tok.to_i
      end
      tok
    end
  end

  def self.parse(text) = Parser.new(text).parse
  def self.to_json(text) = JSON.generate(parse(text))
  def self.validate(text) = (parse(text); true)
end
