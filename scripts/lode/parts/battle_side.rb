# BATTLE with you in it: your injury doll at one side of the creatures.

module Lode
  # --- your doll in the Battle part ------------------------------------------------
  # A column at the left or the right end, from the heading down: your statuses
  # and debuffs, the doll, your bars when they are asked there, your buffs. The
  # creatures have the rest of the width and face the doll. What the column
  # shows depends on its height alone, never on how many effects there are, so
  # nothing in it moves as they come and go. Compact, the bars are the BARS
  # part's own, two a row under the buffs, with the two roundtimes among them.
  BATTLE_DOLL_SIDES = { 'off' => 'No doll', 'left' => 'Your doll at the left', 'right' => 'Your doll at the right' }.freeze
  BATTLE_BARS_PLACES = { 'bottom' => 'Along the bottom', 'doll' => 'Under your doll (plain bars)', 'compact' => 'Under your doll, compact (two a row, with roundtime)' }.freeze
  # The compact bars, a row a line: under a thin line the roundtimes, stance and encumbrance.
  BATTLE_COMPACT = [[%i[health stamina], %i[mana spirit], %i[mind chips]], [%i[hard cast], %i[stance burden]]].freeze
  BATTLE_COMPACT_LINE = 5 # the thin line's room
  BATTLE_COMPACT_LEAST = 0.7 # as small as those bars get in a narrow part; narrower, they go along the bottom
  BATTLE_COMPACT_FX = 2 # the most rows of buffs over them
  BATTLE_RT_BARS = { hard: %w[hard health], cast: %w[cast mana] }.freeze # a roundtime bar's frame and fill
  BATTLE_RT_STEPS = 10 # the most steps one empties in
  BATTLE_RT_DIM = rgb(196, 196, 202) # its fill, dimmed as BAR_SHADE dims the others (a tint multiplies)
  BATTLE_DOLL_SIZE = [50, 300].freeze # percent of its own size, as asked for
  BATTLE_DOLL_STEP = 25 # from the right-click menu
  BATTLE_DOLL_LEAST = 0.45 # as small as it gets where the part is too low for the size asked
  BATTLE_SIDE_W = 116 # the least the column is wide: five effects, or a bar with its words in it
  BATTLE_FX = 16 # an effect's picture there
  BATTLE_FX_ROWS = 4 # the most rows of buffs
  BATTLE_SIDE_BAR = 15 # one of your bars there, with the gap under it

  # An effect's row in the column: its ring, or a line of text.
  def self.battle_fx_row = text_mode? ? row_px : BATTLE_FX + 6

  # Your bars for the column: the BARS part's rows, as plain bars.
  def self.battle_side_rows(m, bt) = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]))

  # What the column holds in a part w by h; nil when there is none. The doll is
  # the size asked for where there is room, smaller where the part is too low
  # or too narrow. Too low for it all at its smallest, the buffs go first, then
  # the bars, then the debuffs: the doll is last.
  # @return [Hash, nil] its width, the doll's zoom, the heights of the debuffs and the bars, the rows of buffs,
  #   the compact bars' rows and zoom
  def self.battle_side_plan(bt, m, w, h)
    want = bt[:doll]
    return nil unless want && !bt[:whole]

    own_w, own_h = L6_NATURAL['doll']
    row = battle_fx_row
    room = h - title_px - 2
    # The creatures come first: two places stay theirs, and half the part.
    most = [w - 1 - (((text_mode? ? BATTLE_SLOT_TEXT : BATTLE_SLOT) * 2) + 8), [w / 2, wide_px(BATTLE_SIDE_W)].max].min
    return nil if most < wide_px(BATTLE_SIDE_W)

    cw, ch = L6_BAR_CELL
    grid = want[:compact] && want[:bars] && bt[:bars] ? battle_compact_grid(m, bt) : []
    gz = [bt[:bars].to_i / 100.0, (most - 4) / (cw * 2.0)].min
    grid = [] if gz < BATTLE_COMPACT_LEAST
    bars, scale = want[:bars] && !want[:compact] && bt[:bars] ? battle_side_rows(m, bt) : [[], 1.0]
    under = if grid.empty? then bars.empty? ? 0 : (bars.size * BATTLE_SIDE_BAR) + 2
            else (((grid.sum(&:size) * ch) + ((grid.size - 1) * BATTLE_COMPACT_LINE)) * gz).ceil + 3
            end
    high = { buffs: want[:buffs] ? row + 2 : 0, bars: under, debuffs: want[:debuffs] ? (row * (text_mode? ? 2 : 1)) + 2 : 0 }
    least = own_h * BATTLE_DOLL_LEAST
    high.each_key { |what| high[what] = 0 if room - high.values.sum < least }
    return nil if room - high.values.sum < least

    grid = [] if high[:bars].zero?
    asked = (want[:size] || 100).to_i.clamp(*BATTLE_DOLL_SIZE) / 100.0
    zoom = [(room - high.values.sum) / own_h.to_f, (most - 4) / own_w.to_f, asked].min
    wide = [(own_w * zoom).ceil + 4, wide_px(BATTLE_SIDE_W), grid.empty? ? 0 : (cw * 2 * gz).ceil + 4].max

    rows = high[:buffs].zero? ? 0 : ((room - high[:debuffs] - high[:bars] - (own_h * zoom).ceil) / row).clamp(1, grid.empty? ? BATTLE_FX_ROWS : BATTLE_COMPACT_FX)
    { w: wide, zoom: zoom, left: want[:side] != 'right', hurt: want[:hurt] == true, debuffs: high[:debuffs], bars: (bars unless high[:bars].zero? || bars.empty?), scale: scale, buffs: rows,
      grid: (grid unless grid.empty?), gz: gz, off: bt[:bars_off], rt: bt[:rt] }
  end

  # The compact bars' rows, in two blocks: each cell a bar that is on, the bonus
  # chips, a roundtime, or nil where that one is off. A row of nothing is left out.
  def self.battle_compact_grid(m, bt)
    on = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]))[0].map { |r| r[1] }
    on << :chips unless (m[:bonuses] || []).empty?
    on.concat((bt[:rt] || {}).keys)
    BATTLE_COMPACT.map { |block| block.map { |cells| cells.map { |cell| cell if on.include?(cell) } }.select(&:any?) }.reject(&:empty?)
  end

  # The column, by its plan.
  # @return [Array(Integer, Integer)] where the creatures' field starts, and how wide it is
  def self.battle_side(l, src, m, side, w, h)
    return [0, w] unless side

    wide = side[:w]
    x = side[:left] ? 0 : w - wide
    y = title_px
    bad, good = (m.dig(:suite, :effects) || []).partition { |fx| DEBUFF_COLORS.include?(fx[:color]) }
    battle_fx(l, src, bad, 'bfd', { x: x + 2, y: y, w: wide - 4, rows: text_mode? ? 2 : 1 }) if side[:debuffs].positive?
    y = battle_side_doll(l, src, m, side, x, y + side[:debuffs])
    y = battle_side_bars(l, src, side, x, y) if side[:bars]
    battle_fx(l, src, good, 'bfb', { x: x + 2, y: y, w: wide - 4, rows: side[:buffs] }) if side[:buffs].positive?
    battle_compact(l, src, m, side, x, y + (side[:buffs].positive? ? (side[:buffs] * battle_fx_row) + 2 : 0)) if side[:grid]
    l << { kind: :rectangle, mode: :fill, x: side[:left] ? wide : x - 1, y: title_px, w: 1, h: [h - title_px, 1].max, color: EDGE_DIM } unless no_dividers?
    [side[:left] ? wide + 1 : 0, w - wide - 1]
  end

  # The DOLL part's doll, at the column's zoom, in the middle of it: its areas are clicked as there.
  # @return [Integer] where it ends
  def self.battle_side_doll(l, src, m, side, x, y)
    zoom = side[:zoom]
    own_w, own_h = L6_NATURAL['doll']
    drawn = []
    body = figure_layers(drawn, m, src, nerves_top: true, hurt_only: side[:hurt])
    x += ((side[:w] - (own_w * zoom)) / 2).round
    l.concat(zoomed(shift(drawn, 0, L6_DOLL_DY), zoom, x, y))
    reach = [6 * zoom, 4].max # (an area stays large enough to click on a small doll)
    body.each do |area, (name, cx, cy)|
      ax = x + (cx * zoom)
      ay = y + ((cy + L6_DOLL_DY) * zoom)
      l << { kind: :region, key: area, x1: [(ax - reach).round, 0].max, y1: [(ay - reach).round, 0].max, x2: (ax + reach).round, y2: (ay + reach).round, label: "cure #{name}", activates: true }
    end
    y + (own_h * zoom).ceil
  end

  # Your bars under the doll: plain ones, the name and the value inside each.
  # @return [Integer] where they end
  def self.battle_side_bars(l, src, side, x, y)
    with_font(side[:scale]) do
      side[:bars].each_with_index do |(_, grad, name, frac, value, tip), i|
        by = y + 1 + (BATTLE_SIDE_BAR * i)
        pill(l, src, x + 3, by, side[:w] - 6, frac, grad, name, value)
        l << { kind: :region, key: "mine_#{i}", x1: x + 3, y1: by, x2: x + side[:w] - 3, y2: by + 13, label: tip || "#{name.capitalize}: #{value}" }
      end
    end
    y + (side[:bars].size * BATTLE_SIDE_BAR) + 2
  end

  # The compact bars: as the BARS part draws them (no names on the art; text
  # only, plain bars with them), two a row in the middle of the column.
  def self.battle_compact(l, src, m, side, x, y)
    rows, k = vital_bar_rows(m.merge(resources: nil, bars_off: side[:off]), src)
    rows = rows.to_h { |r| [r[1], r] }
    cw, ch = L6_BAR_CELL
    zoom = side[:gz]
    x0 = x + ((side[:w] - (cw * 2 * zoom)) / 2.0)
    one = []
    gy = 0
    with_font(k) do
      side[:grid].each_with_index do |block, b|
        if b.positive?
          one << { kind: :rectangle, mode: :fill, x: 2, y: gy + (BATTLE_COMPACT_LINE / 2), w: (cw * 2) - 4, h: 1, color: EDGE_DIM } unless no_dividers?
          gy += BATTLE_COMPACT_LINE
        end
        block.each do |cells|
          cells.each_with_index do |cell, c|
            next unless cell

            cx = 2 + (cw * c)
            tip = battle_compact_cell(one, src, m, cell, rows[cell] || (side[:rt] || {})[cell], cx, gy)
            one << { kind: :region, key: "mine_#{cell}", x1: cx, y1: gy, x2: cx + L3_BAR_W, y2: gy + ch - 1, label: tip } if tip
          end
          gy += ch
        end
      end
    end
    marks, drawn = one.partition { |ly| ly[:kind] == :region }
    l.concat(zoomed(drawn, zoom, x0, y))
    marks.each do |r|
      l << r.merge(x1: (x0 + (r[:x1] * zoom)).round, y1: (y + (r[:y1] * zoom)).round, x2: (x0 + (r[:x2] * zoom)).round, y2: (y + (r[:y2] * zoom)).round)
    end
  end

  # One of them at x, y: a bar (row: its row of the BARS part), the bonus chips (each has
  # its own tip), or a roundtime (row: its gauge).
  # @return [String, nil] the tip for the whole cell
  def self.battle_compact_cell(l, src, m, cell, row, x, y)
    return battle_rt_bar(l, src, cell, row, x, y) if BATTLE_RT_BARS.key?(cell)
    return bonus_chips(l, src, m, x, y + 2) && nil if cell == :chips

    _, grad, name, frac, value, tip = row
    if bar_art?(src) then bar_art(l, src, x, y, frac, *bar_look(grad, name, m), value)
    else pill(l, src, x, y + 1, L3_BAR_W, frac, grad, name, value)
    end
    tip || "#{name.capitalize}: #{value}"
  end

  # A roundtime as one of the bars: full as it starts, emptying as it runs, the
  # seconds left in it; empty when there is none. Where the browser can, it
  # runs it by its own clock, each step a picture shown for its time, so the
  # page is not drawn again for it. Text only: its name, and the seconds.
  # @return [String] its tip
  def self.battle_rt_bar(l, src, kind, g, x, y)
    g ||= {}
    _, short, long = RT_KINDS.assoc(kind)
    total = g[:total].to_i
    secs = g[:clock] ? total : g[:secs].to_i
    if bar_art?(src) then battle_rt_art(l, src, kind, g, secs, x, y)
    else battle_rt_words(l, kind, short, g, secs, x, y)
    end
    return "#{long}: #{total} #{total == 1 ? 'second' : 'seconds'}" if g[:clock]

    secs.positive? ? "#{long}: #{secs} #{secs == 1 ? 'second' : 'seconds'} left of #{total}" : "#{long}: none now"
  end

  def self.battle_rt_art(l, src, kind, g, secs, x, y)
    pic = ->(name) { Pictures.url(src, 'bars', name, gray: mono?) }
    frame, fill = BATTLE_RT_BARS.fetch(kind)
    whole = { kind: :image, x: x, y: y, w: L3_BAR_W, h: BAR_ART_H }
    first, last = BAR_FILL_X
    [[2, 6], [8, 5]].zip(BAR_COVER) { |(top, h), color| l << { kind: :rectangle, mode: :fill, x: x + first, y: y + top, w: BAR_TAIL_X - first, h: h, color: color } }
    l << whole.merge(src: pic.('tail'))
    # The fill squeezed to what is left of it, its bright edge where it ends.
    lit = lambda do |frac, shown|
      next l << whole.merge(src: pic.("fill_#{fill}"), tint: BATTLE_RT_DIM, **shown) if frac >= 1

      at = (first + ((last - first) * frac)).round.clamp(first + 1, BAR_TAIL_X)
      part = (at - first) / (last - first).to_f
      l << whole.merge(x: x + (first * (1 - part)).round, w: [(L3_BAR_W * part).round, 1].max, src: pic.("fill_#{fill}"), tint: BATTLE_RT_DIM, **shown)
      l << { kind: :image, x: x + at - 2, y: y, w: 3, h: BAR_ART_H, src: pic.('edge'), tint: mono? ? MONO_INK : BAR_LIGHT.fetch(fill), **shown }
    end
    if g[:clock]
      steps = g[:total].clamp(1, BATTLE_RT_STEPS)
      span = g[:end_ms] - g[:start_ms]
      steps.times do |i|
        shown = { shown_until: i == steps - 1 ? g[:end_ms] : g[:start_ms] + (span * (i + 1) / steps) }
        shown[:shown_from] = g[:start_ms] + (span * i / steps) if i.positive?
        lit.((steps - i) / steps.to_f, shown)
      end
    elsif secs.positive?
      lit.(secs / [g[:total].to_f, 1].max, {})
    end
    l << whole.merge(src: pic.("frame_#{frame}"))
    return unless secs.positive?

    mark = l.size
    bar_value(l, x, y, secs.to_s)
    l[mark..].each { |ly| ly.merge!(countdown: { end: g[:end_ms] }, shown_until: g[:end_ms]) } if g[:clock]
  end

  def self.battle_rt_words(l, kind, short, g, secs, x, y)
    name = ->(on) { label(l, x + 2, y + 1, L3_BAR_W - 30, row_px, short.upcase, on ? rt_tint(kind) : rt_tint(kind).merge(a: 0.5), size: CAP_SIZE, strong: true) }
    unless secs.positive?
      name.(false)
      return
    end
    if g[:clock]
      rt_timed(l, from_ms: g[:end_ms]) { name.(false) }
      mark = l.size
    end
    name.(true)
    label(l, x + L3_BAR_W - 28, y + 1, 26, row_px, secs.to_s, rt_text(kind), align: :end, size: BODY_SIZE, strong: true)
    return unless g[:clock]

    l.last[:countdown] = { end: g[:end_ms] }
    l[mark..].each { |ly| ly[:shown_until] = g[:end_ms] }
  end

  # Effects in at[:w] pixels, at[:rows] rows of them: each a small ring that runs
  # down with its time, which its tip says; text only, a name a line. Those there
  # is no place for are a number, with their names in its tip.
  def self.battle_fx(l, src, list, key, at)
    return if list.empty? || at[:rows] < 1

    text = text_mode?
    ring = BATTLE_FX + 4
    per = text ? 1 : [at[:w] / (ring + 2), 1].max
    slots = per * at[:rows]
    shown = list.size > slots ? slots - 1 : list.size
    x0 = at[:x] + (text ? 0 : (at[:w] - (per * (ring + 2)) + 2) / 2)
    place = ->(i) { [x0 + ((ring + 2) * (i % per)), at[:y] + (battle_fx_row * (i / per))] }
    list.first(shown).each_with_index do |fx, i|
      x, y = place.(i)
      if text
        label(l, x, y, at[:w], row_px, clip_w((fx[:name] || fx[:tip]).to_s, at[:w], BODY_SIZE), fx_tint(fx), size: BODY_SIZE)
        l << { kind: :region, key: "#{key}_#{i}", x1: x, y1: y, x2: x + at[:w], y2: y + row_px - 1, label: fx[:tip] }
        next
      end
      battle_fx_ring(l, src, fx, x, y, ring)
      icon(l, src, fx[:icon], x + 2, y + 2, BATTLE_FX, lich: fx[:lich], name: fx[:name])
      l << { kind: :region, key: "#{key}_#{i}", x1: x, y1: y, x2: x + ring, y2: y + ring, label: fx[:tip] }
    end
    rest = list.drop(shown)
    return if rest.empty?

    x, y = place.(shown)
    wide = text ? at[:w] : ring
    label(l, x, y + (text ? 0 : (ring - row_px) / 2), wide, row_px, text ? "+#{rest.size} more" : "+#{rest.size}", CAPTION, align: text ? :start : :center, size: text ? BODY_SIZE : CAP_SIZE)
    l << { kind: :region, key: "#{key}_more", x1: x, y1: y, x2: x + wide, y2: y + (text ? row_px - 1 : ring),
           label: clip("+#{rest.size} more: #{rest.map { |fx| fx[:name] || fx[:tip] }.join(', ')}", 200) }
  end

  # An effect's ring: the browser runs it down where the time is known to the second.
  def self.battle_fx_ring(l, src, fx, x, y, ring)
    return unless src[:prefix]

    tint = fx_tint(fx)
    if fx[:clock]
      l << { kind: :image, src: src[:prefix] + Icons.ring_name(0), x: x, y: y, w: ring, h: ring, tint: tint }
      l << { kind: :image, src: src[:prefix] + Icons.ring_name(Icons::RING_STEPS), x: x, y: y, w: ring, h: ring, tint: tint, sweep: { start: fx[:clock][:start_ms], end: fx[:clock][:end_ms] } }
    elsif fx[:ring]
      l << { kind: :image, src: src[:prefix] + Icons.ring_name(fx[:ring]), x: x, y: y, w: ring, h: ring, tint: tint }
    end
  end
end
