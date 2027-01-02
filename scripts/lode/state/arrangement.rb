# Moving, sizing and saving the parts.

module Lode
  # --- the lists' scrolling (L6) ----------------------------------------------
  # Players, creatures and treasure: the first row shown of each, back to
  # the top in a new room. The largest each may take is what its last
  # drawing found (list_clamp).
  def self.list_tops = (@list_tops ||= Hash.new(0))
  def self.list_frac = (@list_frac ||= Hash.new(0.0))

  def self.list_view
    room = (XMLData.room_count rescue nil)
    unless room == @list_room
      @list_room = room
      L6_ROOM_LISTS.each do |id|
        list_tops.delete(id)
        list_frac.delete(id)
      end
    end
    list_tops.dup
  end

  # Scrolls a list by wheel pixels (positive: further down the list; 100 is
  # a notch, LIST_STEP rows), a touchpad's small moves adding up; a pane
  # (L6_PANES) by pixels. @return [Boolean] whether anything moved
  def self.list_scroll(id, pixels)
    was = list_tops[id]
    if L6_PANES.include?(id)
      list_tops[id] = (was + (pixels.to_f / 100 * LIST_STEP * ROW).round).clamp(0, list_max[id] || 0)
    else
      return false unless L6_LISTS.include?(id)

      pixels = -pixels.to_f if BOTTOM_PARTS.include?(id) && settings["#{id}-bottom"] == true
      rows = list_frac[id] + pixels.to_f / 100 * LIST_STEP
      n = rows.truncate
      list_frac[id] = rows - n
      list_tops[id] = (was + n).clamp(0, list_max[id] || 0)
    end
    list_tops[id] != was
  end

  # --- L6: your own arrangement ----------------------------------------------
  # Saved as settings['l6'] (Custom 1) or settings['board-<key>'] = { id => [x, y,
  # w, h, shown] } in board pixels; a part not saved yet is where L5 (or the board) has it. ARRANGE turns the parts into
  # frames. A drag comes as press, motion and release: only the newest
  # motion is drawn, at most 25 times a second, and release saves it.
  L6_PAINT = 0.04 # seconds between redraws while dragging
  L6_MAX = 4000 # no part larger than this
  L6_FAR = 8000 # nor further right or down: the widest board is 5120
  L6_DOUBLE = 0.45 # seconds: a second click on a corner this soon opens its size box

  def self.l6_lock = (@l6_lock ||= Mutex.new)

  # The toolbar moved onto the board (CUSTOMIZE LAYOUT: drag its grip, size
  # its right end): [x, y, w, h] with the board then starting at the top,
  # saved as the layout's 'toolbar'; nil while it is the strip across the top.
  def self.l6_bar_rect
    saved = settings[l6_slot].is_a?(Hash) ? settings[l6_slot] : {}
    r = saved['toolbar']
    return nil unless r.is_a?(Array) && r.size >= 3 && r[0, 3].all?(Integer)

    [r[0].clamp(0, L6_FAR), r[1].clamp(0, L6_FAR), r[2].clamp(L6_BAR_MIN_W, L6_MAX), l6_bar_h]
  end

  # Saves where the toolbar is (page pixels), or nil: back across the top.
  def self.l6_bar_save(rect)
    slot = l6_slot
    all = settings[slot].is_a?(Hash) ? settings[slot].dup : {}
    rect ? all['toolbar'] = rect.first(3).map(&:to_i) + [l6_bar_h, true] : all.delete('toolbar')
    settings[slot] = all
    save_settings
  end

  # Where the board's arrangement is saved: Custom 1 (L6) in settings['l6'],
  # a layout of your own in settings['custom<n>'], a resolution board in
  # settings['board-<key>'], so each keeps its own.
  def self.l6_slot
    key = settings['design'].to_s
    return key if CUSTOM_RX.match?(key) && layout_list.any? { |k, _| k == key }

    BOARD_KEYS.include?(key) ? "board-#{key}" : 'l6'
  end

  # Your own layouts besides Custom 1: [[key, name]], in their order.
  def self.layout_list
    src = settings['layouts']
    cached = @layout_list
    return cached[1] if cached && cached[0].equal?(src)

    list = Array(src).filter_map { |r| r.is_a?(Hash) && CUSTOM_RX.match?(r['key'].to_s) ? [r['key'].to_s, r['name'].to_s[0, 40]] : nil }
                     .uniq(&:first)
    @layout_list = [src, list]
    list
  end

  def self.layout_name(key) = design_label(key, layout_list)

  # Your layouts for a select (the page takes 512 options at most): the
  # first LAYOUT_PICK_MAX, and cur if it is further down.
  LAYOUT_PICK_MAX = 450
  def self.layout_pick_list(cur = settings['design'].to_s)
    list = layout_list
    return list if list.size <= LAYOUT_PICK_MAX

    top = list.first(LAYOUT_PICK_MAX)
    top.any? { |k, _| k == cur } ? top : top + list.select { |k, _| k == cur }
  end

  # The highest custom<n> in use (in the list or left in settings).
  def self.layout_top = ([1] + (layout_list.map(&:first) + settings.keys.grep(CUSTOM_RX)).map { |k| k[/\d+/].to_i }).max

  # A layout's whole arrangement, every part placed and shown or hidden, as
  # settings keeps it, so it no longer leans on any layout's starting
  # places. raw: an arrangement to read in that layout's place.
  def self.layout_copy(from, raw = nil)
    was = settings['design']
    settings['design'] = from.to_s
    slot = l6_slot
    had = settings.key?(slot)
    kept = settings[slot]
    settings[slot] = raw if raw
    rects, hidden = l6_layout
    saved = settings[slot].is_a?(Hash) ? settings[slot] : {}
    out = {}
    hidden.each do |id|
      r = saved[id]
      out[id] = (r.is_a?(Array) && r.size == 5 && r[0, 4].all?(Integer) ? r[0, 4] : l6_default(id)).map(&:to_i) + [false]
    end
    rects.each { |id, r| out[id] = r.map(&:to_i) + [true] }
    out['toolbar'] = saved['toolbar'] if saved['toolbar'].is_a?(Array)
    tabs = tabs_clean(saved['tabs'], rects.keys)
    out['tabs'] = tabs unless tabs.empty?
    out
  ensure
    if raw && slot
      had ? settings[slot] = kept : settings.delete(slot)
    end
    settings['design'] = was
  end

  def self.layout_shown(key) = layout_copy(key).count { |id, r| !%w[toolbar tabs].include?(id) && r[4] }

  # Whether a part not moved yet shows: on Custom 1 every part but those
  # added since (L6_ADDED, hidden until shown), on a board those it lays out.
  L6_ADDED = (%w[battle rt bigshot calendar inventory hotbar hotmagic hotfav hotmagic2 hotmagic3] + ESP_CHANNELS.keys).freeze

  # Where the channels listed before this one start, so that showing several covers none.
  def self.esp_before(id, &at) = ESP_CHANNELS.keys.take_while { |other| other != id }.to_h { |other| [other, at.call(other)] }

  def self.l6_default_on?(id)
    key = settings['design'].to_s
    BOARD_KEYS.include?(key) ? board_defaults(key).key?(id) : !L6_ADDED.include?(id)
  end

  # The shown parts as { id => [x, y, w, h] } in drawing order (the last
  # moved on top) and the hidden ones in L6_PARTS order.
  def self.l6_layout
    slot = l6_slot
    saved = settings[slot].is_a?(Hash) ? settings[slot].except('tabs') : {}
    rects = {}
    hidden = []
    # Parts never moved first, then the saved ones as they were saved.
    ids = l6_ids
    ((ids - saved.keys) + (saved.keys & ids)).each do |id|
      d = l6_default(id)
      r = saved[id]
      x, y, w, h, on = r.is_a?(Array) && r.size == 5 && r[0, 4].all?(Integer) ? r : d + [l6_default_on?(id)]
      if (nat = L6_NATURAL[id])
        z = l6_zoom(id, w)
        w = (nat[0] * z).round
        h = (nat[1] * z).round
      else
        w = w.clamp(l6_min(id)[0], L6_MAX)
        h = h.clamp(l6_min(id)[1], L6_MAX)
      end
      on == false ? hidden << id : rects[id] = [x.clamp(0, L6_FAR), y.clamp(0, L6_FAR), w, h]
    end
    # Bonuses (1.28.0) never placed, with the timers moved: where nothing else is.
    if slot == 'l6' && rects.key?('bonuses') && !saved.key?('bonuses') && saved.key?('timers')
      others = rects.reject { |id, _| id == 'bonuses' }
      @l6_bonus_spot = [others, l6_free_spot(others, SUITE_W, L6_BONUS_H)] unless @l6_bonus_spot&.first == others
      rects['bonuses'] = @l6_bonus_spot.last
    end
    # The quick links (1.35.0) in an arrangement made before them: in a gap
    # on the board, so it stays the size it was; else under the command line.
    if slot == 'l6' && rects.key?('quick') && !saved.key?('quick') && !saved.empty? && (pr = rects['prompt'])
      others = rects.reject { |id, _| id == 'quick' }
      unless @l6_quick_spot&.first == others
        boxes = others.values
        y = pr[1] + pr[3]
        clear = boxes.none? { |ox, oy, ow, oh| ox < pr[0] + pr[2] && pr[0] < ox + ow && oy < y + QUICK_H && y < oy + oh }
        under = [pr[0], clear ? y : boxes.map { |_, oy, _, oh| oy + oh }.max.to_i, pr[2], QUICK_H]
        @l6_quick_spot = [others, l6_quick_spot(boxes) || under]
      end
      rects['quick'] = @l6_quick_spot.last
    end
    [rects, hidden.sort_by { |id| ids.index(id) }]
  end

  # The widest gap inside the board that holds every quick link, wrapped to
  # its width, or nil. Corners are the parts' right and bottom edges.
  QUICK_SPOT_MIN_W = 200
  def self.l6_quick_spot(boxes)
    return nil if boxes.empty?

    bw = boxes.map { |x, _, w, _| x + w }.max
    bh = boxes.map { |_, y, _, h| y + h }.max
    keys = QUICK_LINKS.map(&:first)
    rows_h = ->(w) { quick_slots(keys, w).map { |s| s[3] }.uniq.size * QUICK_ROW + 2 }
    # How far right a strip from x over [y, y + h) reaches, or nil if a part covers x.
    reach = lambda do |x, y, h|
      right = bw
      boxes.each do |rx, ry, rw, rh|
        next if ry + rh <= y || ry >= y + h || rx + rw <= x

        return nil if rx <= x

        right = [right, rx].min
      end
      right
    end
    best = nil
    xs = ([0] + boxes.map { |x, _, w, _| x + w }).uniq.select { |x| x < bw }
    ys = ([0] + boxes.map { |_, y, _, h| y + h }).uniq.select { |y| y < bh }
    xs.product(ys).each do |x, y|
      right = reach.(x, y, QUICK_H)
      next unless right && right - x >= QUICK_SPOT_MIN_W

      h = rows_h.(right - x)
      next if y + h > bh || reach.(x, y, h) != right

      best = [x, y, right - x, h] if best.nil? || right - x > best[2] || (right - x == best[2] && h < best[3])
    end
    best
  end

  # Every part: L6's own and one per imported custom stream.
  def self.l6_ids = L6_IDS + saga_streams.map { |st| st['id'] } + own_panels.map { |p| p['id'] }

  # Where a part starts: L5's place, or a custom stream's under the command
  # line, the streams side by side.
  def self.l6_default(id)
    key = settings['design'].to_s
    return board_default(key, id) if BOARD_KEYS.include?(key)

    d = l6_defaults[id]
    return d if d
    # The map: the largest free space among the other parts' starting places.
    return (@l6_map_default ||= l6_free_spot(l6_defaults, *MAP_START).freeze) if id == 'map'
    # Roundtime (1.1.0) starts hidden: shown, it takes a free space of its size.
    return (@l6_rt_default ||= l6_free_spot(l6_defaults, *RT_START).freeze) if id == 'rt'
    return (@l6_battle_default ||= l6_free_spot(l6_defaults, *BATTLE_START).freeze) if id == 'battle'
    return (@l6_bigshot_default ||= l6_free_spot(l6_defaults, *BIGSHOT_START).freeze) if id == 'bigshot'
    return (@l6_inv_default ||= l6_free_spot(l6_defaults, *INV_START).freeze) if id == 'inventory'
    return (@l6_cal_default ||= l6_free_spot(l6_defaults, *CAL_START).freeze) if id == 'calendar'
    return (@l6_hot_default ||= l6_free_spot(l6_defaults, *HOTBAR_START).freeze) if id == 'hotbar'
    return (@l6_hotmagic_default ||= l6_free_spot(l6_defaults, *HOTMAGIC_START).freeze) if id == 'hotmagic'
    return (@l6_hotsplit_default ||= {})[id] ||= l6_free_spot(l6_defaults, *HOTMAGIC_START).freeze if HOT_SPLITS.include?(id)
    if ESP_CHANNELS.key?(id)
      return (@l6_esp_default ||= {})[id] ||= l6_free_spot(l6_defaults.merge(esp_before(id) { |other| l6_default(other) }), *ESP_START).freeze
    end
    # Favorites: clear of where the two bars start, so showing all three covers none.
    return (@l6_hotfav_default ||= l6_free_spot(l6_defaults.merge(HOT_BARS.to_h { |b| [b, l6_default(b)] }), *HOTFAV_START).freeze) if id == 'hotfav'

    ids = saga_streams.map { |st| st['id'] }
    i = ids.index(id) || 0
    _, py, pw, ph = l6_defaults['quick']
    w = pw / [ids.size, 1].max
    [i * w, py + ph + 2, w, L6_STREAM_H]
  end

  # Saves one part's place (rect, or where it was) and whether it is shown.
  def self.l6_save(id, rect = nil, on: true)
    return unless l6_ids.include?(id)

    slot = l6_slot
    all = settings[slot].is_a?(Hash) ? settings[slot].dup : {}
    rects, = l6_layout
    rect = battle_room(all, rects, on) if id == 'battle' && rect.nil?
    old = all[id].is_a?(Array) && all[id].size == 5 ? all[id][0, 4] : nil
    all.delete(id) # saved last, so drawn on top
    all['tabs'] = tabs_without(all['tabs'], id) if !on && all['tabs'] # hidden, it is no tab either
    all[id] = (rect || rects[id] || old || l6_default(id)).map(&:to_i) + [on]
    settings[slot] = all
    save_settings
  end

  # The Battle part goes under the story: shown, it takes its height from the
  # story's foot, hidden, the story has it back. One put anywhere else, or a
  # story that is hidden, too low or in tabs, is left alone.
  # @return [Array, nil] where to put the part, nil: where it was
  def self.battle_room(all, rects, on)
    story = rects['story']
    return if story.nil? || on == rects.key?('battle') || Array(all['tabs']).any? { |g| Array(g.is_a?(Hash) ? g['ids'] : g).include?('story') }

    x, y, w, h = story
    if on
      was = all['battle'].is_a?(Array) && all['battle'].size == 5 && all['battle'][0, 4].all?(Integer) ? all['battle'][0, 4] : nil
      tall = was ? was[3] : [BATTLE_H, (h * BATTLE_SHARE).floor].min
      spot = [x, y + h - tall, w, tall]
      return if (was && was != spot) || h - tall < BATTLE_STORY_MIN

      all['story'] = [x, y, w, h - tall, true]
      spot
    else
      spot = rects['battle']
      all['story'] = [x, y, w, h + spot[3], true] if spot[0] == x && spot[2] == w && spot[1] == y + h
      nil
    end
  end

  # What L6 draws besides the game: the parts' places and the arranging state.
  def self.l6_view
    return nil unless board?(settings['design'])

    raw, hidden = l6_layout
    rects, tabs = l6_framed(raw)
    # In a window of its own the map keeps its place here, but nothing is drawn
    # there; while arranging it still stands for the tabs attached to it.
    map_out = LodeMap.detached? && raw.key?('map') ? true : false
    rects = rects.except('map') if map_out && !(@l6_arrange && tabs.any? { |g| g[:host] == 'map' })
    d = @l6_drag
    names = custom_names
    s = @l6_size
    size = s && @l6_arrange && rects[s[:id]] ? s.merge(rect: rects[s[:id]], name: l6_name({ names: names }, s[:id])) : nil
    { arrange: @l6_arrange ? true : false, map_out: map_out, tabs: tabs_view(tabs), attach: tab_menu_view(raw, names), rects: rects, hidden: hidden, names: names, bar: l6_bar_rect,
      own: (own_windows + own_panels).map { |w| w['id'] }, resets: part_resets,
      panels: own_panels.to_h { |p| [p['id'], { parts: Array(p['parts']), across: p['across'] == true }] },
      menu: @l6_menu && @l6_arrange && !hidden.empty? ? true : false, dlg_menu: @dlg_menu ? true : false,
      options: @l6_options && @l6_arrange ? l6_options_state : nil, size: size,
      headless: headless_view, titles: l6_option_on?('part-titles'), dividers: l6_option_on?('part-dividers'), outlines: l6_option_on?('part-outlines'),
      drag: d && { id: d[:id], kind: d[:kind], now: d[:now] }, frozen: @l6_arrange || d ? @l6_frozen : nil }
  end

  # From the page's pointer handler: keeps only the newest position, and
  # queues one event for however many arrive before it is drawn.
  def self.l6_motion(events, x, y)
    l6_lock.synchronize do
      events << [:l6, :motion] unless @l6_motion
      @l6_motion = [x, y]
    end
  end

  def self.l6_take_motion
    l6_lock.synchronize do
      m = @l6_motion
      @l6_motion = nil
      m
    end
  end

  def self.l6_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # One drag event. @return [Symbol, nil] :view to redraw the frames, :saved
  # when the arrangement changed, nil when there is nothing to draw.
  def self.l6_handle(ev)
    return tab_handle(ev) if ev[3] == :tab || (@tab_drag && %i[motion release].include?(ev[1]))

    case ev[1]
    when :press
      _l6, _press, id, kind, x, y, scale, cw, ch, clicks = ev
      return dialog_drag_press(kind, x, y, clicks) if id == 'dlg'

      rects, = l6_layout
      top = l6_bar_rect ? 0 : l6_bar_h
      rects = rects.merge('toolbar' => l6_bar_rect || [0, -l6_bar_h, cw.to_i, l6_bar_h]) if id == 'toolbar'
      # The map's corner grip sizes it outside ARRANGE too.
      grip = !@l6_arrange && id == 'map' && kind == :size
      return nil unless (@l6_arrange || grip) && rects[id] && scale.to_f.positive?

      # A corner clicked twice: its size box. The page's own double-click
      # comes after the second press's release, if the corner was not
      # repainted between the clicks; it starts nothing else.
      if @l6_arrange && id != 'toolbar' && L6_CORNERS.key?(kind) && (clicks.to_i >= 2 || l6_double?(id, kind))
        @l6_click = nil
        l6_size_open(id)
        return :view
      end
      return nil if clicks.to_i >= 2

      @l6_click = nil
      @l6_size = nil
      # The board keeps its size while the grip is held, as while arranging.
      @l6_frozen = l6_board({ l6: l6_view.merge(frozen: nil) }) if grip
      l6_take_motion
      @l6_drag = { id: id, kind: kind, x0: x.to_i, y0: y.to_i, scale: scale.to_f, cw: cw.to_i, ch: ch.to_i, top: top,
                   from: rects[id], now: rects[id] }
      :view
    when :motion
      wait = L6_PAINT - (l6_now - @l6_painted.to_f)
      sleep(wait) if wait.positive?
      x, y = l6_take_motion
      d = @l6_drag
      return nil unless d && x

      return dialog_drag(d, x, y, false) if d[:id] == 'dlg'

      now = l6_dragged(d, x, y)
      return nil if now == d[:now]

      d[:now] = now
      @l6_painted = l6_now
      :view
    when :release
      d = @l6_drag
      return nil unless d

      return dialog_drag(d, ev[2], ev[3], true) if d[:id] == 'dlg'

      l6_take_motion
      @l6_drag = nil
      @l6_frozen = nil unless @l6_arrange
      # Let go where it was pressed (a hand's jitter): a click, which moves
      # nothing, though an edge in snapping reach or a size off a 5% step
      # would otherwise shift the part and lose a double-click's first click.
      still = (ev[2].to_i - d[:x0]).abs <= 2 && (ev[3].to_i - d[:y0]).abs <= 2
      now = still ? d[:from] : l6_dragged(d, ev[2], ev[3])
      if now == d[:from]
        # A corner clicked without moving: a second click soon opens its size box.
        @l6_click = L6_CORNERS.key?(d[:kind]) ? { id: d[:id], kind: d[:kind], t: l6_now } : nil
        return :view
      end

      @l6_click = nil
      if d[:id] == 'toolbar'
        # In page pixels; dropped in the top left corner it goes back across the top.
        x, y, w, = now
        y += d[:top]
        l6_bar_save(x <= L6_SNAP && y <= L6_SNAP ? nil : [x, y, w])
        return :saved
      end
      l6_save(d[:id], now)
      :saved
    when :size_set then l6_size_apply(*ev[2..])
    when :size_cancel
      @l6_size = nil
      :view
    end
  end

  def self.l6_double?(id, kind)
    c = @l6_click
    c && c[:id] == id && c[:kind] == kind && l6_now - c[:t] <= L6_DOUBLE
  end

  # Opens a part's size box; opening it again for the same part keeps what is typed.
  def self.l6_size_open(id)
    return if @l6_size && @l6_size[:id] == id

    @l6_size_rev = @l6_size_rev.to_i + 1
    @l6_size = { id: id, rev: @l6_size_rev, error: nil }
  end

  # The size box's Set (or Enter): the part at that size, its top left
  # corner where it is. A zoomed part keeps its shape, the largest that fits.
  # Anything else leaves the box open saying what it takes.
  # ltext: the box's lines, with fit from l6_line_fit and the lines it showed
  # when it opened: a new number there sets the height instead.
  # @return [Symbol] :saved, or :view to show why not
  def self.l6_size_apply(wtext, htext, ltext = nil, fit = nil)
    s = @l6_size
    return nil unless s && @l6_arrange

    rects, = l6_layout
    x, y, = rects[s[:id]]
    unless x
      @l6_size = nil
      return :view
    end
    name = l6_name({ names: custom_names }, s[:id])
    w, h = [wtext, htext].map { |t| t.to_s =~ /\A\s*(\d{1,5})\s*(?:px)?\s*\z/i ? Regexp.last_match(1).to_i : nil }
    if fit && ltext.to_s.strip != fit[2].to_s
      most = [((L6_MAX - fit[0]) / fit[1]).floor, 1].max
      n = ltext.to_s[/\A\s*(\d{1,4})\s*\z/, 1].to_i
      unless n.between?(1, most)
        s[:error] = "#{name}: type the lines to show as a whole number, 1 to #{most}."
        return :view
      end
      h = [(fit[0] + (fit[1] * n)).ceil, l6_min(s[:id])[1]].max
    end
    unless w && h
      s[:error] = "#{name}: type the width and the height as whole pixels, as 300 and 200."
      return :view
    end
    if (nat = L6_NATURAL[s[:id]])
      lo, hi = L6_ZOOM_RANGE
      z = [w.to_f / nat[0], h.to_f / nat[1]].min
      unless z.between?(lo, hi)
        s[:error] = "#{name} keeps its shape: from #{(nat[0] * lo).ceil} x #{(nat[1] * lo).ceil} " \
                    "to #{(nat[0] * hi).floor} x #{(nat[1] * hi).floor}."
        return :view
      end
      w = (nat[0] * ((z * 100).floor / 100.0)).round
      h = (nat[1] * l6_zoom(s[:id], w)).round
    elsif !w.between?(l6_min(s[:id])[0], L6_MAX) || !h.between?(l6_min(s[:id])[1], L6_MAX)
      s[:error] = "#{name}: from #{l6_min(s[:id])[0]} to #{L6_MAX} wide and #{l6_min(s[:id])[1]} to #{L6_MAX} tall."
      return :view
    end
    @l6_size = nil
    l6_save(s[:id], [x, y, w, h])
    :saved
  end

  # Where a dragged part is with the pointer at x, y: moved, or sized from
  # its corner (a zoomed part keeps its shape, in 5% steps), lined up with
  # the other parts' edges when close, and kept on the board.
  def self.l6_dragged(d, x, y)
    dx = (x.to_i - d[:x0]) / d[:scale]
    dy = (y.to_i - d[:y0]) / d[:scale]
    fx, fy, fw, fh = d[:from]
    rects, = l6_framed(arrange: true)
    others = rects.reject { |id, _| id == d[:id] }.values
    xs = [0] + others.flat_map { |ox, _, ow, _| [ox, ox + ow] }
    ys = [0] + others.flat_map { |_, oy, _, oh| [oy, oy + oh] }
    top = d[:top] || l6_bar_h
    if d[:id] == 'toolbar'
      return [fx, fy, (l6_snap_edge(fx + fw + dx, xs) - fx).round.clamp(L6_BAR_MIN_W, L6_MAX), fh] unless d[:kind] == :move

      nx = l6_snap(fx + dx, fw, xs).round.clamp(0, [d[:cw] - 40, 0].max)
      ny = l6_snap(fy + dy, fh, ys).round.clamp(-top, [d[:ch] - top - fh, -top].max)
      return [nx, ny, fw, fh]
    end
    if d[:kind] == :move
      nx = l6_snap(fx + dx, fw, xs).round.clamp(0, [d[:cw] - 20, 0].max)
      ny = l6_snap(fy + dy, fh, ys).round.clamp(0, [d[:ch] - top - 20, 0].max)
      return [nx, ny, fw, fh]
    end

    cx, cy = L6_CORNERS[d[:kind]] || [1, 1]
    if (nat = L6_NATURAL[d[:id]])
      gw = cx == 1 ? fw + dx : fw - dx
      gh = cy == 1 ? fh + dy : fh - dy
      z = [gw / nat[0], gh / nat[1]].max.clamp(*L6_ZOOM_RANGE)
      z = (z * 20).round / 20.0
      nw = (nat[0] * z).round
      nh = (nat[1] * z).round
      [cx == 1 ? fx : [fx + fw - nw, 0].max, cy == 1 ? fy : [fy + fh - nh, 0].max, nw, nh]
    else
      nx, nw = l6_sized_edge(fx, fw, dx, cx, xs, l6_min(d[:id])[0])
      ny, nh = l6_sized_edge(fy, fh, dy, cy, ys, l6_min(d[:id])[1])
      [nx, ny, nw, nh]
    end
  end

  # One axis of a part sized from a corner: the far edge (far = 1) moved by
  # delta with the near edge kept, or the near edge moved with the far one
  # kept; snapped to the edges, no smaller than min and not off the board.
  # @return [Array(Integer, Integer)] the near edge and the length
  def self.l6_sized_edge(pos, len, delta, far, edges, min)
    if far == 1
      [pos, (l6_snap_edge(pos + len + delta, edges) - pos).round.clamp(min, L6_MAX)]
    else
      stop = pos + len
      near = [l6_snap_edge(pos + delta, edges).round, 0].max
      size = (stop - near).clamp(min, L6_MAX)
      [stop - size, size]
    end
  end

  # A part's left (or top) edge at v, size long, moved so either of its
  # edges meets an edge in edges when one is within L6_SNAP.
  def self.l6_snap(v, size, edges)
    best = edges.flat_map { |e| [e - v, e - (v + size)] }.min_by(&:abs)
    best && best.abs <= L6_SNAP ? v + best : v
  end

  def self.l6_snap_edge(v, edges)
    e = edges.min_by { |k| (k - v).abs }
    e && (e - v).abs <= L6_SNAP ? e : v
  end

  # What the OPTIONS panel shows: each switch, the macro sets and the set in
  # use, the triggers set, and whether the keys reach the page.
  def self.l6_options_state
    { on: L6_OPTION_KEYS.to_h { |k| [k, l6_option_on?(k)] },
      sets: macro_sets.map { |name, list| [name, list.size] }, set: macro_set_index,
      triggers: (trigger_rules.size rescue 0), keys: macro_keys? }
  end

  def self.l6_option_on?(key) = L6_OPTIONS_OFF.include?(key) ? settings[key] == true : settings[key] != false

  # A switch in OPTIONS: saved, and the story painted again when it changes
  # how lines look.
  L6_REPAINT = %w[link-colors link-underline bold-over-highlights room-brackets mono-presets].freeze
  def self.l6_option(key)
    return unless L6_OPTION_KEYS.include?(key)
    return links_toggle if key == 'links'

    settings[key] = !l6_option_on?(key)
    save_settings
    story_repaint if L6_REPAINT.include?(key)
  end

  # The toolbar's L6 buttons and the frames' x.
  def self.l6_click(region)
    case region
    when 'l6_arrange'
      @l6_arrange = !@l6_arrange
      @l6_menu = false
      @l6_options = false
      @l6_drag = @l6_size = @l6_click = @tab_drag = @tab_menu = nil
      # The board keeps this size while arranging, so the page does not rescale under the mouse.
      @l6_frozen = @l6_arrange ? l6_board({ l6: l6_view.merge(frozen: nil) }) : nil
    when 'l6_reset'
      settings[l6_slot] = nil
      @l6_size = nil
      save_settings
      msg BOARD_KEYS.include?(settings['design'].to_s) ? "#{board_name(settings['design'])} is back to how it starts." : "#{layout_name(settings['design'])} is back to how it starts."
    when 'l6_menu'
      @l6_menu = !@l6_menu
      @l6_options = false
    when 'l6_options'
      @l6_options = !@l6_options
      @l6_menu = false
    when /\Al6_opt_([a-z-]+)\z/ then l6_option(Regexp.last_match(1))
    when /\Al6_optset_(\d+)\z/ then macro_use(Regexp.last_match(1).to_i)
    when 'l6_optdo_style' then style_open(nil)
    when 'l6_optdo_windows', 'l6_windows' then dialog_open('windows')
    when 'l6_optdo_panels', 'l6_panels' then dialog_open('panels')
    when /\Al6_optedit_(story|macros|text|all)\z/ then dialog_open(DIALOG_FOR_TAB.fetch(Regexp.last_match(1), 'settings'))
    when 'l6_saga' then dialog_open('transfer')
    when /\Al6_hide_(\w+)\z/
      hide = Regexp.last_match(1)
      l6_save(hide, on: false)
      @l6_menu = false
      @l6_size = nil if @l6_size && @l6_size[:id] == hide
    when /\Al6_show_(\w+)\z/
      id = Regexp.last_match(1)
      ESP_CHANNELS.key?(id) ? esp_module(id, true) : l6_save(id, on: true)
    end
  end

  def self.suite_state
    {
      hands: safely('hands', []) { hands_state },
      room: safely('room', {}) { room_state },
      players: safely('players', {}) { players_state },
      filters: safely('filters', {}) { filters_state },
      creatures: safely('creatures', {}) { creatures_state },
      effects: safely('effects', []) { effects_state },
      treasure: safely('treasure', {}) { treasure_state },
      feed: board?(settings['design']) ? safely('feed', {}) { feed_state } : nil,
      timers: board?(settings['design']) ? safely('timers', { live: false }) { timers_state } : nil,
      combat: board?(settings['design']) ? safely('combat', {}) { combat_state } : nil
    }
  end

  # Clicks anywhere on the canvas, by region key.
  def self.handle_region(region)
    # On the simple page a press leaves the focus on its button.
    prompt_refocus if board?(settings['design']) && !simple?
    # Outside an open dialog (its own chip too) the dialog closes, nothing
    # kept; outside a menu, the menu.
    kind = region[/\Adlg_([a-z]+)\z/, 1]
    dialog_close if @dialog && !DIALOG_TITLES.key?(kind)
    @bg_menu = false unless region.start_with?('bg_')
    @design_menu = false unless region.start_with?('design_')
    @dlg_menu = false unless region.start_with?('dlg_') && region != 'dlg_off'
    @l6_menu = false unless region.match?(/\Al6_(menu\z|show_)/)
    @l6_options = false unless region.start_with?('l6_opt')
    return if %w[menu_off dlg_off].include?(region)

    case region
    when 'bg_button' then @bg_menu = !@bg_menu
    when 'battle_art' then CreatureArt.start
    when /\Abg_(?:default|\h{6}|\d+_\d+)\z/
      pick = bg_pick(region)
      return unless pick

      settings['background'] = pick
      save_settings
      @bg_menu = false
    when 'design_menu'
      @design_menu = !@design_menu
      @bg_menu = @dlg_menu = false
    when 'design_layouts'
      @design_menu = false
      @dialog && @dialog[:kind] == 'layouts' ? dialog_close : dialog_open('layouts')
    when 'design_simple'
      @design_menu = false
      simple_switch
    when /\Adesign_(l[1-6]|custom\d+|#{BOARD_KEYS.join('|')})\z/o
      return if Regexp.last_match(1).start_with?('custom') && layout_list.none? { |k, _| k == Regexp.last_match(1) }

      settings['design'] = Regexp.last_match(1)
      save_settings
      @design_menu = false
      @l6_arrange = @l6_menu = @l6_options = false
      @l6_drag = @l6_size = @l6_frozen = nil
    when /\Al6_/ then l6_click(region)
    when 'dlg_menu' then @dlg_menu = !@dlg_menu
    when /\Aql_([a-z0-9]+)\z/ then quick_link(Regexp.last_match(1))
    when /\Adlg_(highlights|triggers|macros|settings|advanced)\z/
      @dlg_menu = false
      # The open dialog's own chip closes it, as Cancel does.
      @dialog && @dialog[:kind] == Regexp.last_match(1) ? dialog_close : dialog_open(Regexp.last_match(1))
    when /\Amap_/ then LodeMap.click(region)
    when /\Abmap_/ then battle_map_click(region)
    when /\Abgs_/ then bigshot_click(region)
    when /\Acal_/ then cal_click(region)
    when /\Ahot_/ then hot_click(region)
    when 'font_down', 'font_up'
      settings['font-scale'] = font_step(settings['font-scale'].to_f, region == 'font_up')
      save_settings
    when 'reader_toggle' then reader_command(nil)
    when 'icons_toggle'
      status_mode_all(next_status_mode(settings['icons']))
    when 'ink_toggle' then status_ink_all(next_status_ink(settings['icon-color']))
    when /\Aget(f?)_(-?\d+)\z/ then put "get ##{Regexp.last_match(2)}"
    when /\Afeed_newest_(\w+)\z/ then feed_scroll(Regexp.last_match(1).to_sym, nil)
    when /\Astory_newest_(\w+)\z/ then story_scroll(Regexp.last_match(1), nil)
    when /\Atmc_([0-9a-z_]+)\z/ then timer_click(Regexp.last_match(1))
    when 'timers_top' then timers_scroll(nil)
    when 'bonuses_top' then bonus_scroll(nil)
    when 'combat_refresh'
      LodeCharManager.open? ? msg('Not while the character manager is open: leave it first.') : LodeCombatStats.request!
    when 'cw_names'
      settings['creature-names'] = settings['creature-names'] == 'noun' ? 'full' : 'noun'
      save_settings
    when 'tw_names'
      settings['treasure-names'] = settings['treasure-names'] == 'noun' ? 'full' : 'noun'
      save_settings
    when /\Atgt_(\d+)\z/ then put "target ##{Regexp.last_match(1)}"
    when BATTLE_TRANSFER_KEY
      cmd = battle_transfer_cmd(region, (model || {})[:battle])
      put cmd if cmd
    when /\A(?:loot|dead)_(\d+)\z/ then put "loot ##{Regexp.last_match(1)}"
    when /\Askin_(\d+)\z/ then put "skin ##{Regexp.last_match(1)}"
    when /\Aexit_(\w+)\z/
      dir = Regexp.last_match(1)
      put dir if EXIT_LABEL.key?(dir)
    when /\Apfm?_/ then filter_click(region)
    when 'cw_action'
      cmd = creature_window&.bounty_action_cmd.to_s
      cmd =~ /\Abounty:\w+\z/ ? bounty_action(cmd) : msg('No bounty turn-in for this step.')
    else
      cmd, = doll_act(region, model || {})
      put cmd if cmd
    end
  end
end
