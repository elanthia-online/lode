# Commands typed for the built-in parts.

module Lode
  # --- typed commands: every one starts with *lode ----------------------------
  # *lode filter ..., *lode roster, *lode messaging, *lode read, and the
  # timers' words straight after *lode (*lode track 101, *lode macros).
  # A *lode line never goes to the game; one no part knows says to try
  # *lode help. They run on a thread of their own, not in the hook (macros
  # and the roster lookups wait on the game); *lode read answers at once.
  COMMAND_HOOK = 'lode_commands'.freeze
  LODE_CMD = /\A\*lode(?:\s|\z)/i.freeze
  LODE_HELP_CMD = /\A\*lode(?:\s+(?:help|\?))?\s*\z/i.freeze
  PWPARSE_CMD = /\A\*lode\s+roster(?:\s+(\S+))?\s*\z/i.freeze

  def self.command_queue
    @command_queue ||= Queue.new.tap do |q|
      @command_thread = Thread.new do
        loop do
          kind, text = q.pop
          begin
            case kind
            when :filter then filter_command(text)
            when :pwparse then pwparse(text)
            when :messaging then LodeMessaging.command(text)
            when :help then lode_help
            else run_timer_command(text)
            end
          rescue StandardError => e
            msg "#{text} failed: #{e.class} - #{e.message}"
          end
        end
      end
    end
  end

  def self.watch_commands
    UpstreamHook.remove(COMMAND_HOOK) rescue nil
    UpstreamHook.add(COMMAND_HOOK, proc do |input|
      text = input.to_s.strip.sub(/\A<c>\s*/i, '')
      reconnect_awake(text)
      story_command(text) if @story_events && !text.start_with?(CONNECTOR_QUESTION)
      @goals_at = l6_now if text.match?(GOALS_CMD) # its answer opens the trainer
      friends_fetch(delay: 3) if @friends_asked && text.match?(/\Abefriend\s+(?!list\b|find\b)\S/i) # a friend added or cleared
      if LodeMap.take(text)
        nil # ;map, while L6 shows the map part
      elsif text.match?(LODE_CMD)
        lode_command(text)
        nil
      elsif text.match?(TRAIN_CMD)
        training_request(text)
        nil
      else
        input
      end
    rescue StandardError
      input
    end, **command_hook_scope)
  end

  # One *lode line, to the part that knows its word.
  def self.lode_command(text)
    if text.match?(LODE_HELP_CMD)
      command_queue << [:help, text]
    elsif text.match?(FILTER_CMD)
      @own_filters ? command_queue << [:filter, text] : msg('The story filters are not running.')
    elsif text.match?(PWPARSE_CMD)
      defined?(LodeFilters) ? command_queue << [:pwparse, text] : msg('The player roster is not loaded.')
    elsif defined?(LodeMessaging) && text.match?(LodeMessaging::COMMAND)
      command_queue << [:messaging, text]
    elsif (rm = text.match(READ_CMD))
      reader_command(rm[1])
    elsif text.match?(SIMPLE_CMD)
      lode_event([:region, 'design_simple'])
    elsif (pm = text.match(REPEATED_CMD))
      lode_event([:dialog, :seen, :command, pm[1].to_s])
    elsif (im = text.match(INV_CMD))
      lode_event([:dialog, :inv_open, im[1]])
    elsif (gm = text.match(GONE_CMD))
      lode_event([:disarm, :gone, gm[1]])
    elsif (cm = text.match(CAL_CMD))
      lode_event([:calendar, :command, cm[1].to_s])
    elsif text.match?(DISARM_CMD)
      lode_event(%i[disarm open])
    elsif @own_timers
      command_queue << [:timers, text] # unknown words are answered there
    else
      msg("#{text.strip}: no such command (*lode help lists them).")
    end
  end

  # The inventory and disarm windows open on the page's own thread.
  def self.lode_event(event)
    @disarm_events ? @disarm_events << event : msg('That opens in the window, which is not up yet.')
  end

  # *lode help: every *lode command, the timers' own list after it.
  def self.lode_help
    respond 'LODE commands:'
    respond '  *lode help                                   this list'
    respond '  *lode filter spam [on|off]                   the spam filter (no word: switch it)'
    respond '  *lode filter animals [on|off]                the animal filter'
    respond '  *lode filter flares [all|3p|off]             the flare filter (no word: next mode)'
    respond '  *lode filter combat [all|you|numbers|damage|off] the combat filter (no word: next mode)'
    respond '  *lode filter preps [clear <number>|clear all] the spell preps the spam filter learned'
    respond '  *lode roster <profession|all>                look up players\' professions'
    respond '  *lode messaging test|anntest|help            try the story markers'
    respond '  *lode read [on|off|auto|screen|voice|both|stop|test|friends|help] read game text aloud'
    respond '  *lode simple                                 the simple page: text and plain buttons in one column (again: back)'
    respond '  *lode repeated [<name>|clear all|clear <name>]  the lines BATTLE shows only five times: list them, or show them again'
    respond '  *lode inventory [words]                      search what you wear, hold and carry (or *lode inv)'
    respond '  *lode gone [words]                           the items that left you, and where (or *lode lost)'
    respond '  *lode disarms                                the rooms you were disarmed or lost an item in'
    respond '  *lode calendar [words]                       the events calendars (or *lode cal; *lode calendar help)'
    respond '  The timers\' words follow *lode directly:'
    @own_timers ? run_timer_command('*lode help') : respond('  (the timers are not running)')
  end

  # Declared to end with the script, so Lich removes the hook itself however
  # the script ends. stop_commands still removes it; one logout got past that
  # with the hook in place, and Lich warned about a hook left behind. An
  # older Lich has no such option and relies on stop_commands alone.
  def self.command_hook_scope
    UpstreamHook.method(:add).parameters.any? { |_kind, name| name == :persist } ? { persist: false } : {}
  end

  def self.stop_commands
    UpstreamHook.remove(COMMAND_HOOK) rescue nil
    DownstreamHook.remove(FILTER_HOOK) rescue nil
    DownstreamHook.remove(TIMER_HOOK) rescue nil
    @command_thread&.kill
    # Lich keeps this module between runs: start the next one clean.
    @command_queue = @command_thread = nil
    @own_filters = @own_timers = @filters_failed = @timers_failed = false
    @l6_arrange = @l6_menu = false
    @l6_drag = @l6_frozen = @l6_motion = @l6_pointers = @l6_size = @l6_click = nil
    @dialog = @macro_events = @dlg_menu = nil
    cal_stop! rescue nil
    stop_story
  end
end
