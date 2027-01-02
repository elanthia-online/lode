# BATTLE with you in it: your injury doll at one side of the creatures.

module Lode
  # --- your doll in the Battle part ------------------------------------------------
  # A column at the left or the right end, from the heading down: your statuses
  # over the doll, as a creature has its own over its head; your debuffs in a
  # column at the doll's left, your statuses first, and your buffs in columns at
  # its right; under it your bars, when they are asked there. The effects are
  # sized by the doll: they grow and shrink as it does. The creatures have the
  # rest of the width and face the doll. What the column shows depends on its
  # size alone, never on how many effects there are, so nothing in it moves as
  # they come and go. Compact, the bars are the BARS part's own, two a row, with
  # the two roundtimes among them. Text only, your statuses and debuffs are
  # lines over the doll and your buffs lines under it.
  # Under the doll's feet your roundtime is a ring on the ground, red, with the
  # cast roundtime a blue one inside it; between the feet and the bars, a line
  # for each of the last things you did (feeds/acts.rb), the newest first.
  BATTLE_DOLL_SIDES = { 'off' => 'No doll', 'left' => 'Your doll at the left', 'right' => 'Your doll at the right' }.freeze
  BATTLE_BARS_PLACES = { 'bottom' => 'Along the bottom', 'doll' => 'Under your doll (plain bars)', 'compact' => 'Under your doll, compact (two a row, with roundtime)' }.freeze
  # The compact bars, a row a line: under a thin line the roundtimes, stance and encumbrance.
  BATTLE_COMPACT = [[%i[health stamina], %i[mana spirit], %i[mind chips]], [%i[hard cast], %i[stance burden]]].freeze
  BATTLE_COMPACT_LINE = 5 # the thin line's room
  BATTLE_COMPACT_LEAST = 0.7 # as small as those bars get in a narrow part; narrower, they go along the bottom
  BATTLE_COMPACT_FX = 2 # the most lines of buffs over them, text only
  BATTLE_RT_BARS = { hard: %w[hard health], cast: %w[cast mana] }.freeze # a roundtime bar's frame and fill
  BATTLE_RT_STEPS = 10 # the most steps one empties in
  BATTLE_RT_DIM = rgb(196, 196, 202) # its fill, dimmed as BAR_SHADE dims the others (a tint multiplies)
  BATTLE_DOLL_SIZE = [50, 300].freeze # percent of its own size, as asked for
  BATTLE_DOLL_STEP = 25 # from the right-click menu
  BATTLE_DOLL_LEAST = 0.45 # as small as it gets where the part has no room for the size asked
  BATTLE_SIDE_W = 116 # the least the column is wide: a bar with its words in it
  # The doll here has no strip over its head (on DOLL, NERVES stands in one): NERVES is beside the figure, as BACK is.
  BATTLE_DOLL_BOX = [94, 170].freeze # (L6_NATURAL's doll, less L6_DOLL_DY)
  # Your statuses: in a row of their own over the doll, which keeps its room whether or not you have one, or
  # else the first of the debuffs' column. The rest are debuffs, or buffs.
  BATTLE_STATUSES = %i[dead posture hidden].freeze
  BATTLE_STATUS = 22 # a status over a doll of its own size...
  BATTLE_STATUS_PX = [16, 40].freeze # ...and the least and the most it gets as the doll does
  BATTLE_FX = 20 # an effect's picture beside a doll of its own size...
  BATTLE_FX_PX = [14, 48].freeze # ...and the least and the most it gets as the doll does
  # Their columns. Each side of the doll has room for as many as the other, so the doll stands in
  # the middle of the column (over the gap of the compact bars); width to spare is more columns.
  BATTLE_FX_COLS = { debuffs: 1, buffs: 1 }.freeze
  BATTLE_FX_ROWS = 4 # the most lines of buffs, text only
  BATTLE_SIDE_BAR = 15 # one of your bars there, with the gap under it
  BATTLE_RING = [0.92, 0.28].freeze # the ring on the ground: that much of the doll's width, and that much of its own width high
  BATTLE_RING_UP = 0.62 # how much of its height is behind the feet; the rest is out in front of them
  BATTLE_RING_IN = 0.62 # the cast roundtime's ring inside it
  BATTLE_RING_DONE_MS = 450 # it lights up whole for that long as a roundtime ends
  BATTLE_ACT_FADE = [1.0, 0.8, 0.64, 0.52, 0.42].freeze # the older, the fainter
  BATTLE_ACT_NEW = [3, 0.16].freeze # the newest one's mark: a bar that wide at its left, and how strong the band behind it is
  BATTLE_ACT_INK = { 'as' => rgb(255, 172, 135), 'atk' => rgb(255, 172, 135), 'uaf' => rgb(255, 172, 135), 'smr' => rgb(255, 172, 135), 'cs' => rgb(146, 214, 255),
                     'heal' => rgb(150, 226, 160), 'buff' => rgb(232, 200, 120), 'hard' => rgb(255, 172, 135), 'cast' => rgb(146, 214, 255) }.freeze

  # A line of effects, text only.
  def self.battle_fx_row = row_px
  # The size asked for the doll: its own, or the largest there is where it is to fill the part.
  def self.battle_doll_asked(want) = (want[:fill] ? BATTLE_DOLL_SIZE[1] : (want[:size] || 100).to_i.clamp(*BATTLE_DOLL_SIZE)) / 100.0
  def self.battle_status_px(zoom) = (BATTLE_STATUS * zoom).round.clamp(*BATTLE_STATUS_PX)

  def self.battle_fx_px(zoom) = (BATTLE_FX * zoom).round.clamp(*BATTLE_FX_PX)

  # The ring under a doll at zoom: its width and height, and how far it reaches under the doll.
  def self.battle_ring_box(zoom)
    wide = (BATTLE_DOLL_BOX[0] * zoom * BATTLE_RING[0]).round
    high = (wide * BATTLE_RING[1]).round
    [wide, high, (high * (1 - BATTLE_RING_UP)).ceil + 1]
  end

  # The room the lines of your actions take.
  def self.battle_acts_tall(lines) = lines.to_i.positive? ? (lines.to_i * row_px) + 1 : 0
  # How many effects stand under each other beside a doll at zoom: their rings may touch, no more.
  # cap: the room under each for its time left.
  def self.battle_fx_per(zoom, cap = 0) = [((BATTLE_DOLL_BOX[1] * zoom) / (battle_fx_px(zoom) + 4.2 + cap)).floor, 1].max

  # An effect's time left under its picture, counted down by the page where it is known to the second.
  def self.battle_fx_time(l, fx, x, y, w, cap)
    time = fx[:time].to_s
    return if cap.to_i.zero? || time.empty?

    label(l, x - 3, y, w + 6, cap, time, VALUE, align: :center, size: CAP_SIZE)
    l.last[:countdown] = { end: fx[:clock][:end_ms], format: 'compact' } if fx[:clock]
  end

  # Your bars for the column: the BARS part's rows, as plain bars.
  def self.battle_side_rows(m, bt) = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]))

  # How far the doll's picture reaches past the doll's own width, at either side and at the
  # doll's own size: the picture has clear margins, and NERVES stands beside the head. The
  # column keeps that room also where nothing stands beside the doll, so the picture is whole at
  # the part's edge and the areas are clicked where they are drawn. With every wound there is,
  # so the column is as wide whatever you are hurt by.
  def self.battle_doll_over(m, src)
    key = [doll_kind(m, src), src[:figure] ? true : false, src[:eye] ? true : false]
    (@battle_doll_over ||= {})[key] ||= begin
      drawn = []
      figure_layers(drawn, m.merge(wounds: BODY.keys.to_h { |area| [area, [1, 0]] }), src)
      spans = drawn.map { |ly| [ly[:x].to_f, ly[:x].to_f + ly[:w].to_f] }
      [0, *spans.map { |from, _| -from }, *spans.map { |_, to| to - BATTLE_DOLL_BOX[0] }].max.ceil
    end
  end

  # What the column holds in a part w by h; nil when there is none. The doll is
  # the size asked for where there is room, smaller where the part is too low
  # or too narrow, and what stands round it is sized with it.
  # @return [Hash, nil] its width, the doll's zoom, what is over, beside and under the doll
  def self.battle_side_plan(bt, m, w, h, src)
    want = bt[:doll]
    return nil unless want && !bt[:whole]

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
    fit = { most: most, room: h - title_px - 2, under: under, grid_w: grid.empty? ? 0 : (cw * 2 * gz).ceil + 4, over: battle_doll_over(m, src),
            acts: battle_acts_tall(want[:acts]), ring: want[:ring] && !text_mode? && src[:prefix] ? true : false }
    plan = text_mode? ? battle_side_words(want, fit) : battle_side_icons(want, fit)
    return nil unless plan

    plan.merge(left: want[:side] != 'right', hurt: want[:hurt] == true, bars: (bars unless plan[:low].zero? || bars.empty?), scale: scale,
               grid: (grid unless plan[:low].zero? || grid.empty?), gz: gz, off: bt[:bars_off], rt: bt[:rt], chips: bt[:chips], you: bt[:you],
               ring: (bt[:ring] || {} if fit[:ring]), acts: plan[:acts].to_i.positive? ? want[:acts].to_i : 0, did: bt[:acts] || [])
  end

  # With pictures: the largest doll, up to the size asked, that fits with your
  # statuses over it, your effects beside it, the ring and the lines of your
  # actions under its feet and the bars under those. Where the smallest one
  # does not, the lines go first, then the bars (along the bottom, then), then
  # the statuses and debuffs, then the buffs: the doll is last.
  def self.battle_side_icons(want, fit)
    own_w, own_h = BATTLE_DOLL_BOX
    asked = battle_doll_asked(want)
    bad = want[:debuffs] ? true : false
    buffs = want[:buffs] ? true : false
    said = fit[:acts].to_i
    row = want[:status] ? true : false
    cap = want[:times] ? hot_cap_h : 0
    [[row, bad, buffs, fit[:under], said], [row, bad, buffs, fit[:under], 0], [row, bad, buffs, 0, said], [row, bad, buffs, 0, 0],
     [false, false, buffs, 0, 0], [false, false, false, 0, 0]].uniq.each do |top, over, good, low, acts|
      head = ->(z) { top ? battle_status_px(z) + 4 + cap : 0 }
      each = [over ? BATTLE_FX_COLS[:debuffs] : 0, good ? BATTLE_FX_COLS[:buffs] : 0].max
      # Beside the doll, each side: its effects' columns, and never less than the picture's own margin.
      beside = ->(z) { [each * (battle_fx_px(z) + 6), (fit[:over].to_i * z).ceil].max }
      feet = ->(z) { (fit[:ring] ? battle_ring_box(z)[2] : 0) + acts }
      fits = lambda do |z|
        head.(z) + (own_h * z).ceil + feet.(z) + low <= fit[:room] && (own_w * z).ceil + 4 + (beside.(z) * 2) <= fit[:most]
      end
      next unless fits.(BATTLE_DOLL_LEAST)

      zoom = asked
      zoom = (0...24).inject([BATTLE_DOLL_LEAST, asked]) { |(lo, hi), _| fits.((lo + hi) / 2) ? [(lo + hi) / 2, hi] : [lo, (lo + hi) / 2] }.first unless fits.(asked)
      cell = battle_fx_px(zoom) + 6
      need = (own_w * zoom).ceil + 4 + (beside.(zoom) * 2)
      wide = [need, wide_px(BATTLE_SIDE_W), low.zero? ? 0 : fit[:grid_w]].max
      cols = each + ((wide - need) / (cell * 2))
      return { w: wide, zoom: zoom, low: low, status: top ? battle_status_px(zoom) : 0, fx: battle_fx_px(zoom), per: battle_fx_per(zoom, cap), times: cap,
               dcols: over ? cols : 0, bcols: good ? cols : 0, debuffs: 0, buffs: 0, acts: acts }
    end
    nil
  end

  # Text only: lines over and under the doll. Too low for it all at the doll's
  # smallest, the lines of your actions go first, then the buffs, then the bars, then the debuffs.
  def self.battle_side_words(want, fit)
    own_w, own_h = BATTLE_DOLL_BOX
    row = battle_fx_row
    high = { acts: fit[:acts].to_i, buffs: want[:buffs] ? row + 2 : 0, bars: fit[:under], debuffs: want[:debuffs] ? (row * 2) + 2 : 0 }
    least = own_h * BATTLE_DOLL_LEAST
    high.each_key { |what| high[what] = 0 if fit[:room] - high.values.sum < least }
    return nil if fit[:room] - high.values.sum < least

    asked = battle_doll_asked(want)
    full_w = own_w + (fit[:over].to_i * 2) # the doll with its picture's margins
    zoom = [(fit[:room] - high.values.sum) / own_h.to_f, (fit[:most] - 4) / full_w.to_f, asked].min
    grid_w = high[:bars].zero? ? 0 : fit[:grid_w]
    rows = high[:buffs].zero? ? 0 : ((fit[:room] - high[:debuffs] - high[:bars] - high[:acts] - (own_h * zoom).ceil) / row).clamp(1, grid_w.zero? ? BATTLE_FX_ROWS : BATTLE_COMPACT_FX)
    { w: [(full_w * zoom).ceil + 4, wide_px(BATTLE_SIDE_W), grid_w].max, zoom: zoom, low: high[:bars], debuffs: high[:debuffs], buffs: rows, fx: 0, per: 0, dcols: 0, bcols: 0,
      acts: high[:acts] }
  end

  # The compact bars' rows, in two blocks: each cell a bar that is on, the bonus
  # chips, a roundtime, or nil where that one is off. A row of nothing is left out.
  def self.battle_compact_grid(m, bt)
    on = vital_bar_rows(m.merge(resources: nil, bars_off: bt[:bars_off]))[0].map { |r| r[1] }
    on << :chips unless (bt[:chips] || []).empty?
    on.concat((bt[:rt] || {}).keys)
    BATTLE_COMPACT.map { |block| block.map { |cells| cells.map { |cell| cell if on.include?(cell) } }.select(&:any?) }.reject(&:empty?)
  end

  # The column, by its plan.
  # @return [Array(Integer, Integer)] where the creatures' field starts, and how wide it is
  # @return [Array] where the creatures' side starts, how wide it is, and where the column's own things end
  def self.battle_side(l, src, m, side, w, h)
    return [0, w, nil] unless side

    wide = side[:w]
    x = side[:left] ? 0 : w - wide
    side = side.merge(at: x)
    y = if text_mode? then battle_side_lines(l, src, m, side, x)
        else
          low = battle_side_pictures(l, src, m, side, x)
          side[:bars] ? battle_side_bars(l, src, side, x, low) : low
        end
    battle_compact(l, src, m.merge(bonuses: side[:chips]), side, x, y) if side[:grid]
    l << { kind: :rectangle, mode: :fill, x: side[:left] ? wide : x - 1, y: title_px, w: 1, h: [h - title_px, 1].max, color: EDGE_DIM } unless no_dividers?
    [side[:left] ? wide + 1 : 0, w - wide - 1, side[:grid] ? y + side[:low].to_i : y, x]
  end

  # With pictures: your statuses and then your debuffs at the doll's left, your buffs at its right.
  # The doll is in the middle of the column whatever stands beside it; the debuffs and the
  # buffs are each in as few columns as hold them, next to it.
  # @return [Integer] where the doll, its ring and the lines under it end
  def self.battle_side_pictures(l, src, m, side, x)
    over, rest = (m.dig(:suite, :effects) || []).partition { |fx| BATTLE_STATUSES.include?(fx[:color]) }
    bad, good = rest.partition { |fx| fx[:color] == :debuff }
    cell = side[:fx] + 6
    own_w = (BATTLE_DOLL_BOX[0] * side[:zoom]).ceil
    dx = x + ((side[:w] - own_w) / 2)
    y = title_px
    if side[:status].to_i.positive?
      battle_statuses(l, src, over, { x: x + 2, y: y + 1, w: side[:w] - 4, mid: dx + (own_w / 2), size: side[:status], times: side[:times] })
      y += side[:status] + 4 + side[:times].to_i
    else
      bad = over + bad
    end
    pitch = (BATTLE_DOLL_BOX[1] * side[:zoom]) / side[:per].to_f
    dcols = (bad.size.to_f / side[:per]).ceil.clamp(1, [side[:dcols], 1].max)
    battle_fx_grid(l, src, bad, 'bfd', { x: dx - cell, y: y, cols: dcols, per: side[:per], size: side[:fx], step: -cell, pitch: pitch, times: side[:times] }) if side[:dcols].positive?
    bcols = (good.size.to_f / side[:per]).ceil.clamp(1, [side[:bcols], 1].max)
    battle_fx_grid(l, src, good, 'bfb', { x: dx + own_w, y: y, cols: bcols, per: side[:per], size: side[:fx], step: cell, pitch: pitch, times: side[:times] }) if side[:bcols].positive?
    # The ring is on the ground: drawn first, so the doll stands in it.
    feet = y + (BATTLE_DOLL_BOX[1] * side[:zoom]).ceil
    under = side[:ring] ? battle_ring(l, src, side[:ring], dx + (own_w / 2), feet, side[:zoom], [x + 2, side[:w] - 4]) : feet
    battle_side_doll(l, src, m, side, dx, y)
    battle_side_acts(l, src, side, x, under)
  end

  # Your roundtime as a ring under the doll's feet, and the cast roundtime as a smaller one in
  # it: a faint ring while there is none, lit for what is left of one, and whole for a moment as
  # it ends. The seconds left stand on its ends, the roundtime's at the left. Where the
  # browser can, it turns the ring and counts the seconds by its own clock.
  # mid, feet: the middle of the doll, and where it ends. within: the column's [x, width].
  # @return [Integer] where the ring ends
  def self.battle_ring(l, src, rt, mid, feet, zoom, within)
    wide, high, low = battle_ring_box(zoom)
    top = feet + low - 1 - high
    size = (CAP_SIZE * [zoom, 1].max).round.clamp(CAP_SIZE, 16)
    [[:hard, 1.0, :start], [:cast, BATTLE_RING_IN, :end]].each do |kind, part, edge|
      g = rt[kind] or next
      w = (wide * part).round
      h = (high * part).round
      at = { kind: :image, x: mid - (w / 2), y: top + ((high - h) / 2), w: w, h: h, tint: rt_tint(kind) }
      l << at.merge(src: src[:prefix] + RtArt.track_name)
      secs = g[:clock] ? g[:total].to_i : g[:secs].to_i
      next unless secs.positive?

      if g[:clock]
        l << at.merge(src: src[:prefix] + RtArt.lit_name, sweep: { start: g[:start_ms], end: g[:end_ms] }, shown_until: g[:end_ms])
        l << at.merge(src: src[:prefix] + RtArt.lit_name, tint: rt_text(kind), shown_from: g[:end_ms], shown_until: g[:end_ms] + BATTLE_RING_DONE_MS)
      else
        l << at.merge(src: src[:prefix] + RtArt.dial_name(g[:step].to_i.clamp(0, RtArt::DIAL_STEPS)))
      end
      # The seconds: over the ring's end, the roundtime's at the left and the cast roundtime's at the right.
      room = [text_w('00', size, strong: true).ceil + 2, 14].max
      x = (edge == :start ? mid - (wide / 2) - (room / 2) : mid + (wide / 2) - (room / 2)).clamp(within[0], within[0] + within[1] - room)
      label(l, x, top + ((high - size - 2) / 2), room, size + 2, secs.to_s, rt_text(kind), align: :center, size: size, strong: true, fixed: true)
      l.last.merge!(countdown: { end: g[:end_ms] }, shown_until: g[:end_ms]) if g[:clock]
    end
    l << { kind: :region, key: 'mine_ring', x1: mid - (wide / 2), y1: feet, x2: mid + (wide / 2), y2: feet + low, label: 'Your roundtime, and your cast roundtime inside it' }
    feet + low
  end

  # What you did last, a line each, the newest first and the older ones fainter:
  #   AS - warg - 118     Heal - Somebody     (an hourglass) 3s
  # Each has its room whether or not there is one to show, so the bars under them stay where
  # they are. A line's tip is what the game said of it. Of two or more the newest has a
  # bar at its left, in the margin, and a band behind it.
  # @return [Integer] where they end
  def self.battle_side_acts(l, src, side, x, y)
    lines = side[:acts].to_i
    return y unless lines.positive?

    row = row_px
    room = side[:w] - 8
    (side[:did] || []).first(lines).each_with_index do |act, i|
      ly = y + 1 + (row * i)
      faint = BATTLE_ACT_FADE[i] || BATTLE_ACT_FADE.last
      ink = (mono? ? MONO_INK : BATTLE_ACT_INK[act[:kind]] || CAPTION).merge(a: faint)
      battle_act_newest(l, x, ly, side[:w], row) if i.zero? && lines > 1
      battle_act_line(l, src, act, { x: x + 4, y: ly, w: room, h: row, ink: ink, faint: faint })
      l << { kind: :region, key: "act_#{i}", x1: x + 2, y1: ly, x2: x + side[:w] - 2, y2: ly + row - 1, label: clip(battle_act_tip(act), 200) }
    end
    y + battle_acts_tall(lines)
  end

  def self.battle_act_newest(l, x, y, w, h)
    ink = mono? ? MONO_INK : BATTLE_INK
    bar, band = BATTLE_ACT_NEW
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w - 2, h: h - 1, color: ink.merge(a: band) }
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: bar, h: h - 1, color: ink.merge(a: 1.0) }
  end

  # One of them in its box: the kind and whom it was for at the left, what came of it at the right.
  def self.battle_act_line(l, src, act, at)
    last = act[:text].to_s
    if %w[hard cast].include?(act[:kind]) && !act[:name]
      size = at[:h] - 1
      if src[:pics] && !text_mode?
        pic = StatusArt.image(src, RT_ART[act[:kind].to_sym], ink: rt_tint(act[:kind].to_sym))
        l << { kind: :image, x: at[:x], y: at[:y], w: size, h: size, opacity: at[:faint], **pic }
        label(l, at[:x] + size + 4, at[:y], at[:w] - size - 4, at[:h], last, at[:ink], size: BODY_SIZE, strong: true)
        return unless act[:cast]

        # It gave cast roundtime too: the blue hourglass and its seconds, after the red.
        x = at[:x] + size + 4 + text_w(last, BODY_SIZE, strong: true).ceil + 8
        also = StatusArt.image(src, RT_ART[:cast], ink: rt_tint(:cast))
        l << { kind: :image, x: x, y: at[:y], w: size, h: size, opacity: at[:faint], **also }
        return label(l, x + size + 4, at[:y], [at[:x] + at[:w] - x - size - 4, 1].max, at[:h], "#{act[:cast]}s", at[:ink], size: BODY_SIZE, strong: true)
      end
      words = "#{act[:kind] == 'cast' ? 'Cast' : 'RT'} - #{last}"
      words += ", Cast - #{act[:cast]}s" if act[:cast]
      return label(l, at[:x], at[:y], at[:w], at[:h], words, at[:ink], size: BODY_SIZE)
    end
    tail = last.empty? ? 0 : text_w(" - #{last}", BODY_SIZE, strong: true).ceil + 1
    head = act[:name] || [ACTS_NAMES[act[:kind]], act[:who]].compact.join(' - ')
    # With room for it, your own number: AS 512 - warg - 118.
    if act[:own] && !act[:name]
      rolled = ["#{ACTS_NAMES[act[:kind]]} #{act[:own]}", act[:who]].compact.join(' - ')
      head = rolled if text_w(rolled, BODY_SIZE).ceil + tail <= at[:w]
    end
    head = clip_w(head, at[:w] - tail, BODY_SIZE)
    label(l, at[:x], at[:y], at[:w] - tail, at[:h], head, at[:ink], size: BODY_SIZE)
    return if last.empty?

    gold = mono? ? MONO_INK : (last.match?(/\A\d/) ? BATTLE_INK : at[:ink])
    label(l, at[:x] + text_w(head, BODY_SIZE).ceil, at[:y], tail, at[:h], " - #{last}", gold.merge(a: at[:faint]), size: BODY_SIZE, strong: true)
  end

  # Its tip: the game's own line, and the roundtime it gave.
  def self.battle_act_tip(act)
    time = act[:secs] && "#{act[:secs]} #{act[:secs] == 1 ? 'second' : 'seconds'} of #{act[:soft] ? 'cast roundtime' : 'roundtime'}"
    time += ", #{act[:cast]} #{act[:cast] == 1 ? 'second' : 'seconds'} of cast roundtime" if time && act[:cast]
    [act[:tip] || ACTS_NAMES[act[:kind]], time].compact.join(' - ')
  end

  # Text only: your statuses and debuffs as lines over the doll, your buffs as
  # lines under it (under plain bars; compact ones come after them).
  # @return [Integer] where they end
  def self.battle_side_lines(l, src, m, side, x)
    wide = side[:w]
    bad, good = (m.dig(:suite, :effects) || []).partition { |fx| DEBUFF_COLORS.include?(fx[:color]) }
    battle_fx(l, bad, 'bfd', { x: x + 2, y: title_px, w: wide - 4, rows: 2 }) if side[:debuffs].positive?
    y = battle_side_doll(l, src, m, side, x + ((wide - (BATTLE_DOLL_BOX[0] * side[:zoom])) / 2).round, title_px + side[:debuffs])
    y = battle_side_acts(l, src, side, x, y)
    y = battle_side_bars(l, src, side, x, y) if side[:bars]
    return y unless side[:buffs].positive?

    battle_fx(l, good, 'bfb', { x: x + 2, y: y, w: wide - 4, rows: side[:buffs] })
    y + (side[:buffs] * battle_fx_row) + 2
  end

  # The DOLL part's doll at x, y, at the column's zoom: its areas are clicked as there.
  # @return [Integer] where it ends
  def self.battle_side_doll(l, src, m, side, x, y)
    zoom = side[:zoom]
    own_h = BATTLE_DOLL_BOX[1]
    drawn = []
    body = figure_layers(drawn, m, src, hurt_only: side[:hurt])
    doll = zoomed(drawn, zoom, x, y)
    # Dead: your picture fades as a dead creature's does.
    if (m.dig(:suite, :effects) || []).any? { |fx| fx[:color] == :dead }
      doll = doll.map { |ly| ly[:kind] == :image ? ly.merge(opacity: (ly[:opacity] || 1.0) * BATTLE_DEAD_FADE) : ly }
    end
    l.concat(doll)
    battle_you_hits(l, doll, side[:you], [x.round, y, (BATTLE_DOLL_BOX[0] * zoom).ceil, (own_h * zoom).ceil], [side[:at].to_i + 1, side[:w] - 2]) if side[:you]
    reach = [6 * zoom, 4].max # (an area stays large enough to click on a small doll)
    body.each do |area, (name, cx, cy)|
      ax = x + (cx * zoom)
      ay = y + (cy * zoom)
      cmd, tip = doll_act(area, m)
      l << { kind: :region, key: area, x1: [(ax - reach).round, 0].max, y1: [(ay - reach).round, 0].max, x2: (ax + reach).round, y2: (ay + reach).round, label: tip || name, activates: !cmd.nil? }
    end
    y + (own_h * zoom).ceil
  end

  # The damage you take, as a creature's is drawn over it: the doll red for a
  # moment and the number rising over it, in red, twice the size and up twice
  # as long. doll: its layers. within: the column's [x, width], which it keeps to.
  def self.battle_you_hits(l, doll, you, box, within)
    hits = you[:hits].last(BATTLE_YOU_MOST)
    return if hits.empty?

    body = doll.select { |ly| ly[:kind] == :image && ly[:src] }.max_by { |ly| ly[:h] }
    reds = body ? battle_flashes(hits).last(2) : []
    reds.each { |ms| l << body.slice(:x, :y, :w, :h, :src).merge(kind: :image, opacity: 0.8, tint: rgb(255, 70, 60), shown_from: ms, shown_until: ms + BATTLE_FLASH_MS) }
    plan = battle_plan({ BATTLE_YOU => hits }, [], BATTLE_YOU_LAYERS - reds.size)
    battle_hits(l, plan[:hits][BATTLE_YOU] || [], box, title_px, plan, [0, you[:max].to_i], ms: BATTLE_YOU_MS, ink: BATTLE_YOU_INK, grow: BATTLE_YOU_GROW, within: within)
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

  # Your statuses over the doll, as a creature's are over its head: in the
  # middle over it, as far as the column has the room. Those there is no place
  # for are a number, with their names in its tip.
  def self.battle_statuses(l, src, list, at)
    return if list.empty?

    size = at[:size]
    fit = [(at[:w] + 3) / (size + 3), 1].max
    shown = list.size > fit ? fit - 1 : list.size
    rest = list.drop(shown)
    span = ((shown + (rest.empty? ? 0 : 1)) * (size + 3)) - 3
    x0 = (at[:mid] - (span / 2)).clamp(at[:x], [at[:x] + at[:w] - span, at[:x]].max)
    list.first(shown).each_with_index do |fx, i|
      x = x0 + ((size + 3) * i)
      icon(l, src, fx[:icon], x, at[:y], size, lich: fx[:lich], name: fx[:name])
      battle_fx_time(l, fx, x, at[:y] + size, size, at[:times])
      l << { kind: :region, key: "bfs_#{i}", x1: x, y1: at[:y], x2: x + size, y2: at[:y] + size, label: fx[:tip] }
    end
    battle_fx_more(l, rest, 'bfs', x0 + ((size + 3) * shown), at[:y], size) unless rest.empty?
  end

  # Effects beside the doll: at[:cols] columns of at[:per], filled a row at a
  # time from the column next to the doll (at[:x]; the others at[:step] on).
  # Each is a ring that runs down with its time, which its tip says.
  def self.battle_fx_grid(l, src, list, key, at)
    return if list.empty?

    size, cols = at.values_at(:size, :cols)
    ring = size + 4
    slots = cols * at[:per]
    shown = list.size > slots ? slots - 1 : list.size
    place = ->(i) { [at[:x] + (at[:step] * (i % cols)) + 1, at[:y] + ((at[:pitch] || (ring + 2)) * (i / cols)).round] }
    list.first(shown).each_with_index do |fx, i|
      x, y = place.(i)
      battle_fx_ring(l, src, fx, x, y, ring)
      icon(l, src, fx[:icon], x + 2, y + 2, size, lich: fx[:lich], name: fx[:name])
      battle_fx_time(l, fx, x, y + ring - 1, ring, at[:times])
      l << { kind: :region, key: "#{key}_#{i}", x1: x, y1: y, x2: x + ring, y2: y + ring, label: fx[:tip] }
    end
    battle_fx_more(l, list.drop(shown), key, *place.(shown), ring) if list.size > shown
  end

  # "+N" where the rest of them would be, their names in its tip.
  def self.battle_fx_more(l, rest, key, x, y, size)
    label(l, x, y + ((size - row_px) / 2), size, row_px, "+#{rest.size}", CAPTION, align: :center, size: CAP_SIZE)
    l << { kind: :region, key: "#{key}_more", x1: x, y1: y, x2: x + size, y2: y + size, label: clip("+#{rest.size} more: #{rest.map { |fx| fx[:name] || fx[:tip] }.join(', ')}", 200) }
  end

  # Text only: effects in at[:w] pixels, a name a line, at[:rows] lines. Those
  # there is no line for are a number, with their names in its tip.
  def self.battle_fx(l, list, key, at)
    return if list.empty? || at[:rows] < 1

    shown = list.size > at[:rows] ? at[:rows] - 1 : list.size
    list.first(shown).each_with_index do |fx, i|
      y = at[:y] + (row_px * i)
      label(l, at[:x], y, at[:w], row_px, clip_w((fx[:name] || fx[:tip]).to_s, at[:w], BODY_SIZE), fx_tint(fx), size: BODY_SIZE)
      l << { kind: :region, key: "#{key}_#{i}", x1: at[:x], y1: y, x2: at[:x] + at[:w], y2: y + row_px - 1, label: fx[:tip] }
    end
    rest = list.drop(shown)
    return if rest.empty?

    y = at[:y] + (row_px * shown)
    label(l, at[:x], y, at[:w], row_px, "+#{rest.size} more", CAPTION, size: BODY_SIZE)
    l << { kind: :region, key: "#{key}_more", x1: at[:x], y1: y, x2: at[:x] + at[:w], y2: y + row_px - 1, label: clip("+#{rest.size} more: #{rest.map { |fx| fx[:name] || fx[:tip] }.join(', ')}", 200) }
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
