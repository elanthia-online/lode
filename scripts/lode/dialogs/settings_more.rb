# SETTINGS' Timers and Calendar tabs (everything their typed words did, as
# boxes, lists and choices), and the order of SETTINGS' tabs.

module Lode
  # The order of SETTINGS' tabs: Frontend always first.
  SETTINGS_ORDERS = { 'grouped' => 'Grouped', 'az' => 'A-Z', 'za' => 'Z-A' }.freeze
  SETTINGS_ORDER_TIPS = { 'grouped' => 'The whole window first, then the parts from the story outward: what you read, you, the room, ' \
                                       'your timers, then the tools',
                          'az' => 'Alphabetical', 'za' => 'Reverse alphabetical' }.freeze
  SETTINGS_TAB_H = 35.4 # one tab's height in the list down the left

  def self.settings_order = SETTINGS_ORDERS.key?(settings['settings-order'].to_s) ? settings['settings-order'].to_s : 'grouped'

  def self.settings_sorted(sections, order = settings_order)
    first, rest = sections.partition { |s| s[:name] == 'Frontend' }
    rest = case order
           when 'az' then rest.sort_by { |s| s[:name].downcase }
           when 'za' then rest.sort_by { |s| s[:name].downcase }.reverse
           else rest
           end
    first + rest
  end

  # A tab's name as a key (its group keeps its fields through a new order).
  def self.settings_slug(name) = name.downcase.gsub(/[^a-z0-9]+/, '_')

  # The settings box's own fields (not saved as they are: special_setting_save).
  def self.special_setting?(key)
    key.start_with?('tm-') || key == 'cal-mine-text' || key.match?(/\Acal-(?:al|hd)-\h{10}\z/)
  end

  # SETTINGS opened at one tab (or turned to it, when it is open).
  # The SETTINGS tab each part's right-click menu opens (Settings: ...).
  # Room, compass and hands have nothing of their own: Frontend
  # has what they share (titles, dividers, outlines, the wheel).
  PART_SETTINGS = {
    'gems' => 'Gemstones', 'room' => 'Frontend', 'compass' => 'Frontend', 'players' => 'Players',
    'speech' => 'Communication', 'thoughts' => 'Communication', 'announcements' => 'Communication',
    'doll' => 'Doll', 'bars' => 'Bars', 'buffs' => 'Buffs and debuffs', 'debuffs' => 'Buffs and debuffs',
    'hands' => 'Frontend', 'timers' => 'Timers', 'bonuses' => 'AS/CS/DS/TD', 'rt' => 'Roundtime', 'hazards' => 'Hazards',
    'creatures' => 'Creatures', 'battle' => 'Battle', 'treasure' => 'Treasure', 'bigshot' => 'Bigshot', 'calendar' => 'Calendar',
    'inventory' => 'Inventory', 'hotbar' => 'Hotbars', 'hotmagic' => 'Hotbars', 'hotfav' => 'Hotbars', 'hotmagic2' => 'Hotbars', 'hotmagic3' => 'Hotbars',
    'story' => 'Story', 'prompt' => 'Command line', 'quick' => 'Quick links', 'map' => 'Map',
    **ESP_CHANNELS.transform_values { 'Communication' }
  }.freeze

  def self.part_settings(id) = PART_SETTINGS[id.to_s] || (l6_story_id?(id.to_s) ? 'Story' : 'Frontend')
  def self.part_settings_label(id) = "Settings: #{part_settings(id)}..."

  # The menu entry's callback, the same one every render.
  def self.part_settings_proc(events, id)
    @set_procs = { queue: events } unless @set_procs && @set_procs[:queue].equal?(events)
    @set_procs[id] ||= proc { events << [:dialog, :settings_at, part_settings(id)] }
  end

  def self.settings_at(name)
    dialog_open('settings')
    return unless @dialog && @dialog[:kind] == 'settings'

    @dialog[:stab] = name
    @dialog[:skey] = @dialog[:skey].to_i + 1
  end

  # A new order for the tabs, from the header: what was typed so far comes
  # along (the boxes are drawn again), and the tab that was open stays open.
  def self.settings_reorder(order, typed)
    d = @dialog
    return unless d && d[:kind] == 'settings' && SETTINGS_ORDERS.key?(order)

    settings['settings-order'] = order
    save_settings
    dr = d[:draft]
    typed.each { |k, v| dr['values'][k.to_s] = v unless v.nil? }
    dr['sections'] = settings_sections(order)
    d[:skey] = d[:skey].to_i + 1
  end

  # --- Timers ----------------------------------------------------------------------

  TM_SORTS = { 'duration_asc' => 'Least time left first', 'duration_desc' => 'Most time left first',
               'name_asc' => 'By name, A to Z', 'name_desc' => 'By name, Z to A' }.freeze
  TM_NAMES = { 'name' => 'Spell name (Spirit Warding I)', 'number' => 'Spell number (101)', 'both' => 'Number and name (101 Spirit Warding I)' }.freeze
  TM_TIMES = { 'native' => 'Hours, minutes and seconds (1:05:30)', 'compact' => 'One unit, never three digits (45s, 12m, 3h)' }.freeze
  TM_SIDES = { 'right' => 'After the name', 'left' => 'In front of the name' }.freeze
  TM_MISSING = { 'top' => 'At the top', 'bottom' => 'At the bottom' }.freeze
  # [key, LodeTimers reader, label, tip]: on and off.
  TM_SWITCHES = [
    ['tm-abbr', :abbr_mode, 'Shorten long names (Meditative Resistance (Puncture) shows as MedRes Puncture)', nil],
    ['tm-bars', :show_bars, 'A bar under each name that empties as its time runs out', nil],
    ['tm-x', :hide_arrows, 'An x on each entry, to hide it (it goes on the Hidden entries list below)', nil],
    ['tm-heads', :category_headers, 'A heading over each kind of spell', 'Click a heading in TIMERS to keep up every spell under it'],
    ['tm-circles', :panel_headers, 'Group spells by circle (Minor Spiritual, Major Elemental...)', nil],
    ['tm-cat-offense', :cat_offense, 'Spells that help you attack under a heading of their own (Offense)', nil],
    ['tm-cat-defense', :cat_defense, 'Spells that help you defend under a heading of their own (Defense)', nil],
    ['tm-cat-both', :cat_both, 'Spells that do both under a heading of their own (Both)', nil],
    ['tm-bonuses', :show_bonuses, 'Under each entry, the bonus it gives (+20 bAS, +10 DS...)', nil],
    ['tm-totals', :show_totals, 'Your grand totals at the end (AS, CS, DS and TD from everything together)', nil],
    ['tm-invoker', :invoker_enabled, 'When the Invoker is next in town (click it in TIMERS to walk there)', nil]
  ].freeze
  TM_TOGGLES = { abbr_mode: :toggle_abbr!, show_bars: :toggle_bars!, hide_arrows: :toggle_hide_arrows!, category_headers: :toggle_category_headers!,
                 panel_headers: :toggle_panel_headers!, cat_offense: :toggle_cat_offense!, cat_defense: :toggle_cat_defense!,
                 cat_both: :toggle_cat_both!, show_bonuses: :toggle_bonuses!, show_totals: :toggle_totals!,
                 invoker_enabled: :toggle_invoker! }.freeze

  # The timers' saved settings, read once if the TIMERS part has not started yet.
  def self.tm
    return nil unless defined?(LodeTimers)

    LodeTimers.load_settings! if LodeTimers.tracked.nil?
    LodeTimers.tracked.nil? ? nil : LodeTimers
  rescue StandardError
    nil
  end

  def self.tm_pick(key, label, names, tip = nil)
    { key: key, type: :select, label: label, options: names.map { |k, v| { value: k, label: v } }, tooltip: tip }.compact
  end

  def self.tm_box(key, label, example, tip: nil, rows: 4)
    { key: key, type: :textarea, label: label, example: example, rows: rows, tooltip: tip }.compact
  end

  def self.timer_settings_section(f)
    switch = TM_SWITCHES.to_h { |key, _, label, tip| [key, { key: key, type: :checkbox, label: label, tooltip: tip }.compact] }
    kinds = TIMER_KIND_NAMES.map { |k, name| { key: "tm-kind-#{k}", type: :checkbox, label: "Show #{name.downcase}" } }
    number = ->(key, label, max, tip) { { key: key, type: :number_input, label: label, min: 0, max: max, step: 1, tooltip: tip } }
    { name: 'Timers', about: 'Your spells, buffs, cooldowns and debuffs with the time each has left, and the spells you keep up that are not on you.',
      fields: [f.('timers-fill'), tm_pick('tm-sort', 'Order within each kind', TM_SORTS), tm_pick('tm-names', 'Show spells by', TM_NAMES),
               tm_pick('tm-time', 'How the time left is written', TM_TIMES), tm_pick('tm-time-side', 'Where the time left goes', TM_SIDES),
               switch['tm-abbr'], switch['tm-bars'], switch['tm-x']],
      more: [['What it shows', kinds + [tm_pick('tm-missing', 'Missing spells go', TM_MISSING)] +
        %w[tm-heads tm-circles tm-cat-offense tm-cat-defense tm-cat-both tm-bonuses tm-totals tm-invoker].map { |k| switch[k] },
              'Untick a kind to leave it out of TIMERS (the right-click menu has the same switches).'],
             ['Spells to keep up',
              [tm_box('tm-tracked', 'Spells to keep up: spell numbers or names, one per line or with commas between them',
                      '101, 103, 107, 401, Spirit Warding II'),
               tm_box('tm-macros', 'Recast commands: one spell per line, its number, a colon, then the commands with > between them',
                      '107: prep 107 > cast', tip: 'Sent one after another when you click the missing spell')],
              'A spell you keep up that is not on you shows under MISSING SPELLS, so you can see what to cast again. ' \
              'Click a spell\'s name in TIMERS to add it to this list. Clicking a missing spell casts it (INCANT), or sends its ' \
              'recast commands when it has some. Right-click TIMERS for "Keep up every spell on me now".'],
             ['Hidden entries',
              [tm_box('tm-ignored', 'Never show these: one name or spell number per line', "Wall of Thorns\n9084")],
              'The x on an entry adds it here. Delete a line to show that entry again.'],
             ['Bonuses for the totals',
              [number.('tm-enchant', "Your weapon's total enchant", 60, 'Item Supercharger adds half of it as physical AS'),
               number.('tm-zelnorn', 'Zelnorn (or another) set bonus', 50, 'Added to both bAS and pAS'),
               number.('tm-trandest', 'Transcend Destiny rank (0 to 10)', 10, 'Raises your level for Casting Strength'),
               { key: 'tm-tattoo', type: :text, label: 'Mystic Tattoo: its stat bonus, a comma, then its skill bonus (empty: none)',
                 placeholder: 'e.g. 10 wisdom, 10 blunt weapons', example: '10 wisdom, 10 blunt weapons (each bonus is 2, 4, 6, 8 or 10)' },
               tm_box('tm-gemstones', 'Always-on bonuses (gemstones, set bonuses): one per line, a name, a |, then the bonuses',
                      'Star Ruby | 10 pAS, 5 pDS', rows: 3),
               tm_box('tm-pinned', 'Bonuses Lich cannot read for an effect: one per line, its name, a |, then what it gives',
                      'Surge of Strength | 20 pAS', rows: 3)],
              'Lich cannot see these, so you tell LODE once. They are added into the grand totals and the AS/CS/DS/TD part. ' \
              'Bonuses are written as a number and a short name: bAS, pAS, bDS, pDS, CS, TD and so on, commas between them.']],
      note: "In TIMERS: click a name to keep that spell up (a spell with recast commands, or a missing one, is cast instead). " \
            "The x hides an entry. A heading (with headings on) keeps up every spell under it. The wheel scrolls.\n" \
            "Right-click TIMERS for the kinds it shows, its fill order, and: Keep up every spell on me now, " \
            "Stop the spells I do not keep up (STOP for each, one at a time), and Show the bonus math in the story.\n" \
            'Its font and colors: right-click it, then Text style...' }
  end

  def self.tm_value(key, t = tm)
    return nil unless t

    if (sw = TM_SWITCHES.find { |k, *| k == key })
      on = t.public_send(sw[1]) ? true : false
      return key == 'tm-x' ? !on : on
    end
    case key
    when /\Atm-kind-(\w+)\z/ then !timers_hidden.include?(Regexp.last_match(1).to_sym)
    when 'tm-sort' then t.sort_mode.to_s
    when 'tm-names' then t.name_display.to_s
    when 'tm-time' then t.duration_format.to_s
    when 'tm-time-side' then t.duration_position.to_s
    when 'tm-missing' then t.missing_position.to_s
    when 'tm-tracked' then Array(t.tracked).sort.join(', ')
    when 'tm-macros' then t.macros.sort.map { |num, chain| "#{num}: #{chain}" }.join("\n")
    when 'tm-ignored' then Array(t.ignored).sort.join("\n")
    when 'tm-enchant' then t.weapon_enchant.to_i
    when 'tm-zelnorn' then t.zelnorn_bonus.to_i
    when 'tm-trandest' then t.trandest_rank.to_i
    when 'tm-tattoo' then t.mystic_tattoo_stat ? "#{t.mystic_tattoo_stat_value} #{t.mystic_tattoo_stat}, #{t.mystic_tattoo_skill_bonus} #{t.mystic_tattoo_skill}" : ''
    when 'tm-gemstones' then t.gemstones.values.map { |g| "#{g['name']} | #{g['text']}" }.join("\n")
    when 'tm-pinned' then t.manual_bonuses.map { |name, text| "#{name} | #{text}" }.join("\n")
    end
  end

  # "name | text" lines as pairs (blank lines and lines with no | left out).
  def self.tm_pairs(text) = text.to_s.lines.filter_map { |l| l.split('|', 2).map(&:strip) if l.include?('|') }.reject { |n, v| n.empty? || v.empty? }

  # @return [Boolean] whether anything changed
  def self.tm_save(key, value, t = tm)
    return false unless t

    if (sw = TM_SWITCHES.find { |k, *| k == key })
      want = key == 'tm-x' ? !value : value
      return false if (t.public_send(sw[1]) ? true : false) == want

      t.public_send(TM_TOGGLES.fetch(sw[1]))
      return true
    end
    case key
    when /\Atm-kind-(\w+)\z/ then timers_show(Regexp.last_match(1), value)
    when 'tm-sort' then t.set_sort_mode!(value)
    when 'tm-names' then t.set_name_display!(value)
    when 'tm-time' then t.set_duration_format!(value)
    when 'tm-time-side' then t.set_duration_position!(value)
    when 'tm-missing' then t.set_missing_position!(value)
    when 'tm-tracked'
      want = value.split(/[,\n]/).map(&:strip).reject(&:empty?).filter_map do |word|
        spell = t.spell_lookup(word)
        msg("Timers: no spell matches '#{word}', so it is not kept up.") unless spell
        spell
      end
      nums = want.map(&:num)
      (Array(t.tracked) - nums).each { |num| t.untrack!(num) }
      want.each { |spell| t.track!(spell) }
    when 'tm-macros'
      lines = value.lines.map(&:strip).reject(&:empty?)
      wanted = lines.filter_map do |l|
        m = l.match(/\A(\d+)\s*[:=]\s*(.+)\z/)
        msg("Timers: '#{l}' is not a spell number, a colon and commands, so it was left out.") unless m
        m && [m[1].to_i, m[2].strip]
      end.to_h
      (t.macros.keys - wanted.keys).each { |num| t.remove_macro!(num) }
      wanted.each { |num, chain| t.set_macro!(num, chain) unless t.macros[num] == chain }
    when 'tm-ignored'
      want = value.lines.map(&:strip).reject(&:empty?).map { |w| (s = t.spell_lookup(w)) && w.match?(/\A\d+\z/) ? s.name : w }
      keys = want.map { |w| t.key(w) }
      (Array(t.ignored) - keys).each { |k| t.remove_ignored!(k) }
      want.each { |w| t.add_ignored!(w) }
    when 'tm-enchant' then t.set_weapon_enchant!(value)
    when 'tm-zelnorn' then t.set_zelnorn_bonus!(value)
    when 'tm-trandest' then t.set_trandest_rank!(value.to_i)
    when 'tm-tattoo'
      if value.strip.empty? then t.clear_mystic_tattoo!
      elsif !(m = value.match(/\A([+-]?\d+)\s+(.+?)\s*,\s*([+-]?\d+)\s+(.+?)\s*\z/)) || !t.set_mystic_tattoo!(m[1], m[2], m[3], m[4])
        msg('Timers: Mystic Tattoo is a stat bonus, a comma, then a skill bonus, each 2, 4, 6, 8 or 10 (10 wisdom, 10 blunt weapons). It was not changed.')
        return false
      end
    when 'tm-gemstones'
      want = tm_pairs(value)
      keys = want.map { |n, _| t.key(n) }
      (t.gemstones.keys - keys).each { |k| t.clear_gemstone!(t.gemstones[k]['name']) }
      want.each { |n, text| t.set_gemstone!(n, text) }
    when 'tm-pinned'
      want = tm_pairs(value)
      keys = want.map { |n, _| t.key(n) }
      (t.manual_bonuses.keys - keys).each { |k| t.clear_manual_bonus!(k) }
      want.each { |n, text| t.set_manual_bonus!(n, text) }
    else return false
    end
    t.push(force: true)
    true
  end

  # The TIMERS right-click menu's actions: [label, words after *lode, confirm].
  TIMER_ACTIONS = [
    ['Keep up every spell on me now', 'track all', nil],
    ['Stop the spells I do not keep up...', 'stop', 'Send STOP, one at a time, for every spell on you that is not on your keep-up list?'],
    ['Show the bonus math in the story', 'totalscheck', nil]
  ].freeze

  def self.timer_action(words)
    return unless TIMER_ACTIONS.any? { |_, w, _| w == words }

    @own_timers ? command_queue << [:timers, "*lode #{words}"] : msg('The timers are not running yet: show TIMERS first.')
  end

  # --- Calendar ----------------------------------------------------------------------

  CAL_ABOUT = { 'prime' => 'Prime: events on GemStone IV Prime', 'premium' => 'Premium: events for Premium members',
                'platinum' => 'Platinum: events on GemStone IV Platinum', 'general' => 'General: events for every instance',
                'houses' => 'Houses: events run by the player houses (CHEs)', 'mho' => 'MHOs: events run by Meeting Hall Organizations',
                'towncrier' => 'TownCrier: the player-run GS calendar (gstowncrier.com)', 'onslaught' => 'Onslaught: the next Gem Onslaught, from the game itself', 'mine' => 'Mine: the events you add yourself' }.freeze

  def self.cal_hex(text) = Digest::SHA256.hexdigest(text.to_s)[0, 10]

  def self.cal_warn_on?(mins) = settings["cal-warn-#{mins}"] != false
  def self.cal_warn_minutes = CAL_ALARM_MINUTES.select { |m| cal_warn_on?(m) }

  def self.calendar_settings_section(f)
    cal_carry_over # the old panel's settings first: Okay would be written over by them later
    yes = ->(key, label, tip = nil) { { key: key, type: :checkbox, label: label, tooltip: tip }.compact }
    alarms = cal_alarms.sort_by { |a| a['start'] }.map do |a|
      yes.("cal-al-#{cal_hex(a['key'])}", "#{cal_alarm_when(a)} - #{a['title']}", 'Untick to turn this alarm off')
    end
    hidden = cal_hidden.sort_by { |h| h['start'] }.map do |h|
      yes.("cal-hd-#{cal_hex(h['key'])}", "#{Time.at(h['start']).strftime('%a %b %-d, %-I:%M %p')} - #{h['title']}",
           'Untick to put it back on your calendar')
    end
    warn = CAL_ALARM_MINUTES.map { |m| yes.("cal-warn-#{m}", "#{cal_minutes(m)} before it starts") }
    { name: 'Calendar', about: 'The GemStone IV events calendars, with alarms, and events of your own.',
      fields: CAL_LIST.map { |c| yes.("cal-show-#{c[:key]}", CAL_ABOUT[c[:key]]) } +
        [yes.('cal-grouped', 'A section for each calendar (off: every calendar in one list, by day)', 'BY CALENDAR in the part switches it too')],
      more: [['Alarms', warn + [yes.('cal-summary', 'A minute after LODE starts, list the alarms I have set'), f.('alert-calendar'), f.('alert-calendar-sound')],
              "Click + beside an event's time in CALENDAR for an alarm (it turns into a gold dot). A CALENDAR ALARM line is written " \
              'in the story at each time ticked here.'],
             ['Alarms set', alarms.empty? ? [] : alarms,
              alarms.empty? ? 'None yet.' : 'Untick one to turn it off when you press Okay.'],
             ['Events you removed', hidden,
              hidden.empty? ? "None. The red #{CAL_REMOVE} beside an event takes it off your calendar." : 'Untick one to put it back when you press Okay.'],
             ['Your own events',
              [{ key: 'cal-mine-text', type: :textarea, rows: 5,
                 label: 'One event per line: how often (if it repeats), the date, the time, the title, then @ and where',
                 example: "weekly fri 8pm-10pm Guild night @ Lich 1438\n12/31 11pm New Year party @ the town square\n2027-01-02 allday Merchant day" }],
              'Dates: 2026-12-31, 12/31, today, tomorrow or a weekday (fri). Times: 8pm, 8:30pm, 20:30, an end after - (8pm-10pm), ' \
              'or allday; with no end it lasts an hour. How often: daily, weekly, monthly or yearly at the start of the line, ' \
              'or nothing for once. Delete a line to delete that event. + ADD in the part adds one too.']],
      note: "In CALENDAR: UPCOMING lists the next #{CAL_DAYS} days, WEEK a week, MONTH a month (click a day for its events). " \
            "< and > go back and on, TODAY comes back, BACK returns from a day or an event. Click an event for all it says: " \
            "where, when, its calendar, and GO2 buttons for the rooms it names (the room number is copied too, and go2 walks you there). " \
            "In BY CALENDAR, #{CAL_UP} moves a calendar's section up.\n" \
            'The calendars download when LODE starts and every 6 hours; REFRESH downloads them now. Times are in your computer\'s time zone.' }
  end

  def self.cal_mine_line(h)
    when_text = if h['time']
                  hour, min = h['time'].split(':').map(&:to_i)
                  start = hour * 60 + min
                  stop = (start + h['minutes'].to_i) % 1440
                  h['minutes'].to_i == 60 ? h['time'] : "#{h['time']}-#{format('%02d:%02d', stop / 60, stop % 60)}"
                else
                  'allday'
                end
    [h['repeat'], h['date'], when_text, h['title']].compact.join(' ') + (h['where'] ? " @ #{h['where']}" : '')
  end

  def self.cal_value(key)
    case key
    when 'cal-mine-text' then cal_my_list.sort_by { |h| [h['date'], h['time'].to_s] }.map { |h| cal_mine_line(h) }.join("\n")
    when /\Acal-(?:al|hd)-\h{10}\z/ then true
    end
  end

  def self.cal_save(key, value)
    case key
    when /\Acal-al-(\h{10})\z/
      return false if value

      hex = Regexp.last_match(1)
      cal_save_alarms(cal_alarms.reject { |a| cal_hex(a['key']) == hex })
    when /\Acal-hd-(\h{10})\z/
      return false if value

      hex = Regexp.last_match(1)
      cal_save_hidden(cal_hidden.reject { |h| cal_hex(h['key']) == hex })
    when 'cal-mine-text'
      lines = value.lines.map(&:strip).reject(&:empty?)
      keep, gone = cal_my_list.partition { |h| lines.include?(cal_mine_line(h)) }
      fresh = lines - keep.map { |h| cal_mine_line(h) }
      # Every new line is read before anything goes: with a mistake in one,
      # an event that was edited would be deleted and nothing put in its place.
      bad = fresh.filter_map { |line| (error = cal_add_check(line)) && [line, error] }
      bad.each do |line, error|
        why = error.start_with?(CAL_ADD_USAGE.first) ? 'It needs a date, a time and a title, in that order.' : error.split("\n").first
        msg("Calendar: '#{line}' was not added. #{why}")
      end
      unless bad.empty?
        msg('Calendar: your own events were left as they were, the ones you changed or deleted too. ' \
            'Fix that line in SETTINGS, Calendar and press Okay again.')
        return false
      end
      gone.each { |h| cal_delete(h['id']) }
      fresh.each { |line| cal_add(line) }
    else return false
    end
    true
  end

  def self.special_setting_value(key) = key.start_with?('tm-') ? tm_value(key) : cal_value(key)
  def self.special_setting_save(key, value) = key.start_with?('tm-') ? tm_save(key, value) : cal_save(key, value)
end
