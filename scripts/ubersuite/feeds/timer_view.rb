# Timers: the window's contents and the *tm command.

module UberSuiteTimers
  def self.snapshot
    entries = UberSuiteTimers::CATEGORY_ORDER.flat_map { |category| UberSuiteTimers.category_entries(category) }
    entries += UberSuiteTimers.missing_entries
    lines = entries.map { |a, b| "#{a}|#{b}" }
    # Rusalka's target count can change (mid-window increments, then the
    # final latch) without any Effects::Buffs entry changing, so it needs
    # its own line here to make sure a bonus-sub-line update still forces
    # a redraw rather than waiting on the 5s fallback.
    lines << "rusalka|#{UberSuiteTimers.rusalka_target_count}"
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

    totals = UberSuiteTimers.show_totals ? UberSuiteTimers.totals_entries : { buffs: [], grand: [] }
    render_totals_group = lambda do |header_text, rows, prefix|
      next if rows.empty?

      if UberSuiteTimers.category_headers
        out << "<label id='tm_#{prefix}_header' value='#{header_text}' justify='left' left='0' top='#{top}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        top += UberSuiteTimers::ROW_HEIGHT
      end
      rows.each_with_index do |(name, value), idx|
        ignore_cmd = "*tm ignore #{UberSuiteTimers.sanitize_xml(UberSuiteTimers.key(name))}"
        out << "<link id='tm_#{prefix}_icon_#{idx}' value='#{UberSuiteTimers::TOTALS_ICON}' cmd='' justify='left' left='#{UberSuiteTimers.icon_left}' top='#{top}' width='#{UberSuiteTimers::ICON_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        out << "<label id='tm_#{prefix}_name_#{idx}' value='#{UberSuiteTimers.sanitize_xml(UberSuiteTimers.abbreviate_name(name))}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers::NAME_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        out << "<label id='tm_#{prefix}_val_#{idx}' value='#{UberSuiteTimers.sanitize_xml(value)}' justify='left' left='#{UberSuiteTimers.duration_left}' top='#{top}' width='#{UberSuiteTimers.duration_width}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        out << "<link id='tm_#{prefix}_x_#{idx}' value='#{UberSuiteTimers::REMOVE_ICON}' cmd='#{ignore_cmd}' justify='left' left='#{UberSuiteTimers.remove_left}' top='#{top}' width='#{UberSuiteTimers::REMOVE_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />" unless UberSuiteTimers.hide_arrows
        top += UberSuiteTimers::ROW_HEIGHT
      end
    end

    # *tm invoker -- on by default, always the first row when enabled.
    # The hide-arrow and *tm invoker itself both run the same toggle, so
    # either one turns it back on later.
    if UberSuiteTimers.invoker_enabled
      out << "<link id='tm_invoker_icon' value='#{UberSuiteTimers::INVOKER_ICON}' cmd='#{UberSuiteTimers::INVOKER_GO2_CMD}' justify='left' left='#{UberSuiteTimers.icon_left}' top='#{top}' width='#{UberSuiteTimers::ICON_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_invoker_name' value='Invoker' cmd='#{UberSuiteTimers::INVOKER_GO2_CMD}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers::NAME_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<label id='tm_invoker_dur' value='#{UberSuiteTimers.sanitize_xml(UberSuiteTimers.invoker_row_value)}' justify='left' left='#{UberSuiteTimers.duration_left}' top='#{top}' width='#{UberSuiteTimers.duration_width}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_invoker_x' value='#{UberSuiteTimers::REMOVE_ICON}' cmd='*tm invoker' justify='left' left='#{UberSuiteTimers.remove_left}' top='#{top}' width='#{UberSuiteTimers::REMOVE_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />" unless UberSuiteTimers.hide_arrows
      top += UberSuiteTimers::ROW_HEIGHT
    end

    render_missing = lambda do
      missing = UberSuiteTimers.missing_entries
      next if missing.empty?

      out << "<link id='tm_missing_header_icon' value='#{UberSuiteTimers::MISSING_ICON}' cmd='' justify='left' left='#{UberSuiteTimers.icon_left}' top='#{top}' width='#{UberSuiteTimers::ICON_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_missing_header' value='Missing Spells' cmd='' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers.remove_left - UberSuiteTimers.name_left}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      top += UberSuiteTimers::ROW_HEIGHT
      missing.each do |num, name|
        out << "<link id='tm_missing_icon_#{num}' value='#{UberSuiteTimers::MISSING_ICON}' cmd='' justify='left' left='#{UberSuiteTimers.icon_left}' top='#{top}' width='#{UberSuiteTimers::ICON_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        display = UberSuiteTimers.sanitize_xml(UberSuiteTimers.display_text(name))
        command = UberSuiteTimers.missing_spell_command(num)
        out << "<link id='tm_missing_name_#{num}' value='#{display}' cmd='#{command}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers::NAME_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        out << "<link id='tm_missing_x_#{num}' value='#{UberSuiteTimers::REMOVE_ICON}' cmd='*tm untrack #{num}' justify='left' left='#{UberSuiteTimers.remove_left}' top='#{top}' width='#{UberSuiteTimers::REMOVE_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />" unless UberSuiteTimers.hide_arrows
        top += UberSuiteTimers::ROW_HEIGHT
      end
    end

    render_missing.call if UberSuiteTimers.missing_position == "top"

    render_row = lambda do |category, name, duration, secs, row_id|
      spell = UberSuiteTimers.spell_lookup(name)
      track_cmd = if spell && (UberSuiteTimers.macros.key?(spell.num.to_i) || UberSuiteTimers.default_action_spell?(spell.num))
                    "*tm run #{spell.num}"
                  else
                    "*tm track #{UberSuiteTimers.sanitize_xml(name)}"
                  end
      ignore_cmd = "*tm ignore #{UberSuiteTimers.sanitize_xml(UberSuiteTimers.key(name))}"
      # :society has no single fixed icon (CATEGORY_ICONS omits it on
      # purpose) -- each row resolves its own, zombie/troll/vampire
      # depending on which of the 3 societies that spell belongs to.
      row_icon = if category == :society
                   spell = UberSuiteTimers.spell_lookup(name)
                   (spell && UberSuiteTimers::SOCIETY_ICONS[UberSuiteTimers.circle_num(spell.num)]) || UberSuiteTimers::SOCIETY_HEADER_ICON
                 else
                   UberSuiteTimers::CATEGORY_ICONS[category]
                 end
      out << "<link id='tm_icon_#{row_id}' value='#{row_icon}' cmd='' justify='left' left='#{UberSuiteTimers.icon_left}' top='#{top}' width='#{UberSuiteTimers::ICON_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_name_#{row_id}' value='#{UberSuiteTimers.sanitize_xml(UberSuiteTimers.display_text(name, category))}' cmd='#{track_cmd}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers::NAME_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<label id='tm_dur_#{row_id}' value='#{UberSuiteTimers.sanitize_xml(duration)}' justify='left' left='#{UberSuiteTimers.duration_left}' top='#{top}' width='#{UberSuiteTimers.duration_width}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
      out << "<link id='tm_x_#{row_id}' value='#{UberSuiteTimers::REMOVE_ICON}' cmd='#{ignore_cmd}' justify='left' left='#{UberSuiteTimers.remove_left}' top='#{top}' width='#{UberSuiteTimers::REMOVE_WIDTH}' height='#{UberSuiteTimers::ROW_HEIGHT}' />" unless UberSuiteTimers.hide_arrows
      top += UberSuiteTimers::ROW_HEIGHT

      if UberSuiteTimers.show_bars
        # *tm bars -- a row of colored square glyphs under the name/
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
        filled_icon, tier_max = if secs.infinite? || secs > UberSuiteTimers::BARS_YELLOW_THRESHOLD_SECONDS
                                  [UberSuiteTimers::BARS_GREEN_ICON, UberSuiteTimers::BARS_MAX_SECONDS]
                                elsif secs > UberSuiteTimers::BARS_RED_THRESHOLD_SECONDS
                                  [UberSuiteTimers::BARS_YELLOW_ICON, UberSuiteTimers::BARS_YELLOW_THRESHOLD_SECONDS]
                                else
                                  [UberSuiteTimers::BARS_RED_ICON, UberSuiteTimers::BARS_RED_THRESHOLD_SECONDS]
                                end
        filled = secs.infinite? ? UberSuiteTimers::BARS_CELL_COUNT : ((secs.to_f / tier_max) * UberSuiteTimers::BARS_CELL_COUNT).clamp(0, UberSuiteTimers::BARS_CELL_COUNT).round
        bar = (filled_icon * filled) + (UberSuiteTimers::BARS_EMPTY_ICON * (UberSuiteTimers::BARS_CELL_COUNT - filled))
        out << "<link id='tm_bar_#{row_id}' value='#{bar}' cmd='' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers.remove_left - UberSuiteTimers.name_left - UberSuiteTimers::DURATION_ICON_GAP}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        top += UberSuiteTimers::ROW_HEIGHT
      end

      if UberSuiteTimers.show_bonuses && (summary = UberSuiteTimers.bonus_summary(name))
        out << "<label id='tm_bonus_#{row_id}' value='#{UberSuiteTimers.sanitize_xml(summary)}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' width='#{UberSuiteTimers.remove_left - UberSuiteTimers.name_left - UberSuiteTimers::DURATION_ICON_GAP}' height='#{UberSuiteTimers::ROW_HEIGHT}' font='small' />"
        top += UberSuiteTimers::ROW_HEIGHT
      end
    end

    UberSuiteTimers::CATEGORY_ORDER.each do |category|
      entries = UberSuiteTimers.category_entries(category)
      next if entries.empty?

      if UberSuiteTimers.category_headers
        header_cmd = "*tm trackall #{category}"
        out << "<link id='tm_header_#{category}' value='#{UberSuiteTimers::CATEGORY_LABELS[category]}' cmd='#{header_cmd}' justify='left' left='0' top='#{top}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
        top += UberSuiteTimers::ROW_HEIGHT
      end

      if UberSuiteTimers.panel_headers
        idx = 0
        UberSuiteTimers.group_by_circle(entries).each do |circle_label, circle_entries|
          out << "<label id='tm_circle_#{category}_#{idx}' value='#{UberSuiteTimers.sanitize_xml(circle_label)}' justify='left' left='#{UberSuiteTimers.name_left}' top='#{top}' height='#{UberSuiteTimers::ROW_HEIGHT}' font='small' />"
          top += UberSuiteTimers::ROW_HEIGHT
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

    render_missing.call if UberSuiteTimers.missing_position == "bottom"

    # *tm totals -- always the very last thing rendered, regardless of
    # missing_position, same red-triangle/ignore mechanism as every other
    # row (see render_row) but without a track link, since a total isn't
    # a single trackable spell.
    if UberSuiteTimers.show_totals
      unless totals[:buffs].empty? && totals[:grand].empty?
        if UberSuiteTimers.category_headers
          out << "<link id='tm_totals_section_header' value='#{UberSuiteTimers::TOTALS_ICON} Totals' cmd='' justify='left' left='0' top='#{top}' height='#{UberSuiteTimers::ROW_HEIGHT}' />"
          top += UberSuiteTimers::ROW_HEIGHT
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
  # Inside UberSuiteTimers.in_pass each of the methods below works out its answer
  # once and hands back the same result for the rest of the pass. Outside
  # a pass (the *tm commands) they run as before.
  def self.in_pass
    return yield if Thread.current[:ubersuite_timers_pass]

    Thread.current[:ubersuite_timers_pass] = {}
    begin
      yield
    ensure
      Thread.current[:ubersuite_timers_pass] = nil
    end
  end

  def self.pass_memo(*key)
    pass = Thread.current[:ubersuite_timers_pass]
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
    UberSuiteTimers::PASS_MEMO_METHODS.each do |name|
      define_method(name) do |*args|
        UberSuiteTimers.pass_memo(name, *args) { super(*args) }
      end
    end
  end
  singleton_class.prepend(PassMemo)

  # Bonus text and casting-strength inputs (stats, circle ranks, level)
  # barely change from one snapshot to the next, yet working them out was
  # most of each timers pass (about 25 ms, three times a second). Keep each
  # answer for STEADY_TTL seconds across passes. The key carries every
  # *tm setting the answer reads, so a setbonus/enchant/tattoo/trandest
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

      manual = manual_bonuses.is_a?(Hash) ? manual_bonuses[UberSuiteTimers.key(name)] : nil
      key = [:bonus_summary, name.to_s, manual, weapon_enchant, mystic_tattoo.hash]
      UberSuiteTimers.steady_memo(key) { super }
    end

    def cs_circle_rank(circle)
      UberSuiteTimers.steady_memo([:cs_circle_rank, circle]) { super }
    end

    def cs_stat_bonus(stat)
      UberSuiteTimers.steady_memo([:cs_stat_bonus, stat]) { super }
    end

    def cs_effective_level
      UberSuiteTimers.steady_memo([:cs_effective_level, trandest_rank]) { super }
    end
  end
  singleton_class.prepend(SteadyMemo)
