# Text styles, and icons or text per window.

module Lode
  # --- Text style: a part's font, size and colours ---------------------------

  # The saved styles: { part id => { 'font', 'fixed', 'size', 'color', 'link', 'bg' } }.
  def self.style_saved
    st = settings['styles']
    st.is_a?(Hash) ? st.select { |id, h| id.is_a?(String) && h.is_a?(Hash) } : {}
  end

  # What the board draws with: the open Text Style's draft (so each change
  # shows at once), else the saved styles.
  def self.style_view
    src = @dialog && @dialog[:kind] == 'style' ? @dialog[:draft]['styles'] : style_saved
    src.to_h { |id, h| [id, h.dup.freeze] }
  end

  # Only what differs from the usual: no empty styles, no 100%.
  def self.style_clean(styles)
    styles.to_h { |id, h| [id, h.reject { |k, v| v.nil? || v == '' || (k == 'size' && v.to_i == 100) }] }.reject { |_, h| h.empty? }
  end

  # The parts on this board that have a text style, [id, name], in its order.
  def self.style_choices
    rects, = l6_layout
    names = custom_names
    rects.keys.select { |id| style_part?(id) }.map { |id| [id, l6_name({ names: names }, id)] }
  end

  # Whether the part is drawn as a story window (it has a fixed-width font then).
  def self.style_window?(id) = story_native? && (l6_story_id?(id) || (L6_FEEDS.include?(id) && !feed_pictures?))

  # Text Style for a part (its right-click menu, OPTIONS, or the dialog's own
  # Panel list): opened, or switched to that part.
  def self.style_open(id)
    choices = style_choices
    id = id.to_s
    id = choices.first&.first unless choices.any? { |c, _| c == id }
    return unless id

    dialog_open('style') unless @dialog && @dialog[:kind] == 'style'
    d = @dialog
    return unless d && d[:kind] == 'style'

    d[:draft]['part'] = id
    d[:sk] = d[:sk].to_i + 1 # its boxes show the new part's values
    d[:target] = 'color'
  end

  # The right-click menu's Usual text style: that part's text style gone,
  # saved (its status mode and icon size stay).
  def self.style_clear(id)
    id = id.to_s
    styles = style_saved
    return unless styles.key?(id)

    (kept = status_keys_of(styles[id])) ? styles[id] = kept : styles.delete(id)
    settings['styles'] = styles.empty? ? nil : styles
    save_settings
    msg "#{l6_name({ names: custom_names }, id)} is back to the usual text style."
  end

  # The parts with a setting of their own to reset: a text style, statuses
  # or icon size (settings['styles'][id]), or a NAME / NOUN switched.
  def self.part_resets(styles = style_saved)
    ids = styles.reject { |_, h| h.empty? }.keys
    ids + PART_SWITCHES.select { |_, sw| sw.any? { |k, v| settings[k].to_s != v } }.keys + hot_keys.values.map { |r| hot_bar_of(r) }.uniq
  end

  # The right-click menu's Reset to default settings: the part's text style,
  # statuses and icon size, and its own switches, as they first were. Where
  # it sits stays (CUSTOMIZE LAYOUT moves it).
  def self.part_reset(id)
    id = id.to_s
    styles = style_saved
    return unless part_resets(styles).include?(id)

    styles.delete(id)
    settings['styles'] = styles.empty? ? nil : styles
    hot_key_drop(*hot_keys.values.select { |r| hot_bar_of(r) == id }) if HOT_BARS.include?(id)
    PART_SWITCHES.fetch(id, {}).each { |k, v| settings[k] = { 'true' => true, 'false' => false }.fetch(v) { v.match?(/\A\d+\z/) ? v.to_i : v } }
    @looks_wanted = true if id == 'doll' # its looks are back on: draw them, as the menu's switch does
    # Text style open: its draft forgets the part too, so Okay keeps the reset.
    if @dialog && @dialog[:kind] == 'style'
      @dialog[:draft]['styles'].delete(id)
      @dialog[:sk] = @dialog[:sk].to_i + 1 if @dialog[:draft]['part'] == id
    end
    save_settings
    msg "#{l6_name({ names: custom_names }, id)} is back to its default settings."
  end

  # Right-click, Hide this module: as the x does under CUSTOMIZE LAYOUT.
  def self.part_hide(id)
    id = id.to_s
    return unless l6_ids.include?(id)

    l6_save(id, on: false)
    msg "#{l6_name({ names: custom_names }, id)} is hidden. To bring it back: CUSTOMIZE LAYOUT, then HIDDEN."
  end

  # The draft style of the part in the dialog.
  def self.style_draft
    dr = @dialog && @dialog[:draft]
    id = dr && dr['part']
    id && (dr['styles'][id] ||= {})
  end

  def self.style_set(key, value)
    st = style_draft
    return unless st

    case key
    when 'font', 'fixed'
      name = value.to_s.strip
      if name.empty? then st.delete(key)
      elsif name.match?(STYLE_FONT_RX) then st[key] = name
      else return dialog_note('A font name is letters, digits, spaces, dots and dashes.', error: true)
      end
    when 'size'
      n = value.to_f.round
      n == 100 || !n.positive? ? st.delete('size') : st['size'] = n.clamp(*STYLE_SIZES)
    when 'status' # '' follows the toolbar
      (mode = status_mode(value)) ? st['status'] = mode : st.delete('status')
    when 'ink'
      (ink = status_ink(value)) ? st['ink'] = ink : st.delete('ink')
    when 'icons'
      (px = icon_px(value.to_f.round.to_s)) ? st['icons'] = px : st.delete('icons')
    end
  end

  # A colour from the palette or typed; nil or :default: the usual one.
  def self.style_pick(hex)
    st = style_draft
    return unless st

    key = %w[link tile bg clothes].include?(@dialog[:target]) ? @dialog[:target] : 'color'
    if hex.nil? || hex == :default
      st.delete(key)
      return
    end

    value = hex.to_s.strip.downcase.sub(/\A(?!#)/, '#')
    return dialog_note('A color is #rrggbb, as #ffd75e.', error: true) unless value.match?(/\A#\h{6}\z/)

    st[key] = value
  end

  # A style with only its status keys (a window's status mode and icon size), or nil.
  def self.status_keys_of(st)
    kept = (st || {}).slice(*STATUS_STYLE_KEYS)
    kept.empty? ? nil : kept
  end

  # Usual style: the part's text style gone; its status mode and icon size stay.
  def self.style_reset
    d = @dialog
    id = d[:draft]['part'].to_s
    kept = status_keys_of(d[:draft]['styles'][id])
    kept ? d[:draft]['styles'][id] = kept : d[:draft]['styles'].delete(id)
    d[:sk] = d[:sk].to_i + 1
  end

  # Use on every panel: this part's text style for each part on the board
  # (each keeps its own status mode and icon size).
  def self.style_all
    d = @dialog
    dr = d[:draft]
    st = (dr['styles'][dr['part'].to_s] || {}).reject { |k, _| STATUS_STYLE_KEYS.include?(k) }
    style_choices.each do |id, _|
      both = st.merge(status_keys_of(dr['styles'][id]) || {})
      both.empty? ? dr['styles'].delete(id) : dr['styles'][id] = both
    end
    d[:sk] = d[:sk].to_i + 1
    dialog_note('Every panel has this style now. Okay keeps it; Cancel undoes it.')
  end

  # --- status windows: text or art, the ink, and the icon size ------

  # The settings key of a status window's usual icon size.
  ICON_SIZE_KEYS = { 'buffs' => 'effect-icons', 'debuffs' => 'effect-icons', 'players' => 'player-icons',
                     'creatures' => 'creature-icons', 'gems' => 'gem-icons' }.freeze
  ICON_PX_STEP = 2 # the right-click menu's Larger / Smaller

  # Changes a status window's own keys: in the open Text style's draft (its
  # Okay or Cancel then decides), else saved at once.
  def self.status_style_edit(id)
    if @dialog && @dialog[:kind] == 'style'
      dr = @dialog[:draft]['styles']
      st = (dr[id] ||= {})
      yield st
      dr.delete(id) if st.empty?
      @dialog[:sk] = @dialog[:sk].to_i + 1
    else
      styles = style_saved
      st = (styles[id] || {}).dup
      yield st
      st.empty? ? styles.delete(id) : styles[id] = st
      settings['styles'] = styles.empty? ? nil : styles
      save_settings
    end
  end

  # The toolbar's button: one mode for every window (their own choices go).
  def self.status_mode_all(mode)
    settings['icons'] = mode
    status_own_gone('status')
  end

  # The toolbar's second button: full color or grayscale, every window.
  def self.status_ink_all(ink)
    settings['icon-color'] = ink
    status_own_gone('ink')
  end

  # Takes one key out of every window's own style, and saves.
  def self.status_own_gone(key)
    strip = ->(styles) { styles.each_value { |h| h.delete(key) }.reject! { |_, h| h.empty? } }
    saved = style_saved.transform_values(&:dup)
    strip.(saved)
    settings['styles'] = saved.empty? ? nil : saved
    strip.(@dialog[:draft]['styles']) if @dialog && @dialog[:kind] == 'style'
    save_settings
  end

  # CREATURES' right-click menu: the target on its own row, or not.
  # ROUNDTIME's right-click menu: its look, its gauges' layout, the cast gauge.
  def self.rt_set(key, value)
    case key
    when 'rt-style', 'rt-layout'
      return unless (key == 'rt-style' ? RT_STYLES : RT_LAYOUTS).include?(value.to_s)

      settings[key] = value.to_s
    when 'rt-cast' then settings[key] = value ? true : false
    else return
    end
    save_settings
  end

  # The Roundtime part's gauges while it shows, on the board or in a module
  # of your own (nil otherwise, so a hidden part never redraws the page).
  def self.rt_state(l6)
    return nil unless part_read?(l6, 'rt')

    s = settings
    rt = { style: s['rt-style'].to_s, layout: s['rt-layout'].to_s, cast_on: s['rt-cast'].to_s != 'false',
           hard: rt_gauge(:hard, XMLData.roundtime_end), cast: rt_gauge(:cast, XMLData.cast_roundtime_end) }
    # The simple page has the seconds as text, which no browser clock counts: it is drawn again as they go.
    rt[:left] = %i[hard cast].map { |kind| rt_left(rt[kind]) } if simple?
    rt
  end

  # The whole seconds a gauge has left just now.
  def self.rt_left(gauge)
    return gauge[:secs].to_i unless gauge[:clock]

    ((gauge[:end_ms] / 1000.0) - Time.now.to_f).ceil.clamp(0, gauge[:total])
  end

  def self.rt_shown?(l6) = part_shown?(l6, 'rt')

  # Whether a part shows: on the board or in a panel of your own that shows.
  def self.part_shown?(l6, part)
    rects = (l6 || {})[:rects] || {}
    rects.key?(part) || ((l6 || {})[:panels] || {}).any? { |id, pn| rects.key?(id) && Array(pn[:parts]).include?(part) }
  end

  # Whether what is on a part is needed: it shows, or it is open on the simple
  # page, which lists the parts behind another tab too. Only for what a part
  # says: what LODE does because a part shows goes by part_shown?.
  def self.part_read?(l6, part)
    part_shown?(l6, part) || (simple? && simple_open.include?(part) && simple_ids(l6 || {}).include?(part))
  end

  # One gauge: the seconds left (as checkrt and checkcastrt count them),
  # the whole roundtime they belong to (its length when first seen) and how
  # much of the dial is lit. The whole stays once it is over, for the blocks.
  def self.rt_gauge(kind, ends)
    @rt_seen ||= {}
    ends = ends.to_f
    left = ends - Time.now.to_f + XMLData.server_time_offset.to_f
    seen = @rt_seen[kind]
    seen = @rt_seen[kind] = [ends, left.ceil.clamp(1, RT_MAX)] if left > 0.05 && seen&.first != ends
    total = seen ? seen[1] : 0
    return { secs: 0, step: 0, total: total } if left <= 0.05 || total.zero?

    if rt_clock?
      # The same every time it is read until the roundtime ends, so the page
      # is not redrawn for it; the browser counts it down.
      # The end is fixed when the roundtime is first seen, so a later
      # change in the clock offset does not redraw it either.
      end_ms = (seen[2] ||= ((ends + XMLData.server_time_offset.to_f) * 1000).round)
      return { clock: true, total: total, start_ms: end_ms - total * 1000, end_ms: end_ms }
    end

    { secs: left.ceil.clamp(1, total), step: (left / total * RtArt::DIAL_STEPS).ceil.clamp(1, RtArt::DIAL_STEPS), total: total }
  end

  # A part's right-click menu (or --creatures-fill= and the rest): its fill order.
  def self.fill_set(id, value)
    id = id.to_s
    return unless FILL_PARTS.key?(id) && fill_choices(id).include?(value.to_s)

    settings["#{id}-fill"] = value.to_s
    save_settings
  end

  # A list's right-click menu (or --creatures-bottom=on): start at the bottom of the part.
  def self.bottom_set(id, on)
    id = id.to_s
    return unless BOTTOM_PARTS.include?(id)

    settings["#{id}-bottom"] = on ? true : false
    list_tops[id] = 0
    save_settings
  end

  # CREATURES: its health as numbers, current, maximum, percent, any of them.
  CREATURE_HP_SHOWS = %w[current max percent].freeze
  CREATURE_HP_NAMES = { 'current' => 'HP: current', 'max' => 'HP: maximum', 'percent' => 'HP: percent' }.freeze

  def self.creature_hp_set(which, on)
    return unless CREATURE_HP_SHOWS.include?(which)

    settings["creature-hp-#{which}"] = on ? true : false
    save_settings
  end

  # What BARS shows, each on or off: [its setting, its name].
  BAR_SHOWS = { 'health' => ['bar-health', 'Health'], 'mana' => ['bar-mana', 'Mana'], 'stamina' => ['bar-stamina', 'Stamina'], 'spirit' => ['bar-spirit', 'Spirit'],
                'stance' => ['bar-stance', 'Stance'], 'burden' => ['bar-burden', 'Encumbrance'], 'mind' => ['bar-mind', 'Mind'],
                'weekly' => ['bar-weekly', "Your profession's resource, this week"], 'total' => ['bar-total', "Your profession's resource, in all"],
                'lum' => ['bar-lum', 'LUM: Gift of Lumnis'], 'fash' => ['bar-fash', "FASH: Fash'lo'nae's Tutelage"], 'rpa' => ['bar-rpa', 'RPA'],
                'scroll' => ['bar-scroll', '50%: experience scroll'] }.freeze
  # Your bars and bonus chips in BATTLE, each on or off there, whatever the BARS part shows: all but the resource's two.
  BATTLE_BAR_SHOWS = BAR_SHOWS.except('weekly', 'total').to_h { |what, (key, name)| [what, ["battle-#{key}", name]] }.freeze
  # The two roundtime bars among the compact ones: a switch of their own, as the ring under the doll shows the same.
  BATTLE_BAR_RT = ['battle-bar-rt', 'Roundtime and cast roundtime (with the compact bars)'].freeze

  # The two switches 1.0.0 had for several at once. ;lode --display-bonuses=off
  # and a settings file from then still turn off all of theirs.
  BAR_GROUPS = { 'display-resources' => %w[bar-weekly bar-total], 'display-bonuses' => %w[bar-lum bar-fash bar-rpa bar-scroll] }.freeze

  def self.split_bar_groups(all)
    BAR_GROUPS.each do |group, keys|
      next unless all[group] == false

      keys.each { |key| all[key] = false }
      all[group] = true
    end
    all
  end

  # The same for a file being read, on or off: its groups become the switches
  # they stand for, where the file does not have those itself.
  def self.bar_groups_read(data)
    BAR_GROUPS.each_with_object(data.dup) do |(group, keys), all|
      next unless [true, false].include?(all[group])

      keys.each { |key| all[key] = all[group] unless all.key?(key) }
      all[group] = true
    end
  end

  def self.bar_group_on?(group) = BAR_GROUPS.fetch(group).any? { |key| settings[key] != false }

  def self.bars_off = BAR_SHOWS.filter_map { |what, (key, _)| what.to_sym if settings[key] == false }

  def self.bar_show_set(what, on)
    return unless BAR_SHOWS.key?(what)

    settings[BAR_SHOWS[what][0]] = on ? true : false
    save_settings
  end

  # What CREATURES says over its list, each on or off: by its count's icon, or the bounty.
  CREATURE_SHOWS = { 'claw.creature' => 'creature-show-count', 'hazard.hazard' => 'creature-show-hazards', 'skull.dead' => 'creature-show-dead',
                     'bounty' => 'creature-show-bounty' }.freeze
  CREATURE_SHOW_NAMES = { 'claw.creature' => 'Creature count', 'hazard.hazard' => 'Hazard count', 'skull.dead' => 'Dead count', 'bounty' => 'Bounty' }.freeze

  def self.creature_shows = CREATURE_SHOWS.transform_values { |key| settings[key] != false }

  def self.creature_show_set(what, on)
    return unless CREATURE_SHOWS.key?(what)

    settings[CREATURE_SHOWS[what]] = on ? true : false
    save_settings
  end

  def self.creature_brief_set(on)
    settings['creature-brief'] = on ? true : false
    save_settings
  end

  # The creatures' right-click menu: each creature's own picture, or the sign every creature has.
  # A part's heading, from its right-click menu.
  def self.part_head_set(id, on)
    key = HEAD_PARTS[id.to_s] or return
    settings[key] = on ? true : false
    save_settings
  end

  def self.creature_pictures_set(on)
    settings['creature-pictures'] = on ? true : false
    save_settings
  end

  def self.target_row_set(on)
    settings['target-row'] = on ? true : false
    save_settings
  end

  # The doll's right-click menu: which doll to draw.
  def self.doll_pick(kind)
    kind = kind.to_s
    return unless DOLL_CHOICES.include?(kind)

    settings['doll'] = kind
    save_settings
  end

  # The doll's right-click menu: your own hair and skin on the doll, or the plain race doll.
  def self.doll_looks_set(on)
    settings['doll-looks'] = on ? true : false
    save_settings
    @looks_wanted = true
  end

  # The doll's right-click menu: the eyes, BACK and NERVES always, or only where you are hurt.
  def self.doll_hurt_set(on)
    settings['doll-hurt-only'] = on ? true : false
    save_settings
  end

  # The doll's right-click menu: PROFILE FULL read again, for new hair or a new color.
  def self.doll_looks_again
    @looks_read = nil
    @looks_wanted = true
  end

  # A window's right-click menu: its statuses in full color or grayscale.
  def self.status_window_ink(id, ink)
    id = id.to_s
    ink = status_ink(ink)
    return unless STATUS_WINDOWS.include?(id) && ink

    status_style_edit(id) { |st| st['ink'] = ink }
  end

  # A window's right-click menu: its statuses as text or art.
  def self.status_window_mode(id, mode)
    id = id.to_s
    mode = status_mode(mode)
    return unless STATUS_WINDOWS.include?(id) && mode

    status_style_edit(id) { |st| st['status'] = mode }
  end

  # A window's icon size now: its own, else the usual for its kind.
  def self.status_window_px(id, styles = style_view)
    icon_px((styles[id] || {})['icons']) || icon_px(settings[ICON_SIZE_KEYS[id]]) || ICON_PX_DEFAULTS[id]
  end

  # A window's right-click menu: icons step larger or smaller.
  def self.status_window_step(id, step)
    id = id.to_s
    return unless STATUS_WINDOWS.include?(id)

    px = (status_window_px(id) + step.to_i).clamp(*ICON_PX_RANGE)
    status_style_edit(id) { |st| st['icons'] = px }
  end
end
