# The timers' state and clicks.

module Lode
  # --- the timers (L5) -------------------------------------------------------
  # etimers_sagapanel's active spells, effects, cooldowns, missing spells and
  # totals, built in (LodeTimers): it starts the first time L5 or L6 is
  # shown, on the same saved settings.
  TIMER_HOOK = 'lode_timers'.freeze
  TIMER_CMD = /\A\*lode(?:\s|\z)/i.freeze
  TIMER_STEP = 3 # rows per wheel notch

  def self.timer_module
    @own_timers && defined?(LodeTimers) ? LodeTimers : nil
  end

  def self.timers_tick
    return unless board?(settings['design']) && defined?(LodeTimers)
    return if @own_timers || @timers_failed

    t = LodeTimers
    t.load_settings!
    DownstreamHook.remove(TIMER_HOOK) rescue nil
    # First, like etimers: it reads the raw damage lines before any filter drops them.
    DownstreamHook.add(TIMER_HOOK, proc do |line|
      begin
        t.rusalka_observe(line)
        t.rage_observe(line)
      rescue StandardError
        nil # an observer error must never get the hook removed
      end
      line
    end, priority: 100, persist: false)
    @own_timers = true
  rescue StandardError => e
    @timers_failed = true
    msg "The timers could not start: #{e.message}"
  end

  # XML character references in etimers' icons and labels, as text.
  def self.unentity(text)
    text.to_s.gsub(/&#x(\h+);/) { [Regexp.last_match(1).hex].pack('U') }.gsub(/&#(\d+);/) { [Regexp.last_match(1).to_i].pack('U') }
        .gsub(/&(lt|gt|amp|quot|apos);/) { ENTITIES[Regexp.last_match(1)] }
  end

  def self.timers_back = (@timers_back ||= 0)
  def self.bonus_back = (@bonus_back ||= 0)

  # The AS/CS/DS/TD part's wheel, as the timers'.
  def self.bonus_scroll(notches)
    @bonus_back = notches.nil? ? 0 : (bonus_back + notches * TIMER_STEP).clamp(0, [@bonus_rows.to_i - 1, 0].max)
  end

  # The kinds the Timers part leaves out.
  def self.timers_hidden = settings['timers-hide'].to_s.split(',').map(&:to_sym) & TIMER_SECTIONS.map(&:first)

  # The Timers right-click menu: one kind shown or not, from the top of the list.
  def self.timers_show(kind, shown)
    kind = kind.to_s.to_sym
    return unless TIMER_KIND_NAMES.key?(kind)

    settings['timers-hide'] = (shown ? timers_hidden - [kind] : timers_hidden | [kind]).join(',')
    timers_scroll(nil)
    save_settings
  end

  def self.timers_scroll(notches)
    # Wheel down (positive) moves down the list; nil goes back to the top.
    @timers_back = notches.nil? ? 0 : (timers_back + notches * TIMER_STEP).clamp(0, [@timer_rows.to_i - 1, 0].max)
  end

  # The widest a counted time gets in its format, to size its label.
  def self.timer_time_w(clock, secs) = clock == 'compact' ? '00m' : (secs.to_f >= 3600 ? '0:00:00' : '00:00')

  # The countdown format the browser shows for *lode time's style, or nil
  # when this Lich cannot count it: then the page carries the time itself.
  def self.timer_clock_format(t)
    want = t.respond_to?(:duration_format) && t.duration_format == 'compact' ? 'compact' : 'clock'
    @countdown_formats ||= begin
      Array(Lich::WebUI::Contract::COUNTDOWN_LAYER.dig(:fields, :format, :shape, :values)).map(&:to_s)
    rescue StandardError
      []
    end
    fx_clock? && @countdown_formats.include?(want) ? want : nil
  end

  # A counting timer's seconds where the browser also runs its bar (see
  # timer_bar): only which color it is in, so the page is drawn again just
  # twice in its life, at ten minutes and at 1:40.
  def self.timer_band_secs(secs)
    s = secs.to_f
    return s unless s.finite?

    if s > 600 then 601.0
    elsif s > 100 then 600.0
    else 100.0
    end
  end

  # A counting timer's seconds as the page needs them: only as fine as its
  # bar and color can show (5 s in the last 1:40, 30 s to ten minutes,
  # 5 minutes beyond), so the page is drawn again only when either moves.
  def self.timer_held_secs(secs)
    s = secs.to_f
    return s unless s.finite?

    if s > 600 then (s / 300).ceil * 300.0
    elsif s > 100 then [(s / 30).ceil * 30.0, 600.0].min
    else [(s / 5).ceil * 5.0, 100.0].min
    end
  end

  # The end of a counting timer, in ms: the same every time it is read (an
  # end that wanders by under 2 s is the same end), so it is not redrawn.
  def self.timer_end_ms(name, secs)
    @timer_ends ||= {}
    end_ms = ((Time.now.to_f + secs.to_f) * 1000).round
    held = @timer_ends[name]
    @timer_ends[name] = end_ms unless held && (held - end_ms).abs < 2000
    @timer_ends[name]
  end

  # The rows etimers would show, in its order and by its settings: Invoker,
  # missing spells (top or bottom), each category (headers and circles when
  # on) and the totals. Clicks send etimers' own commands (see timer_click).
  # Seconds left, only as precise as the panel can show: the time and its
  # color change at whole seconds, and above 600 a bar moves less than a
  # pixel in 10 seconds. Finer values made every snapshot differ, so each
  # tick refreshed the whole page.
  def self.timer_secs(secs)
    s = secs.to_f
    return s unless s.finite?

    # Rounded up, so the 600 and 100 color thresholds still fall where they did.
    s > 600 ? (s / 10).ceil * 10.0 : s.ceil.to_f
  end

  # A row's name as the timers show it. etimers_sagapanel's own copy (used
  # while it runs) takes no category and numbers everything, so its number
  # comes off here the same way: none on buffs, debuffs and cooldowns, nor
  # on item effects from 9000 up (9084 Item Supercharger).
  def self.timer_name(t, name, category)
    return t.display_text(name, category) unless t.method(:display_text).arity == 1

    shown = t.display_text(name).to_s
    num = shown[/\A(\d+)(?=\s|\z)/, 1]
    return shown unless num && (LodeTimers::TEXT_ONLY_CATEGORIES.include?(category) ||
                                num.to_i >= LodeTimers::FIRST_PSEUDO_SPELL)

    rest = shown.sub(/\A\d+\s*/, '')
    return rest unless rest.empty?

    t.respond_to?(:abbreviate_name) ? t.abbreviate_name(name).to_s : name.to_s
  end

  # The totals as the Bonuses part shows them: grouped under AS, CS, DS, TD
  # and Other, each a value and a short name (bAS, pAS, MnS, MjS, Emp...),
  # names in order within a group. Only the grand totals: what the
  # character has, buffs, stats, skills and gear together.
  STAT_GROUPS = [['AS', /AS\z/], ['CS', /(?:CS|\A(?:min|maj)[SEM])\z/], ['DS', /DS\z/], ['TD', /TD\z/]].freeze
  STAT_SHORT = { 'minS' => 'MnS', 'majS' => 'MjS', 'minE' => 'MnE', 'majE' => 'MjE', 'minM' => 'MnM',
                 'spirCS' => 'Spir', 'elemCS' => 'Elem', 'mentCS' => 'Ment', 'sorcCS' => 'Sorc' }.freeze
  # A profession's own circle, by the CS label the timers give it.
  PROF_CS = { 'Empath' => %w[spirCS Emp], 'Cleric' => %w[spirCS Clr], 'Ranger' => %w[spirCS Rng],
              'Paladin' => %w[spirCS Pal], 'Wizard' => %w[elemCS Wiz], 'Bard' => %w[elemCS Brd],
              'Sorcerer' => %w[sorcCS Sor] }.freeze

  # @param grand [Array<Array(String, String)>] ["Grand Total pAS", "745"], ...
  # @return [Array<Array(String, Array)>] [["AS", [[name, short, value], ...]], ...]
  def self.stat_groups(grand, prof = (Stats.prof.to_s rescue ''))
    own, own_short = PROF_CS[prof]
    groups = Hash.new { |h, k| h[k] = [] }
    Array(grand).each do |name, value|
      label = name.to_s.sub(/\A(?:Grand )?Total /, '')
      head = STAT_GROUPS.find { |_, rx| label.match?(rx) }&.first || 'Other'
      short = label == own ? own_short : STAT_SHORT.fetch(label, label)
      groups[head] << [name.to_s, short, value]
    end
    (STAT_GROUPS.map(&:first) + ['Other']).filter_map do |head|
      list = groups[head]
      [head, list.sort_by { |_, short, _| short.downcase }] unless list.empty?
    end
  end

  def self.timers_state
    t = timer_module
    return { live: false } unless t

    # Each click is keyed by its command, so a click on a row that changed
    # (or went) as the page was drawn again runs nothing, never the row now there.
    # A second row with the same command (one spell under two names) gets
    # _2: the WebUI refuses a page whose regions share a key.
    cmds = {}
    cmd = lambda do |c|
      next nil if c.to_s.empty?

      base = Zlib.crc32(c.to_s).to_s(36)
      id = base
      n = 1
      id = "#{base}_#{n += 1}" while cmds.key?(id)
      cmds[id] = c.to_s
      id
    end
    rows = []
    clock = timer_clock_format(t)
    t.in_pass do
      if t.invoker_enabled
        row = { kind: :row, name: 'Invoker', time: t.invoker_row_value.to_s, secs: Float::INFINITY,
                cmd: cmd.(t::INVOKER_GO2_CMD), x: (cmd.('*lode invoker') unless t.hide_arrows), tip: 'Invoker: click to walk there',
                sec: :spells }
        state, left = t.respond_to?(:invoker_status) ? t.invoker_status : nil
        # Counted by the browser too, until the Invoker is here.
        if clock && state != :here && left.to_f.finite? && left.to_f.positive?
          row.merge!(time: clock == 'compact' ? '0s' : '0:00', time_w: timer_time_w(clock, left),
                     clock: { end: timer_end_ms('Invoker', left), format: clock })
        end
        rows << row
      end
      missing = lambda do
        list = t.missing_entries
        next if list.empty?

        rows << { kind: :head, text: 'Missing Spells', sec: :missing }
        list.each do |num, name|
          rows << { kind: :row, name: unentity(timer_name(t, name, nil)), time: '', missing: true,
                    cmd: cmd.(t.missing_spell_command(num)), x: (cmd.("*lode untrack #{num}") unless t.hide_arrows),
                    tip: "#{name} (#{num}) is not up: click to cast", sec: :missing }
        end
      end
      missing.call if t.missing_position == 'top'
      t::CATEGORY_ORDER.each do |category|
        entries = t.category_entries(category)
        next if entries.empty?

        sec = TIMER_COLUMN_OF.fetch(category, :spells)
        if t.category_headers
          rows << { kind: :head, text: unentity(t::CATEGORY_LABELS[category]).sub(/\s*-\s*Click to Track All\z/, ''),
                    cmd: cmd.("*lode trackall #{category}"), tip: 'Track every one of these', sec: sec, own: sec == category }
        end
        groups = t.panel_headers ? t.group_by_circle(entries) : [[nil, entries]]
        groups.each do |label, list|
          rows << { kind: :sub, text: unentity(label), sec: sec } if label
          list.each do |name, duration, secs|
            spell = t.spell_lookup(name)
            run = spell && (t.macros.key?(spell.num.to_i) || t.default_action_spell?(spell.num))
            row = { kind: :row, name: unentity(timer_name(t, name, category)), time: duration.to_s, secs: timer_secs(secs),
                    bar: t.show_bars ? true : false, cmd: cmd.(run ? "*lode run #{spell.num}" : "*lode track #{name}"),
                    x: (cmd.("*lode ignore #{t.key(name)}") unless t.hide_arrows),
                    tip: "#{name}: #{duration}#{run ? ' - click to recast' : ' - click to track'}", sec: sec }
            if clock && secs.to_f.finite? && secs.to_f.positive? && !duration.to_s.empty?
              # The browser counts it; the page keeps only what its bar and color need.
              ends = timer_end_ms(name.to_s, secs)
              held = (art || {})[:solid] ? timer_band_secs(secs) : timer_held_secs(secs)
              row.merge!(time: clock == 'compact' ? '0s' : '0:00', time_w: timer_time_w(clock, secs), secs: held,
                         clock: { end: ends, format: clock },
                         tip: "#{name}: ends at #{Time.at(ends / 1000.0).strftime('%-I:%M:%S %p')}#{run ? ' - click to recast' : ' - click to track'}")
            end
            rows << row
            summary = t.show_bonuses && t.bonus_summary(name)
            rows << { kind: :note, text: unentity(summary), sec: sec } if summary
          end
        end
      end
      if t.show_totals
        stat_groups(t.totals_entries[:grand]).each do |head, list|
          rows << { kind: :head, text: head, sec: :totals }
          list.each do |name, short, value|
            rows << { kind: :stat, text: short, value: value.to_s, tip: "#{name.sub(/\AGrand Total /, '')}: #{value}", sec: :totals,
                      x: (cmd.("*lode ignore #{t.key(name)}") unless t.hide_arrows) }
          end
        end
      end
      missing.call if t.missing_position == 'bottom'
    end
    # The columns' headers track all of a kind.
    track_all = %i[spells buffs cooldowns debuffs].to_h { |c| [c, cmd.("*lode trackall #{c}")] }
    hide = timers_hidden
    rows.reject! { |r| hide.include?(r[:sec]) }
    # Only what is still drawn can be clicked: a kind just hidden runs nothing.
    @timer_cmds = cmds.slice(*rows.flat_map { |r| [r[:cmd], r[:x]] }.compact, *track_all.values.compact)
    out = { live: true, rows: rows, left: t.duration_position == 'left', track_all: track_all, hide: hide,
            missing_low: t.missing_position == 'bottom', missing_top: t.missing_position == 'top' }
    # As far as the longest way it is drawn goes: the one-column list has a header (or None) for each kind more.
    @timer_rows = [rows.size, timer_list_lines(out).size].max
    out.merge(back: [timers_back, [@timer_rows - 1, 0].max].min)
  end

  # A timer row clicked: *lode commands run here; anything else (incant, ;go2)
  # is sent as if typed.
  def self.timer_click(id)
    c = (@timer_cmds || {})[id.to_s]
    return unless c
    return command_queue << [:timers, c] if c.match?(TIMER_CMD) && @own_timers

    do_client(c)
  end

  # *lode roster <profession|all>: eplayer_sagapanel's WHO PROFESSION lookup, one
  # profession after another, merged into the shared roster (professions never
  # change, so someone offline keeps the one already known).
  def self.pwparse(text)
    return msg('Not while the character manager is open: leave it first.') if LodeCharManager.open?

    f = LodeFilters
    names = f::PROFESSION_NAMES
    requested = text[PWPARSE_CMD, 1].to_s.strip
    list = if requested.casecmp?('all') then names
           else names.select { |p| p.casecmp?(requested) }
           end
    if list.empty?
      return msg("Choose one of #{names.join(', ')}, or all: *lode roster <profession|all>.") if requested.empty?

      return msg("'#{requested}' isn't a valid profession. Choose one of #{names.join(', ')}, or all.")
    end
    list.each_with_index do |profession, i|
      msg "looking up the #{profession} roster..."
      roster = profession_roster(profession)
      if roster == :invalid
        msg "the game rejected '#{profession}' as a profession."
      elsif roster == :timeout
        msg "no complete #{profession} roster came back in time. Try *lode roster #{profession.downcase} again."
      else
        roster.each { |name| f.profession_map[name.downcase] = profession }
        f.save_profession_map! unless roster.empty?
        left = list.size - i - 1
        msg "#{profession} roster updated (#{roster.size} player#{roster.size == 1 ? '' : 's'})#{" (#{left} more to go)" if left.positive?}."
      end
    end
  end

  # eplayer's fetch_profession_roster: WHO PROFESSION's reply sits in a mono
  # block (a "...:" header, the names, then "Total: N"); nothing outside it
  # is taken for a name, and the reply is kept out of the story.
  def self.profession_roster(profession, timeout: 6)
    names = []
    state = :before
    invalid = false
    hook = "lode_who_#{Time.now.to_f}"
    DownstreamHook.add(hook, proc do |line|
      clean = strip_xml(line).to_s
      case state
      when :before
        if clean =~ /^Valid options:/i
          invalid = true
          state = :done
          nil
        elsif line =~ /<output class=["']mono["']\s*\/>/i
          state = :header
          nil
        else
          line
        end
      when :header
        if clean.strip.empty?
          nil
        elsif clean.strip.end_with?(':')
          state = :capturing
          nil
        else
          state = :before
          line
        end
      when :capturing
        if clean =~ /^Total:\s*\d+/i || line =~ /<output class=["']["']\s*\/>/i
          state = :done
        else
          names.concat(clean.scan(/\S+/))
        end
        nil
      else
        line
      end
    end)
    fput "who profession #{profession.downcase}"
    ttl = Time.now + timeout
    sleep 0.05 until state == :done || Time.now > ttl
    return :invalid if invalid
    return :timeout unless state == :done

    names
  ensure
    DownstreamHook.remove(hook) if hook
  end

  def self.run_timer_command(text)
    rest = LodeTimers.handle_command(text)
    respond "#{rest.strip}: no such command (*lode help lists them)" if rest
  end
end