end

# The saved timer settings (lichwindows.yaml, shared with etimers_sagapanel).
def UberSuiteTimers.load_settings!
  @tm_settings = UberSuiteTimers.load_window_settings
  UberSuiteTimers.tracked = @tm_settings["timers"]["tracked"]
  UberSuiteTimers.ignored = @tm_settings["timers"]["ignored"]
  UberSuiteTimers.missing_position = @tm_settings["timers"]["missing_position"]
  UberSuiteTimers.sort_mode = @tm_settings["timers"]["sort_mode"]
  UberSuiteTimers.name_display = @tm_settings["timers"]["name_display"]
  UberSuiteTimers.panel_headers = @tm_settings["timers"]["panel_headers"]
  UberSuiteTimers.macros = @tm_settings["timers"]["macros"]
  UberSuiteTimers.category_headers = @tm_settings["timers"]["category_headers"]
  UberSuiteTimers.cat_offense = @tm_settings["timers"]["cat_offense"]
  UberSuiteTimers.cat_defense = @tm_settings["timers"]["cat_defense"]
  UberSuiteTimers.cat_both = @tm_settings["timers"]["cat_both"]
  UberSuiteTimers.show_bonuses = @tm_settings["timers"]["show_bonuses"]
  UberSuiteTimers.manual_bonuses = @tm_settings["timers"]["manual_bonuses"]
  UberSuiteTimers.weapon_enchant = @tm_settings["timers"]["weapon_enchant"]
  UberSuiteTimers.show_totals = @tm_settings["timers"]["show_totals"]
  UberSuiteTimers.show_bars = @tm_settings["timers"]["show_bars"]
  UberSuiteTimers.zelnorn_bonus = @tm_settings["timers"]["zelnorn_bonus"]
  UberSuiteTimers.gemstones = @tm_settings["timers"]["gemstones"]
  UberSuiteTimers.mystic_tattoo = @tm_settings["timers"]["mystic_tattoo"]
  UberSuiteTimers.duration_width = @tm_settings["timers"]["duration_width"]
  UberSuiteTimers.hide_arrows = @tm_settings["timers"]["hide_arrows"]
  UberSuiteTimers.trandest_rank = @tm_settings["timers"]["trandest_rank"]
  UberSuiteTimers.invoker_enabled = @tm_settings["timers"]["invoker_enabled"]
  UberSuiteTimers.duration_position = @tm_settings["timers"]["duration_position"]
  UberSuiteTimers.duration_format = @tm_settings["timers"]["duration_format"]
  UberSuiteTimers.abbr_mode = @tm_settings["timers"]["abbr_mode"]
