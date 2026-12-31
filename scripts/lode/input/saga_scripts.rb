# Saga's (and Wrayth's) scripts and %variables%, run here.

require 'tempfile'

module Lode
  # --- scripts: .name in the command line, a macro or a trigger ----------------
  # A Saga script is text: put, wait, match, goto and a few more, a step to a
  # line. LODE reads it itself and only ever sends commands. Lich can run
  # such files too, but it turns them into Ruby, and one from another player
  # could then do anything.
  SCRIPT_STEPS = 5000 # steps in a row with no wait: a script going round and round
  SCRIPT_PUTS = 100 # commands in a row with no wait: one that would flood the game
  SCRIPT_HOOK = 'lode_script_lines'.freeze
  # All the scripts together, as JSON: well under TRANSFER_MAX_BYTES, so a
  # backup or an export with them in it can be read back.
  SCRIPT_STORE_MAX = 12 * 1024 * 1024
  SCRIPT_MAX_LINES = 1000 # of the game's kept for a step that reads them later
  # Steps that need Saga: passed over.
  SCRIPT_SKIP = /\A(?:addto|deletefrom)(?:highlight\w*|ignores)\z|\A(?:#class|sound|playsound|playtheme|logline|debug|exportsettings|importsettings)\z/
  # A line for Lich (; or , starts one) can bring in code and run it in many
  # ways (;e, ;lich5-update --add-gem=, ;repository download), so a script
  # sends none unless the player allows it ('script-lich'). Even then not Ruby
  # as such, nor handed to another command to run later (;alias add x=;e ...).
  SCRIPT_LICH = /\A(?:<c>)?\s*[;,]/i
  SCRIPT_RUBY = /[;,]\s*(?:e|eq|en|enq|exec|execq|execname|execnameq|eval)(?:\s|\z)/i
  # Nor make an alias: one for ; with \? after it runs whatever the next line
  # gives it. Lich takes the start of a script's name for the whole.
  SCRIPT_ALIAS = /\A(?:<c>)?\s*[;,]\s*(?:force\s+)?a(?:l(?:i(?:as?)?)?)?(?:\.lic)?\s/i

  # What can stand before a value's ; or , and still leave a command for Lich,
  # alone or with another value put before it: a piece of <c>, or a %name%
  # that may be empty by then.
  SCRIPT_LEAD = /(?:[\s>@]|<c?|c>|%[^%\s;,\\]++%?+)++(?=[;,])/i

  # All of it at the front of text someone else may have written.
  SCRIPT_CAUGHT = /\A(?:#{SCRIPT_LEAD}|[\s;,])+/

  # Text someone else may have written, as a script keeps it: it starts no Lich
  # command and no script, also once its quotes are taken off.
  def self.script_caught(text)
    sign = Regexp.escape(script_sign)
    text.sub(/\A(?:#{SCRIPT_LEAD}|[\s;,]|#{sign}|"(?=["\s]*(?:#{SCRIPT_LEAD})?(?:[;,]|#{sign})))+/, '')
  end

  # Whether a line would run Ruby in Lich, or could make a later one do so.
  def self.script_ruby?(text) = text.match?(SCRIPT_ALIAS) || (text.match?(SCRIPT_LICH) && text.match?(SCRIPT_RUBY))

  # Why a script may not send a line, or nil when it may.
  def self.script_refused(text)
    return 'a script may not send Ruby to Lich, or make an alias' if script_ruby?(text)
    return if settings['script-lich'] == true || !text.match?(SCRIPT_LICH)

    "it sends Lich a command (#{text.strip[0, 60]}). SETTINGS, Command line can allow that: only do so if you trust every script you have"
  end

  # Kept in a file of its own: scripts are large, and the settings are saved often.
  def self.scripts_path
    who = "#{(XMLData.game rescue '')}-#{transfer_who}".gsub(/[^A-Za-z0-9-]/, '')
    File.join(defined?(DATA_DIR) ? DATA_DIR : lich_folder, "lode-scripts-#{who}.json")
  end

  # [{ 'name', 'alias', 'body' }]
  def self.saga_scripts
    @saga_scripts ||= begin
      File.file?(scripts_path) ? scripts_clean(JSON.parse(File.read(scripts_path, encoding: 'UTF-8'))) : []
    rescue StandardError
      []
    end
  end

  def self.scripts_save(list)
    list = scripts_clean(list)
    scripts_write(JSON.generate(list)) if list.any? || File.file?(scripts_path)
    @saga_scripts = list
  end

  # Whole or not at all: written beside the file, then renamed over it, so a full
  # disk leaves the scripts as they were. The error goes on to the caller.
  def self.scripts_write(text)
    Tempfile.create(['.lode-scripts-', '.tmp'], File.dirname(scripts_path)) do |file|
      file.binmode
      file.write(text)
      file.close
      File.rename(file.path, scripts_path)
    end
  end

  def self.scripts_clean(list)
    Array(list).filter_map do |s|
      next unless s.is_a?(Hash) && s['body'].is_a?(String) && !s['body'].strip.empty?

      called = s['alias'].to_s.strip.empty? ? s['name'].to_s.strip : s['alias'].to_s.strip
      { 'name' => s['name'].to_s[0, 80], 'alias' => called[0, 40], 'body' => s['body'][0, 500_000] } if called.match?(/\A\S+\z/)
    end.first(1000)
  end

  def self.script_vars = settings['variables'].is_a?(Hash) ? settings['variables'] : {}
  def self.script_sign = settings['script-sign'].to_s.empty? ? '.' : settings['script-sign'].to_s

  def self.vars_clean(vars)
    (vars.is_a?(Hash) ? vars : {}).select { |k, v| k.match?(/\A[^%\s]{1,60}\z/) && (v.is_a?(String) || v.is_a?(Numeric)) }
                                  .first(2000).to_h { |k, v| [k, v.to_s.gsub(/[[:cntrl:]]+/, ' ')[0, 500]] }
  end

  # %name% (the last % may be left off) as its value; any other % stays.
  # args: a script's %1, %c and %s too, with anything but a small letter after them.
  def self.vars_expand(text, more = nil, args: false)
    return text unless text.to_s.include?('%')

    vars = more || script_vars
    text.gsub(/%([^%\s]+)%?/) do |all|
      name = Regexp.last_match(1)
      next vars[name] if vars.key?(name)
      next vars[name[0]].to_s + all[2..] if args && name.match?(/\A[0-9cs][^a-z]/)

      # %cloak, or %1.: the longest name it starts with, ending where a word does.
      cut = (name.size - 1).downto(1).find { |n| !name[n].match?(/\w/) && vars.key?(name[0, n]) }
      cut ? vars[name[0, cut]] + all[(cut + 1)..] : all
    end
  end

  # A command about to go out: a script's name starts it, setvariable and
  # deletevariable are kept here, and %names% are filled in.
  # @return [String, nil] what to send, nil when nothing is left to
  def self.script_command(text)
    line = text.to_s.strip
    case line
    when /\Asetvariable\s+(\S+)(?:\s+(.*))?\z/i
      script_var_set(Regexp.last_match(1), Regexp.last_match(2).to_s)
      msg "%#{Regexp.last_match(1)} is now #{Regexp.last_match(2)}"
      return nil
    when /\Adeletevariable\s+(\S+)\z/i
      script_var_set(Regexp.last_match(1), nil)
      msg "%#{Regexp.last_match(1)} is gone"
      return nil
    end
    line = vars_expand(text.to_s)
    script_named(line) ? script_start(line) : line
  end

  def self.script_var_set(name, value)
    vars = script_vars.dup
    value.nil? ? vars.delete(name) : vars[name] = value.to_s[0, 500]
    settings['variables'] = vars
    save_settings
  end

  # The script a line names, or nil: such a line goes to the game.
  def self.script_named(line)
    sign = script_sign
    line = line.to_s.strip
    return nil unless line.start_with?(sign)

    name = line[sign.size..].split(/\s/, 2).first.to_s.downcase
    name.empty? ? nil : saga_scripts.find { |s| s['alias'].downcase == name }
  end

  # One script taking another's place and a stop never overlap: a stop comes
  # before the change, and nothing starts, or after it, and stops the new one.
  @script_lock ||= Monitor.new # script_start stops the old one inside it

  # Starts it in place of one running. from: the script that asked for it, if
  # one did: its counts go on, and nothing starts once that one was stopped.
  # caught: a trigger put what it caught in the line.
  # @return [nil]
  def self.script_start(line, from: nil, caught: from&.caught)
    line = line.strip
    script = script_named(line) or return
    args = line[script_sign.size..].split(/\s/, 2)[1].to_s
    run = ScriptRun.new(script['alias'], script['body'], args, from&.pace, caught)
    @script_lock.synchronize do
      next if from && !@script_run.equal?(from)

      script_stop(quiet: true)
      @script_run = run
      msg "Script #{script['alias']} started: Esc stops it."
      run.start
    end
    nil
  end

  def self.script_running? = @script_run&.alive? ? true : false

  # @return [Boolean] whether one was running
  def self.script_stop(quiet: false)
    @script_lock.synchronize do
      run = @script_run
      next false unless run&.alive?

      @script_run = nil
      run.stop
      msg "Script #{run.name} stopped." unless quiet
      true
    end
  end

  def self.script_pause
    run = @script_run
    return unless run&.alive?

    msg "Script #{run.name} #{run.pause ? 'paused' : 'goes on'}."
  end

  # One script as it runs, on a thread of its own.
  class ScriptRun
    LABEL = /\A([^\s:]+):\z/
    Failed = Class.new(StandardError)

    # pace: { steps:, puts: } since the last real wait.
    # caught: what it was started with holds text a trigger caught.
    attr_reader :name, :pace, :caught

    CAUGHT = "\u0001".freeze # in own, where a word may be caught text

    def initialize(name, body, args, pace = nil, caught = false)
      @caught = caught ? true : false
      @pace = pace || { steps: 0, puts: 0 }
      @name = name
      @lines = body.split(/\r?\n/).map(&:strip)
      @labels = {}
      @lines.each_with_index { |l, i| (m = l.match(LABEL)) && (@labels[m[1].downcase] ||= i) }
      words = args.scan(/"([^"]*)"|(\S+)/).map { |q, w| (q || w).tr('_.', '  ') }
      @args = [args, *words]
      @counter = 0
      @matches = []
      @watching = false
      @events = Queue.new
      @at = 0
    end

    def hook = "#{SCRIPT_HOOK}_#{object_id}"
    def alive? = @thread&.alive? ? true : false

    def start
      events = @events
      DownstreamHook.add(hook, proc { |text| ScriptRun.watch(events, text) })
      @thread = Thread.new do
        run
      rescue Failed => e
        Lode.msg "Script #{@name} stopped, line #{@at}: #{e.message}"
      rescue StandardError => e
        Lode.msg "Script #{@name} failed, line #{@at}: #{e.class} - #{e.message}"
      ensure
        DownstreamHook.remove(hook) rescue nil
      end
    end

    # The hook goes here too: a thread killed before it began never gets to its ensure.
    def stop
      DownstreamHook.remove(hook) rescue nil
      @thread&.kill
    end

    # @return [Boolean] whether it is paused now
    def pause = (@paused = !@paused)

    # What the game sent, as steps see it: lines, prompts and new rooms.
    def self.watch(events, text)
      text.to_s.each_line do |raw|
        events << [:room] if raw.match?(/<nav\b/)
        plain = raw.gsub(/<[^>]*>/, '').gsub('&lt;', '<').gsub('&gt;', '>').gsub('&quot;', '"').gsub('&apos;', "'").gsub('&amp;', '&').strip
        prompt = raw.include?('<prompt')
        events << [:line, plain] unless plain.empty? || prompt
        events << [:prompt] if prompt
        (events.pop(true) rescue nil) while events.size > SCRIPT_MAX_LINES # one line can add two; never waits: this is the game's own thread
      end
      text
    rescue StandardError
      text
    end

    def run
      while @at < @lines.size
        hold
        line = @lines[@at]
        @at += 1
        next if line.empty? || line.start_with?('#') || line.match?(LABEL)

        raise Failed, 'it goes round without ever waiting' if (@pace[:steps] += 1) > SCRIPT_STEPS

        @own = @caught ? fill(line, own: true) : ''
        return if step(fill(line)) == :exit
      end
    end

    private

    def hold = (sleep 0.1 while @paused)

    # Slept, or took something the game sent: the counts start again.
    def waited = @pace.transform_values! { 0 }

    def count_put
      raise Failed, "it sends #{SCRIPT_PUTS} commands without ever waiting" if (@pace[:puts] += 1) > SCRIPT_PUTS
    end

    # %1 to %9, %0 (all of them), %c, %s and the named ones; %% is a percent sign.
    # own: with CAUGHT for each that may hold what a trigger caught.
    def fill(line, own: false)
      vars = Lode.script_vars.merge('c' => @counter.to_s, 's' => own ? CAUGHT : ScriptRun.saved, **(0..9).to_h { |i| [i.to_s, own ? CAUGHT : @args[i].to_s] })
      line.split('%%', -1).map { |part| Lode.vars_expand(part, vars, args: true) }.join('%')
    end

    class << self
      # SAVE's text outlives the script, as in Saga.
      def saved = (@saved ||= '')
      attr_writer :saved
    end

    # Whether the line being run has caught text in it, and what the script itself wrote after its first word.
    def caught? = @own.include?(CAUGHT)
    def own_rest = @own.sub(/\A(?:if_\d\s+)*\S+\s?/i, '')

    # @return [Symbol, nil] :exit to end
    def step(line)
      if (m = line.match(/\Aif_([0-9])\s+(.*)\z/i))
        return @args.size - 1 >= [m[1].to_i, 1].max ? step(m[2].strip) : nil
      end

      word, rest = line.split(/\s/, 2)
      rest = rest.to_s
      case word.downcase
      when 'put' then put(rest)
      when 'echo' then respond(rest)
      when 'pause' then nap(rest.strip.empty? ? 1 : rest.to_f)
      when 'wait' then rest.to_f.positive? ? nap(rest.to_f) : wait_for(:prompt)
      when 'waitfor' then wait_line { |t| t.downcase.include?(rest.downcase) }
      when 'waitforre'
        rx, names = pattern(rest)
        wait_line { |t| (md = rx.match(t)) && (capture(md, names) || true) }
      when 'move'
        send_line(rest)
        wait_for(:room)
      when 'nextroom'
        @events.clear
        wait_for(:room)
      when 'goto' then go(rest.split.first.to_s)
      when 'match', 'matchre' then add_match(word.downcase, rest)
      when 'matchwait' then match_wait
      when 'counter' then count(rest)
      when 'save'
        said = (m = rest.match(/\A\s*(?:"([^"]*)"|(\S+))/)) ? (m[1] || m[2]) : ''
        ScriptRun.saved = caught? ? Lode.script_caught(said) : said
      when 'setvariable'
        m = rest.match(/\A(?:"([^"]+)"|(\S+))\s?(.*)\z/) or raise Failed, 'setvariable needs a name'
        value = caught? ? Lode.script_caught(m[3]) : m[3]
        # A key with %name% in it would send it. Nor with SETTINGS allowing it: that is for what a script sends itself.
        raise Failed, 'a script may not keep the start of a Lich command in a variable' if value.sub(/\A#{SCRIPT_LEAD}/, '').match?(SCRIPT_LICH)

        Lode.script_var_set(m[1] || m[2], value)
      when 'deletevariable' then Lode.script_var_set(rest.delete('"').strip, nil)
      when 'shift'
        @args.delete_at(1)
        @args[0] = @args.drop(1).join(' ')
      when 'exit' then return :exit
      when SCRIPT_SKIP then nil
      else raise Failed, "#{word} is not a script command"
      end
      nil
    end

    def refuse(text)
      (why = Lode.script_refused(text)) && raise(Failed, why)
    end

    def put(text)
      if Lode.script_named(text) && (!caught? || Lode.script_named(own_rest))
        # Another script takes this one's place, from outside this thread.
        count_put
        Thread.new { Lode.script_start(text, from: self) }
        sleep
      end
      send_line(text)
    end

    def send_line(text)
      text = text.gsub(/[[:cntrl:]]+/, ' ').strip # one line: Lich reads a command at the start of any
      # What a trigger caught starts no Lich command: only the script's own ; does.
      text = text.sub(SCRIPT_CAUGHT, '') if caught? && !own_rest.match?(SCRIPT_LICH)
      return if text.empty?

      refuse(text)
      until (left = Lode.script_roundtime) <= 0
        sleep([left, 0.25].min.clamp(0.05, 0.25))
        waited
      end
      hold
      unless @watching && @matches.any?
        @events.clear
        @watching = @matches.any?
      end
      count_put
      do_client(text.dup)
    end

    def nap(secs)
      sleep(secs.clamp(0, 86_400))
      waited if secs.positive?
      return if @matches.any?

      @events.clear
    end

    # The next thing the game sent, waiting for it.
    def take
      hold
      @events.pop.tap { waited }
    end

    def wait_for(kind)
      loop { break if take[0] == kind }
    end

    def wait_line
      loop do
        ev = take
        break if ev[0] == :line && yield(ev[1])
      end
      wait_for(:prompt)
    end

    def label(name)
      name = name.sub(/:.*\z/, '').downcase
      return name if @labels.key?(name)
      return 'labelerror' if @labels.key?('labelerror')

      raise Failed, "there is no #{name}: in it"
    end

    def go(name) = (@at = @labels[label(name)] + 1)

    def add_match(kind, rest)
      m = rest.match(/\A([^\s:]+):?\s+(\S.*)\z/) or raise Failed, "#{kind} needs a label and the text to look for"
      to = label(m[1])
      @watching = false if @matches.empty?
      if kind == 'match'
        want = m[2].downcase
        @matches << [to, ->(t) { t.downcase.include?(want) }]
      else
        rx, names = pattern(m[2])
        @matches << [to, ->(t) { (md = rx.match(t)) && (capture(md, names) || true) }]
      end
    end

    def match_wait
      loop do
        ev = take
        next unless ev[0] == :line && (hit = @matches.find { |_, test| test.(ev[1]) })

        @matches = []
        @watching = false
        return go(hit[0])
      end
    end

    # /pattern/i name name: what its groups catch goes in those variables.
    def pattern(text)
      m = text.strip.match(%r{\A/(.*)/(i?)(?:\s+(\S.*))?\z}) or raise Failed, 'a pattern goes between slashes: /text/ or /text/i'
      [Lode.saga_regexp(m[1], m[2]), m[3].to_s.split.map { |n| n.delete_prefix('%') }]
    rescue RegexpError => e
      raise Failed, "that pattern cannot be read: #{e.message}"
    end

    def capture(match, names)
      # Another player may have written it: it never starts a Lich command or a script.
      names.each_with_index { |n, i| Lode.script_var_set(n, Lode.script_caught(match[i + 1].to_s)) }
      nil
    end

    def count(rest)
      m = rest.strip.match(/\A(set|add|subtract|multiply|divide)(?:\s+(\S+))?\z/i) or raise Failed, 'counter takes set, add, subtract, multiply or divide'
      n = m[2] ? m[2].to_i : 1
      raise Failed, 'counter cannot divide by zero' if n.zero? && m[1].casecmp?('divide')

      @counter = case m[1].downcase
                 when 'set' then n
                 when 'add' then @counter + n
                 when 'subtract' then @counter - n
                 when 'multiply' then @counter * n
                 else @counter.fdiv(n).truncate
                 end
    end
  end

  def self.script_roundtime = (checkrt rescue 0).to_f
end
