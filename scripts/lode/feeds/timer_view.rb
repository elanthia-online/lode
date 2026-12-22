# Timers: the window's contents and the *lode command.

module LodeTimers
  def self.snapshot
    entries = LodeTimers::CATEGORY_ORDER.flat_map { |category| LodeTimers.category_entries(category) }
    entries += LodeTimers.missing_entries
    lines = entries.map { |a, b| "#{a}|#{b}" }
    # Rusalka's target count can change (mid-window increments, then the
    # final latch) without any Effects::Buffs entry changing, so it needs
    # its own line here to make sure a bonus-sub-line update still forces
    # a redraw rather than waiting on the 5s fallback.
    lines << "rusalka|#{LodeTimers.rusalka_target_count}"
    lines
  rescue StandardError
    []
  end

  # A whole redraw at least this often, so a missed partial update cannot
  # leave the panel wrong for long.
  FULL_REDRAW_SECONDS = 60

  # id => whole tag for every element of a built dialog, in order; nil if
  # any tag lacks an id or an id repeats, which forces a full redraw.
  def self.dialog_elements(dialog)
    tag_re = /<(?:label|link|progressBar|image|skin)\b[^>]*\/>/
    inner = dialog.to_s.strip.sub(/\A<dialogData[^>]*>/, '').delete_suffix('</dialogData>')
    return nil unless inner.gsub(tag_re, '').strip.empty?

    elements = {}
    inner.scan(tag_re) do |tag|
      id = tag[/\bid='([^']*)'/, 1]
      return nil if id.nil? || elements.key?(id)

      elements[id] = tag
    end
    elements
  end

  def self.build_dialog
    out = String.new("<dialogData id='Timers' clear='t'>")
    top = 0

    totals = LodeTimers.show_totals ? LodeTimers.totals_entries : { buffs: [], grand: [] }
    render_totals_group = lambda do |header_text, rows, prefix|
      next if rows.empty?

      if LodeTimers.category_headers
        out << "<label id='tm_#{prefix}_header' value='#{header_text}' justify='left' left='0' top='#{top}' height='#{LodeTimers::ROW_HEIGHT}' />"
        top += LodeTimers::ROW_HEIGHT
      end
      rows.each_with_index do |(name, value), idx|
        ignore_cmd = "*lode ignore #{LodeTimers.sanitize_xml(LodeTimers.key(name))}"
        out << "<link id='tm_#{prefix}_icon_#{idx}' value='#{LodeTimers::TOTALS_ICON}' cmd='' justify='left' left='#{LodeTimers.icon_left}' top='#{top}' width='#{LodeTimers::ICON_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
        out << "<label id='tm_#{prefix}_name_#{idx}' value='#{LodeTimers.sanitize_xml(LodeTimers.abbreviate_name(name))}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers::NAME_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
        out << "<label id='tm_#{prefix}_val_#{idx}' value='#{LodeTimers.sanitize_xml(value)}' justify='left' left='#{LodeTimers.duration_left}' top='#{top}' width='#{LodeTimers.duration_width}' height='#{LodeTimers::ROW_HEIGHT}' />"
        out << "<link id='tm_#{prefix}_x_#{idx}' value='#{LodeTimers::REMOVE_ICON}' cmd='#{ignore_cmd}' justify='left' left='#{LodeTimers.remove_left}' top='#{top}' width='#{LodeTimers::REMOVE_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />" unless LodeTimers.hide_arrows
        top += LodeTimers::ROW_HEIGHT
      end
    end

    # *lode invoker -- on by default, always the first row when enabled.
    # The hide-arrow and *lode invoker itself both run the same toggle, so
    # either one turns it back on later.
    if LodeTimers.invoker_enabled
      out << "<link id='tm_invoker_icon' value='#{LodeTimers::INVOKER_ICON}' cmd='#{LodeTimers::INVOKER_GO2_CMD}' justify='left' left='#{LodeTimers.icon_left}' top='#{top}' width='#{LodeTimers::ICON_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_invoker_name' value='Invoker' cmd='#{LodeTimers::INVOKER_GO2_CMD}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers::NAME_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<label id='tm_invoker_dur' value='#{LodeTimers.sanitize_xml(LodeTimers.invoker_row_value)}' justify='left' left='#{LodeTimers.duration_left}' top='#{top}' width='#{LodeTimers.duration_width}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_invoker_x' value='#{LodeTimers::REMOVE_ICON}' cmd='*lode invoker' justify='left' left='#{LodeTimers.remove_left}' top='#{top}' width='#{LodeTimers::REMOVE_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />" unless LodeTimers.hide_arrows
      top += LodeTimers::ROW_HEIGHT
    end

    render_missing = lambda do
      missing = LodeTimers.missing_entries
      next if missing.empty?

      out << "<link id='tm_missing_header_icon' value='#{LodeTimers::MISSING_ICON}' cmd='' justify='left' left='#{LodeTimers.icon_left}' top='#{top}' width='#{LodeTimers::ICON_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_missing_header' value='Missing Spells' cmd='' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers.remove_left - LodeTimers.name_left}' height='#{LodeTimers::ROW_HEIGHT}' />"
      top += LodeTimers::ROW_HEIGHT
      missing.each do |num, name|
        out << "<link id='tm_missing_icon_#{num}' value='#{LodeTimers::MISSING_ICON}' cmd='' justify='left' left='#{LodeTimers.icon_left}' top='#{top}' width='#{LodeTimers::ICON_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
        display = LodeTimers.sanitize_xml(LodeTimers.display_text(name))
        command = LodeTimers.missing_spell_command(num)
        out << "<link id='tm_missing_name_#{num}' value='#{display}' cmd='#{command}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers::NAME_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
        out << "<link id='tm_missing_x_#{num}' value='#{LodeTimers::REMOVE_ICON}' cmd='*lode untrack #{num}' justify='left' left='#{LodeTimers.remove_left}' top='#{top}' width='#{LodeTimers::REMOVE_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />" unless LodeTimers.hide_arrows
        top += LodeTimers::ROW_HEIGHT
      end
    end

    render_missing.call if LodeTimers.missing_position == "top"

    render_row = lambda do |category, name, duration, secs, row_id|
      spell = LodeTimers.spell_lookup(name)
      track_cmd = if spell && (LodeTimers.macros.key?(spell.num.to_i) || LodeTimers.default_action_spell?(spell.num))
                    "*lode run #{spell.num}"
                  else
                    "*lode track #{LodeTimers.sanitize_xml(name)}"
                  end
      ignore_cmd = "*lode ignore #{LodeTimers.sanitize_xml(LodeTimers.key(name))}"
      # :society has no single fixed icon (CATEGORY_ICONS omits it on
      # purpose) -- each row resolves its own, zombie/troll/vampire
      # depending on which of the 3 societies that spell belongs to.
      row_icon = if category == :society
                   spell = LodeTimers.spell_lookup(name)
                   (spell && LodeTimers::SOCIETY_ICONS[LodeTimers.circle_num(spell.num)]) || LodeTimers::SOCIETY_HEADER_ICON
                 else
                   LodeTimers::CATEGORY_ICONS[category]
                 end
      out << "<link id='tm_icon_#{row_id}' value='#{row_icon}' cmd='' justify='left' left='#{LodeTimers.icon_left}' top='#{top}' width='#{LodeTimers::ICON_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_name_#{row_id}' value='#{LodeTimers.sanitize_xml(LodeTimers.display_text(name, category))}' cmd='#{track_cmd}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers::NAME_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<label id='tm_dur_#{row_id}' value='#{LodeTimers.sanitize_xml(duration)}' justify='left' left='#{LodeTimers.duration_left}' top='#{top}' width='#{LodeTimers.duration_width}' height='#{LodeTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_x_#{row_id}' value='#{LodeTimers::REMOVE_ICON}' cmd='#{ignore_cmd}' justify='left' left='#{LodeTimers.remove_left}' top='#{top}' width='#{LodeTimers::REMOVE_WIDTH}' height='#{LodeTimers::ROW_HEIGHT}' />" unless LodeTimers.hide_arrows
      top += LodeTimers::ROW_HEIGHT

      if LodeTimers.show_bars
        # *lode bars -- a row of colored square glyphs under the name/
        # duration. Three tiers, each rescaled to its OWN window rather
        # than one continuous scale, so the bar visibly refills to full
        # at each color change instead of just continuing to shrink:
        #   green:  > 10 min left -- filled against the fixed 4h10m max
        #           (BARS_MAX_SECONDS), same as everything above 10 min
        #   yellow: <= 10 min left -- refills to full 10/10 right at the
        #           10:00 mark, each cell worth ~1 min, ticking down
        #   red:    <= 1:40 left -- refills to full 10/10 right at the
        #           1:40 mark, each cell worth ~10 sec, ticking down to 0
        # Indefinite-duration entries always show full green. Rendered as
        # a plain label (not the native progressBar widget -- that showed
        # only a bare number with no fill/color at all in this custom
        # dialog, even with customText set, and without a way to test
        # live it wasn't worth more guessing) so the color comes from the
        # glyphs themselves rather than any dialog-side styling,
        # guaranteed to render the same way every other label here does.
        filled_icon, tier_max = if secs.infinite? || secs > LodeTimers::BARS_YELLOW_THRESHOLD_SECONDS
                                  [LodeTimers::BARS_GREEN_ICON, LodeTimers::BARS_MAX_SECONDS]
                                elsif secs > LodeTimers::BARS_RED_THRESHOLD_SECONDS
                                  [LodeTimers::BARS_YELLOW_ICON, LodeTimers::BARS_YELLOW_THRESHOLD_SECONDS]
                                else
                                  [LodeTimers::BARS_RED_ICON, LodeTimers::BARS_RED_THRESHOLD_SECONDS]
                                end
        filled = secs.infinite? ? LodeTimers::BARS_CELL_COUNT : ((secs.to_f / tier_max) * LodeTimers::BARS_CELL_COUNT).clamp(0, LodeTimers::BARS_CELL_COUNT).round
        bar = (filled_icon * filled) + (LodeTimers::BARS_EMPTY_ICON * (LodeTimers::BARS_CELL_COUNT - filled))
        out << "<link id='tm_bar_#{row_id}' value='#{bar}' cmd='' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers.remove_left - LodeTimers.name_left - LodeTimers::DURATION_ICON_GAP}' height='#{LodeTimers::ROW_HEIGHT}' />"
        top += LodeTimers::ROW_HEIGHT
      end

      if LodeTimers.show_bonuses && (summary = LodeTimers.bonus_summary(name))
        out << "<label id='tm_bonus_#{row_id}' value='#{LodeTimers.sanitize_xml(summary)}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' width='#{LodeTimers.remove_left - LodeTimers.name_left - LodeTimers::DURATION_ICON_GAP}' height='#{LodeTimers::ROW_HEIGHT}' font='small' />"
        top += LodeTimers::ROW_HEIGHT
      end
    end

    LodeTimers::CATEGORY_ORDER.each do |category|
      entries = LodeTimers.category_entries(category)
      next if entries.empty?

      if LodeTimers.category_headers
        header_cmd = "*lode trackall #{category}"
        out << "<link id='tm_header_#{category}' value='#{LodeTimers::CATEGORY_LABELS[category]}' cmd='#{header_cmd}' justify='left' left='0' top='#{top}' height='#{LodeTimers::ROW_HEIGHT}' />"
        top += LodeTimers::ROW_HEIGHT
      end

      if LodeTimers.panel_headers
        idx = 0
        LodeTimers.group_by_circle(entries).each do |circle_label, circle_entries|
          out << "<label id='tm_circle_#{category}_#{idx}' value='#{LodeTimers.sanitize_xml(circle_label)}' justify='left' left='#{LodeTimers.name_left}' top='#{top}' height='#{LodeTimers::ROW_HEIGHT}' font='small' />"
          top += LodeTimers::ROW_HEIGHT
          circle_entries.each do |name, duration, secs|
            render_row.call(category, name, duration, secs, "#{category}_#{idx}")
            idx += 1
          end
        end
      else
        entries.each_with_index do |(name, duration, secs), idx|
          render_row.call(category, name, duration, secs, "#{category}_#{idx}")
        end
      end
    end

    render_missing.call if LodeTimers.missing_position == "bottom"

    # *lode totals -- always the very last thing rendered, regardless of
    # missing_position, same red-triangle/ignore mechanism as every other
    # row (see render_row) but without a track link, since a total isn't
    # a single trackable spell.
    if LodeTimers.show_totals
      unless totals[:buffs].empty? && totals[:grand].empty?
        if LodeTimers.category_headers
          out << "<link id='tm_totals_section_header' value='#{LodeTimers::TOTALS_ICON} Totals' cmd='' justify='left' left='0' top='#{top}' height='#{LodeTimers::ROW_HEIGHT}' />"
          top += LodeTimers::ROW_HEIGHT
        end
        render_totals_group.call("From Buffs/Spells", totals[:buffs], "totals_buffs")
        render_totals_group.call("Grand Totals", totals[:grand], "totals_grand")
      end
    end

    if top.zero?
      out << "<label id='tm_none' value='Nothing active or missing' justify='left' left='0' top='0' />"
    end

    out << "</dialogData>"
    out
  end

  # One pass of the panel (the half-second snapshot plus the redraw that
  # may follow it) used to ask for the same lists many times over: every
  # Offense/Defense/Both/Society bucket rebuilt the Spells, Buffs and
  # Debuffs lists, each Spells list scanned the whole spell list, and the
  # totals re-ran every spell's bonus formulas once per spell circle.
  # Inside LodeTimers.in_pass each of the methods below works out its answer
  # once and hands back the same result for the rest of the pass. Outside
  # a pass (the *lode commands) they run as before.
  def self.in_pass
    return yield if Thread.current[:lode_timers_pass]

    Thread.current[:lode_timers_pass] = {}
    begin
      yield
    ensure
      Thread.current[:lode_timers_pass] = nil
    end
  end

  def self.pass_memo(*key)
    pass = Thread.current[:lode_timers_pass]
    return yield unless pass
    return pass[key] if pass.key?(key)

    pass[key] = yield
  end

  PASS_MEMO_METHODS = %i[
    raw_category_entries other_category_names classify_entry bonus_summary
    bonus_totals missing_entries casting_strength_contributions
    character_bonus_contributions indefinite_dialog_entries
  ].freeze

  module PassMemo
    LodeTimers::PASS_MEMO_METHODS.each do |name|
      define_method(name) do |*args|
        LodeTimers.pass_memo(name, *args) { super(*args) }
      end
    end
  end
  singleton_class.prepend(PassMemo)

  # Bonus text and casting-strength inputs (stats, circle ranks, level)
  # barely change from one snapshot to the next, yet working them out was
  # most of each timers pass (about 25 ms, three times a second). Keep each
  # answer for STEADY_TTL seconds across passes. The key carries every
  # *lode setting the answer reads, so a setbonus/enchant/tattoo/trandest
  # change shows at once; game-side changes (training, a level) show
  # within STEADY_TTL. Rage Armor and Brine of the Rusalka count live from
  # combat text, so they are never kept.
  STEADY_TTL = 5.0
  STEADY_LIVE_RE = /\A(?:Rage Armor|Brine of the Rusalka)\z/i.freeze
  @steady = {}
  @steady_mutex = Mutex.new

  def self.steady_memo(key)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    hit = @steady_mutex.synchronize { @steady[key] }
    return hit[1] if hit && now - hit[0] < STEADY_TTL

    value = yield
    @steady_mutex.synchronize do
      @steady.clear if @steady.size > 1000
      @steady[key] = [now, value].freeze
    end
    value
  end

  def self.steady_clear!
    @steady_mutex.synchronize { @steady.clear }
  end

  module SteadyMemo
    def bonus_summary(name)
      return super if name.to_s.match?(STEADY_LIVE_RE)

      manual = manual_bonuses.is_a?(Hash) ? manual_bonuses[LodeTimers.key(name)] : nil
      key = [:bonus_summary, name.to_s, manual, weapon_enchant, mystic_tattoo.hash]
      LodeTimers.steady_memo(key) { super }
    end

    def cs_circle_rank(circle)
      LodeTimers.steady_memo([:cs_circle_rank, circle]) { super }
    end

    def cs_stat_bonus(stat)
      LodeTimers.steady_memo([:cs_stat_bonus, stat]) { super }
    end

    def cs_effective_level
      LodeTimers.steady_memo([:cs_effective_level, trandest_rank]) { super }
    end
  end
  singleton_class.prepend(SteadyMemo)
