require "strscan"

class LuauTableParser
  class ParseError < StandardError; end

  SETTINGS_PATTERN = /\A--!strict\s+local\s+settings\s*:\s*OmniWMSettings\s*=\s*(\{.*\})\s+return\s+settings\s*\z/m
  RETURN_TABLE_PATTERN = /\Areturn\s+(\{.*\})\s*\z/m
  UNESCAPE = {"\"" => "\"", "\\" => "\\", "n" => "\n", "t" => "\t", "r" => "\r"}.freeze

  def self.parse_settings(source)
    parse_matching(source, SETTINGS_PATTERN, "Expected --!strict OmniWMSettings assignment returning settings")
  end

  def self.parse_return_table(source)
    parse_matching(source, RETURN_TABLE_PATTERN, "Expected Luau file returning a table literal")
  end

  def self.parse_matching(source, pattern, message)
    match = pattern.match(source)
    raise ParseError, message unless match
    new(match[1]).parse
  end

  def initialize(text)
    @scanner = StringScanner.new(text)
  end

  def parse
    value = parse_value
    skip_ws
    raise ParseError, "Unexpected trailing input at #{@scanner.pos}" unless @scanner.eos?
    value
  end

  private

  def skip_ws
    loop do
      @scanner.skip(/\s+/)
      break unless @scanner.skip(/--[^\n]*/)
    end
  end

  def parse_value
    skip_ws
    return parse_table if @scanner.check(/\{/)
    return parse_string if @scanner.check(/"/)
    return @scanner.scan(/(?:true|false)\b/) == "true" if @scanner.check(/(?:true|false)\b/)
    return parse_number if @scanner.check(/-?\d/)

    raise ParseError, "Unexpected token at #{@scanner.pos}: #{@scanner.peek(20).inspect}"
  end

  def parse_table
    @scanner.getch
    skip_ws
    return {} if @scanner.skip(/\}/)
    return parse_entries({}) { |h| h[parse_key] = expect_eq_value } if @scanner.check(/(?:[A-Za-z_]\w*|\["[^"]*"\])\s*=/)

    parse_entries([]) { |a| a << parse_value }
  end

  def parse_entries(collection)
    loop do
      skip_ws
      break if @scanner.skip(/\}/)
      yield collection
      skip_ws
      break if @scanner.skip(/\}/)
      expect_token(/,/)
    end
    collection
  end

  def expect_eq_value
    expect_token(/=/)
    parse_value
  end

  def parse_key
    skip_ws
    return parse_string.tap { expect_token(/\]/) } if @scanner.skip(/\[/)

    @scanner.scan(/[A-Za-z_]\w*/) || raise(ParseError, "Expected table key at #{@scanner.pos}")
  end

  def parse_string
    @scanner.getch
    chars = +""
    until @scanner.eos?
      chars << (@scanner.scan(/[^"\\]+/) || "")
      return chars if @scanner.skip(/"/)
      raise ParseError, "Unterminated string" unless @scanner.skip(/\\/)
      escaped = @scanner.getch
      chars << UNESCAPE.fetch(escaped, escaped)
    end
    raise ParseError, "Unterminated string"
  end

  def parse_number
    raw = @scanner.scan(/-?\d+(?:\.\d+)?/)
    raw.include?(".") ? raw.to_f : raw.to_i
  end

  def expect_token(pattern)
    skip_ws
    raise ParseError, "Expected #{pattern.inspect} at #{@scanner.pos}" unless @scanner.skip(pattern)
  end
end
