# Commands typed for the built-in parts.

module Lode
  # --- typed commands for the built-in copies ---------------------------------
  # *filter..., *tm, *pwparse and *messaging work as they do with the panels.
  # They run on a thread of their own, not in the hook (macros and the
  # roster lookups wait on the game).
  COMMAND_HOOK = 'lode_commands'.freeze
  PWPARSE_CMD = /\A\*pwparse(?:\s+(\S+))?\s*\z/i.freeze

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
      elsif @own_filters && text.match?(FILTER_CMD)
        command_queue << [:filter, text]
        nil
      elsif @own_timers && text.match?(TIMER_CMD)
        command_queue << [:timers, text]
        nil
      elsif defined?(LodeFilters) && text.match?(PWPARSE_CMD)
        command_queue << [:pwparse, text]
        nil
      elsif defined?(LodeMessaging) && text.match?(LodeMessaging::COMMAND)
        command_queue << [:messaging, text]
        nil
      elsif (rm = text.match(READ_CMD))
        reader_command(rm[1])
        nil
      elsif @disarm_events && (im = text.match(INV_CMD))
        @disarm_events << [:dialog, :inv_open, im[1]]
        nil
      elsif @disarm_events && (gm = text.match(GONE_CMD))
        @disarm_events << [:disarm, :gone, gm[1]]
        nil
      elsif @disarm_events && text.match?(DISARM_CMD)
        @disarm_events << %i[disarm open]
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
    stop_story
  end
end