end

# The saved timer settings (lichwindows.yaml, shared with etimers_sagapanel).
def LodeTimers.load_settings!
  @tm_settings = LodeTimers.load_window_settings
  LodeTimers.tracked = @tm_settings["timers"]["tracked"]
  LodeTimers.ignored = @tm_settings["timers"]["ignored"]
  LodeTimers.missing_position = @tm_settings["timers"]["missing_position"]
  LodeTimers.sort_mode = @tm_settings["timers"]["sort_mode"]
  LodeTimers.name_display = @tm_settings["timers"]["name_display"]
  LodeTimers.panel_headers = @tm_settings["timers"]["panel_headers"]
  LodeTimers.macros = @tm_settings["timers"]["macros"]
  LodeTimers.category_headers = @tm_settings["timers"]["category_headers"]
  LodeTimers.cat_offense = @tm_settings["timers"]["cat_offense"]
  LodeTimers.cat_defense = @tm_settings["timers"]["cat_defense"]
  LodeTimers.cat_both = @tm_settings["timers"]["cat_both"]
  LodeTimers.show_bonuses = @tm_settings["timers"]["show_bonuses"]
  LodeTimers.manual_bonuses = @tm_settings["timers"]["manual_bonuses"]
  LodeTimers.weapon_enchant = @tm_settings["timers"]["weapon_enchant"]
  LodeTimers.show_totals = @tm_settings["timers"]["show_totals"]
  LodeTimers.show_bars = @tm_settings["timers"]["show_bars"]
  LodeTimers.zelnorn_bonus = @tm_settings["timers"]["zelnorn_bonus"]
  LodeTimers.gemstones = @tm_settings["timers"]["gemstones"]
  LodeTimers.mystic_tattoo = @tm_settings["timers"]["mystic_tattoo"]
  LodeTimers.duration_width = @tm_settings["timers"]["duration_width"]
  LodeTimers.hide_arrows = @tm_settings["timers"]["hide_arrows"]
  LodeTimers.trandest_rank = @tm_settings["timers"]["trandest_rank"]
  LodeTimers.invoker_enabled = @tm_settings["timers"]["invoker_enabled"]
  LodeTimers.duration_position = @tm_settings["timers"]["duration_position"]
  LodeTimers.duration_format = @tm_settings["timers"]["duration_format"]
  LodeTimers.abbr_mode = @tm_settings["timers"]["abbr_mode"]
