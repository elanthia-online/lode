# Triggers: a command when the game says something.

module Lode
  # --- triggers: a command when the game says something ----------------------
  # One per line of the Story tab's Triggers box, as Saga's triggers work:
  #   pattern => command                 (text, any case)
  #   /regex/i => command                (a regular expression; i: any case)
  #   pattern => command => 5            (fires at most every 5 seconds; 1 if not said)
  # In the command $1 to $9 and $<name> are what the pattern caught, $$ is a
  # dollar sign, \r separates commands and \p waits a second. A line that
  # starts with # is off. Triggers read the game's lines only (the story and
  # the thoughts, speech and other feeds), never a script's or their own
  # command, and one batch of the game's text sends at most TRIGGER_BATCH.
  TRIGGER_BATCH = 10
  TRIGGER_COOLDOWN = 1.0
  TRIGGER_STREAMS = %w[thoughts speech talk whispers death logons familiar group atmospherics].to_set.freeze
  TRIGGER_RX = %r{\A/(.+)/(i?)\s*=>\s*(.+)\z}.freeze

  # A trigger line as {rx:, command:, cooldown:}, nil for a blank or # line,
  # :bad when it cannot be read.
  def self.trigger_parse(line)
    line = line.to_s.strip
    return nil if line.empty? || line.start_with?('#')

    if (m = TRIGGER_RX.match(line))
      src, flags, rest = m.captures
    elsif (i = line.index('=>'))
      src = Regexp.escape(line[0...i].strip)
      flags = 'i'
      rest = line[(i + 2)..]
    else
      return :bad
    end
    rest = rest.strip
    cooldown = TRIGGER_COOLDOWN
    if (c = rest.match(/\s*=>\s*(\d+(?:\.\d+)?)\s*s?\z/))
      cooldown = c[1].to_f
      rest = rest[0...c.begin(0)].strip
    end
    return :bad if src.strip.empty? || rest.empty?

    { rx: saga_regexp(src, flags), command: rest, cooldown: cooldown }
  rescue RegexpError
    :bad
  end

  # The triggers, read again only when the box changes.
  def self.trigger_rules
    text = settings['triggers']
    cached = @trigger_rules
    return cached[1] if cached && cached[0].equal?(text)

    list = text.to_s.lines.filter_map { |l| (r = trigger_parse(l)).is_a?(Hash) ? r : nil }
    @trigger_rules = [text, list]
    list
  end

  # The lines of the box that cannot be read, for the setup window.
  def self.trigger_errors(text) = text.to_s.lines.map(&:strip).select { |l| trigger_parse(l) == :bad }

  # A new batch of the game's text, which may send TRIGGER_BATCH commands.
  def self.story_feed(parser, text)
    @trigger_budget = TRIGGER_BATCH
    parser.feed(text)
  end

  def self.story_triggers(plain)
    return if settings['triggers-on'] == false

    rules = trigger_rules
    return if rules.empty?

    now = l6_now
    rules.each do |t|
      break unless (@trigger_budget || TRIGGER_BATCH).positive?
      next if t[:last] && now - t[:last] < t[:cooldown]
      next if @saga_slow&.key?(t[:rx])

      md = begin
        t[:rx].match(plain)
      rescue RegexpError
        saga_slow(t[:rx])
        nil
      end
      next unless md

      t[:last] = now
      trigger_send(t[:command], md)
    end
  end

  # One command of a trigger with the matched text put in. A line break in
  # the matched text becomes a space: what the game sent never ends a command.
  def self.trigger_expand(command, md)
    command.gsub(/\$(?:(\$)|<(\w+)>|(\d))/) do
      lm = Regexp.last_match
      next '$' if lm[1]

      (lm[2] ? (md[lm[2]] rescue nil) : md[lm[3].to_i]).to_s.gsub(/[\r\n]+/, ' ')
    end
  end

  # A trigger's commands (\r or a line break between them), each as its pieces: \p stands between two.
  def self.trigger_cut(text) = text.split(/\\r|\r?\n/).map(&:strip).reject(&:empty?).map { |c| c.split(/(\\p)/) }

  # A piece of a trigger as it is sent: your %variables% go in before the
  # matched text, which another player may have written and which never starts
  # a Lich command. Only the trigger's own words before it can.
  def self.trigger_fill(piece, match)
    mine = vars_expand(piece)
    return mine.strip unless match

    text = trigger_expand(mine, match).strip
    before = trigger_own(mine)
    before == mine || before.match?(SCRIPT_LICH) ? text : text.sub(SCRIPT_CAUGHT, '')
  end

  # The trigger's own words, up to the first it takes from the line.
  def self.trigger_own(text) = text[/\A(?:[^$]|\$\$|\$(?!<\w+>|\d))*+/]

  # Sends a piece. Matched text alone never starts a script, and one handed
  # some knows it (ScriptRun's caught).
  def self.trigger_out(piece, match)
    command = trigger_fill(piece, match)
    return if command.empty?
    return do_client(command.dup) unless script_named(command) && script_named(piece)

    mine = vars_expand(piece)
    script_start(command, caught: match && trigger_own(mine) != mine)
  end

  # Sends a trigger's commands as if typed. One with \p waits on a thread
  # of its own, so the story is never held up. The trigger's own text is
  # cut into commands (\r) and waits (\p) before the matched text goes in:
  # the game's text, which another player may have written, is only ever
  # part of one command and never adds one or a wait.
  def self.trigger_send(text, match = nil)
    budget = @trigger_budget || TRIGGER_BATCH
    cmds = trigger_cut(text).first([budget, 0].max)
    @trigger_budget = budget - cmds.size
    steps = cmds.flatten
    return steps.each { |piece| trigger_out(piece, match) } unless steps.include?('\p')

    Thread.new do
      steps.each { |piece| piece == '\p' ? sleep(1) : trigger_out(piece, match) }
    rescue StandardError => e
      Lich.log "error: lode trigger: #{e.message}"
    end
  end
end
