# The roundtime dial, blocks and hourglass.

module UberSuiteWebUI
  # --- the Roundtime part (L6) -----------------------------------------------
  # Roundtime and cast roundtime, a gauge each, side by side or one above the
  # other (rt-layout; auto takes whichever draws them larger). Three looks
  # (rt-style): a dial that empties clockwise with the seconds inside, as
  # Saga's; a block a second, as Wrayth's; or an hourglass whose sand runs
  # out. Red for roundtime and blue for cast, as health and mana are.
  # Idle, each shows dimly which it is. The cast gauge can be turned off.
  RT_KINDS = [[:hard, 'Hard RT', 'Roundtime'], [:cast, 'Cast RT', 'Cast roundtime']].freeze
  RT_TINT = { hard: rgb(255, 70, 64), cast: rgb(48, 156, 255) }.freeze
  RT_TEXT = { hard: rgb(255, 220, 216), cast: rgb(206, 232, 255) }.freeze
  RT_IDLE_TEXT = rgb(150, 158, 172, 0.7)
  RT_STYLES = %w[dial blocks hourglass].freeze
  RT_STYLE_NAMES = { 'dial' => 'Dial (as Saga)', 'blocks' => 'Blocks (as Wrayth)', 'hourglass' => 'Hourglass' }.freeze
  RT_LAYOUTS = %w[auto across down].freeze
  RT_LAYOUT_NAMES = { 'auto' => 'Fit the part', 'across' => 'Side by side', 'down' => 'One above the other' }.freeze
  RT_EMOJI = { hard: U8[0x23F1, 0xFE0F], cast: U8[0x23F3] }.freeze # stopwatch, hourglass with flowing sand
  RT_NEON = { hard: 'hard_rt', cast: 'cast_rt' }.freeze
  RT_START = [170, 84].freeze # its size when first shown
  RT_IDLE_BLOCKS = 5 # blocks drawn before any roundtime has been seen
  RT_MAX = 600 # no roundtime counted as longer than this
  RT_NUM = 0.3 # the seconds under a ring, as a share of the ring's size

  # As the statuses go (the toolbar's ICONS / EMOJI / TEXT): text, Hard RT
  # and Cast RT in their colours with the seconds under each; emoji, the
  # stopwatch and the hourglass each in a ring that counts down; icons, the
  # look picked (rt-style), the gates standing for each.
  def self.rt_layers(l, src, rt, w, h)
    rt ||= {}
    kinds = rt[:cast_on] == false ? RT_KINDS.first(1) : RT_KINDS
    style = RT_STYLES.include?(rt[:style]) ? rt[:style] : 'dial'
    look = if text_mode? then 'text'
           elsif emoji_mode? then 'ring'
           else style
           end
    n = kinds.size
    across = rt_across?(look, rt[:layout], w, h, n)
    cells = kinds.each_index.map do |i|
      x0, y0, x1, y1 = across ? [w * i / n, 0, w * (i + 1) / n, h] : [0, h * i / n, w, h * (i + 1) / n]
      [[x0, y0, x1, y1], [x0 + 2, y0 + 2, x1 - x0 - 4, y1 - y0 - 4]]
    end
    if look == 'blocks'
      block = kinds.each_with_index.filter_map { |(kind, *), i| rt_block_plan(rt[kind] || {}, *cells[i][1][2, 2])&.fetch(:b) }.min
    end
    kinds.each_with_index do |(kind, short, long), i|
      (x0, y0, x1, y1), cell = cells[i]
      g = rt[kind] || {}
      next if cell[2] < 10 || cell[3] < 10

      draw = lambda do |gg|
        case look
        when 'text' then rt_words(l, kind, short, gg, *cell)
        when 'blocks' then rt_blocks(l, src, kind, gg, *cell, block)
        when 'hourglass' then rt_glass(l, src, kind, short, gg, *cell)
        else rt_ring(l, src, kind, short, gg, *cell)
        end
      end
      if g[:clock]
        # The browser runs it: the running look until its end, the idle look
        # from then, so the page is not redrawn as it counts down.
        rt_timed(l, until_ms: g[:end_ms]) { draw.(g.merge(secs: g[:total], step: RtArt::DIAL_STEPS, live: true)) }
        rt_timed(l, from_ms: g[:end_ms]) { draw.({ secs: 0, step: 0, total: g[:total] }) }
        tip = "#{long}: #{g[:total]} #{g[:total] == 1 ? 'second' : 'seconds'}"
      else
        draw.(g)
        secs = g[:secs].to_i
        tip = secs.positive? ? "#{long}: #{secs} #{secs == 1 ? 'second' : 'seconds'} left of #{g[:total]}" : "#{long}: none now"
      end
      l << { kind: :region, key: "rt_#{kind}", x1: x0, y1: y0, x2: x1, y2: y1, label: tip }
    end
  end

  # Whether the gauges go side by side. Blocks: a row each when the part is
  # wide, a column each when it is tall. The others: whichever is larger.
  def self.rt_across?(look, layout, w, h, n)
    return layout == 'across' if %w[across down].include?(layout)
    return w < h if look == 'blocks'

    fit = lambda do |cw, ch|
      case look
      when 'hourglass' then rt_glass_fit(cw, ch)[0]
      when 'text' then [cw / 4.0, ch / 2.4].min
      else rt_ring_size(cw, ch)
      end
    end
    fit.(w / n, h) >= fit.(w, h / n)
  end

  # The hourglass's height in a cell w by h, and where its seconds go
  # (:under it or :beside it), whichever draws it taller.
  def self.rt_glass_fit(w, h)
    under = [h / 1.42, w * 1.5].min
    beside = [h.to_f, (w - 6) / 1.1].min
    under >= beside ? [under.floor, :under] : [beside.floor, :beside]
  end

  # Whether this Lich's WebUI draws time-driven layers (a sweeping image, a
  # countdown label, a layer shown only from or until a time). Then the
  # browser animates the roundtime by its own clock: the ring turns every
  # frame, the seconds tick, and the page is not redrawn for it.
  def self.rt_clock?
    return @rt_clock unless @rt_clock.nil?

    variants = (Lich::WebUI::Contract::COMPOSITE_LAYER[:variants] rescue nil) || []
    has = ->(kind, field) { variants.any? { |v| Array(v.dig(:fields, :kind, :shape, :values)).include?(kind) && v[:fields].key?(field) } }
    @rt_clock = has.('image', :sweep) && has.('label', :countdown) && has.('image', :shown_until)
  end

  # Whether the countdown label can also show compact times (45s, 2m, 3h), as
  # the effect rings need. Then their rings and times run by the browser clock.
  def self.fx_clock?
    return @fx_clock unless @fx_clock.nil?

    fields = (Lich::WebUI::Contract::COUNTDOWN_LAYER[:fields] rescue nil) || {}
    @fx_clock = rt_clock? && fields.key?(:format)
  end

  # Draws what the block gives, each layer shown only until until_ms and/or
  # from from_ms (in the browser, by its clock).
  def self.rt_timed(l, until_ms: nil, from_ms: nil)
    mark = l.size
    yield
    l[mark..].each do |ly|
      next unless %i[image label bar].include?(ly[:kind])

      ly[:shown_until] = [ly[:shown_until], until_ms].compact.min if until_ms
      ly[:shown_from] = [ly[:shown_from], from_ms].compact.max if from_ms
    end
  end

  # A ring's size in a cell, the seconds under it.
  def self.rt_ring_size(w, h) = [w, h / (1 + RT_NUM * 1.2)].min.floor

  # The size text of size would be drawn at to fit width w.
  def self.rt_fit(text, size, w, strong: true)
    tw = text_w(text, size, strong: strong)
    tw > w && tw.positive? ? [(size * w / tw).floor(1), 6].max : size
  end

  # Which gauge it is: its gate (the roundtime art, when installed and the
  # icon art is not the drawn set), the neon sign, else a drawn badge.
  def self.rt_emblem(l, src, kind, x, y, size, dim: false)
    fade = dim ? 0.45 : 1.0
    x = x.round
    y = y.round
    size = size.round
    return unless src[:prefix] && size.positive?

    if src[:gates] && icon_art != 'drawn'
      l << { kind: :image, src: src[:prefix] + GateArt.file(kind, size), x: x, y: y, w: size, h: size, opacity: fade }
    elsif icon_art == 'neon' && src[:neon]
      l << { kind: :image, src: src[:prefix] + NeonArt.file(RT_NEON[kind], size), x: x, y: y, w: size, h: size, opacity: fade }
    else
      l << { kind: :image, src: src[:prefix] + RtArt.badge_name(kind), x: x, y: y, w: size, h: size, tint: RT_TINT[kind],
             opacity: fade }
      return if size < 16

      label(l, x, y, size, size, 'RT', rgb(255, 255, 255, fade), align: :center, size: (size * 0.3).round(1), strong: true, fixed: true)
    end
  end

  # A ring lit for the part of the roundtime left, round the gate (icons) or
  # the emoji, the seconds under it in the gauge's colour; idle, the ring
  # faint, the gate or emoji dim, and the gauge's name under it.
  def self.rt_ring(l, src, kind, short, g, x, y, w, h)
    d = rt_ring_size(w, h)
    return if d < 14 || !src[:prefix]

    ns = [(d * RT_NUM).round(1), 6].max
    nh = (ns * 1.2).round
    dx = x + (w - d) / 2
    dy = y + (h - d - nh) / 2
    step = g[:step].to_i.clamp(0, RtArt::DIAL_STEPS)
    secs = g[:secs].to_i
    idle = !secs.positive?
    if g[:live]
      l << { kind: :image, src: src[:prefix] + RtArt.track_name, x: dx, y: dy, w: d, h: d, tint: RT_TINT[kind] }
      l << { kind: :image, src: src[:prefix] + RtArt.lit_name, x: dx, y: dy, w: d, h: d, tint: RT_TINT[kind],
             sweep: { start: g[:start_ms], end: g[:end_ms] } }
    else
      l << { kind: :image, src: src[:prefix] + RtArt.dial_name(step), x: dx, y: dy, w: d, h: d, tint: RT_TINT[kind] }
    end
    inner = (d * 0.5).round
    ix = dx + (d - inner) / 2
    iy = dy + (d - inner) / 2
    if emoji_mode?
      label(l, ix - 2, iy - 1, inner + 4, inner + 2, RT_EMOJI[kind], rgb(255, 255, 255, idle ? 0.45 : 1.0), align: :center,
                                                                     size: [inner * 0.82, 6].max.round(1), fixed: true)
    else
      rt_emblem(l, src, kind, ix, iy, inner, dim: idle)
    end
    text = idle ? short : secs.to_s
    size = idle ? rt_fit(short, [ns * 0.62, 6].max.round(1), w) : rt_fit(text, ns, w)
    label(l, x, dy + d, w, nh, text, idle ? RT_IDLE_TEXT : RT_TINT[kind], align: :center, size: size, strong: true, fixed: true)
    l.last[:countdown] = { end: g[:end_ms] } if g[:live]
  end

  # Text only: the gauge's name in its colour, the seconds under it (0
  # while there is none), both as large as the cell allows.
  def self.rt_words(l, kind, short, g, x, y, w, h)
    secs = g[:secs].to_i
    color = secs.positive? ? RT_TINT[kind] : rgb(RT_TINT[kind][:r], RT_TINT[kind][:g], RT_TINT[kind][:b], 0.5)
    ts = rt_fit(short, [[h * 0.3, 18].min, 6].max.round(1), w)
    th = (ts * 1.3).round
    ns = rt_fit(secs.to_s, [[h - th, 1].max / 1.25, 40].min.round(1), w)
    ns = [ns, 6].max
    nh = (ns * 1.25).round
    top = y + [(h - th - nh) / 2, 0].max
    label(l, x, top, w, th, short, color, align: :center, size: ts, strong: true, fixed: true)
    label(l, x, top + th, w, nh, secs.to_s, color, align: :center, size: ns, strong: true, fixed: true)
    l.last[:countdown] = { end: g[:end_ms] } if g[:live]
  end

  # The hourglass: its sand runs out as the roundtime does, the seconds
  # beside or under it; idle, all the sand is down and RT or CAST shows.
  def self.rt_glass(l, src, kind, short, g, x, y, w, h)
    gh, how = rt_glass_fit(w, h)
    return if gh < 14 || !src[:prefix]

    gw = (gh / 1.5).round
    secs = g[:secs].to_i
    ns = [(gh * 0.34).round(1), 6].max
    nh = (ns * 1.2).round
    if how == :under
      bx = x + (w - gw) / 2
      by = y + (h - gh - nh) / 2
      tx, ty, tw, th = x, by + gh, w, nh
    else
      nw = (ns * 1.3).round
      bx = x + (w - gw - 6 - nw) / 2
      by = y + (h - gh) / 2
      tx, ty, tw, th = bx + gw + 6, by, nw, gh
    end
    sand = (g[:step].to_i * RtArt::GLASS_STEPS / RtArt::DIAL_STEPS.to_f).ceil.clamp(0, RtArt::GLASS_STEPS)
    idle = secs.zero?
    l << { kind: :image, src: src[:prefix] + RtArt.glass_name, x: bx, y: by, w: gw, h: gh, tint: RT_TEXT[kind], opacity: idle ? 0.4 : 0.95 }
    if g[:live]
      span = g[:end_ms] - g[:start_ms]
      (1..RtArt::GLASS_STEPS).each do |k|
        l << { kind: :image, src: src[:prefix] + RtArt.sand_name(k), x: bx, y: by, w: gw, h: gh, tint: RT_TINT[kind],
               shown_from: g[:end_ms] - (span * k / RtArt::GLASS_STEPS.to_f).round,
               shown_until: g[:end_ms] - (span * (k - 1) / RtArt::GLASS_STEPS.to_f).round }
      end
    else
      l << { kind: :image, src: src[:prefix] + RtArt.sand_name(sand), x: bx, y: by, w: gw, h: gh, tint: RT_TINT[kind],
             opacity: idle ? 0.35 : 1.0 }
    end
    size = idle ? rt_fit(short, [ns * 0.5, 6].max.round(1), tw) : ns
    label(l, tx, ty, tw, th, idle ? short : secs.to_s, idle ? RT_IDLE_TEXT : RT_TEXT[kind], align: :center, size: size, strong: true,
                                                                                             fixed: true)
    l.last[:countdown] = { end: g[:end_ms] } if g[:live]
  end

  # How a gauge's blocks fit a cell w by h: along its long side, the emblem,
  # a block a second of the whole roundtime (or of RT_IDLE_BLOCKS before
  # any), then the seconds. When a block a second would be too small, each
  # block stands for several. nil when it does not fit at all.
  def self.rt_block_plan(g, w, h)
    flat = w >= h
    len, side = flat ? [w, h] : [h, w]
    e = [side - 2, 30].min
    ns = [[side * 0.62, 20].min, 6].max.round(1)
    nl = (ns * 1.3).round
    avail = len - e - nl - 12
    return nil if avail < 8 || e < 6

    total = g[:total].to_i.positive? ? g[:total].to_i : RT_IDLE_BLOCKS
    lit = g[:secs].to_i
    per = 1
    fit = ->(n) { [side * 0.62, avail / (n + (n - 1) * 0.35)].min }
    if fit.(total) < 5
      per = (total.to_f / [((avail + 2) / 7.0).floor, 1].max).ceil
      total = (total.to_f / per).ceil
      lit = (lit.to_f / per).ceil
    end
    { flat: flat, e: e, ns: ns, nl: nl, total: total, lit: lit, b: fit.(total), per: per }
  end

  # The blocks: lit for the seconds left, from the emblem rightward, or
  # upward from the seconds at the foot. size: the block size both gauges
  # share (the smaller of the two), so every block in the part matches.
  def self.rt_blocks(l, src, kind, g, x, y, w, h, size = nil)
    plan = rt_block_plan(g, w, h)
    return unless plan && src[:prefix]

    flat, e, ns, nl, total, lit, b = plan.values_at(:flat, :e, :ns, :nl, :total, :lit, :b)
    b = [b, size].min if size
    pitch = b * 1.35
    halo = b * RtArt::BLOCK_PX / RtArt::BLOCK_CORE.to_f
    pad = (halo - b) / 2
    rt_emblem(l, src, kind, flat ? x : x + (w - e) / 2, flat ? y + (h - e) / 2 : y, e, dim: lit.zero?)
    total.times do |i|
      bx, by = if flat then [x + e + 6 + i * pitch, y + (h - b) / 2.0]
               else [x + (w - b) / 2.0, y + h - nl - 6 - b - i * pitch]
               end
      if g[:live]
        # Lit while more than i blocks' worth of seconds are left.
        out = g[:end_ms] - i * plan[:per] * 1000
        [[true, { shown_until: out }], [false, { shown_from: out }]].each do |on, shown|
          next if !on && out >= g[:end_ms] # the first goes out at the end, when the idle blocks take over

          l << { kind: :image, src: src[:prefix] + RtArt.block_name(on), x: (bx - pad).round, y: (by - pad).round, w: halo.round,
                 h: halo.round, tint: RT_TINT[kind], opacity: on ? 1.0 : 0.6, **shown }
        end
        next
      end
      on = i < lit
      l << { kind: :image, src: src[:prefix] + RtArt.block_name(on), x: (bx - pad).round, y: (by - pad).round, w: halo.round,
             h: halo.round, tint: RT_TINT[kind], opacity: on ? 1.0 : 0.6 }
    end
    return unless g[:secs].to_i.positive?

    tx, ty, tw, th = flat ? [x + w - nl, y, nl, h] : [x, y + h - nl, w, nl]
    label(l, tx, ty, tw, th, g[:secs].to_s, RT_TEXT[kind], align: :center, size: ns, strong: true, fixed: true)
    l.last[:countdown] = { end: g[:end_ms] } if g[:live]
  end
end
