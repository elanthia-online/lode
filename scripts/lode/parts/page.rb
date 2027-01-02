# The layout menu, and fitting parts into the window.

module Lode
  # The design's name on its button: Custom 1, a board's resolution, or L1 to L5.
  def self.design_label(key, layouts = nil)
    board_name(key, layouts)
  end

  # The designs to pick from, under the button: Custom 1, your own layouts
  # and Layouts... (to save, rename and delete them), then the laptops and
  # desktops, and the widescreens and the vertical screens.
  def self.design_menu_cols(layouts)
    mine = Array(layouts)
    own = [['l6', 'Custom 1', 'Custom 1: your own arrangement (CUSTOMIZE LAYOUT moves, sizes and hides each part)']] +
          mine.first(DESIGN_MENU_CUSTOMS).map { |key, name| [key, name, "#{name}: a layout of your own"] } +
          [['layouts', mine.size > DESIGN_MENU_CUSTOMS ? "Layouts... (#{mine.size + 1})" : 'Layouts...',
            'Save the layout in use as a new one of your own; rename, delete or pick one'],
           ['simple', 'Simple page', SIMPLE_TIP]]
    boards = BOARDS.map do |key, name, kind, *|
      what = BOARDS_SMALL.include?(key) ? 'the story and the fight; the rest hidden until you show it' : 'every part around the story'
      [key, name, "#{kind}, #{key[1..].sub('x', ' x ')}: #{what} (maximize the window)"]
    end
    [own, boards.first(6), boards.drop(6)]
  end

  def self.design_menu(src, cur, x0 = 20, layouts = nil)
    cols = design_menu_cols(layouts)
    widths = cols.map { |col| col.map { |_, name, _| fixed_chip_width(name) }.max }
    lh = 4 + 13 * cols.map(&:size).max
    mw = widths.sum + 3 * cols.size + 3
    l = []
    l << { kind: :rectangle, mode: :fill, x: x0, y: 14, w: mw, h: lh, color: PANEL_BG }
    l << { kind: :rectangle, mode: :stroke, x: x0 + 0.5, y: 14.5, w: mw - 1, h: lh - 1, color: PANEL_EDGE, line_width: 1 }
    x = x0 + 3
    cols.each_with_index do |col, c|
      col.each_with_index do |(key, name, tip), i|
        chip(l, src, x, 17 + 13 * i, widths[c], name, key == cur, key: "design_#{key}", tip: tip, fixed: true)
      end
      x += widths[c] + 3
    end
    l
  end

  # A board's toolbar starts with BG, the layout, A- / A+ and the icon
  # style as chips the size of the filters'. @return [Array(Array, Integer, Array)]
  # the layers, the x where the filters start, and the open menus (the BG
  # palette, the layout list), each its own layers
  def self.board_buttons(m, src)
    l = []
    x = 2
    # room: every text the chip can show, so the ones after it stay put.
    add = lambda do |text, lit, key, tip, dim: false, room: [text]|
      w = room.map { |t| fixed_chip_width(t) }.max
      chip(l, src, x, 2, w, text, lit ? true : false, key: key, tip: tip, dim: dim, fixed: true)
      x += w + 3
      x - w - 3
    end
    add.('BG', m[:bg_menu], 'bg_button', 'Background color')
    dx = add.("#{design_label(m[:design], m[:layouts])} #{U8[0x25BE]}", m[:design_menu], 'design_menu',
              'Layout: Custom 1, your own, or one made for your screen')
    font = (m[:font] || 1.0).to_f
    pct = "(now #{(font * 100).round}%)"
    add.('A-', false, 'font_down', "Smaller text #{pct}", dim: font <= FONT_RANGE.first)
    add.('A+', false, 'font_up', "Larger text #{pct}", dim: font >= FONT_RANGE.last)
    mode = status_mode(m[:icons]) || 'icons'
    add.(STATUS_CHIP[mode], false, 'icons_toggle', status_toggle_tip(mode), room: STATUS_CHIP.values)
    ink = status_ink(m[:icon_color]) || 'full'
    add.(STATUS_INK_CHIP[ink], false, 'ink_toggle', status_ink_tip(ink), room: STATUS_INK_CHIP.values)
    rd = m[:reader] || {}
    add.('READ', rd[:on], 'reader_toggle', reader_tip(rd))
    menus = [bg_palette(m)]
    menus << design_menu(src, m[:design].to_s, dx, m[:layouts]) if m[:design_menu]
    [l, x, menus.reject(&:empty?)]
  end

  # --- fitting it into the window --------------------------------------------

  # The size the layout needs, as its one arrangement.
  # @return [Hash{Symbol => Array(Integer, Integer)}] { large: [width, height] }
  def self.arrangements(m) = { large: l6_board(m) }

  # Scale, canvas size and arrangement for the window. With m[:window] (the
  # measured inner size, when auto-resize is on) it scales to fit, choosing
  # the arrangement that shows it largest; the canvas grows to fill the rest
  # with the background. The one pixel kept free is WebUI's hidden
  # screen-reader line (see page_size).
  # @return [Array(Float, Integer, Integer, Symbol)]
  def self.fit(m)
    options = arrangements(m)
    unless m[:window]
      mode = options.key?(:side) ? :side : options.keys.first
      w, h = options[mode]
      s = m[:scale].to_f
      # At its own size in a window of just that size (a locked one): on a screen scaled 125% the window's inside is a
      # fraction of a pixel short of the whole number it reports, and both scroll bars would come for it. The last
      # pixel of the page goes instead.
      if (inner = m[:inner]) && s.positive?
        w = ((inner[0] - 1) / s).floor if ((w * s).ceil - inner[0]).between?(0, 1)
        h = ((inner[1] - 2) / s).floor if ((h * s).ceil + 1 - inner[1]).between?(0, 1)
      end
      return [s, w, h, mode]
    end

    ww, wh = m[:window]
    rank = { side: 2, large: 1, stack: 0 }
    mode, (w, h) = options.max_by { |k, (bw, bh)| [[ww.to_f / bw, (wh - 1).to_f / bh].min.round(3), rank[k]] }
    s = [ww.to_f / w, (wh - 1).to_f / h].min.clamp(0.25, 8.0)
    s = (s * 1000).floor / 1000.0
    [s, [(ww / s).floor, w].max, [((wh - 1) / s).floor, h].max, mode]
  end

  # Moves every layer by dx, dy.
  def self.shift(layers, dx, dy = 0)
    return layers if dx.zero? && dy.zero?

    layers.map do |layer|
      if layer[:kind] == :region then layer.merge(x1: layer[:x1] + dx, x2: layer[:x2] + dx, y1: layer[:y1] + dy, y2: layer[:y2] + dy)
      else layer.merge(x: layer[:x] + dx, y: layer[:y] + dy)
      end
    end
  end

  # One pixel taller than the content: WebUI's hidden screen-reader line sits
  # just below the page, and an exact fit would scroll by that pixel.
  def self.page_size(m)
    apply_icon_sizes(m)
    s = m[:scale].to_f
    _s, w, h, = fit(m.merge(window: nil, inner: nil))
    [(w * s).ceil, (h * s).ceil + 1]
  end

  # --- shared by both designs ------------------------------------------------

  # The LUM / FASH / RPA / 50% chips: lit when active, details on hover.
  def self.bonus_chips(l, src, m, x, y, room: 98)
    k = [font_scale, room / 100.0].min
    h = chip_h(fixed: true)
    chips = m[:bonuses] || []
    widths = [29, 25, 20, 20].map { |w| (w * k).floor }
    size = (6.5 * k / font_scale).round(2)
    if big_chips? && !chips.empty?
      # L6: the row's width split by each chip's text, all at the one largest
      # size that fits (at most 9). Two chips a row (l6_bars) get it larger.
      per = chips.map { |c| text_w(c[1], 1, strong: true) }
      room_w = (room * k).floor - 2 * (chips.size - 1)
      size = [9.0, 10.0 / font_scale, (room_w - 4 * chips.size) / [per.sum, 1].max].min.round(2) # (a chip here keeps its height at any text size)
      widths = per.map { |pw| (pw * size + 4).floor }
    end
    chips.zip(widths) do |(key, text, lit, tip), w|
      if (plate = big_chips? && !mono? && bar_art?(src))
        l << { kind: :image, x: x, y: y, w: w, h: h, src: "#{src[:pics]}bars/chip_#{lit ? 'on' : 'off'}.png" }
      else
        button_shape(l, src, x, y, w, h, lit)
      end
      label(l, x, y, w, h, text, lit ? (plate ? CHIP_LIT_TEXT : DARK) : VALUE, align: :center, size: size, strong: true)
      l << { kind: :region, key: "bonus_#{key}", x1: x, y1: y, x2: x + w, y2: y + h, label: tip }
      x += w + 2
    end
  end

  # --- design 2 (L2) ---------------------------------------------------------
  # Three columns: experience beside the doll, then the experience bars, hands
  # and room; the vitals, buffs, debuffs and players; hazards over the
  # creatures. Side by side puts the last two in one column, stacked puts all
  # three in one.

  DEBUFF_COLORS = %i[debuff posture dead].freeze

  def self.hazards_h(rows) = title_px + 1 + row_px * rows

  HAZARD_PX = 32 # a hazard's picture at its largest

  # A hazard's row: as tall as lets all of them show in h pixels and cols
  # columns, up to HAZARD_PX for its picture; a line of text when they do not
  # fit even so (then they scroll), or when statuses show as text.
  def self.hazard_row_h(count, h, cols)
    return row_px if text_mode? || count.zero?

    [h / ((count + cols - 1) / cols), [HAZARD_PX + 2, row_px].max].min.clamp(row_px, nil)
  end

  # Hazards across w, filling cols columns of 200 pixels row by row, each
  # with its picture unless statuses show as text.
  def self.hazards_layers(l, src, s, y0, rows, w: SUITE_W, cols: 1, col_w: SUITE_W, scroll: nil, row_h: row_px)
    list = (s[:creatures] || {})[:hazards] || []
    section(l, y0, "HAZARDS #{list.size}", w: w)
    cells = rows * cols
    if scroll
      total = (list.size + cols - 1) / cols
      first = list_clamp('hazards', scroll, total - rows)
      shown = list[first * cols, cells] || []
      list_bar(l, w - 3, y0 + title_px, rows * row_h, first, rows, total)
    else
      shown = list.size > cells ? list.first(cells - 1) : list
    end
    px = src && src[:pics] && !text_mode? ? [row_h - 2, HAZARD_PX].min : 0
    left = px.zero? ? 8 : px + 9
    shown.each_with_index do |name, i|
      x = col_w * (i % cols)
      y = y0 + title_px + row_h * (i / cols)
      text = clip_w(name, col_w - left - 8, BODY_SIZE)
      if px.positive?
        icon(l, src, 'hazard.hazard', x + 4, y + (row_h - px) / 2, px, text == name ? nil : name,
             lich: hazard_arts(name).find { |art| Pictures.have?('status', art) })
      end
      label(l, x + left, y + (row_h - row_px) / 2, col_w - left - 6, row_px, text, VALUE, size: BODY_SIZE)
    end
    if list.size > cells && !scroll
      label(l, col_w * (cols - 1) + 8, y0 + title_px + row_px * (rows - 1), col_w - 14, row_px, "+#{list.size - cells + 1} more", CAPTION,
            size: BODY_SIZE)
    end
    label(l, 4, y0 + title_px, w - 8, row_px, 'No hazards', CAPTION, size: BODY_SIZE) if list.empty?
  end
end