end

# The *tm commands, as etimers_sagapanel handles them. Returns nil when
# handled, else the command (not one of these).
def UberSuiteTimers.handle_command(command)
  if command.strip.match?(/\A\*tm\s+(?:help|\?)\z/i)
    respond 'Timers: *tm run <spell number> runs a macro. *tm <spell number> <commands separated by > registers one.'
    respond 'Timers: *tm track <spell>, *tm untrack <spell>, *tm tracked, *tm ignore <entry>, and *tm unignore <entry> manage the display.'
    respond 'Timers: Use *tm macros to list registered macros, or open the Suite Timers tab for display settings.'
    respond 'Timers: *tm setbonus Surge of Strength|20 pAS pins an effect bonus. Remove it with *tm clearbonus Surge of Strength.'
    respond 'Timers: *tm gemstone Star Ruby|10 pAS, 5 pDS sets an always-on bonus. Use *tm gemstones to list them or *tm cleargemstone Star Ruby to remove one.'
    respond 'Timers: *tm mystictattoo 10 wisdom, 10 blunt weapons sets Mystic Tattoo. Use *tm mystictattoo to show it or *tm mystictattoo clear to remove it.'
    respond 'Timers: *tm enchant 35, *tm zelnorn 10, and *tm trandest 3 set weapon enchant, Zelnorn set bonus, and Transcend Destiny rank.'
  elsif command.strip =~ /\*tm\s+track\s+all\b/i
    added = UberSuiteTimers.track_all!
    UberSuiteTimers.push(force: true)
    respond "Timers: added #{added} new spell(s) to the watch list"
    nil
  elsif command.strip =~ /\*tm\s+track\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = UberSuiteTimers.spell_lookup(requested)
    if spell
      if UberSuiteTimers.track!(spell)
        UberSuiteTimers.push(force: true)
        respond "Timers now watching: #{spell.name} (#{spell.num})"
      else
        respond "Timers: already watching #{spell.name} (#{spell.num})"
      end
    else
      respond "Timers: could not find a spell matching '#{requested}'"
    end
    nil
  elsif command.strip =~ /\*tm\s+untrack\s+all\b/i
    UberSuiteTimers.untrack_all!
    UberSuiteTimers.push(force: true)
    respond "Timers: no longer watching anything"
    nil
  elsif command.strip =~ /\*tm\s+stop\b/i
    nums = UberSuiteTimers.untracked_active_spell_numbers
    if nums.empty?
      respond "Timers: nothing active to stop (everything active is tracked)"
    else
      UberSuiteTimers.send_stop_commands!(nums)
      respond "Timers: sending stop for #{nums.size} spell(s), one at a time: #{nums.join(', ')}"
    end
    nil
  elsif command.strip =~ /\*tm\s+untrack\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = UberSuiteTimers.spell_lookup(requested)
    num = spell ? spell.num : requested.to_i
    if UberSuiteTimers.untrack!(num)
      UberSuiteTimers.push(force: true)
      respond "Timers: no longer watching ##{num}"
    else
      respond "Timers: wasn't watching ##{num}"
    end
    nil
  elsif command.strip =~ /\*tm\s+tracked\s*\z/i
    if UberSuiteTimers.tracked.empty?
      respond "Timers: not watching any spells"
    else
      respond "Timers watch list:"
      by_circle = UberSuiteTimers.tracked.sort.group_by { |num| UberSuiteTimers.circle_num(num) }
      by_circle.keys.sort.each do |circle|
        respond "  #{Lich::Gemstone::Spells.get_circle_name(circle)}:"
        by_circle[circle].each do |num|
          spell = UberSuiteTimers.spell_lookup(num)
          respond "    #{num} #{spell ? spell.name : '(unknown)'}"
        end
      end
    end
    nil
  elsif command.strip =~ /\*tm\s+trackall\s+(spells|buffs|debuffs|cooldowns)\b/i
    category = Regexp.last_match(1).downcase.to_sym
    added = 0
    UberSuiteTimers.active_names(category).each do |name|
      spell = UberSuiteTimers.spell_lookup(name)
      next unless spell

      added += 1 if UberSuiteTimers.track!(spell)
    end
    UberSuiteTimers.push(force: true)
    respond "Timers: added #{added} new spell(s) from #{category} to the watch list"
    nil
  elsif command.strip =~ /\*tm\s+ignore\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    # Resolve a spell number (or fuzzy name) to its real name first --
    # ignoring the literal string "1605" does nothing, since category
    # entries are matched by name text, never by number.
    spell = UberSuiteTimers.spell_lookup(requested)
    name = spell ? spell.name : requested
    if UberSuiteTimers.add_ignored!(name)
      UberSuiteTimers.push(force: true)
      respond "Timers: hiding '#{name}'"
    else
      respond "Timers: already hiding '#{name}'"
    end
    nil
  elsif command.strip =~ /\*tm\s+unignore\s+all\b/i
    UberSuiteTimers.unignore_all!
    UberSuiteTimers.push(force: true)
    respond "Timers: no longer hiding anything"
    nil
  elsif command.strip =~ /\*tm\s+unignore\s+(.+?)\s*\z/i
    requested = Regexp.last_match(1)
    spell = UberSuiteTimers.spell_lookup(requested)
    name = spell ? spell.name : requested
    if UberSuiteTimers.remove_ignored!(name)
      UberSuiteTimers.push(force: true)
      respond "Timers: no longer hiding '#{name}'"
    else
      respond "Timers: wasn't hiding '#{name}'"
    end
    nil
  elsif command.strip =~ /\*tm\s+ignored\s*\z/i
    if UberSuiteTimers.ignored.empty?
      respond "Timers: nothing hidden"
    else
      respond "Timers hidden names:"
      resolved = []
      unresolved = []
      UberSuiteTimers.ignored.sort.each do |key|
        spell = UberSuiteTimers.spell_lookup(key)
        spell ? resolved << spell : unresolved << key
      end
      by_circle = resolved.group_by { |spell| UberSuiteTimers.circle_num(spell.num) }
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
  elsif command.strip =~ /\*tm\s+missing\s+(top|bottom)\b/i
    position = Regexp.last_match(1).downcase
    UberSuiteTimers.set_missing_position!(position)
    UberSuiteTimers.push(force: true)
    respond "Timers: Missing Spells now shown at the #{position}"
    nil
  elsif command.strip =~ /\*tm\s+(left|right)\b/i
    position = Regexp.last_match(1).downcase
    UberSuiteTimers.set_duration_position!(position)
    UberSuiteTimers.push(force: true)
    respond "Timers: duration now shown on the #{position} (#{position == 'left' ? 'in front of the icon' : 'after the name'})"
    nil
  elsif command.strip =~ /\A\*tm\s+time(?:\s+(native|compact))?\z/i
    requested = Regexp.last_match(1)
    format = requested ? UberSuiteTimers.set_duration_format!(requested.downcase) : UberSuiteTimers.cycle_duration_format!
    UberSuiteTimers.push(force: true)
    label = format == "compact" ? "compact (single unit, e.g. 45m/12h)" : "native (h:mm:ss)"
    respond "Timers: duration format is now #{label}"
    nil
  elsif command.strip =~ /\*tm\s+sort\s+(az|za|dhigh|dlow)\b/i
    mode = { "az" => "name_asc", "za" => "name_desc", "dhigh" => "duration_desc", "dlow" => "duration_asc" }[Regexp.last_match(1).downcase]
    UberSuiteTimers.set_sort_mode!(mode)
    UberSuiteTimers.push(force: true)
    respond "Timers: sort order is now #{mode}"
    nil
  elsif command.strip =~ /\*tm\s+display\s+(name|number|both)\b/i
    mode = Regexp.last_match(1).downcase
    UberSuiteTimers.set_name_display!(mode)
    UberSuiteTimers.push(force: true)
    respond "Timers: name display is now #{mode}"
    nil
  elsif command.strip =~ /\*tm\s+mystictattoo\s*\z/i
    stat = UberSuiteTimers.mystic_tattoo_stat
    skill = UberSuiteTimers.mystic_tattoo_skill
    if stat && skill
      respond "Timers Mystic Tattoo: #{UberSuiteTimers.mystic_tattoo_stat_value} #{stat}, #{UberSuiteTimers.mystic_tattoo_skill_bonus} #{skill}"
      respond "  Mystic Resonance: #{UberSuiteTimers.mystic_tattoo_resonance_active? ? 'ACTIVE' : 'inactive'}"
      respond "  Applied bonus: #{UberSuiteTimers.mystic_tattoo_resonance_bonus_summary || '(no CS/AS contribution)'}"
    else
      respond "Timers: Mystic Tattoo is not configured"
      respond "Enter bonuses such as 10 wisdom, 10 blunt weapons in the Mystic Tattoo field."
    end
    nil
  elsif command.strip =~ /\*tm\s+mystictattoo\s+clear\s*\z/i
    UberSuiteTimers.clear_mystic_tattoo!
    UberSuiteTimers.push(force: true)
    respond "Timers: cleared Mystic Tattoo stat and skill"
    nil
  elsif command.strip =~ /\*tm\s+mystictattoo\s+(.+?)\s*\z/i
    rest = Regexp.last_match(1)
    stat_bonus, stat_name, skill_bonus, skill_name =
      if rest =~ /\A([+-]?\d+)\s+(.+?)\s*,\s*([+-]?\d+)\s+(.+?)\s*\z/i
        [Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3), Regexp.last_match(4)]
      elsif rest =~ /\Astat\s+([+-]?\d+)\s+(.+?)\s+skill\s+([+-]?\d+)\s+(.+?)\s*\z/i
        [Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3), Regexp.last_match(4)]
      else
        [nil, nil, nil, nil]
      end

    if stat_bonus && UberSuiteTimers.set_mystic_tattoo!(stat_bonus, stat_name, skill_bonus, skill_name)
      UberSuiteTimers.push(force: true)
      respond "Timers: Mystic Tattoo set to #{UberSuiteTimers.mystic_tattoo_stat_value} #{UberSuiteTimers.mystic_tattoo_stat}, #{UberSuiteTimers.mystic_tattoo_skill_bonus} #{UberSuiteTimers.mystic_tattoo_skill}"
    else
      respond "Timers: invalid Mystic Tattoo bonus, stat, or skill"
      respond "  Bonuses must be 2, 4, 6, 8, or 10"
      respond "Enter bonuses such as 10 wisdom, 10 blunt weapons in the Mystic Tattoo field."
    end
    nil
  elsif command.strip =~ /\*tm\s+pheaders\b/i
    enabled = UberSuiteTimers.toggle_panel_headers!
    UberSuiteTimers.push(force: true)
    respond "Timers: spell circle headers in panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+headers\b/i
    enabled = UberSuiteTimers.toggle_category_headers!
    UberSuiteTimers.push(force: true)
    respond "Timers: category headers in panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+bonuses\b/i
    enabled = UberSuiteTimers.toggle_bonuses!
    UberSuiteTimers.push(force: true)
    respond "Timers: bonus sub-line under each entry: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+totals\b/i
    enabled = UberSuiteTimers.toggle_totals!
    UberSuiteTimers.push(force: true)
    respond "Timers: totals section at the bottom of the panel: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+bars\b/i
    enabled = UberSuiteTimers.toggle_bars!
    UberSuiteTimers.push(force: true)
    respond "Timers: progress bars in place of name/duration: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+totalscheck\b/i
    UberSuiteTimers.send_to_story(["Timers totals check -- everything currently being added up:"] + UberSuiteTimers.totals_debug_report)
    nil
  elsif command.strip =~ /\*tm\s+ragecheck\b/i
    respond "Timers ragecheck:"
    respond "  UberSuiteTimers.rage_buffs: #{UberSuiteTimers.rage_buffs.inspect}"
    respond "  UberSuiteTimers.rage_bonus: #{UberSuiteTimers.rage_bonus.inspect}"
    respond "  UberSuiteTimers.rage_seconds_left: #{UberSuiteTimers.rage_seconds_left.inspect}"
    respond "  UberSuiteTimers.bonus_summary('Rage Armor'): #{UberSuiteTimers.bonus_summary('Rage Armor').inspect}"
    respond "  UberSuiteTimers.show_bonuses: #{UberSuiteTimers.show_bonuses.inspect}"
    respond "  UberSuiteTimers.manual_bonuses['rage armor']: #{UberSuiteTimers.manual_bonuses['rage armor'].inspect}"
    nil
  elsif command.strip =~ /\*tm\s+set\s*bonus\s+(.+?)\s*\z/i
    rest = Regexp.last_match(1)
    name, text =
      if rest =~ /\A(.+?)\s*\|\s*(.+?)\s*\z/
        [Regexp.last_match(1), Regexp.last_match(2)]
      else
        UberSuiteTimers.split_name_and_text(rest)
      end

    if name && text && !text.to_s.empty?
      UberSuiteTimers.set_manual_bonus!(name, text)
      UberSuiteTimers.push(force: true)
      respond "Timers: bonus for '#{name}' set to: #{text} (stored under key '#{UberSuiteTimers.key(name)}')"
    else
      respond "Timers: could not tell where the name ends and the bonus text begins."
      respond "Either use a separator (*tm setbonus Soul Crusher|AS +20), or make sure"
      respond "the name is currently showing in the panel/tracked, then omit it:"
      respond "  *tm setbonus Soul Crusher AS +20"
    end
    nil
  elsif command.strip =~ /\*tm\s+clear\s*bonus\s+(.+?)\s*\z/i
    name = Regexp.last_match(1)
    if UberSuiteTimers.clear_manual_bonus!(name)
      UberSuiteTimers.push(force: true)
      respond "Timers: cleared the pinned bonus for '#{name}'"
    else
      respond "Timers: no pinned bonus was set for '#{name}'"
    end
    nil
  elsif command.strip =~ /\*tm\s+enchant\s+(\d+)\s*\z/i
    value = UberSuiteTimers.set_weapon_enchant!(Regexp.last_match(1))
    UberSuiteTimers.push(force: true)
    respond "Timers: weapon total enchant set to #{value} (Item Supercharger now shows Phys AS +#{value / 2})"
    nil
  elsif command.strip =~ /\*tm\s+zelnorn\s+(\d+)\s*\z/i
    value = UberSuiteTimers.set_zelnorn_bonus!(Regexp.last_match(1))
    UberSuiteTimers.push(force: true)
    respond "Timers: Zelnorn set bonus set to +#{value} bAS and +#{value} pAS in Grand Totals"
    nil
  elsif command.strip =~ /\*tm\s+gemstones?\s*\z/i
    if UberSuiteTimers.gemstones.empty?
      respond "Timers: no gemstones set"
    else
      respond "Timers gemstones:"
      UberSuiteTimers.gemstones.each_value { |gem| respond "  #{gem['name']}: #{gem['text']}" }
    end
    nil
  elsif command.strip =~ /\*tm\s+cleargemstone\s+(.+?)\s*\z/i
    name = Regexp.last_match(1)
    if UberSuiteTimers.clear_gemstone!(name)
      UberSuiteTimers.push(force: true)
      respond "Timers: cleared gemstone '#{name}'"
    else
      respond "Timers: no gemstone named '#{name}' was set"
    end
    nil
  elsif command.strip =~ /\*tm\s+gemstone\s+([^|]+?)\s*\|\s*([+-]?\d+.*)\z/i ||
        command.strip =~ /\*tm\s+gemstone\s+(.+?)\s+([+-]?\d+.*)\z/i
    name, text = Regexp.last_match(1).strip, Regexp.last_match(2)
    UberSuiteTimers.set_gemstone!(name, text)
    UberSuiteTimers.push(force: true)
    respond "Timers: gemstone '#{name}' set to: #{text} (added to Grand Totals)"
    nil
  elsif command.strip =~ /\*tm\s+gemstone\b/i
    respond "Timers: Enter a gemstone name and bonuses such as 10 pAS in the Suite Timers tab."
    nil
  elsif command.strip =~ /\*tm\s+(?:cat|category)\s+(o|offense|d|defense|b|both)\b/i
    key = Regexp.last_match(1).downcase
    case key
    when "o", "offense"
      enabled = UberSuiteTimers.toggle_cat_offense!
      label = "Offense"
    when "d", "defense"
      enabled = UberSuiteTimers.toggle_cat_defense!
      label = "Defense"
    else
      enabled = UberSuiteTimers.toggle_cat_both!
      label = "Both"
    end
    UberSuiteTimers.push(force: true)
    respond "Timers: #{label} category: #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+run\s+(\d+)\b/i
    num = Regexp.last_match(1).to_i
    if UberSuiteTimers.start_macro(num)
      respond "Timers: running macro for ##{num}"
    else
      respond "Timers: no macro registered for ##{num}"
    end
    nil
  elsif command.strip =~ /\*tm\s+clearmacro\s+(\d+)\b/i
    num = Regexp.last_match(1).to_i
    if UberSuiteTimers.remove_macro!(num)
      UberSuiteTimers.push(force: true)
      respond "Timers: removed macro for ##{num}"
    else
      respond "Timers: no macro registered for ##{num}"
    end
    nil
  elsif command.strip =~ /\*tm\s+macros\s*\z/i
    if UberSuiteTimers.macros.empty?
      respond "Timers: no macros registered"
    else
      respond "Timers macros:"
      UberSuiteTimers.macros.keys.sort.each do |num|
        spell = UberSuiteTimers.spell_lookup(num)
        respond "  #{num} #{spell ? spell.name : '(unknown)'}: #{UberSuiteTimers.macros[num]}"
      end
    end
    nil
  elsif command.strip =~ /\*tm\s+width\s+(\d+)\s*\z/i
    width = Regexp.last_match(1).to_i
    if UberSuiteTimers.set_duration_width!(width)
      UberSuiteTimers.push(force: true)
      respond "Timers: duration column width set to #{width}. Use the same value column width in the Suite Experience tab to align both panels."
    else
      respond "Timers: width must be a positive number"
    end
    nil
  elsif command.strip =~ /\*tm\s+hidearrows\b/i
    hidden = UberSuiteTimers.toggle_hide_arrows!
    UberSuiteTimers.push(force: true)
    respond "Timers: hide arrows #{hidden ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+abbr\b/i
    abbr = UberSuiteTimers.toggle_abbr!
    UberSuiteTimers.push(force: true)
    respond "Timers: name abbreviation #{abbr ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+invoker\b/i
    enabled = UberSuiteTimers.toggle_invoker!
    UberSuiteTimers.push(force: true)
    respond "Timers: Invoker row #{enabled ? 'ON' : 'OFF'}"
    nil
  elsif command.strip =~ /\*tm\s+trandest\s+(\d+)\s*\z/i
    rank = Regexp.last_match(1).to_i
    if UberSuiteTimers.set_trandest_rank!(rank)
      UberSuiteTimers.push(force: true)
      respond "Timers: Transcend Destiny rank set to #{rank} (phantom level #{Lich::Gemstone::Stats.level.to_i + rank} for Casting Strength)"
    else
      respond "Timers: Transcend Destiny rank must be 0-#{UberSuiteTimers::TRANDEST_MAX_RANK}"
    end
    nil
  elsif command.strip =~ /\*tm\s+save\s*\z/i
    UberSuiteTimers.save_all!
    respond "Timers: current settings saved to lichwindows.yaml"
    nil
  elsif command.strip =~ /\*tm\s+(\d+)\s+(.+)\z/i
    num = Regexp.last_match(1).to_i
    chain = Regexp.last_match(2).strip
    UberSuiteTimers.set_macro!(num, chain)
    UberSuiteTimers.push(force: true)
    spell = UberSuiteTimers.spell_lookup(num)
    respond "Timers: macro set for ##{num}#{spell ? " (#{spell.name})" : ''}: #{chain}"
    nil
  else
    command
  end
end

module UberSuiteTimers
  # The suite draws the timers itself on its next pass; a change needs no push.
  def self.push(**) = (@changed = true)
end
