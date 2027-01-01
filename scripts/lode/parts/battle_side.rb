# BATTLE with you in it: your injury doll at one side of the creatures.

module Lode
  # --- your doll in the Battle part ------------------------------------------------
  # A column at the left or the right end, from the heading down: your statuses
  # and debuffs, the doll, your bars when they are asked there, your buffs. The
  # creatures have the rest of the width and face the doll. What the column
  # shows depends on its height alone, never on how many effects there are, so
  # nothing in it moves as they come and go.
  BATTLE_DOLL_SIDES = { 'off' => 'No doll', 'left' => 'Your doll at the left', 'right' => 'Your doll at the right' }.freeze
  BATTLE_BARS_PLACES = { 'bottom' => 'Along the bottom', 'doll' => 'Under your doll (plain bars)' }.freeze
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
  # @return [Hash, nil] its width, the doll's zoom, the heights of the debuffs and the bars, the rows of buffs
  def self.battle_side_plan(bt, m, w, h)
    want = bt[:doll]
    return nil unless want && !bt[:whole]

    own_w, own_h = L6_NATURAL['doll']
    row = battle_fx_row
    room = h - title_px - 2
    bars, scale = want[:bars] && bt[:bars] ? battle_side_rows(m, bt) : [[], 1.0]
    high = { buffs: want[:buffs] ? row + 2 : 0, bars: bars.empty? ? 0 : (bars.size * BATTLE_SIDE_BAR) + 2, debuffs: want[:debuffs] ? (row * (text_mode? ? 2 : 1)) + 2 : 0 }
    least = own_h * BATTLE_DOLL_LEAST
    high.each_key { |what| high[what] = 0 if room - high.values.sum < least }
    return nil if room - high.values.sum < least

    # The creatures come first: two places stay theirs, and half the part.
    most = [w - 1 - (((text_mode? ? BATTLE_SLOT_TEXT : BATTLE_SLOT) * 2) + 8), [w / 2, wide_px(BATTLE_SIDE_W)].max].min
    return nil if most < wide_px(BATTLE_SIDE_W)

    asked = (want[:size] || 100).to_i.clamp(*BATTLE_DOLL_SIZE) / 100.0
    zoom = [(room - high.values.sum) / own_h.to_f, (most - 4) / own_w.to_f, asked].min
    wide = [(own_w * zoom).ceil + 4, wide_px(BATTLE_SIDE_W)].max

    rows = high[:buffs].zero? ? 0 : ((room - high[:debuffs] - high[:bars] - (own_h * zoom).ceil) / row).clamp(1, BATTLE_FX_ROWS)
    { w: wide, zoom: zoom, left: want[:side] != 'right', hurt: want[:hurt] == true, debuffs: high[:debuffs], bars: (bars unless high[:bars].zero?), scale: scale, buffs: rows }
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
