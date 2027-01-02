# The toolbar and the whole page.

module Lode
  # The OPTIONS panel from x, y: the switches in two columns, the macro sets
  # to pick from under MACROS.
  # @return [Array(Integer, Integer)] its width and height
  def self.l6_options_panel(l, _src, o, x, y)
    pad = 6
    rh = L6_OPT_ROW
    pw = 2 * L6_OPT_COL + 3 * pad
    rows = []
    heading = ->(col, text) { rows << [col, :head, text] }
    L6_OPTIONS.each_with_index do |sections, col|
      sections.each do |title, list|
        heading.(col, title)
        list.each { |key, text, tip| rows << [col, :switch, key, text, tip] }
        if title == 'PARTS'
          rows << [col, :action, 'style', 'Text style of a part...', "A part's font, size, colors and background (or right-click the part)"]
          rows << [col, :action, 'panels', 'Custom modules...', 'Parts you pick, together in one module']
        end
        rows << [col, :action, 'windows', 'Custom streams...', 'Story windows of your own: the lines with words you pick, or a game stream'] if title == 'STORY WINDOWS'
      end
    end
    sets = o[:sets] || []
    unless sets.empty?
      heading.(1, 'MACRO SET IN USE')
      sets.first(10).each_with_index { |(name, n), i| rows << [1, :set, i, "#{name} (#{n})", "Use #{name} - Alt+#{i}"] }
    end
    rows << [1, :note, 'Macro keys need a newer Lich: see MACROS'] unless o[:keys]
    tall = [0, 1].map { |c| rows.count { |r| r[0] == c } }.max
    ph = pad + rh * tall + pad
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: pw, h: ph, color: PANEL_BG }
    l << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: y + 0.5, w: pw - 1, h: ph - 1, color: PANEL_EDGE, line_width: 1 }
    at = [0, 0]
    rows.each do |col, kind, *rest|
      cx = x + pad + col * (L6_OPT_COL + pad)
      cy = y + pad + rh * at[col]
      at[col] += 1
      case kind
      when :head
        label(l, cx, cy, L6_OPT_COL, rh, rest[0], CAPTION, size: CAP_SIZE * 0.8, strong: true, fixed: true)
      when :note
        label(l, cx, cy, L6_OPT_COL, rh, rest[0], rgb(224, 154, 30), size: L6_OPT_SIZE, fixed: true)
      when :action
        label(l, cx + 2, cy, 10, rh, U8[0x203A], GOLD, size: L6_OPT_SIZE, strong: true, fixed: true)
        label(l, cx + 14, cy, L6_OPT_COL - 14, rh, rest[1], VALUE, size: L6_OPT_SIZE, fixed: true)
        l << { kind: :region, key: "l6_optdo_#{rest[0]}", x1: cx, y1: cy, x2: cx + L6_OPT_COL, y2: cy + rh, label: spoken_tip(rest[1], rest[2]), activates: true }
      else
        on = kind == :switch ? (o[:on] || {})[rest[0]] : rest[0] == o[:set]
        box = PANEL_EDGE
        l << { kind: :rectangle, mode: :stroke, x: cx + 1.5, y: cy + 2.5, w: 8, h: 8, color: box, line_width: 1 }
        l << { kind: :rectangle, mode: :fill, x: cx + 3, y: cy + 4, w: 5, h: 5, color: GOLD } if on
        text = kind == :switch && rest[0] == 'triggers-on' ? "#{rest[1]} (#{o[:triggers].to_i} set)" : rest[1]
        label(l, cx + 14, cy, L6_OPT_COL - 14, rh, clip(text, 44), on ? VALUE : CAPTION, size: L6_OPT_SIZE, fixed: true)
        key = kind == :switch ? "l6_opt_#{rest[0]}" : "l6_optset_#{rest[0]}"
        l << { kind: :region, key: key, x1: cx, y1: cy, x2: cx + L6_OPT_COL, y2: cy + rh, label: spoken_tip(text, rest[2], on ? 'on' : 'off'),
               activates: true }
      end
    end
    [pw, ph]
  end

  # The toolbar row: L5's, then CUSTOMIZE LAYOUT (or DONE, RESET and HIDDEN while
  # arranging), with HIDDEN's list of parts to bring back under it.
  # @return [Array(Array<Hash>, Integer)] the layers and how tall they reach
  # Whether a toolbar menu (or a dialog) is open: a click anywhere else closes it.
  def self.l6_menu_open?(m)
    v = m[:l6] || {}
    m[:bg_menu] || m[:design_menu] || v[:dlg_menu] || v[:menu] || v[:options] || m[:dialog] ? true : false
  end

  # An open menu of the toolbar's, drawn as much larger as the text (A+): from
  # its own corner, kept inside the width, and no larger than the room for it.
  def self.l6_grow_menu(layers, cw, room)
    box = layers.find { |ly| ly[:kind] == :rectangle }
    x, y, w, h = box.values_at(:x, :y, :w, :h)
    k = [[font_scale, 1.0].max, (cw - 4) / w.to_f, room ? (room - y - 2) / h.to_f : FONT_RANGE.last].min
    k = [k, 1.0].max
    x0 = [x, cw - 2 - w * k].min.clamp(0, nil)
    # Whole pixels (a picture takes no less), but for an outline's half.
    at = ->(v, from, to) { (to + (v.floor - from) * k).round + (v % 1) }
    return layers if k <= 1 && x0 == x

    layers.map do |ly|
      if ly[:kind] == :region
        next ly.merge(x1: at.(ly[:x1], x, x0), x2: at.(ly[:x2], x, x0), y1: at.(ly[:y1], y, y), y2: at.(ly[:y2], y, y))
      end

      nx = at.(ly[:x], x, x0)
      ny = at.(ly[:y], y, y)
      ly = ly.merge(x: nx, y: ny, w: at.(ly[:x] + ly[:w], x, x0) - nx, h: at.(ly[:y] + ly[:h], y, y) - ny)
      ly[:font_size] ? ly.merge(font_size: (ly[:font_size] * k).round(2)) : ly
    end
  end

  # room: how far down its open menus may reach (the toolbar's own pixels), nil for no limit.
  def self.l6_toolbar(m, src, cw, room: nil)
    v = m[:l6] || {}
    l, x, menus = board_buttons(m, src)
    tool_menus = [] # those that open from the tools: they move with them
    left_end = x
    mark = l.size
    x = toolbar_filters(l, src, m[:suite] || {}, x + 9) + 8
    tools_at = [l.size, x]
    tool = lambda do |text, lit, key, tip, state = 'open'|
      w = fixed_chip_width(text)
      chip(l, src, x, 2, w, text, lit, key: key, tip: tip, fixed: true, state: state)
      x += w + 3
    end
    if v[:arrange]
      tool.('DONE', true, 'l6_arrange', 'Done arranging: the parts work again', '')
      back = BOARD_KEYS.include?(m[:design].to_s) ? "where #{board_name(m[:design])} starts" : 'where it starts'
      tool.('RESET', false, 'l6_reset', "Put every part back #{back}")
      open = (m[:dialog] || {})[:kind]
      tool.('IMPORT/EXPORT', open == 'transfer', 'l6_saga', 'Bring settings in from a file (yours, a backup, Saga\'s or Wrayth\'s), ' \
                                                           'or save them to one: pick the layout, streams, highlights, macros...')
      tool.('CUSTOM STREAMS', open == 'windows', 'l6_windows',
            'Story windows of your own: the lines with words you pick, or a game stream (familiar, deaths...)')
      tool.('CUSTOM MODULES', open == 'panels', 'l6_panels', 'Modules of your own: parts you pick, together in one you move and size as one')
      ox = x
      tool.('OPTIONS', v[:options] ? true : false, 'l6_options', 'Quick switches: parts, story windows, links, triggers and macros')
      if v[:options]
        with_font(1.0) { l6_options_panel(tool_menus.push([]).last, src, v[:options], ox, 14) } # l6_grow_menu enlarges it
      end
      hidden = v[:hidden] || []
      unless hidden.empty?
        mx = x
        tool.("HIDDEN #{hidden.size}", v[:menu], 'l6_menu', 'Parts you hid: click one to bring it back')
        if v[:menu]
          mw = hidden.map { |id| (text_w(l6_name(v, id), CHIP_SIZE, strong: true) / font_scale).ceil + 12 }.max
          lh = 4 + 13 * hidden.size
          list = tool_menus.push([]).last
          list << { kind: :rectangle, mode: :fill, x: mx, y: 14, w: mw, h: lh, color: PANEL_BG }
          list << { kind: :rectangle, mode: :stroke, x: mx + 0.5, y: 14.5, w: mw - 1, h: lh - 1, color: PANEL_EDGE,
                    line_width: 1 }
          hidden.each_with_index do |id, i|
            chip(list, src, mx + 3, 17 + 13 * i, mw - 6, l6_name(v, id), false, key: "l6_show_#{id}", tip: "Show #{l6_name(v, id)} again",
                                                                                fixed: true)
          end
        end
      end
    else
      tool.('CUSTOMIZE LAYOUT', false, 'l6_arrange', 'Move, size and hide the parts and the toolbar')
      map_on = (v[:rects] || {}).key?('map') || v[:map_out] == true
      tool.('MAP', map_on, 'map_toggle', map_on ? 'Hide the map' : 'Show the map (as ;map does)', 'on')
    end
    # Too wide for one row: the filters go under MENUS, unless the toolbar was
    # put where a second row is free (l6_bar_deep?) and holds them. Too wide without them
    # as well (a very narrow window or toolbar): they stay, and the filters and
    # the tools go to a second row, under the first, which keeps the layout
    # buttons and the dialogs.
    right = cw - 4
    menus_w = fixed_chip_width('MENUS')
    over = x + 8 + menus_w > right
    spare = tools_at[1] - (left_end + 9)
    filters_in = over && x - spare + 8 + menus_w <= right && !(l6_bar_deep?(v) && x + 4 - (left_end + 9) <= right)
    rows = over && !filters_in ? 2 : 1
    dx, dy = rows == 2 ? [4 - (left_end + 9), TOOLBAR_H] : [filters_in ? -spare : 0, 0]
    # Too wide for that second row as well (arranging, in a narrow window): the tools get a third, under the filters.
    rows = 3 if rows == 2 && x + dx > right
    if over
      seg = l.slice!(mark..)
      seg = seg.drop(tools_at[0] - mark) if filters_in
      if rows == 3
        l.concat(shift(seg.first(tools_at[0] - mark), dx, dy))
        seg = seg.drop(tools_at[0] - mark)
        dx, dy = 4 - tools_at[1], TOOLBAR_H * 2
      end
      l.concat(shift(seg, dx, dy))
      menus.concat(tool_menus.map { |menu| shift(menu, dx, dy) })
      x = rows > 1 ? left_end : x - spare
    else
      menus.concat(tool_menus)
    end
    l.unshift({ kind: :region, key: 'menu_off', x1: 0, y1: 0, x2: cw, y2: TOOLBAR_H * rows, label: 'Close the menu', activates: true }) if l6_menu_open?(m)
    # Wrayth's Options, along the right: each opens its dialog in this window.
    open = (m[:dialog] || {})[:kind]
    rx = right - DIALOG_TOOLS.sum { |_, text, _| fixed_chip_width(text) + 3 }
    if rx >= x + 8 && !filters_in
      DIALOG_TOOLS.each do |kind, text, tip|
        w = fixed_chip_width(text)
        chip(l, src, rx, 2, w, text, open == kind, key: "dlg_#{kind}", tip: tip, fixed: true, state: 'open')
        rx += w + 3
      end
    else
      # Too narrow for them all: one chip that drops them down.
      w = menus_w
      mx = [right - w, x + 3].max
      chip(l, src, mx, 2, w, 'MENUS', v[:dlg_menu] || open ? true : false, key: 'dlg_menu',
                                                                           tip: 'Highlights, triggers, macros and settings', fixed: true, state: 'open')
      if v[:dlg_menu]
        chips, dim = filters_in ? filter_chips(m[:suite] || {}, long: true) : [[], false]
        items = chips.map { |key, text, lit, tip| ["pf_#{key}", "FILTER #{text}", lit && !dim, tip, dim] } +
                DIALOG_TOOLS.map { |kind, text, tip| ["dlg_#{kind}", text, open == kind, tip, false] }
        mw = items.map { |_, text, *| fixed_chip_width(text) }.max + 6
        mx = [mx + w - mw, 0].max
        lh = 4 + 13 * items.size
        list = menus.push([]).last
        list << { kind: :rectangle, mode: :fill, x: mx, y: 14, w: mw, h: lh, color: PANEL_BG }
        list << { kind: :rectangle, mode: :stroke, x: mx + 0.5, y: 14.5, w: mw - 1, h: lh - 1, color: PANEL_EDGE,
                  line_width: 1 }
        items.each_with_index do |(key, text, lit, tip, off), i|
          chip(list, src, mx + 3, 17 + 13 * i, mw - 6, text, lit, key: key, tip: tip, dim: off, fixed: true)
        end
      end
    end
    if mono?
      l = to_mono(l)
      menus.map! { |menu| menu.any? { |ly| ly[:key].to_s.start_with?('bg_') } ? menu : to_mono(menu) }
    end
    # Drawn last, so they open over the buttons.
    menus.each { |menu| l.concat(l6_grow_menu(menu, cw, room)) }
    foot = menus.flatten.empty? ? 0 : l.filter_map { |ly| (ly[:y].to_f + ly[:h].to_f if ly[:kind] == :rectangle) }.max.to_f.ceil
    [l, [TOOLBAR_H * rows, foot].max, rows]
  end

  # The scale and canvas size of the last L6 render, for the drag handlers.
  def self.l6_geometry = @l6_geometry || [1.0, L6_MIN_W, 400]

  # One part's drag handlers (:move for its frame, :size for its corner).
  # The same procs on every render: WebUI keeps a drag going across repaints
  # only while its callbacks are unchanged, and refuses the release if not.
  def self.l6_pointer(events, id, kind)
    @l6_pointers = { queue: events } unless @l6_pointers && @l6_pointers[:queue].equal?(events)
    @l6_pointers[[id, kind]] ||= {
      pointer_press: proc do |ev|
        scale, cw, ch = Lode.l6_geometry
        events << [:l6, :press, id, kind, ev.payload[:x].to_i, ev.payload[:y].to_i, scale, cw, ch, ev.payload[:click_count].to_i]
      end,
      pointer_motion: proc { |ev| Lode.l6_motion(events, ev.payload[:x].to_i, ev.payload[:y].to_i) },
      pointer_release: proc { |ev| events << [:l6, :release, ev.payload[:x].to_i, ev.payload[:y].to_i] }
    }
  end

  # L6 as a page: the background, every shown part where it was put, then
  # the toolbar over them, so its menus open over the parts. While arranging
  # each part is a frame to drag, with a corner to size it and x to hide it.
  def self.render_l6(ui, m, src, events, handler, scale, cw, ch)
    v = m[:l6] || {}
    arrange = v[:arrange] ? true : false
    drag = v[:drag]
    rects = l6_live_rects(v)
    # The toolbar: across the top, or where it was put; while customizing a
    # grip to drag it by (and, put on the board, one to size it). Laid out
    # first: its rows (one, or two when it does not fit) set where the board starts.
    bar_zoom = l6_bar_zoom
    bar_at = l6_bar_live(v)
    grip = arrange ? L6_BAR_GRIP : 0
    tail = arrange && bar_at ? L6_BAR_END : 0
    bar_w = (((bar_at ? bar_at[2] : cw) - grip - tail) / bar_zoom).floor
    # Its open menus may reach the foot of the board, or its top when it sits low (l6_bar_flip).
    room = bar_at ? [ch - bar_at[1], bar_at[1] + l6_bar_h].max : ch
    bar, bar_h, rows = l6_toolbar(m, src, bar_w, room: (room / bar_zoom).floor)
    @l6_bar_rows = rows
    bar_top = l6_bar_h(rows)
    top = v[:bar] ? 0 : bar_top
    top_was = Thread.current[:lode_top]
    Thread.current[:lode_top] = top
    # In the saved order (the last moved on top), the one being dragged over all.
    order = rects.keys.each_with_index.sort_by { |id, i| [drag && drag[:id] == id ? 1 : 0, i] }.map(&:first)
    bg = hex_rgb(m[:background]) || BG
    back = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: cw, h: ch, color: bg }]
    if arrange
      grid = rgb(150, 158, 172, 0.08)
      (L6_GRID..cw).step(L6_GRID) { |gx| back << { kind: :rectangle, mode: :fill, x: gx, y: top, w: 1, h: ch, color: grid } }
      (L6_GRID..ch).step(L6_GRID) { |gy| back << { kind: :rectangle, mode: :fill, x: 0, y: top + gy, w: cw, h: 1, color: grid } }
    end
    at = ->(bx, by) { { x: (bx * scale).round, y: ((top + by) * scale).round } }
    bx, by, bfull = bar_at || [0, -top, cw]
    # Put on the board it has a strip of its own, so what is under it does not show through.
    if bar_at
      bar.unshift({ kind: :rectangle, mode: :fill, x: 0, y: 0, w: bar_w, h: TOOLBAR_H * rows, color: bg },
                  { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: bar_w - 1, h: TOOLBAR_H * rows - 1, color: rgb(150, 158, 172, 0.45),
                    line_width: 1 })
    end
    bar_px = bar_h * bar_zoom
    flip = bar_at && bar_h > TOOLBAR_H * rows && top + by + bar_px > ch
    bar = l6_bar_flip(bar, bar_h, rows) if flip
    bar_place = at.(bx + grip, flip ? by + bar_top - bar_px : by)
    # A story window scrolls by the wheel's pixels (a touchpad's small moves
    # add up) and splits where the pointer is (tall: its height on the page);
    # the feeds and timers move a notch at a time.
    wheel = lambda do |id, tall = nil|
      lambda do |ev|
        dy = ev.payload[:delta_y].to_f
        next if dy.zero?

        if id == 'story' || id.start_with?('cs_')
          at = tall&.positive? ? (ev.payload[:y].to_f / tall).round(3) : nil
          events << [:story_scroll, id, dy, at]
          next
        end
        if L6_LISTS.include?(id) || L6_PANES.include?(id)
          events << [:list_scroll, id, dy]
          next
        end
        n = dy.positive? ? [(dy / 100.0).round, 1].max : -[(-dy / 100.0).round, 1].max
        events << (%w[timers bonuses].include?(id) ? [id.to_sym, n] : [:feed, id.to_sym, n])
      end
    end
    # Over a panel of your own, the wheel goes to the part under the pointer (k: page pixels a panel pixel).
    panel_wheel = lambda do |slots, k|
      lambda do |ev|
        px = ev.payload[:x].to_f / k
        py = ev.payload[:y].to_f / k
        p, = slots.find { |_, sx, sy, sw, sh| px >= sx && px < sx + sw && py >= sy && py < sy + sh }
        wheel.(p).call(ev) if p && l6_wheel?(p)
      end
    end
    @l6_geometry = [scale, cw, ch]
    pointer = ->(id, kind) { l6_pointer(events, id, kind) }
    native = !arrange && m[:story_native] == true # from the model: the render never reads settings
    # (Those the browser scrolls itself.)
    window = ->(id) { native && (id == 'story' || id.start_with?('cs_') || (L6_FEEDS.include?(id) && !m[:feed_pictures])) }
    # Titles off, divider lines off (while arranging too, so OPTIONS shows them
    # at once), an outline round each part (not while arranging: the frames are).
    bare = v[:titles] == false
    lines_off = v[:dividers] == false
    outline = !arrange && v[:outlines] == true
    edge = rgb(150, 158, 172, 0.55)
    # A story window or the map, drawn inside its outline: the outline is on the board.
    inset = ->(x, y, w, h) { outline ? [x + 1, y + 1, w - 2, h - 2] : [x, y, w, h] }
    bare_was = Thread.current[:lode_bare]
    lines_was = Thread.current[:lode_nolines]
    Thread.current[:lode_bare] = bare
    Thread.current[:lode_nolines] = lines_off
    # Each part's text style; outside CUSTOMIZE LAYOUT a right-click menu to change it.
    styles = m[:styles] || {}
    menus = arrange || m[:early] ? [] : order.select { |id| style_part?(id) }
    # Before the login the words stand in the story, or the largest module without one.
    told = m[:early] && (rects.key?('story') ? 'story' : rects.max_by { |_, (_, _, w, h)| w * h }&.first)
    chips_was = Thread.current[:lode_chips]
    track_was = Thread.current[:lode_track]
    chips = Thread.current[:lode_chips] = {}.compare_by_identity
    panel_slots = {}
    corner_art = {} # the hazards behind the story
    corner_names = [] # how many and what they are, over it
    battle_live = nil # BATTLE taken apart, while its map is in a box of its own
    tabs = v[:tabs] || []
    tabbed = arrange ? [] : tabs.flat_map { |g| g[:ids] }
    parts = order.map do |id|
      x, y, w, h = rects[id]
      zoom = L6_NATURAL[id]
      z = zoom ? l6_zoom(id, w) : 1.0
      pw, ph = zoom || [w, h]
      ph = [(h / z).floor, 1].max if zoom && h < (ph * z).floor # a tab in a place too low for it
      st = styles[id]
      # Its size: drawn smaller and zoomed to fill the part (a story window's text grows instead).
      if !zoom && style_sizable?(id) && !window.(id) && (f = style_factor(st))
        z = f
        pw = (w / f).floor
        ph = (h / f).floor
      end
      # The bars: drawn at their own size in the columns that fit, then zoomed to fill the part.
      if id == 'bars'
        z, *bar_rows = l6_bars_fit(m, w, h)
        pw = (w / z).floor
        ph = (h / z).floor
      end
      # Each its own background, so a part laid over another hides it. What is
      # drawn on it goes by it too: the empty tracks, the hotbars' ink.
      behind = part_back(st, bg)
      Thread.current[:lode_back] = behind
      Thread.current[:lode_track] = track_for(behind)
      Thread.current[:lode_face] = st.is_a?(Hash) ? face_caps(st['font']) : nil
      layers = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: pw, h: ph, color: behind }]
      layers << { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: pw - 1, h: ph - 1, color: edge, line_width: 1 } if outline
      if window.(id) || id == 'map'
        back << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: top + y + 0.5, w: w - 1, h: h - 1, color: edge, line_width: 1 } if outline
      end
      if id == 'story' && !arrange
        listed = order.any? { |o| o == 'hazards' || Array((v[:panels] || {}).dig(o, :parts)).include?('hazards') } || !(m[:battle] || {})[:hazards].nil?
        corner_art[id], corner_names = hazard_corner_layers(m, src, pw, ph, listed)
      end
      layers.concat(corner_art[id]) if corner_art[id] && !window.(id)
      Thread.current[:lode_map_live] = id == 'battle' && !arrange
      if window.(id)
        section(layers, 0, l6_name(v, id).upcase, w: pw) unless id == 'story' || tabbed.include?(id) # its tab names it
      else
        part = if id.start_with?('cp_')
                 panel_slots[id] = l6_panel_slots(id, m, pw, ph)
                 l6_panel_layers(id, m, src, pw, ph, bare: bare, still: arrange)
               elsif bare && !zoom && !%w[bars map quick].include?(id)
                 with_font(l6_part_font(id, pw, ph, m)) { l6_bare_layers(id, m, src, pw, ph) }
               else
                 with_font(l6_part_font(id, pw, ph, m)) { l6_part_layers(id, m, src, pw, ph, bar_rows: id == 'bars' ? bar_rows : nil) }
               end
        part = l6_pane(id, part, pw, ph, (m[:lists] || {})[id].to_i) if L6_PANES.include?(id) && !arrange
        if id == 'inventory'
          part += with_font(l6_part_font(id, pw, ph)) { inv_count_layers(m[:inventory], pw, !arrange && (m[:lists] || {})[id].to_i.positive?) }
        end
        layers += m[:early] ? early_blank(id, part) : part
      end
      layers += corner_names if id == 'story' && !window.(id)
      with_font(l6_part_font(id, pw, ph)) { early_label(layers, m[:early], pw, ph) } if told == id
      layers = l6_restyle(layers, st, chips) if st.is_a?(Hash) && !st.empty?
      if id == 'battle'
        # The map behind its creatures runs to the part's edge: the outline again, over it.
        layers << layers[1] if outline && m[:battle_map] && (m[:battle] || {})[:map]
        # Clicks the map's: the browser moves it, in a box of its own.
        battle_live = Thread.current[:lode_map_live] && battle_map_live(layers, m[:battle_map], (m[:battle] || {})[:map] || {}, (scale * z).round(4), events)
        Thread.current[:lode_map_live] = nil
        layers = battle_live[:part] if battle_live
      end
      live = drag && drag[:id] == id
      if arrange
        layers = layers.reject { |ly| ly[:kind] == :region }
        note = if live && L6_CORNERS.key?(drag[:kind]) then zoom ? "#{(z * 100).round}%" : "#{w}x#{h}"
               end
        l6_frame(layers, (tab_group_of(v, id) || { ids: [id] })[:ids].map { |t| l6_name(v, t) }.join(' + '), pw, ph, live, note, left: (15 / z).ceil, right: (30 / z).ceil)
      end
      [id, x, y, w, h, z, pw, ph, trim(layers)]
    end
    Thread.current[:lode_bare] = bare_was
    Thread.current[:lode_map_live] = nil
    battle_map_on_page(battle_live ? true : false)
    Thread.current[:lode_nolines] = lines_was
    Thread.current[:lode_chips] = chips_was
    Thread.current[:lode_back] = nil
    Thread.current[:lode_track] = track_was
    Thread.current[:lode_face] = nil
    # Each corner's grip: an L in gold along its two edges, its tooltip naming the part.
    corner = lambda do |id, cx, cy|
      vx = cx == 1 ? 8 : 2
      hy = cy == 1 ? 8 : 2
      [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: 12, h: 12, color: rgb(12, 14, 18, 0.8) },
       { kind: :rectangle, mode: :fill, x: vx, y: 2, w: 2, h: 8, color: GOLD },
       { kind: :rectangle, mode: :fill, x: 2, y: hy, w: 8, h: 2, color: GOLD },
       { kind: :region, key: "l6_corner_#{id}", x1: 0, y1: 0, x2: 12, y2: 12,
         label: "Drag to size #{l6_name(v, id)} from this corner; double-click to type its size" }]
    end
    shut = ->(id) do
      l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: 12, h: 12, color: rgb(196, 72, 83, 0.8) }]
      label(l, 0, 0, 12, 12, 'x', VALUE, align: :center, size: 8, strong: true, fixed: true)
      l << { kind: :region, key: "l6_hide_#{id}", x1: 0, y1: 0, x2: 12, y2: 12, label: "Hide #{l6_name(v, id)} (HIDDEN brings it back)",
             activates: true }
    end
    bar = trim(bar)
    windows = parts.filter_map { |id, *| id if window.(id) }
    cmd = nil
    live = nil
    map_focus = map_at = battle_map_at = nil
    page_w = cw * scale
    page_h = ch * scale
    views = m[:story] || {}
    size_focus = nil
    quick_focus = nil
    dialog_focus = nil
    sizing = arrange ? v[:size] : nil
    arrange_drag = drag ? true : false
    behind = m[:dialog] || m[:early] ? true : false # before the login everything is inert, as behind a dialog
    boxes = []
    kb = m[:kb]
    kb_cid = nil
    ui.group(key: 'seams', padding: 0, border_width: 0, radius: 0, margin: 0, background: bg) do
      overlay(key: 'l6', positioned: true, clip_children: true) do
        # While a dialog is open what is behind it is inert: Tab and a screen
        # reader stay in the dialog. (Always a box of its own, so opening one
        # moves nothing on the page.)
        overlay(key: 'board', positioned: true, placement: { x: 0, y: 0 }, width: page_w.ceil, height: page_h.ceil, disabled: behind) do
          composite(key: 'l6_back', placement: { x: 0, y: 0 }, width: cw, height: ch, scale: scale, clip_layers: true, layers: back)
          parts.each do |id, x, y, w, h, z, pw, ph, layers|
            canvas = { key: "l6p_#{id}", width: pw, height: ph, scale: (scale * z).round(4), clip_layers: true, layers: layers,
                       a11y_role: 'group', a11y_label: Lode.l6_name(v, id), on: handler }
            # A right-click opens the part's menu (a left click's surface event goes nowhere: none is bound).
            if menus.include?(id) && HOT_PARTS.intersect?([id, *Array((v[:panels] || {}).dig(id, :parts))])
              # The hotbars: the button under the pointer has a menu of its own.
              spot = at.(x, y)
              grow = scale * z
              canvas.merge!(surface_events: true,
                            on: handler.merge(surface_activate: proc do |ev|
                              p = ev.payload
                              if p[:button].to_s == 'secondary'
                                events << [:quick, :hot_menu, id, p[:region]&.to_s, spot[:x] + (p[:x].to_f * grow).round, spot[:y] + (p[:y].to_f * grow).round]
                              end
                            end))
            elsif menus.include?(id) || (id == 'prompt' && !arrange) then canvas.merge!(surface_events: true, context_menu: "l6cm_#{id}")
            end
            if id == 'battle' && !arrange && m[:battle_map] && (m[:battle] || {})[:map]
              # Its menu opens under the strip, and its boxes (find a room, a note) too while the MAP part does not show.
              battle_map_at = [(x * scale).round, ((top + y + (Lode.title_px * 2)) * scale).round, (w * scale).round]
            end
            if arrange
              overlay(key: "l6m_#{id}", placement: at.(x, y), pointer_events: true, pointer_tracking: true, on: pointer.(id, :move)) do
                composite(**canvas)
              end
              L6_CORNERS.each do |kind, (cx, cy)|
                tag = kind == :size ? '' : kind.to_s.delete_prefix('size_')
                overlay(key: "l6s#{tag}_#{id}", placement: at.(x + cx * (w - 12), y + cy * (h - 12)), pointer_events: true,
                        pointer_tracking: true, on: pointer.(id, kind)) do
                  composite(key: "l6sc#{tag}_#{id}", width: 12, height: 12, scale: scale, layers: corner.(id, cx, cy))
                end
              end
              composite(key: "l6x_#{id}", placement: at.(x + w - 26, y), width: 12, height: 12, scale: scale, layers: shut.(id), on: handler)
            elsif window.(id)
              composite(**canvas.merge(height: Lode.title_px, placement: at.(x, y))) unless id == 'story' || bare || tabbed.include?(id)
              seen = Lode.part_back(styles[id], bg)
              if corner_art[id]&.any?
                # Under a clear story window: its background, then the hazards.
                composite(key: 'l6h_story', placement: at.(x, y), width: w, height: h, scale: scale, clip_layers: true,
                          layers: [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: seen }, *corner_art[id]])
                seen = Lode.rgb(0, 0, 0, 0)
              end
              Lode.story_window(self, events, id, views[id], *inset.(x, y, w, h), scale, seen, top: bare || tabbed.include?(id) ? 0 : nil,
                                          style: styles[id], menu: menus.include?(id) ? "l6cm_#{id}" : nil)
              if id == 'story' && corner_names.any?
                composite(key: 'l6h_names', placement: at.(x, y).merge(pass_through: true), width: w, height: h, scale: scale, clip_layers: true, layers: corner_names)
              end
            elsif id == 'map' && !m[:early]
              Lode.with_font(Lode.l6_part_font(id, w, h)) do
                composite(**canvas.merge(height: Lode.title_px, placement: at.(x, y)))
                map_focus = Lode.map_window(self, events, m[:map], *inset.(x, y, w, h), scale, bg, tabbed.include?(id) ? nil : pointer.(id, :size))
                map_at = [((x + w - 180) * scale).round.clamp(0, 65_536), ((top + y + Lode.title_px) * scale).round]
              end
            elsif id == 'inventory'
              Lode.inv_geometry(at.(x, y), scale * z, pw, ph)
              overlay(key: 'l6i_inventory', placement: at.(x, y), pointer_events: true, pointer_tracking: true,
                      on: Lode.inv_pointer(events, m[:wheel] != false)) { composite(**canvas) }
            elsif id.start_with?('cp_') && m[:wheel] != false
              overlay(key: "l6w_#{id}", placement: at.(x, y), on: { scroll: panel_wheel.(panel_slots[id] || [], scale * z) }) { composite(**canvas) }
            elsif Lode.l6_wheel?(id) && (m[:wheel] != false || Lode.l6_story_id?(id))
              overlay(key: "l6w_#{id}", placement: at.(x, y), on: { scroll: wheel.(id, ph * scale * z) }) { composite(**canvas) }
              if id == 'story' || id.start_with?('cs_')
                cid = Lode.story_live_button(self, events, id, views[id], x, y, w, scale, page_w, page_h, id != 'story' && !tabbed.include?(id))
                live = cid if id == 'story'
              end
            elsif id == 'battle' && battle_live
              # The part, the map in its box, what stands on the map (the pointer goes through it), and your group's buttons.
              composite(**canvas, placement: at.(x, y))
              grow = canvas[:scale]
              spot = at.(x, y).then { |pt| { x: pt[:x] + (battle_live[:at][0] * grow).round, y: pt[:y] + (battle_live[:at][1] * grow).round } }
              own = { width: battle_live[:at][2], scale: grow, clip_layers: true }
              menu = canvas.slice(:context_menu)
              scroll(**battle_live[:box], placement: spot) { composite(**battle_live[:canvas], **menu) }
              composite(key: 'l6bmap_over', placement: spot.merge(pass_through: true), height: battle_live[:at][3], layers: battle_live[:over], **own)
              if battle_live[:band].any?
                composite(key: 'l6bmap_band', placement: spot, height: battle_live[:band_h], layers: battle_live[:band], on: handler, surface_events: true, **menu, **own)
              end
            elsif id == 'prompt'
              composite(**canvas, placement: at.(x, y))
              cmd = Lode.prompt_controls(self, m, events, x, y, w, h, scale, page_h)
            else
              composite(**canvas, placement: at.(x, y))
            end
          end
          if battle_map_at
            bx, by, bw = battle_map_at
            map_at = [(bx + bw - (180 * scale).round).clamp(0, 65_536), by] if map_at.nil? || m[:battle_map][:menu_from] == :battle
            map_focus ||= Lode.map_dialog(self, m[:battle_map][:dialog], Lode.map_procs(events), events, bx + 4, by + 4, [[bw - 8, 200].max, 460].min) unless m[:map]
          end
          tabs.each { |g| Lode.tab_strip(self, events, g, v[:names] || {}, scale, Lode.part_back(styles[g[:on]], bg), at) } unless arrange
          # A part's size, typed (a corner double-clicked).
          if sizing
            sid = sizing[:id]
            # While arranging a canvas stands in for a story window; the lines are the window's.
            own = m[:story_native] && (Lode.l6_story_id?(sid) || (L6_FEEDS.include?(sid) && !m[:feed_pictures])) ? true : false
            fk = own ? Lode.font_scale : Lode.l6_part_font(sid, *sizing[:rect][2, 2])
            fit = Lode.with_font(fk) { Lode.l6_line_fit(sid, styles[sid], own, bare, v[:outlines] == true, scale, m) } unless sid == 'creatures' && Lode.creatures_brief?(m)
            size_focus = Lode.l6_size_box(self, events, sizing, scale, page_w, page_h, fit)
          end
          boxes << Lode.disarm_box(self, events, m[:disarm_box], scale, page_w) if m[:disarm_box] && !arrange && !m[:dialog]
          boxes << Lode.gone_draw(self, events, m[:gone_box], scale, page_w) if m[:gone_box] && !arrange && !m[:dialog]
        end
        Lode.l6_backdrop(self, m, scale, cw, ch, events, bar, bar_place, bar_zoom) if Lode.l6_menu_open?(m) && !arrange_drag
        overlay(key: 'l6_bar_box', placement: bar_place, disabled: behind) do
          composite(key: 'l6_bar', width: bar_w, height: bar_h, scale: (scale * bar_zoom).round(4), clip_layers: true,
                    a11y_role: 'toolbar', a11y_label: 'LODE toolbar', layers: bar, on: handler)
        end
        if arrange
          overlay(key: 'l6m_toolbar', placement: at.(bx, by), pointer_events: true, pointer_tracking: true, on: pointer.('toolbar', :move)) do
            composite(key: 'l6g_toolbar', width: L6_BAR_GRIP, height: bar_top, scale: scale,
                      layers: Lode.l6_bar_grip(bar_at ? true : false, bar_top))
          end
          if bar_at
            overlay(key: 'l6s_toolbar', placement: at.(bx + bfull - L6_BAR_END, by), pointer_events: true, pointer_tracking: true,
                    on: pointer.('toolbar', :size)) do
              composite(key: 'l6e_toolbar', width: L6_BAR_END, height: bar_top, scale: scale, layers: Lode.l6_bar_end(bar_top))
            end
          end
        end
        # Over the toolbar too: a box opened at the bottom of the window reaches it.
        quick_focus = Lode.quick_box(self, events, m[:quick_box], scale, page_w, page_h, src: src) if m[:quick_box] && !arrange && !m[:dialog]
        # The keyboard cursor, over the board and the toolbar.
        if kb && !behind
          drawn = windows.any? ? parts.map { |pt| windows.include?(pt[0]) ? pt[0, 8] + [[]] : pt } : parts
          stops = Lode.kb_stops(v, drawn, scale, at, [bar, bar_place, scale * bar_zoom], tabs, boxes, windows)
          stops.each do |s|
            s[:scroll] = Lode.kb_wheel(s, panel_slots[s[:part]], drawn, scale) unless arrange || windows.include?(s[:part])
            s[:in] = Lode.kb_slot(s, panel_slots[s[:part]], drawn, scale)&.first
          end
          Lode.kb_badges(self, parts.reject { |pt| pt[0] == 'prompt' }, v[:names] || {}, scale, page_w, page_h)
          here = Lode.kb_find(kb, stops)
          if (stop = here && stops[here])
            hot = stop[:key].start_with?('inv_r_') || (menus.include?(stop[:part]) && HOT_PARTS.intersect?([stop[:part], *Array((v[:panels] || {}).dig(stop[:part], :parts))]))
            own = if stop[:tab] then "l6tm_#{stop[:tab]}"
                  elsif menus.include?(stop[:part]) && !hot then "l6cm_#{stop[:part]}"
                  end
            kb_cid = Lode.kb_draw(self, events, kb, stop, own, page_w, page_h)
            Lode.kb_drawn(stops, here, hot)
          end
        end
        # HIGHLIGHTS, TRIGGERS, MACROS or SETTINGS, over the board.
        dialog_focus = Lode.dialog_box(self, events, m[:dialog], scale, cw, ch, page_w) if m[:dialog]
      end
      # The map's menu sits outside the board: a menu places itself.
      Lode.map_menu(self, events, m[:map] || m[:battle_map], map_at, tabbed: tabbed.include?('map')) if map_at && !arrange && (m[:map] || m[:battle_map])
      Lode.tab_menus(self, events, tabs) unless arrange
      if (mn = v[:attach]) && !arrange
        spot = (tabs.find { |g| g[:ids].include?(mn[:id]) } || {})[:rect] || rects[mn[:id]] || [0, 0]
        Lode.tab_attach_menu(self, events, mn, at.(spot[0] + 12, spot[1] + 18).values.map { |n| n.clamp(0, 65_536) })
      end
      # Each part's right-click menu (Text style...).
      Lode.part_menus(self, events, menus, m, src, opened: m[:hot_menu], tabbed: tabbed) unless menus.empty?
      Lode.prompt_menu(self, events) if !arrange && order.include?('prompt')
      Lode.hot_button_menu(self, events, m[:hot_menu]) if m[:hot_menu] && m[:hot_menu][:region] && !arrange
      Lode.hot_button_menu(self, events, m[:hot_menu][:from]) if m[:hot_menu] && m[:hot_menu][:from] && !arrange
      # An object's verbs, where it was clicked in the story.
      Lode.story_menu(self, events, m[:story_menu]) if m[:story_menu] && !arrange
      # The macro sets, from the command line's set button.
      set_menu = (m[:prompt] || {})[:set_menu]
      Lode.macro_menu(self, events, set_menu) if set_menu && !arrange
    end
    # A highlight's toast (Saga's Notify), one a render; a macro set's name first.
    if (toast = take_macro_note || take_toast)
      ui.facility(:notify, { text: toast, level: :info })
    end
    # Read aloud: the newest lines into the page's hidden live region, which
    # screen readers speak. A space every other batch makes the same words
    # twice in a row a change the reader hears.
    rd = m[:reader]
    said = m[:kb_said]
    if said && said[:reader] == (rd || {})[:n].to_i
      # The keyboard cursor's own word (where a part was moved to), until the next lines are read.
      ui.facility(:announce, { text: said[:n].odd? ? "#{said[:text]} " : said[:text], politeness: :assertive })
    elsif rd && rd[:screen] && !rd[:text].to_s.empty?
      ui.facility(:announce, { text: rd[:n].to_i.odd? ? "#{rd[:text]} " : rd[:text], politeness: :polite })
    end
    # The command line has the focus from the start and after each command;
    # the map's Find room or note box while it is open; a part's width box
    # when its size box opens (its own revisions, far above the command line's).
    # While a dialog is open only its own boxes take the focus (each new one once).
    # The keyboard cursor has it while it is on, but for a box you type in.
    target = m[:dialog] ? dialog_focus : (quick_focus || (kb_cid && (size_focus || kb_cid)) || map_focus || cmd || size_focus)
    # A click that focuses nothing you can type in (the story, a part, empty
    # space, coming back to the window) puts the caret back in the command line,
    # or the map's Find box while it is open. Not while a dialog is open.
    home = map_focus || cmd
    ui.facility(:focus_home, home) if home && !m[:dialog] && !quick_focus && Lode.focus_home?
    # A dialog has the keys to itself (no macros fire into its boxes) but Esc, which closes it.
    ui.facility(:keymap, [{ code: 'Escape', state: 0, in_text: true }]) if m[:dialog] && macro_keys?
    # While arranging there is no command line: only the keyboard cursor's keys.
    ui.facility(:keymap, kb_keymap([])) if arrange && !m[:dialog] && macro_keys?
    return unless target

    ui.facility(:focus, target)
    rev = if target == dialog_focus then dialog_focus_rev(m[:dialog])
          elsif target == quick_focus then 1_200_000_000 + m[:quick_box][:rev].to_i
          elsif target == size_focus then 1_000_000_000 + sizing[:rev].to_i
          elsif target == kb_cid then KB_FOCUS_REV + kb[:rev].to_i
          else (m[:prompt] || {})[:focus].to_i
          end
    ui.facility(:focus_revision, rev.clamp(1, 2_147_483_647))
    # Set a key... waits for one.
    ui.facility(:keymap, hot_key_capture) if macro_keys? && !m[:dialog] && quick_focus && m[:quick_box][:key_for]
    caret = (m[:prompt] || {})[:caret]
    ui.facility(:focus_caret, caret.clamp(0, 65_536)) if caret && target == cmd && macro_keys?
    return unless cmd

    # The macros' keys: the browser hands these to the page (when Lich provides the keymap facility).
    ui.facility(:keymap, kb_keymap(macro_keymap(recall: target == cmd))) if macro_keys? && !m[:dialog] && !quick_focus

    up, down, links = @prompt_buttons
    keys = [{ keys: 'ctrl+arrowup', target: up, event: 'activate' }, { keys: 'ctrl+arrowdown', target: down, event: 'activate' }]
    keys << { keys: 'alt+l', target: links, event: 'activate' } if links
    keys << { keys: 'ctrl+end', target: live, event: 'activate' } if live
    ui.facility(:accelerators, keys)
  ensure
    Thread.current[:lode_back] = Thread.current[:lode_face] = Thread.current[:lode_map_live] = nil
    Thread.current[:lode_top] = top_was
    Thread.current[:lode_bare] = bare_was # as they were, should the parts raise
    Thread.current[:lode_nolines] = lines_was
  end

  # How a part made of lines of text takes its height: [what is not lines,
  # one line], board pixels, at the font size, style and titles it has now;
  # nil for a part that is not (the doll, the hotbars...). window: it is one
  # of Lich's story windows, whose lines the browser draws (1.25 of the font).
  def self.l6_line_fit(id, style, window, bare, outline, scale, m = {})
    k = style_factor(style) || 1
    if window
      font = (BODY_SIZE * font_scale * scale * k).round(2).clamp(6, 96)
      return [(id == 'story' || bare ? 0 : title_px) + (outline ? 2 : 0) + 1 + (4 / scale.to_f), 1.25 * font / scale]
    end
    title = bare && !L6_ROW_KEPT.include?(id) ? 2 : title_px # l6_bare_layers draws the part this much taller
    fit = case id
          when 'story' then [4, ([(BODY_SIZE * font_scale).round(2), 6].max * 1.25).ceil]
          when /\Acs_/ then [title + 2, ([(BODY_SIZE * font_scale).round(2), 6].max * 1.25).ceil]
          when *L6_FEEDS, 'hazards', 'treasure' then [title + 1, row_px]
          when 'room' then [title, row_px]
          when 'players' then [(no_head?('players') ? 0 : title) + 2, pc_row]
          when 'buffs', 'debuffs' then [title, text_window?(id) ? row_px : fx_row(id)]
          when 'creatures' then [2 + creatures_top(0, m.dig(:suite, :creatures, :shows, 'bounty') == false ? creatures_extra(m[:suite][:creatures], 0) : 0), cr_h(L3_WIDE[:creature_h])]
          when 'hands' then [2, row_px]
          when 'timers' then [4, row_px]
          when 'bonuses' then [6 + chip_h(fixed: true), row_px]
          when 'inventory' then [(bare ? 2 : title_px + 2) + chip_h + 4, row_px]
          end
    fit&.map { |px| px * k }
  end

  # The size box: a part's width and height in pixels, Enter or Set to
  # apply. s is l6_view's :size. @return [String] the width box's cid
  def self.l6_size_box(b, events, s, scale, page_w, page_h, fit = nil)
    x, y, w, h = s[:rect]
    width = fit ? 440 : 340
    fit += [((h - fit[0]) / fit[1] + 0.001).floor.clamp(0, L6_MAX)] if fit # the lines it shows now
    px = ((x + 14) * scale).round.clamp(0, [page_w.floor - width, 0].max)
    py = ((Lode.l6_top + y + 14) * scale).round.clamp(0, [page_h.floor - 84, 0].max)
    shape = L6_NATURAL[s[:id]] ? ' (it keeps its shape: the largest that fits)' : ''
    title = s[:error] || "#{s[:name]}: width and height in pixels#{fit ? ', or how many lines to show' : shape}"
    cid = nil
    b.instance_exec do
      group(key: 'l6_size', placement: { x: px, y: py }, width: width, padding: 6, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        text(key: 'l6_size_title', content: title, tone: s[:error] ? :caution : :neutral)
        stack(key: 'l6_size_row', orientation: :horizontal, gap: 4) do
          wb = hb = nb = nil
          go = proc { |ev| events << [:l6, :size_set, ev.submission[wb.cid].to_s, ev.submission[hb.cid].to_s, *(nb && [ev.submission[nb.cid].to_s, fit])] }
          wb = text_input(key: "l6_size_w#{s[:rev]}", a11y_label: 'Width', value: w.to_s, max_length: 6, width: 64, placeholder: 'width', on: { submit: go })
          text(key: 'l6_size_by', content: 'x')
          hb = text_input(key: "l6_size_h#{s[:rev]}", a11y_label: 'Height', value: h.to_s, max_length: 6, width: 64, placeholder: 'height', on: { submit: go })
          if fit
            text(key: 'l6_size_or', content: 'or')
            nb = text_input(key: "l6_size_n#{s[:rev]}", a11y_label: 'Lines of text', value: fit[2].to_s, max_length: 4, width: 48, placeholder: 'lines', on: { submit: go })
            text(key: 'l6_size_lines', content: 'lines')
          end
          all = [wb, hb, nb].compact
          all.each { |t| submit(t, all) }
          button(key: 'l6_size_set', label: 'Set', variant: :primary, submit: all, on: { activate: go })
          button(key: 'l6_size_cancel', label: 'Cancel', on: { activate: proc { events << [:l6, :size_cancel] } })
          cid = wb.cid
        end
      end
    end
    cid
  end
end