end

# The *lode commands, as etimers_sagapanel handles them. Returns nil when
# handled, else the command (not one of these).
def LodeTimers.handle_command(command)
  if command.strip.match?(/\A\*lode\s+(?:help|\?)\z/i)
    respond 'Timers: *lode run <spell number> runs a macro. *lode <spell number> <commands separated by > registers one.'
    respond 'Timers: *lode track <spell>, *lode untrack <spell>, *lode tracked, *lode ignore <entry>, and *lode unignore <entry> manage the display.'
    respond 'Timers: *lode stop sends STOP for every spell on you that is active and not tracked, one at a time. It does not stop LODE.'
    respond 'Timers: Use *lode macros to list registered macros, or open the Suite Timers tab for display settings.'
    respond 'Timers: *lode setbonus Surge of Strength|20 pAS pins an effect bonus. Remove it with *lode clearbonus Surge of Strength.'
    respond 'Timers: *lode gemstone Star Ruby|10 pAS, 5 pDS sets an always-on bonus. Use *lode gemstones to list them or *lode cleargemstone Star Ruby to remove one.'
    respond 'Timers: *lode mystictattoo 10 wisdom, 10 blunt weapons sets Mystic Tattoo. Use *lode mystictattoo to show it or *lode mystictattoo clear to remove it.'
    respond 'Timers: *lode enchant 35, *lode zelnorn 10, and *lode trandest 3 set weapon enchant, Zelnorn set bonus, and Transcend Destiny rank.'
    respond 'Timers: *lode totalscheck prints the full bonus math in the story: every buff, skill, stat and custom bonus being added up.'
  elsif command.strip =~ /\*lode\s+track\s+all\b/i
    added = LodeTimers.track_all!
    LodeTimers.push(force: true)
    respond "Timers: added #{added} new spell(s) to the watch list"
    nil
  elsif command.strip =~ /\*lode\s+track\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = LodeTimers.spell_lookup(requested)
    if spell
      if LodeTimers.track!(spell)
        LodeTimers.push(force: true)
        respond "Timers now watching: #{spell.name} (#{spell.num})"
      else
        respond "Timers: already watching #{spell.name} (#{spell.num})"
      end
    else
      respond "Timers: could not find a spell matching '#{requested}'"
    end
    nil
  elsif command.strip =~ /\*lode\s+untrack\s+all\b/i
    LodeTimers.untrack_all!
    LodeTimers.push(force: true)
    respond "Timers: no longer watching anything"
    nil
  elsif command.strip =~ /\*lode\s+stop\b/i
    nums = LodeTimers.untracked_active_spell_numbers
    if nums.empty?
      respond "Timers: nothing active to stop (everything active is tracked)"
    else
      LodeTimers.send_stop_commands!(nums)
      respond "Timers: sending stop for #{nums.size} spell(s), one at a time: #{nums.join(', ')}"
    end
    nil
  elsif command.strip =~ /\*lode\s+untrack\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = LodeTimers.spell_lookup(requested)
    num = spell ? spell.num : requested.to_i
    if LodeTimers.untrack!(num)
      LodeTimers.push(force: true)
      respond "Timers: no longer watching ##{num}"
    else
      respond "Timers: wasn't watching ##{num}"
    end
    nil
  elsif command.strip =~ /\*lode\s+tracked\s*\z/i
    if LodeTimers.tracked.empty?
      respond "Timers: not watching any spells"
    else
      respond "Timers watch list:"
      by_circle = LodeTimers.tracked.sort.group_by { |num| LodeTimers.circle_num(num) }
      by_circle.keys.sort.each do |circle|
        respond "  #{Lich::Gemstone::Spells.get_circle_name(circle)}:"
        by_circle[circle].each do |num|
          spell = LodeTimers.spell_lookup(num)
          respond "    #{num} #{spell ? spell.name : '(unknown)'}"
        end
      end
    end
    nil
  elsif command.strip =~ /\*lode\s+trackall\s+(spells|buffs|debuffs|cooldowns)\b/i
    category = Regexp.last_match(1).downcase.to_sym
    added = 0
    LodeTimers.active_names(category).each do |name|
      spell = LodeTimers.spell_lookup(name)
      next unless spell

      added += 1 if LodeTimers.track!(spell)
    end
    LodeTimers.push(force: true)
    respond "Timers: added #{added} new spell(s) from #{category} to the watch list"
    nil
  elsif command.strip =~ /\*lode\s+ignore\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    # Resolve a spell number (or fuzzy name) to its real name first --
    # ignoring the literal string "1605" does nothing, since category
    # entries are matched by name text, never by number.
    spell = LodeTimers.spell_lookup(requested)
    name = spell ? spell.name : requested
    if LodeTimers.add_ignored!(name)
      LodeTimers.push(force: true)
      respond "Timers: hiding '#{name}'"
    else
      respond "Timers: already hiding '#{name}'"
    end
    nil
  elsif command.strip =~ /\*lode\s+unignore\s+all\b/i
    LodeTimers.unignore_all!
    LodeTimers.push(force: true)
    respond "Timers: no longer hiding anything"
    nil
  elsif command.strip =~ /\*lode\s+unignore\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = LodeTimers.spell_lookup(requested)
    name = spell ? spell.name : requested
    if LodeTimers.remove_ignored!(name)
      LodeTimers.push(force: true)
      respond "Timers: no longer hiding '#{name}'"
    else
      respond "Timers: wasn't hiding '#{name}'"
    end
    nil
  elsif command.strip =~ /\*lode\s+ignored\s*\z/i
    if LodeTimers.ignored.empty?
      respond "Timers: nothing hidden"
    else
      respond "Timers hidden names:"
      resolved = []
      unresolved = []
      LodeTimers.ignored.sort.each do |key|
        spell = LodeTimers.spell_lookup(key)
        spell ? resolved << spell : unresolved << key
      end
      by_circle = resolved.group_by { |spell| LodeTimers.circle_num(spell.num) }
      by_circle.keys.sort.each do |circle|
        respond "  #{Lich::Gemstone::Spells.get_circle_name(circle)}:"
        by_circle[circle].sort_by(&:num).each { |spell| respond "    #{spell.num} #{spell.name}" }
      end
      unless unresolved.empty?
        respond "  Other:"
        unresolved.each { |key| respond "    #{key}" }
      end
    end
    nil
  elsif command.strip =~ /\*lode\s+missing\s+(top|bottom)\b/i
    position = Regexp.last_match(1).downcase
    LodeTimers.set_missing_position!(position)
    LodeTimers.push(force: true)
    respond "Timers: Missing Spells now shown at the #{position}"
    nil
  elsif command.strip =~ /\*lode\s+(left|right)\b/i
    position = Regexp.last_match(1).downcase
    LodeTimers.set_duration_position!(position)
    LodeTimers.push(force: true)
    respond "Timers: duration now shown on the #{position} (#{position == 'left' ? 'in front of the icon' : 'after the name'})"
    nil
  elsif command.strip =~ /\A\*lode\s+time(?:\s+(native|compact))?\z/i
    requested = Regexp.last_match(1)
    format = requested ? LodeTimers.set_duration_format!(requested.downcase) : LodeTimers.cycle_duration_format!
    LodeTimers.push(force: true)
    label = format == "compact" ? "compact (single unit, e.g. 45m/12h)" : "native (h:mm:ss)"
    respond "Timers: duration format is now #{label}"
    nil
  elsif command.strip =~ /\*lode\s+sort\s+(az|za|dhigh|dlow)\b/i
    mode = { "az" => "name_asc", "za" => "name_desc", "dhigh" => "duration_desc", "dlow" => "duration_asc" }[Regexp.last_match(1).downcase]
    LodeTimers.set_sort_mode!(mode)
    LodeTimers.push(force: true)
    respond "Timers: sort order is now #{mode}"
    nil
  elsif command.strip =~ /\*lode\s+display\s+(name|number|both)\b/i
    mode = Regexp.last_match(1).downcase
    LodeTimers.set_name_display!(mode)
    LodeTimers.push(force: true)
    respond "Timers: name display is now #{mode}"
    nil
  elsif command.strip =~ /\*lode\s+mystictattoo\s*\z/i
    stat = LodeTimers.mystic_tattoo_stat
    skill = LodeTimers.mystic_tattoo_skill
    if stat && skill
      respond "Timers Mystic Tattoo: #{LodeTimers.mystic_tattoo_stat_value} #{stat}, #{LodeTimers.mystic_tattoo_skill_bonus} #{skill}"
      respond "  Mystic Resonance: #{LodeTimers.mystic_tattoo_resonance_active? ? 'ACTIVE' : 'inactive'}"
      respond "  Applied bonus: #{LodeTimers.mystic_tattoo_resonance_bonus_summary || '(no CS/AS contribution)'}"
    else
      respond "Timers: Mystic Tattoo is not configured"
      respond "Enter bonuses such as 10 wisdom, 10 blunt weapons in the Mystic Tattoo field."
    end
    nil
  elsif command.strip =~ /\*lode\s+mystictattoo\s+clear\s*\z/i
    LodeTimers.clear_mystic_tattoo!
    LodeTimers.push(force: true)
    respond "Timers: cleared Mystic Tattoo stat and skill"
    nil
  elsif command.strip =~ /\*lode\s+mystictattoo\s+(.+?)\s*\z/i
    rest = Regexp.last_match(1)
    stat_bonus, stat_name, skill_bonus, skill_name =
      if rest =~ /\A([+-]?\d+)\s+(.+?)\s*,\s*([+-]?\d+)\s+(.+?)\s*\z/i
        [Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3), Regexp.last_match(4)]
      elsif rest =~ /\Astat\s+([+-]?\d+)\s+(.+?)\s+skill\s+([+-]?\d+)\s+(.+?)\s*\z/i
        [Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3), Regexp.last_match(4)]
      else
        [nil, nil, nil, nil]
      end

    if stat_bonus && LodeTimers.set_mystic_tattoo!(stat_bonus, stat_name, skill_bonus, skill_name)
      LodeTimers.push(force: true)
      respond "Timers: Mystic Tattoo set to #{LodeTimers.mystic_tattoo_stat_value} #{LodeTimers.mystic_tattoo_stat}, #{LodeTimers.mystic_tattoo_skill_bonus} #{LodeTimers.mystic_tattoo_skill}"
    else
      respond "Timers: invalid Mystic Tattoo bonus, stat, or skill"
      respond "  Bonuses must be 2, 4, 6, 8, or 10"
      respond "Enter bonuses such as 10 wisdom, 10 blunt weapons in the Mystic Tattoo field."
    end
    nil
  elsif command.strip =~ /\*lode\s+pheaders\b/i
    enabled = LodeTimers.toggle_panel_headers!
    LodeTimers.push(force: true)
    respond "Timers: spell circle headers in panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+headers\b/i
    enabled = LodeTimers.toggle_category_headers!
    LodeTimers.push(force: true)
    respond "Timers: category headers in panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+bonuses\b/i
    enabled = LodeTimers.toggle_bonuses!
    LodeTimers.push(force: true)
    respond "Timers: bonus sub-line under each entry: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+totals\b/i
    enabled = LodeTimers.toggle_totals!
    LodeTimers.push(force: true)
    respond "Timers: totals section at the bottom of the panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+bars\b/i
    enabled = LodeTimers.toggle_bars!
    LodeTimers.push(force: true)
    respond "Timers: progress bars in place of name/duration: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+totalscheck\b/i
    LodeTimers.send_to_story(["Timers totals check -- everything currently being added up:"] + LodeTimers.totals_debug_report)
    nil
  elsif command.strip =~ /\*lode\s+ragecheck\b/i
    respond "Timers ragecheck:"
    respond "  LodeTimers.rage_buffs: #{LodeTimers.rage_buffs.inspect}"
    respond "  LodeTimers.rage_bonus: #{LodeTimers.rage_bonus.inspect}"
    respond "  LodeTimers.rage_seconds_left: #{LodeTimers.rage_seconds_left.inspect}"
    respond "  LodeTimers.bonus_summary('Rage Armor'): #{LodeTimers.bonus_summary('Rage Armor').inspect}"
    respond "  LodeTimers.show_bonuses: #{LodeTimers.show_bonuses.inspect}"
    respond "  LodeTimers.manual_bonuses['rage armor']: #{LodeTimers.manual_bonuses['rage armor'].inspect}"
    nil
  elsif command.strip =~ /\*lode\s+set\s*bonus\s+(.+?)\s*\z/i
    rest = Regexp.last_match(1)
    name, text =
      if rest =~ /\A(.+?)\s*\|\s*(.+?)\s*\z/
        [Regexp.last_match(1), Regexp.last_match(2)]
      else
        LodeTimers.split_name_and_text(rest)
      end

    if name && text && !text.to_s.empty?
      LodeTimers.set_manual_bonus!(name, text)
      LodeTimers.push(force: true)
      respond "Timers: bonus for '#{name}' set to: #{text} (stored under key '#{LodeTimers.key(name)}')"
    else
      respond "Timers: could not tell where the name ends and the bonus text begins."
      respond "Either use a separator (*lode setbonus Soul Crusher|AS +20), or make sure"
      respond "the name is currently showing in the panel/tracked, then omit it:"
      respond "  *lode setbonus Soul Crusher AS +20"
    end
    nil
  elsif command.strip =~ /\*lode\s+clear\s*bonus\s+(.+?)\s*\z/i
    name = Regexp.last_match(1)
    if LodeTimers.clear_manual_bonus!(name)
      LodeTimers.push(force: true)
      respond "Timers: cleared the pinned bonus for '#{name}'"
    else
      respond "Timers: no pinned bonus was set for '#{name}'"
    end
    nil
  elsif command.strip =~ /\*lode\s+enchant\s+(\d+)\s*\z/i
    value = LodeTimers.set_weapon_enchant!(Regexp.last_match(1))
    LodeTimers.push(force: true)
    respond "Timers: weapon total enchant set to #{value} (Item Supercharger now shows Phys AS +#{value / 2})"
    nil
  elsif command.strip =~ /\*lode\s+zelnorn\s+(\d+)\s*\z/i
    value = LodeTimers.set_zelnorn_bonus!(Regexp.last_match(1))
    LodeTimers.push(force: true)
    respond "Timers: Zelnorn set bonus set to +#{value} bAS and +#{value} pAS in Grand Totals"
    nil
  elsif command.strip =~ /\*lode\s+gemstones?\s*\z/i
    if LodeTimers.gemstones.empty?
      respond "Timers: no gemstones set"
    else
      respond "Timers gemstones:"
      LodeTimers.gemstones.each_value { |gem| respond "  #{gem['name']}: #{gem['text']}" }
    end
    nil
  elsif command.strip =~ /\*lode\s+cleargemstone\s+(.+?)\s*\z/i
    name = Regexp.last_match(1)
    if LodeTimers.clear_gemstone!(name)
      LodeTimers.push(force: true)
      respond "Timers: cleared gemstone '#{name}'"
    else
      respond "Timers: no gemstone named '#{name}' was set"
    end
    nil
  elsif command.strip =~ /\*lode\s+gemstone\s+([^|]+?)\s*\|\s*([+-]?\d+.*)\z/i ||
        command.strip =~ /\*lode\s+gemstone\s+(.+?)\s+([+-]?\d+.*)\z/i
    name, text = Regexp.last_match(1).strip, Regexp.last_match(2)
    LodeTimers.set_gemstone!(name, text)
    LodeTimers.push(force: true)
    respond "Timers: gemstone '#{name}' set to: #{text} (added to Grand Totals)"
    nil
  elsif command.strip =~ /\*lode\s+gemstone\b/i
    respond "Timers: Enter a gemstone name and bonuses such as 10 pAS in the Suite Timers tab."
    nil
  elsif command.strip =~ /\*lode\s+(?:cat|category)\s+(o|offense|d|defense|b|both)\b/i
    key = Regexp.last_match(1).downcase
    case key
    when "o", "offense"
      enabled = LodeTimers.toggle_cat_offense!
      label = "Offense"
    when "d", "defense"
      enabled = LodeTimers.toggle_cat_defense!
      label = "Defense"
    else
      enabled = LodeTimers.toggle_cat_both!
      label = "Both"
    end
    LodeTimers.push(force: true)
    respond "Timers: #{label} category: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+run\s+(\d+)\b/i
    num = Regexp.last_match(1).to_i
    if LodeTimers.start_macro(num)
      respond "Timers: running macro for ##{num}"
    else
      respond "Timers: no macro registered for ##{num}"
    end
    nil
  elsif command.strip =~ /\*lode\s+clearmacro\s+(\d+)\b/i
    num = Regexp.last_match(1).to_i
    if LodeTimers.remove_macro!(num)
      LodeTimers.push(force: true)
      respond "Timers: removed macro for ##{num}"
    else
      respond "Timers: no macro registered for ##{num}"
    end
    nil
  elsif command.strip =~ /\*lode\s+macros\s*\z/i
    if LodeTimers.macros.empty?
      respond "Timers: no macros registered"
    else
      respond "Timers macros:"
      LodeTimers.macros.keys.sort.each do |num|
        spell = LodeTimers.spell_lookup(num)
        respond "  #{num} #{spell ? spell.name : '(unknown)'}: #{LodeTimers.macros[num]}"
      end
    end
    nil
  elsif command.strip =~ /\*lode\s+width\s+(\d+)\s*\z/i
    width = Regexp.last_match(1).to_i
    if LodeTimers.set_duration_width!(width)
      LodeTimers.push(force: true)
      respond "Timers: duration column width set to #{width}. Use the same value column width in the Suite Experience tab to align both panels."
    else
      respond "Timers: width must be a positive number"
    end
    nil
  elsif command.strip =~ /\*lode\s+hidearrows\b/i
    hidden = LodeTimers.toggle_hide_arrows!
    LodeTimers.push(force: true)
    respond "Timers: hide arrows #{hidden ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+abbr\b/i
    abbr = LodeTimers.toggle_abbr!
    LodeTimers.push(force: true)
    respond "Timers: name abbreviation #{abbr ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+invoker\b/i
    enabled = LodeTimers.toggle_invoker!
    LodeTimers.push(force: true)
    respond "Timers: Invoker row #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*lode\s+trandest\s+(\d+)\s*\z/i
    rank = Regexp.last_match(1).to_i
    if LodeTimers.set_trandest_rank!(rank)
      LodeTimers.push(force: true)
      respond "Timers: Transcend Destiny rank set to #{rank} (phantom level #{Lich::Gemstone::Stats.level.to_i + rank} for Casting Strength)"
    else
      respond "Timers: Transcend Destiny rank must be 0-#{LodeTimers::TRANDEST_MAX_RANK}"
    end
    nil
  elsif command.strip =~ /\*lode\s+save\s*\z/i
    LodeTimers.save_all!
    respond "Timers: current settings saved to lichwindows.yaml"
    nil
  elsif command.strip =~ /\*lode\s+(\d+)\s+(.+)\z/i
    num = Regexp.last_match(1).to_i
    chain = Regexp.last_match(2).strip
    LodeTimers.set_macro!(num, chain)
    LodeTimers.push(force: true)
    spell = LodeTimers.spell_lookup(num)
    respond "Timers: macro set for ##{num}#{spell ? " (#{spell.name})" : ''}: #{chain}"
    nil
  else
    command
  end
end

module LodeTimers
  # The suite draws the timers itself on its next pass; a change needs no push.
  def self.push(**) = (@changed = true)
end
