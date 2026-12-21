# The toolbar and the whole page.

module UberSuiteWebUI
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
          rows << [col, :action, 'style', 'Text style of a part...', "A part's font, size and colors (or right-click the part)"]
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
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: pw, h: ph, color: rgb(12, 14, 18, 0.96) }
    l << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: y + 0.5, w: pw - 1, h: ph - 1, color: rgb(150, 158, 172, 0.6), line_width: 1 }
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
        l << { kind: :region, key: "l6_optdo_#{rest[0]}", x1: cx, y1: cy, x2: cx + L6_OPT_COL, y2: cy + rh, label: rest[2], activates: true }
      else
        on = kind == :switch ? (o[:on] || {})[rest[0]] : rest[0] == o[:set]
        box = rgb(150, 158, 172, 0.8)
        l << { kind: :rectangle, mode: :stroke, x: cx + 1.5, y: cy + 2.5, w: 8, h: 8, color: box, line_width: 1 }
        l << { kind: :rectangle, mode: :fill, x: cx + 3, y: cy + 4, w: 5, h: 5, color: GOLD } if on
        text = kind == :switch && rest[0] == 'triggers-on' ? "#{rest[1]} (#{o[:triggers].to_i} set)" : rest[1]
        label(l, cx + 14, cy, L6_OPT_COL - 14, rh, clip(text, 44), on ? VALUE : CAPTION, size: L6_OPT_SIZE, fixed: true)
        key = kind == :switch ? "l6_opt_#{rest[0]}" : "l6_optset_#{rest[0]}"
        l << { kind: :region, key: key, x1: cx, y1: cy, x2: cx + L6_OPT_COL, y2: cy + rh, label: rest[2], activates: true }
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

  def self.l6_toolbar(m, src, cw)
    v = m[:l6] || {}
    l, x = board_buttons(m, src)
    # The bar itself, under its buttons: a click there closes an open menu or dialog.
    l.unshift({ kind: :region, key: 'menu_off', x1: 0, y1: 0, x2: cw, y2: TOOLBAR_H, label: QUIET_TIP, activates: true }) if l6_menu_open?(m)
    x = toolbar_filters(l, src, m[:suite] || {}, x + 9) + 8
    h = TOOLBAR_H
    h = [h, design_menu_h(m[:layouts])].max if m[:design_menu]
    tool = lambda do |text, lit, key, tip|
      w = fixed_chip_width(text)
      chip(l, src, x, 2, w, text, lit, key: key, tip: tip, fixed: true)
      x += w + 3
    end
    if v[:arrange]
      tool.('DONE', true, 'l6_arrange', 'Done arranging: the parts work again')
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
        _pw, ph = l6_options_panel(l, src, v[:options], [ox, [cw - 2 * L6_OPT_COL - 18, 0].max].min, 14)
        h = [h, 15 + ph].max
      end
      hidden = v[:hidden] || []
      unless hidden.empty?
        mx = x
        tool.("HIDDEN #{hidden.size}", v[:menu], 'l6_menu', 'Parts you hid: click one to bring it back')
        if v[:menu]
          mw = hidden.map { |id| (text_w(l6_name(v, id), CHIP_SIZE, strong: true) / font_scale).ceil + 12 }.max
          lh = 4 + 13 * hidden.size
          l << { kind: :rectangle, mode: :fill, x: mx, y: 14, w: mw, h: lh, color: rgb(12, 14, 18, 0.94) }
          l << { kind: :rectangle, mode: :stroke, x: mx + 0.5, y: 14.5, w: mw - 1, h: lh - 1, color: rgb(150, 158, 172, 0.6),
                 line_width: 1 }
          hidden.each_with_index do |id, i|
            chip(l, src, mx + 3, 17 + 13 * i, mw - 6, l6_name(v, id), false, key: "l6_show_#{id}", tip: "Show #{l6_name(v, id)} again",
                                                                          fixed: true)
          end
          h = [h, 15 + lh].max
        end
      end
    else
      tool.('CUSTOMIZE LAYOUT', false, 'l6_arrange', 'Move, size and hide the parts and the toolbar')
      map_on = (v[:rects] || {}).key?('map')
      tool.('MAP', map_on, 'map_toggle', map_on ? 'Hide the map' : 'Show the map (as ;map does)')
    end
    # Wrayth's Options, along the right: each opens its dialog in this window.
    open = (m[:dialog] || {})[:kind]
    right = cw - 4
    rx = right - DIALOG_TOOLS.sum { |_, text, _| fixed_chip_width(text) + 3 }
    if rx >= x + 8
      DIALOG_TOOLS.each do |kind, text, tip|
        w = fixed_chip_width(text)
        chip(l, src, rx, 2, w, text, open == kind, key: "dlg_#{kind}", tip: tip, fixed: true)
        rx += w + 3
      end
    else
      # Too narrow for all four: one chip that drops them down.
      w = fixed_chip_width('MENUS')
      mx = [right - w, x + 3].max
      chip(l, src, mx, 2, w, 'MENUS', v[:dlg_menu] || open ? true : false, key: 'dlg_menu',
                                                                           tip: 'Highlights, triggers, macros and settings', fixed: true)
      if v[:dlg_menu]
        mw = DIALOG_TOOLS.map { |_, text, _| fixed_chip_width(text) }.max + 6
        mx = [mx + w - mw, 0].max
        lh = 4 + 13 * DIALOG_TOOLS.size
        l << { kind: :rectangle, mode: :fill, x: mx, y: 14, w: mw, h: lh, color: rgb(12, 14, 18, 0.94) }
        l << { kind: :rectangle, mode: :stroke, x: mx + 0.5, y: 14.5, w: mw - 1, h: lh - 1, color: rgb(150, 158, 172, 0.6),
               line_width: 1 }
        DIALOG_TOOLS.each_with_index do |(kind, text, tip), i|
          chip(l, src, mx + 3, 17 + 13 * i, mw - 6, text, open == kind, key: "dlg_#{kind}", tip: tip, fixed: true)
        end
        h = [h, 15 + lh].max
      end
    end
    h = [h, 48].max if m[:bg_menu] # room for the open BG palette
    [l, h]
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
        scale, cw, ch = UberSuiteWebUI.l6_geometry
        events << [:l6, :press, id, kind, ev.payload[:x].to_i, ev.payload[:y].to_i, scale, cw, ch, ev.payload[:click_count].to_i]
      end,
      pointer_motion: proc { |ev| UberSuiteWebUI.l6_motion(events, ev.payload[:x].to_i, ev.payload[:y].to_i) },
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
    top = v[:bar] ? 0 : L6_TOP
    top_was = Thread.current[:ubersuite_top]
    Thread.current[:ubersuite_top] = top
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
    # The toolbar: across the top, or where it was put; while customizing a
    # grip to drag it by (and, put on the board, one to size it).
    bar_at = l6_bar_live(v)
    grip = arrange ? L6_BAR_GRIP : 0
    tail = arrange && bar_at ? L6_BAR_END : 0
    bx, by, bfull = bar_at || [0, -top, cw]
    bar_w = ((bfull - grip - tail) / L6_BAR_ZOOM).floor
    bar, bar_h = l6_toolbar(m, src, bar_w)
    # Put on the board it has a strip of its own, so what is under it does not show through.
    if bar_at
      bar.unshift({ kind: :rectangle, mode: :fill, x: 0, y: 0, w: bar_w, h: TOOLBAR_H, color: bg },
                  { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: bar_w - 1, h: TOOLBAR_H - 1, color: rgb(150, 158, 172, 0.45),
                    line_width: 1 })
    end
    bar_px = bar_h * L6_BAR_ZOOM
    flip = bar_at && bar_h > TOOLBAR_H && top + by + bar_px > ch
    bar = l6_bar_flip(bar, bar_h) if flip
    bar_place = at.(bx + grip, flip ? by + L6_TOP - bar_px : by)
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
    window = ->(id) { native && (id == 'story' || id.start_with?('cs_') || L6_FEEDS.include?(id)) }
    # Titles off, divider lines off (while arranging too, so OPTIONS shows them
    # at once), an outline round each part (not while arranging: the frames are).
    bare = v[:titles] == false
    lines_off = v[:dividers] == false
    outline = !arrange && v[:outlines] == true
    edge = rgb(150, 158, 172, 0.55)
    # A story window or the map, drawn inside its outline: the outline is on the board.
    inset = ->(x, y, w, h) { outline ? [x + 1, y + 1, w - 2, h - 2] : [x, y, w, h] }
    bare_was = Thread.current[:ubersuite_bare]
    lines_was = Thread.current[:ubersuite_nolines]
    Thread.current[:ubersuite_bare] = bare
    Thread.current[:ubersuite_nolines] = lines_off
    # Each part's text style; outside CUSTOMIZE LAYOUT a right-click menu to change it.
    styles = m[:styles] || {}
    menus = arrange ? [] : order.select { |id| style_part?(id) }
    chips_was = Thread.current[:ubersuite_chips]
    chips = Thread.current[:ubersuite_chips] = {}.compare_by_identity
    panel_slots = {}
    parts = order.map do |id|
      x, y, w, h = rects[id]
      zoom = L6_NATURAL[id]
      z = zoom ? l6_zoom(id, w) : 1.0
      pw, ph = zoom || [w, h]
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
      # Each its own background, so a part laid over another hides it.
      layers = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: pw, h: ph, color: bg }]
      layers << { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: pw - 1, h: ph - 1, color: edge, line_width: 1 } if outline
      if window.(id) || id == 'map'
        back << { kind: :rectangle, mode: :stroke, x: x + 0.5, y: top + y + 0.5, w: w - 1, h: h - 1, color: edge, line_width: 1 } if outline
      end
      if window.(id)
        section(layers, 0, l6_name(v, id).upcase, w: pw) unless id == 'story'
      else
        part = if id.start_with?('cp_')
                 panel_slots[id] = l6_panel_slots(id, m, pw, ph)
                 l6_panel_layers(id, m, src, pw, ph, bare: bare, still: arrange)
               elsif bare && !zoom && !%w[bars map quick].include?(id)
                 l6_bare_layers(id, m, src, pw, ph)
               else
                 l6_part_layers(id, m, src, pw, ph, bar_rows: id == 'bars' ? bar_rows : nil)
               end
        part = l6_pane(id, part, pw, ph, (m[:lists] || {})[id].to_i) if L6_PANES.include?(id) && !arrange
        layers += part
      end
      layers = l6_restyle(layers, st, chips) if st.is_a?(Hash) && !st.empty?
      live = drag && drag[:id] == id
      if arrange
        layers = layers.reject { |ly| ly[:kind] == :region }
        note = if live && L6_CORNERS.key?(drag[:kind]) then zoom ? "#{(z * 100).round}%" : "#{w}x#{h}"
               end
        l6_frame(layers, l6_name(v, id), pw, ph, live, note, left: (15 / z).ceil, right: (30 / z).ceil)
      end
      [id, x, y, w, h, z, pw, ph, trim(layers)]
    end
    Thread.current[:ubersuite_bare] = bare_was
    Thread.current[:ubersuite_nolines] = lines_was
    Thread.current[:ubersuite_chips] = chips_was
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
    cmd = nil
    live = nil
    map_focus = map_at = nil
    page_w = cw * scale
    page_h = ch * scale
    views = m[:story] || {}
    size_focus = nil
    dialog_focus = nil
    sizing = arrange ? v[:size] : nil
    arrange_drag = drag ? true : false
    ui.group(key: 'seams', padding: 0, border_width: 0, radius: 0, margin: 0, background: bg) do
      overlay(key: 'l6', positioned: true, clip_children: true) do
        composite(key: 'l6_back', placement: { x: 0, y: 0 }, width: cw, height: ch, scale: scale, clip_layers: true, layers: back)
        parts.each do |id, x, y, w, h, z, pw, ph, layers|
          canvas = { key: "l6p_#{id}", width: pw, height: ph, scale: (scale * z).round(4), clip_layers: true, layers: layers,
                     on: handler }
          # A right-click opens the part's menu (a left click's surface event goes nowhere: none is bound).
          canvas.merge!(surface_events: true, context_menu: "l6cm_#{id}") if menus.include?(id)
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
            composite(**canvas.merge(height: UberSuiteWebUI.title_px, placement: at.(x, y))) unless id == 'story' || bare
            UberSuiteWebUI.story_window(self, events, id, views[id], *inset.(x, y, w, h), scale, bg, top: bare ? 0 : nil,
                                        style: styles[id], menu: menus.include?(id) ? "l6cm_#{id}" : nil)
          elsif id == 'map'
            composite(**canvas.merge(height: UberSuiteWebUI.title_px, placement: at.(x, y)))
            map_focus = UberSuiteWebUI.map_window(self, events, m[:map], *inset.(x, y, w, h), scale, bg, pointer.(id, :size))
            map_at = [((x + w - 180) * scale).round.clamp(0, 65_536), ((top + y + UberSuiteWebUI.title_px) * scale).round]
          elsif id.start_with?('cp_') && m[:wheel] != false
            overlay(key: "l6w_#{id}", placement: at.(x, y), on: { scroll: panel_wheel.(panel_slots[id] || [], scale * z) }) { composite(**canvas) }
          elsif UberSuiteWebUI.l6_wheel?(id) && (m[:wheel] != false || UberSuiteWebUI.l6_story_id?(id))
            overlay(key: "l6w_#{id}", placement: at.(x, y), on: { scroll: wheel.(id, ph * scale * z) }) { composite(**canvas) }
            if id == 'story' || id.start_with?('cs_')
              cid = UberSuiteWebUI.story_live_button(self, events, id, views[id], x, y, w, scale, page_w, page_h, id != 'story')
              live = cid if id == 'story'
            end
          elsif id == 'prompt'
            composite(**canvas, placement: at.(x, y))
            cmd = UberSuiteWebUI.prompt_controls(self, m, events, x, y, w, h, scale, page_h)
          else
            composite(**canvas, placement: at.(x, y))
          end
        end
        # A part's size, typed (a corner double-clicked).
        size_focus = UberSuiteWebUI.l6_size_box(self, events, sizing, scale, page_w, page_h) if sizing
        UberSuiteWebUI.l6_backdrop(self, m, scale, cw, ch, handler) if UberSuiteWebUI.l6_menu_open?(m) && !arrange_drag
        composite(key: 'l6_bar', placement: bar_place, width: bar_w, height: bar_h, scale: (scale * L6_BAR_ZOOM).round(4),
                  clip_layers: true,
                  layers: bar, on: handler)
        if arrange
          overlay(key: 'l6m_toolbar', placement: at.(bx, by), pointer_events: true, pointer_tracking: true, on: pointer.('toolbar', :move)) do
            composite(key: 'l6g_toolbar', width: L6_BAR_GRIP, height: L6_TOP, scale: scale, layers: UberSuiteWebUI.l6_bar_grip(bar_at ? true : false))
          end
          if bar_at
            overlay(key: 'l6s_toolbar', placement: at.(bx + bfull - L6_BAR_END, by), pointer_events: true, pointer_tracking: true,
                    on: pointer.('toolbar', :size)) do
              composite(key: 'l6e_toolbar', width: L6_BAR_END, height: L6_TOP, scale: scale, layers: UberSuiteWebUI.l6_bar_end)
            end
          end
        end
        # HIGHLIGHTS, TRIGGERS, MACROS or SETTINGS, over the board.
        dialog_focus = UberSuiteWebUI.dialog_box(self, events, m[:dialog], scale, cw, ch, page_w) if m[:dialog]
      end
      # The map's menu sits outside the board: a menu places itself.
      UberSuiteWebUI.map_menu(self, events, m[:map], map_at) if map_at && !arrange && m[:map]
      # Each part's right-click menu (Text style...).
      UberSuiteWebUI.style_menus(self, events, menus, styles, v[:own] || [], v[:resets] || [], v[:names] || {}, m[:doll], ((m[:suite] || {})[:creatures] || {}).fetch(:target_row, true), src, m[:rt], (m[:suite] || {})[:combat]) unless menus.empty?
      # An object's verbs, where it was clicked in the story.
      UberSuiteWebUI.story_menu(self, events, m[:story_menu]) if m[:story_menu] && !arrange
      # The macro sets, from the command line's set button.
      set_menu = (m[:prompt] || {})[:set_menu]
      UberSuiteWebUI.macro_menu(self, events, set_menu) if set_menu && !arrange
    end
    # A highlight's toast (Saga's Notify), one a render; a macro set's name first.
    if (toast = take_macro_note || take_toast)
      ui.facility(:notify, { text: toast, level: :info })
    end
    # Read aloud: the newest lines into the page's hidden live region, which
    # screen readers speak. A space every other batch makes the same words
    # twice in a row a change the reader hears.
    rd = m[:reader]
    if rd && rd[:screen] && !rd[:text].to_s.empty?
      ui.facility(:announce, { text: rd[:n].to_i.odd? ? "#{rd[:text]} " : rd[:text], politeness: :polite })
    end
    # The command line has the focus from the start and after each command;
    # the map's Find room or note box while it is open; a part's width box
    # when its size box opens (its own revisions, far above the command line's).
    # While a dialog is open only its own boxes take the focus (each new one once).
    target = m[:dialog] ? dialog_focus : (map_focus || cmd || size_focus)
    # A click that focuses nothing you can type in (the story, a part, empty
    # space, coming back to the window) puts the caret back in the command line,
    # or the map's Find box while it is open. Not while a dialog is open.
    home = map_focus || cmd
    ui.facility(:focus_home, home) if home && !m[:dialog] && UberSuiteWebUI.focus_home?
    # A dialog has the keys to itself (no macros fire into its boxes) but Esc, which closes it.
    ui.facility(:keymap, [{ code: 'Escape', state: 0, in_text: true }]) if m[:dialog] && macro_keys?
    return unless target

    ui.facility(:focus, target)
    rev = if target == dialog_focus then 1_500_000_000 + m[:dialog][:rev].to_i * 1000 + m[:dialog][:ed].to_i
          elsif target == size_focus then 1_000_000_000 + sizing[:rev].to_i
          else (m[:prompt] || {})[:focus].to_i
          end
    ui.facility(:focus_revision, rev.clamp(1, 2_147_483_647))
    caret = (m[:prompt] || {})[:caret]
    ui.facility(:focus_caret, caret.clamp(0, 65_536)) if caret && target == cmd && macro_keys?
    return unless cmd

    # The macros' keys: the browser hands these to the page (when Lich provides the keymap facility).
    ui.facility(:keymap, macro_keymap(recall: target == cmd)) if macro_keys? && !m[:dialog]

    up, down, links = @prompt_buttons
    keys = [{ keys: 'ctrl+arrowup', target: up, event: 'activate' }, { keys: 'ctrl+arrowdown', target: down, event: 'activate' }]
    keys << { keys: 'alt+l', target: links, event: 'activate' } if links
    keys << { keys: 'ctrl+end', target: live, event: 'activate' } if live
    ui.facility(:accelerators, keys)
  ensure
    Thread.current[:ubersuite_top] = top_was
    Thread.current[:ubersuite_bare] = bare_was # as they were, should the parts raise
    Thread.current[:ubersuite_nolines] = lines_was
  end

  # The size box: a part's width and height in pixels, Enter or Set to
  # apply. s is l6_view's :size. @return [String] the width box's cid
  def self.l6_size_box(b, events, s, scale, page_w, page_h)
    x, y, w, h = s[:rect]
    width = 340
    px = ((x + 14) * scale).round.clamp(0, [page_w.floor - width, 0].max)
    py = ((UberSuiteWebUI.l6_top + y + 14) * scale).round.clamp(0, [page_h.floor - 84, 0].max)
    shape = L6_NATURAL[s[:id]] ? ' (it keeps its shape: the largest that fits)' : ''
    title = s[:error] || "#{s[:name]}: width and height in pixels#{shape}"
    cid = nil
    b.instance_exec do
      group(key: 'l6_size', placement: { x: px, y: py }, width: width, padding: 6, border_width: 1, radius: 4,
            border_color: UberSuiteWebUI.rgb(150, 158, 172, 0.6), background: UberSuiteWebUI.rgb(20, 23, 30, 0.97)) do
        text(key: 'l6_size_title', content: title, tone: s[:error] ? :caution : :neutral)
        stack(key: 'l6_size_row', orientation: :horizontal, gap: 4) do
          wb = hb = nil
          go = proc { |ev| events << [:l6, :size_set, ev.submission[wb.cid].to_s, ev.submission[hb.cid].to_s] }
          wb = text_input(key: "l6_size_w#{s[:rev]}", value: w.to_s, max_length: 6, width: 64, placeholder: 'width', on: { submit: go })
          text(key: 'l6_size_by', content: 'x')
          hb = text_input(key: "l6_size_h#{s[:rev]}", value: h.to_s, max_length: 6, width: 64, placeholder: 'height', on: { submit: go })
          submit(wb, [wb, hb])
          submit(hb, [wb, hb])
          button(key: 'l6_size_set', label: 'Set', variant: :primary, submit: [wb, hb], on: { activate: go })
          button(key: 'l6_size_cancel', label: 'Cancel', on: { activate: proc { events << [:l6, :size_cancel] } })
          cid = wb.cid
        end
      end
    end
    cid
  end
end
