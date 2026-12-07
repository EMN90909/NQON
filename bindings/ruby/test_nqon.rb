# frozen_string_literal: true
require_relative 'nqon'

doc = NQON.parse(File.read(File.expand_path('../../examples/project-latest.nqon', __dir__)))
raise 'name mismatch' unless doc['name'] == 'demo' && doc['version'] == '>' && doc['private'] == true
raise 'forge mismatch' unless doc['packages']['forge'] == '>'
raise 'platform mismatch' unless doc['platforms'] == %w[linux windows macos]
puts 'RUBY_BINDINGS_OK'
