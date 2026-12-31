# The player filters' state and clicks.

module Lode
  # --- the player filters ----------------------------------------------------
  # eplayer_sagapanel's spam, flare, combat and animal filters, built in
  # (LodeFilters, copied from it) on the same saved settings.
  FILTER_HOOK = 'lode_filters'.freeze
  INV_STREAM_PUSH = /<pushStream id=['"]inv['"]/.freeze
  FILTER_CMD = /\A\*lode\s+filter\s+(?:(spam|animals?|flares?|combat)(?:\s+(\w+))?|preps?(?:\s+clear(?:\s+\w+)?)?)\s*\z/i.freeze
  PREPS_CMD = /\A\*lode\s+filter\s+preps?(?:\s+(clear)(?:\s+(\w+))?)?\s*\z/i.freeze
  PREPS_SHOWN = 100 # the newest learned preps listed

  def self.filter_module = (@own_filters && defined?(LodeFilters) ? LodeFilters : nil)

  def self.filters_tick
    return unless defined?(LodeFilters)

    start_filters unless @own_filters || @filters_failed
  end

  def self.start_filters
    f = LodeFilters
    f.load_settings!
    filter = f.downstream_proc
    # The game resends the whole worn-inventory stream (a hundred lines or
    # so, between <pushStream id='inv'/> and <popStream/>) every time the
    # hands change. Those lines are the inventory window's, never story
    # text, and the filters never dropped one, but each went through every
    # phrase list: 100 us a line with spam on, 260 with the combat filter
    # (replayed ;webuicpu capture, same output either way). They pass
    # straight on. A prompt ends the skip in case a popStream goes missing.
    in_inv = false
    DownstreamHook.remove(FILTER_HOOK) rescue nil
    DownstreamHook.add(FILTER_HOOK, proc do |line|
      if in_inv
        next line unless line.include?('<popStream') || line.include?('<prompt')

        in_inv = false
      end
      result = filter.call(line)
      push = line.rindex(INV_STREAM_PUSH)
      in_inv = true if push && !line.index('<popStream', push)
      result
    rescue StandardError => e
      debug "filters: #{e.message}"
      line
    end, persist: false)
    @own_filters = true
  rescue StandardError => e
    @filters_failed = true
    msg "The player filters could not start: #{e.message}"
  end

  def self.filters_state
    f = filter_module
    if f
      { live: true, spam: f.filter_spam ? true : false, flare: f.flare_filter_mode.to_s,
        combat: f.combat_filter_mode.to_s, animals: f.filter_animals ? true : false }
    else
      saved = lichwindows('playerwindow')
      { live: false, spam: saved.fetch('filter_spam', true) ? true : false, flare: saved.fetch('flare_filter_mode', 'off').to_s,
        combat: saved.fetch('combat_filter_mode', 'off').to_s, animals: saved.fetch('filter_animals', false) ? true : false }
    end
  end

  # A filter chip: the same change its * command makes.
  # FLARES and COMBAT step to the next mode, as eplayer's buttons do.
  def self.filter_click(region)
    cmd = { 'pf_spam' => '*lode filter spam', 'pf_animals' => '*lode filter animals', 'pf_flare' => '*lode filter flares',
            'pf_combat' => '*lode filter combat' }[region]
    return unless cmd
    return msg('The player filters are not running.') unless @own_filters

    filter_command(cmd)
  end

  # *lode filter spam|animals|flares|combat: eplayer_sagapanel's filter commands (same
  # messages, same saved settings). Spam and animals take on or off; no word switches them.
  def self.filter_command(text)
    f = LodeFilters
    return preps_command(*text.strip.match(PREPS_CMD).captures) if text.strip.match?(PREPS_CMD)

    which = text.strip[FILTER_CMD, 1].to_s.downcase
    mode = text.strip[FILTER_CMD, 2]&.downcase
    case which
    when 'spam'
      return respond("Spam filter: on or off.") if mode && !%w[on off].include?(mode)

      f.filter_spam = mode ? mode == "on" : !f.filter_spam
      respond "Spam filtering is now #{f.filter_spam ? 'ENABLED' : 'DISABLED'}."
      f.update_player_setting('filter_spam', f.filter_spam)
    when /\Aanimal/
      return respond("Animal filter: on or off.") if mode && !%w[on off].include?(mode)

      f.filter_animals = mode ? mode == "on" : !f.filter_animals
      respond "Animal filtering is now #{f.filter_animals ? 'ENABLED' : 'DISABLED'}."
      f.update_player_setting('filter_animals', f.filter_animals)
    when /\Aflare/
      return respond('Flare filtering unavailable. flare_patterns.rb not loaded.') if f.flare_patterns.empty?
      return respond('Flare filter modes: all, 3p, off.') if mode && !%w[all 3p off].include?(mode)

      mode ? f.flare_filter_mode = mode : f.cycle_flare_filter_mode!
      respond "Flare filtering is now #{f.flare_filter_mode.upcase}."
      f.update_player_setting('flare_filter_mode', f.flare_filter_mode)
    when 'combat'
      return respond("Combat filter modes: #{f::COMBAT_FILTER_MODES.join(', ')}.") if mode && !f::COMBAT_FILTER_MODES.include?(mode)

      mode ? f.combat_filter_mode = mode : f.cycle_combat_filter_mode!
      respond "Combat filtering is now #{f.combat_filter_mode.upcase}."
      f.update_player_setting('combat_filter_mode', f.combat_filter_mode)
    end
  end

  # *lode filter preps: the spell preps LODE learned to hide, numbered; clear 3 or clear all forgets.
  def self.preps_command(clear, which)
    f = LodeFilters
    list = f.learned_preps_list
    return respond('LODE has not learned any spell preps.') if list.empty?

    unless clear
      respond "The spam filter hides #{list.size} spell #{list.size == 1 ? 'prep' : 'preps'} it learned#{", the newest #{PREPS_SHOWN}" if list.size > PREPS_SHOWN}:"
      list.each.with_index(1).to_a.last(PREPS_SHOWN).each { |key, n| respond format('  %3d. %s', n, f.prep_words(key)) }
      return respond('*lode filter preps clear 3 shows number 3 again, *lode filter preps clear all every one.')
    end

    one = which.to_s.match?(/\A\d+\z/) && which.to_i.positive? ? list[which.to_i - 1] : nil
    return respond("Which one? Its number from *lode filter preps (1 to #{list.size}), or all.") unless one || which.to_s.casecmp?('all')

    f.forget_preps(one)
    respond "#{one ? "Forgotten: #{f.prep_words(one)}" : "All #{list.size} learned preps are forgotten."} Your other characters playing now forget when their LODE starts again."
  end
end
