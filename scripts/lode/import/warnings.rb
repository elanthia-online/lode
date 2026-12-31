# Import and export: what to look at before taking another player's file.

module Lode
  # --- what a file can send Lich ------------------------------------------------
  # Each command is cut as its sender cuts it (trigger_cut, macro_gather), and a
  # piece counts when any state of the %variables% could make it start a Lich
  # command: a script may empty one, or leave a part of <c> in it. So these are
  # the ones that can, not the ones that will.

  # What can be gone, or be white space or <c>, by the time a piece is sent.
  TRANSFER_FRONT = /(?:[\s<>c@]|%[^%\s;,]++%?+)*+/i
  TRANSFER_LICH = /\A#{TRANSFER_FRONT}%?[;,]/

  # What a trigger caught, first or after what can be gone (%a$1 may read %a).
  TRANSFER_CAUGHT = /\A(?:[\s<>c@]|%[^%\s;,]++%?+)*?(?:%[^%\s;,]*?\$[<\d]|\$(?:[<\d%]|\z))/i

  # Left in the command line, the Enter that sends it fills it in once more, and
  # setvariable is kept.
  TRANSFER_LINE = /\A(?:[\s<>c]*+[;,%]|[a-z]*+%|\s*setvariable\s.*[;,%])/i

  TRANSFER_ANY = "\u0001".freeze # stands for your target (\a) or your answer (\?)

  # The names a text's front can read, the shorter ones vars_expand tries too.
  def self.transfer_names(text)
    text[/\A#{TRANSFER_FRONT}/].scan(/%([^%\s]+)/).flat_map { |(name)| [name] + (1...name.size).reject { |n| name[n].match?(/\w/) }.map { |n| name[0, n] } }
  end

  # A macro's or hotbar button's text as [[:send or :line, piece]...], with a
  # target and an answer, and with none.
  def self.transfer_macro_pieces(cmd, send)
    ['', TRANSFER_ANY].product(['', TRANSFER_ANY]).flat_map do |target, answer|
      macro_gather(macro_ops(cmd.to_s.gsub('\a') { target }.gsub('\?') { answer }, send)).grep(Array)
    end.uniq
  end

  # Every command in the file, by what it is: { name => [pieces of one, ...] }.
  def self.transfer_commands(cats)
    prefs = cats['prefs'].to_h
    rows = ->(cat, how) { cats.dig(cat, cat).to_s.lines.map { |l| how.(l) }.grep(Hash) }
    { 'trigger'       => rows.('triggers', method(:trigger_parse)).map { |t| trigger_cut(t[:command]).flatten.map { |piece| [:send, piece] } },
      'macro'         => rows.('macros', method(:macro_parse)).filter_map { |m| m[:cmd] && transfer_macro_pieces(m[:cmd], m[:send]) },
      'hotbar button' => HOT_OWN.values.flat_map { |k| prefs[k].to_h.values.map { |h| transfer_macro_pieces(h['command'], true) } },
      'quick link'    => prefs['quick-own'].to_a.map { |ln| [[:send, ln['command'].to_s]] } }
  end

  # What to look at before taking another player's keys, buttons and triggers.
  def self.transfer_warnings(cats)
    file = cats['scripts'].to_h
    theirs = file['variables'].to_h
    scripts = file['scripts'].to_a
    trust = 'which can do anything on this computer: bring them in only from someone you trust.'
    many = ->(n, name) { "#{n} #{name}#{'s' if n > 1}" }
    # Yours count too: which are here when a command goes out depends on what is ticked.
    holds = lambda do |text, test|
      test.(text) || transfer_names(text).any? do |name|
        (name.include?(TRANSFER_ANY) ? [script_vars, theirs].flat_map(&:values) : [script_vars[name], theirs[name]]).any? { |v| test.(v.to_s) }
      end
    end
    allowed = settings['script-lich'] == true
    signs = Regexp.union([script_sign, file['script-sign']].grep(String))
    # With SETTINGS allowing it, a script of yours can send what it is started with.
    lich = lambda do |text|
      text.match?(TRANSFER_LICH) ||
        (allowed && (text.match?(/\A#{TRANSFER_FRONT}#{signs}.*[;,%]/) || text.match?(/\A[\s<>c@]*%.*[;,]/i)))
    end
    caught = ->(text) { text.match?(TRANSFER_CAUGHT) }
    commands = transfer_commands(cats)

    notes = commands.filter_map do |name, list|
      n = list.count { |pieces| pieces.any? { |kind, text| holds.(text, lich) || (kind == :line && text.delete('@').match?(TRANSFER_LINE)) } }
      "#{many.(n, name)} in it can send commands to Lich (;...), #{trust}" if n.positive?
    end
    n = theirs.values.count { |v| lich.(v.to_s) }
    notes << "#{many.(n, 'variable')} in it can start a Lich command (;...) in any trigger, macro or button that begins with one, yours too, #{trust}" if n.positive?
    notes << "Saga scripts may send Lich commands here (SETTINGS, Command line), and it has #{many.(scripts.size, 'script')}: those commands can do anything on this computer, so bring them in only from someone you trust." if allowed && scripts.any?

    # A script can put a $1 of its own in a variable.
    dollar = scripts.any? { |s| s['body'].to_s.match?(/\bsetvariable\b.*\$/i) }
    who = 'and another player may have written that line.'
    n = commands['trigger'].count { |pieces| pieces.any? { |_, text| holds.(text, caught) || (dollar && transfer_names(text).any?) } }
    notes << "#{many.(n, 'trigger')} in it #{n > 1 ? 'let' : 'lets'} the line that sets #{n > 1 ? 'them' : 'it'} off pick the command, #{who}" if n.positive?
    n = theirs.values.count { |v| caught.(v.to_s) }
    notes << "#{many.(n, 'variable')} in it #{n > 1 ? 'stand' : 'stands'} for what a trigger caught ($1): a trigger that begins with one, yours too, lets the line that sets it off pick the command, #{who}" if n.positive?
    notes
  end
end
