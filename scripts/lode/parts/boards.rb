# The layouts by resolution, and each panel's frame.

module Lode
  # --- the resolution boards (1.34.0) ----------------------------------------
  # L6's parts, laid out ready for a screen: [key, button, kind, width,
  # height]. Each is a board as Custom 1 (L6) is, arranged to fill a
  # maximized window at that resolution; ARRANGE changes it and saves it as
  # that board's own, RESET puts it back. Width and height are the window's
  # size in the browser's pixels: the screen's divided by Windows' scaling
  # (a 4K screen at 125% is 3072 x 1728), so the parts are drawn at their
  # own size there.
  #
  # Laid out as a game's HUD (1.1.0): the story in the middle, the command
  # line under it, and what a fight needs around them where the eye drops
  # to, down and to either side: the doll, the bars and roundtime with the
  # debuffs at the foot on the left, the hazards over the creatures on the
  # right. The timers, hands and buffs are over the vitals; the map, the
  # room and the feeds further out. Small screens show the fight and leave
  # the rest hidden (CUSTOMIZE LAYOUT, HIDDEN brings each back). Bigshot and
  # your own streams start hidden on every board.
  BOARDS = [
    ['t1280x800', 'T1280x800', 'Tablet', 1280, 800],
    ['l1366x768', 'L1366x768', 'Small laptop', 1366, 768],
    ['l1920x1200', 'L1920x1200', 'Gaming laptop', 1920, 1200],
    ['d1920x1080', 'D1920x1080', 'Desktop', 1920, 1080],
    ['d2560x1440', 'D2560x1440', 'Desktop (or 4K at 150% scaling)', 2560, 1440],
    ['d3840x2160', 'D3840x2160', '4K at 125% scaling', 3072, 1728],
    ['w2560x1080', 'W2560x1080', 'Widescreen', 2560, 1080],
    ['w3440x1440', 'W3440x1440', 'Widescreen', 3440, 1440],
    ['w5120x1440', 'W5120x1440', 'Widescreen', 5120, 1440],
    ['v1080x1920', 'V1080x1920', 'Vertical', 1080, 1920],
    ['v1440x2560', 'V1440x2560', 'Vertical', 1440, 2560],
    ['v2160x3840', 'V2160x3840', 'Vertical 4K at 125% scaling', 1728, 3072]
  ].freeze
  # The boards that show only the fight and the story: the rest start hidden.
  BOARDS_SMALL = %w[t1280x800 l1366x768].freeze
  BOARD_KEYS = BOARDS.map(&:first).freeze
  # Custom layouts of your own besides Custom 1 (1.40.0): custom2, custom3...,
  # each saved in settings[key], named in settings['layouts'].
  CUSTOM_RX = /\Acustom(?:[2-9]|[1-9]\d+)\z/
  DESIGN_MENU_CUSTOMS = 14 # in the list under the button; Layouts... has them all
  # The title bar and the taskbar of a maximized window, and the toolbar:
  # what the board leaves of the screen's height.
  BOARD_CHROME = 80

  # Whether a design is a board (Custom 1, a custom layout or a resolution).
  def self.board?(key) = key.to_s == 'l6' || BOARD_KEYS.include?(key.to_s) || CUSTOM_RX.match?(key.to_s)

  # A design's button text: Custom 1 for L6, a custom layout's name (layouts:
  # [[key, name]]), the resolution for a board.
  def self.board_name(key, layouts = nil)
    return (Array(layouts).find { |k, _| k == key.to_s }&.last || "Custom #{key.to_s[/\d+/]}") if CUSTOM_RX.match?(key.to_s)

    row = BOARDS.find { |k, *| k == key.to_s }
    row ? row[1] : 'Custom 1'
  end

  # Lays a spec out in x, y, w, h. A spec is a part's id, nil (left empty), or
  # [:cols or :rows, [[size, spec], ...]]: a size in pixels, a Float share of
  # what the pixels leave, or :zoom (the doll or the compass: as wide, or as
  # tall, as its own shape makes it). The last share takes the remainder.
  def self.board_place(spec, x, y, w, h, out)
    case spec
    when String
      if (nat = L6_NATURAL[spec])
        z = [w.to_f / nat[0], h.to_f / nat[1]].min
        pw = (nat[0] * z).floor
        out[spec] = [x + (w - pw) / 2, y, pw, (nat[1] * z).floor]
      else
        out[spec] = [x, y, w, h]
      end
    when Array
      dir, kids = spec
      across = dir == :cols
      total = across ? w : h
      sizes = kids.map do |size, kid|
        next size unless size == :zoom

        nat = L6_NATURAL.fetch(kid)
        across ? (h * nat[0] / nat[1].to_f).floor : (w * nat[1] / nat[0].to_f).floor
      end
      fixed = sizes.sum { |s| s.is_a?(Integer) ? s : 0 }
      shares = sizes.sum { |s| s.is_a?(Float) ? s : 0.0 }
      last = sizes.rindex { |s| s.is_a?(Float) }
      pos = 0
      kids.each_with_index do |(_, kid), i|
        s = sizes[i]
        len = if s.is_a?(Integer) then s
              elsif i == last then total - fixed - (pos - sizes[0...i].sum { |t| t.is_a?(Integer) ? t : 0 })
              else ((total - fixed) * s / shares).floor
              end
        across ? board_place(kid, x + pos, y, len, h, out) : board_place(kid, x, y + pos, w, len, out)
        pos += len
      end
    end
    out
  end

  # Each board's arrangement, as board_place takes it.
  def self.board_spec(key)
    nav = [:cols, [[:zoom, 'compass'], [1.0, 'room']]]
    feeds = ->(*ids) { [:cols, ids.map { |id| [1.0, id] }] }
    # The doll beside the bars over the roundtime.
    vitals = ->(bars_h) { [:cols, [[:zoom, 'doll'], [1.0, [:rows, [[bars_h, 'bars'], [1.0, 'rt']]]]]] }
    # Left of the story: the room and the map (unless the board has them
    # further out), the timers, hands, buffs and debuffs, and the vitals at
    # the foot, beside the command line.
    left = lambda do |vh, bars_h, timers_h, hands_h: 130, buffs_h: 73, map: true|
      rows = map ? [[56, nav], [1.0, 'map'], [timers_h, 'timers']] : [[1.0, 'timers']]
      [:rows, rows + [[hands_h, 'hands'], [buffs_h, 'buffs'], [73, 'debuffs'], [vh, vitals.(bars_h)]]]
    end
    # Right of the story: the hazards over the creatures, the treasure and AS/CS/DS/TD.
    right = ->(hz, tr, bo) { [:rows, [[hz, 'hazards'], [1.0, 'creatures'], [tr, 'treasure'], [bo, 'bonuses']]] }
    center = ->(top = []) { [:rows, top + [[1.0, 'story'], [QUICK_H, 'quick'], [40, 'prompt']]] }
    # Furthest left, out of the way: the gemstones, the people and the feeds.
    social = lambda do |ph, wide: false|
      talk = wide ? [[0.4, feeds.('announcements', 'thoughts')], [0.6, 'speech']] : [[0.25, 'announcements'], [0.35, 'thoughts'], [0.4, 'speech']]
      [:rows, [[GEMS_H, 'gems'], [ph, 'players']] + talk]
    end
    way = [:rows, [[56, nav], [1.0, 'map']]]
    # A vertical screen: the feeds over the story (the map beside it), the
    # command line, then the fight under it, the timers at the foot.
    vertical = lambda do |fh, side, hud, left_w, foot|
      fight = [:cols, [[left_w, [:rows, [[hud - 146, vitals.((hud - 146) / 2)], [73, 'debuffs'], [73, 'buffs']]]],
                       [1.0, [:rows, [[50, 'hazards'], [1.0, 'creatures'], [66, 'treasure']]]]]]
      [:rows, [[GEMS_H, 'gems'], [fh, feeds.('announcements', 'thoughts', 'speech')], [60, 'players'],
               [1.0, [:cols, [[1.0, 'story'], [side, way]]]], [QUICK_H, 'quick'], [40, 'prompt'],
               [hud, fight], [foot, [:cols, [[1.0, 'timers'], [left_w / 2, 'hands'], [240, 'bonuses']]]]]]
    end
    case key
    when 't1280x800'
      [:cols, [[1.0, center.()],
               [460, [:rows, [[56, nav], [44, 'hazards'], [1.0, 'creatures'], [73, 'debuffs'], [230, vitals.(120)]]]]]]
    when 'l1366x768'
      [:cols, [[340, [:rows, [[1.0, 'timers'], [73, 'buffs'], [73, 'debuffs'], [110, 'hands'], [230, vitals.(120)]]]],
               [1.0, center.([[90, 'thoughts']])],
               [340, [:rows, [[56, nav], [44, 'hazards'], [1.0, 'creatures'], [60, 'treasure']]]]]]
    when 'd1920x1080'
      [:cols, [[460, left.(280, 150, 190)],
               [1.0, center.([[GEMS_H, 'gems'], [130, feeds.('announcements', 'thoughts', 'speech')], [56, 'players']])],
               [460, right.(50, 66, 150)]]]
    when 'l1920x1200'
      [:cols, [[460, left.(300, 160, 220)],
               [1.0, center.([[GEMS_H, 'gems'], [170, feeds.('announcements', 'thoughts', 'speech')], [56, 'players']])],
               [460, right.(50, 66, 150)]]]
    when 'd2560x1440'
      [:cols, [[400, social.(110)], [480, left.(320, 170, 260, hands_h: 140, buffs_h: 130)], [1.0, center.()], [560, right.(60, 80, 150)]]]
    when 'd3840x2160'
      [:cols, [[480, social.(140)], [580, left.(380, 200, 320, hands_h: 150, buffs_h: 130)], [1.0, center.()], [700, right.(70, 90, 170)]]]
    when 'w2560x1080'
      [:cols, [[420, social.(82)], [460, left.(280, 150, 190)], [1.0, center.()], [520, right.(50, 66, 150)]]]
    when 'w3440x1440'
      [:cols, [[540, social.(110)], [520, left.(320, 170, nil, hands_h: 140, buffs_h: 130, map: false)], [1.0, center.()],
               [620, right.(60, 80, 150)], [440, way]]]
    when 'w5120x1440'
      [:cols, [[760, social.(110, wide: true)], [620, left.(340, 180, nil, hands_h: 150, buffs_h: 130, map: false)], [1.0, center.()],
               [820, right.(60, 80, 170)], [1100, way]]]
    when 'v1080x1920' then vertical.(150, 340, 420, 540, 200)
    when 'v1440x2560' then vertical.(200, 440, 480, 700, 260)
    when 'v2160x3840' then vertical.(240, 520, 520, 820, 300)
    end
  end

  # A board's starting arrangement: { id => [x, y, w, h] }, the same at every
  # text size (A+ makes the text larger inside the parts, never moves them).
  def self.board_defaults(key)
    @board_defaults ||= {}
    @board_defaults[key] ||= begin
      _, _, _, sw, sh = BOARDS.find { |k, *| k == key }
      board_place(board_spec(key), 0, 0, sw, sh - BOARD_CHROME - L6_TOP, {}).freeze
    end
  end

  # Where a part starts on a board, and whether it shows: a part the board
  # leaves out (the tablet's, a custom stream) starts hidden, in the largest
  # free space, so showing it moves nothing else.
  def self.board_default(key, id)
    d = board_defaults(key)
    return d[id] if d[id]

    @board_spots ||= {}
    return @board_spots[[key, id]] if @board_spots[[key, id]]

    want = { 'battle' => BATTLE_START, 'map' => MAP_START, 'rt' => RT_START, 'bigshot' => BIGSHOT_START, 'calendar' => CAL_START, 'inventory' => INV_START,
             'hotbar' => HOTBAR_START, 'hotmagic' => HOTMAGIC_START, 'hotfav' => HOTFAV_START,
             **HOT_SPLITS.to_h { |part| [part, HOTMAGIC_START] }, **ESP_CHANNELS.keys.to_h { |part| [part, ESP_START] } }.fetch(id, [400, L6_STREAM_H])
    d = esp_before(id) { |other| board_default(key, other) }.merge(d) if ESP_CHANNELS.key?(id)
    d = d.merge(HOT_BARS.to_h { |b| [b, board_default(key, b)] }) if id == 'hotfav' # clear of the bars
    @board_spots[[key, id]] ||= l6_free_spot(d, *want).freeze
  end

  # Where the shown parts are, with the one being dragged where it is now.
  def self.l6_live_rects(v)
    v ||= {}
    rects = v[:rects] || l6_defaults
    d = v[:drag]
    d && rects.key?(d[:id]) ? rects.merge(d[:id] => d[:now]) : rects
  end

  # The board: wide and tall enough for every shown part and the toolbar;
  # while arranging, never smaller than when ARRANGE was clicked.
  # @return [Array(Integer, Integer)] width, height (toolbar included)
  def self.l6_board(m)
    v = m[:l6] || {}
    rects = l6_live_rects(v).values
    bar = l6_bar_live(v)
    rects += (v[:tabs] || []).map { |g| g[:rect] } unless v[:arrange]
    w = [(rects + [bar].compact).map { |x, _, rw, _| x + rw }.max.to_i, L6_MIN_W].max
    rows = l6_bar_rows(m, bar ? bar[2] : w)
    rects += [bar.first(3) + [l6_bar_h(rows)]] if bar
    top = v[:bar] ? 0 : l6_bar_h(rows)
    h = top + [rects.map { |_, y, _, rh| y + rh }.max.to_i + 2, 60].max
    fw, fh = v[:frozen] || [0, 0]
    [[w, fw].max, [h, fh].max]
  end

  # The toolbar's place on the board as drawn: where it is being dragged,
  # where it was put, or nil (the strip across the top).
  def self.l6_bar_live(v)
    d = v[:drag]
    d && d[:id] == 'toolbar' ? d[:now] : v[:bar]
  end

  # Whether a toolbar put on the board has room for a second row: no part lies
  # there, and the board reaches as far down without it.
  def self.l6_bar_deep?(v)
    bx, by, bw = l6_bar_live(v)
    return false unless bx

    from, to = by + l6_bar_h(1), by + l6_bar_h(2)
    parts = l6_live_rects(v).values + (v[:tabs] || []).map { |g| g[:rect] }
    parts.any? { |_, y, _, h| y + h >= to } && parts.none? { |x, y, w, h| x < bx + bw && x + w > bx && y < to && y + h > from }
  end

  # The toolbar's layers turned over, for a toolbar near the bottom: its
  # buttons along the foot of the canvas and its menus opening upward.
  def self.l6_bar_flip(layers, h, rows = 1)
    row_h = TOOLBAR_H * rows
    down = h - row_h
    layers.map do |ly|
      y = ly[:kind] == :region ? ly[:y1] : ly[:y]
      dy = y < row_h ? down : -row_h
      ly[:kind] == :region ? ly.merge(y1: ly[:y1] + dy, y2: ly[:y2] + dy) : ly.merge(y: y + dy)
    end
  end

  # The toolbar's grip while customizing: dots to drag it by.
  def self.l6_bar_grip(moved, h = L6_TOP)
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: L6_BAR_GRIP, h: h, color: rgb(12, 14, 18, 0.9) }]
    [5, 10].each { |x| [4, 9, 14].each { |y| l << { kind: :rectangle, mode: :fill, x: x, y: y, w: 2, h: 2, color: GOLD } } }
    tip = moved ? 'Drag to move the toolbar; drop it in the top left corner to put it back across the top' : 'Drag to move the toolbar'
    l << { kind: :region, key: 'l6_bar_grip', x1: 0, y1: 0, x2: L6_BAR_GRIP, y2: h, label: tip }
  end

  def self.l6_bar_end(h = L6_TOP)
    [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: L6_BAR_END, h: h, color: rgb(12, 14, 18, 0.9) },
     { kind: :rectangle, mode: :fill, x: 4, y: 3, w: 2, h: h - 6, color: GOLD },
     { kind: :region, key: 'l6_bar_end', x1: 0, y1: 0, x2: L6_BAR_END, y2: h, label: 'Drag to make the toolbar wider or narrower' }]
  end

  # How large a zoomed part is drawn: its width over its own.
  def self.l6_zoom(id, w) = (w.to_f / L6_NATURAL[id][0]).clamp(*L6_ZOOM_RANGE)

  # A part with its title off: drawn L6_BARE_UP taller and moved up that much,
  # so its rows start at the top. A part with more than the title on that row
  # (creatures' NAME / NOUN and counts, the timers' column heads) keeps the row.
  L6_BARE_UP = TITLE_H - 2
  def self.l6_bare_up = title_px - 2
  # These always have more on that row (or no title): drawn once, as they are.
  L6_ROW_KEPT = %w[timers bonuses rt creatures treasure inventory hotbar hotmagic].freeze
  # A pane's layers moved up by its scroll (pixels), with a bar at the right
  # while they reach past its foot; what scrolled out of sight takes no clicks.
  def self.l6_pane(id, layers, w, h, scroll)
    foot = ->(ly) { ly[:kind] == :region ? ly[:y2].to_f : ly[:y].to_f + ly[:h].to_f }
    bottom = layers.map(&foot).max.to_f.ceil
    top = list_clamp(id, scroll, bottom - h + 2)
    return layers if top.zero? && bottom <= h

    out = layers.filter_map do |ly|
      if ly[:kind] == :region
        next nil if ly[:y2] - top <= 0 || ly[:y1] - top >= h

        ly.merge(y1: [ly[:y1] - top, 0].max, y2: [ly[:y2] - top, h].min)
      elsif ly.key?(:y)
        ly.merge(y: ly[:y] - top)
      else
        ly
      end
    end
    list_bar(out, w - 3, 0, h, top, h, bottom + 2)
    out
  end

  def self.l6_bare_layers(id, m, src, w, h)
    return l6_part_layers(id, m, src, w, h) if L6_ROW_KEPT.include?(id)

    tall = l6_part_layers(id, m, src, w, h + l6_bare_up)
    return l6_part_layers(id, m, src, w, h) if l6_title_row_used?(tall)

    tall.filter_map do |ly|
      if ly[:kind] == :region
        next nil if ly[:y2] - l6_bare_up <= 0

        ly.merge(y1: [ly[:y1] - l6_bare_up, 0].max, y2: ly[:y2] - l6_bare_up)
      else
        y = ly[:y] - l6_bare_up
        # Only pictures and rectangles may start above the canvas.
        next nil if y.negative? && !%i[image rectangle].include?(ly[:kind])

        ly.merge(y: y)
      end
    end
  end

  # Whether anything but a background starts on the title's row.
  def self.l6_title_row_used?(layers)
    band = l6_bare_up
    layers.any? do |ly|
      case ly[:kind]
      when :region then ly[:y1] < band && ly[:y2] <= band + 4
      when :rectangle then ly[:y] < band && ly[:y] + ly[:h] <= band + 4
      else ly[:y] < band
      end
    end
  end

  # A panel of your own's parts: [part id, x, y, w, h] across or down it. The
  # compass and doll take their own size; the rest share what is left.
  def self.l6_panel_slots(id, m, w, h)
    pn = ((m[:l6] || {})[:panels] || {})[id] || {}
    parts = Array(pn[:parts]).select { |p| L6_PANEL_PARTS.include?(p) }.uniq
    return [] if parts.empty?

    across = pn[:across] ? true : false
    own = ->(p) { (nat = L6_NATURAL[p]) ? nat[across ? 0 : 1] + 2 : nil }
    flex = parts.count { |p| !own.(p) }
    share = flex.positive? ? [((across ? w : h) - parts.sum { |p| own.(p) || 0 }) / flex, 0].max : 0
    at = 0
    parts.map do |p|
      len = own.(p) || share
      slot = across ? [p, at, 0, len, h] : [p, 0, at, w, len]
      at += len
      slot
    end
  end

  # The panel's layers: each part drawn in its slot (and scrolled there), what
  # falls past the slot's foot left out.
  def self.l6_panel_layers(id, m, src, w, h, bare: false, still: false)
    lists = m[:lists] || {}
    l6_panel_slots(id, m, w, h).flat_map do |p, x, y, sw, sh|
      next [] if sw < 8 || sh < 8

      part = with_font(l6_part_font(p, sw, sh, m)) do
        bare && !L6_NATURAL.key?(p) && !%w[bars quick].include?(p) ? l6_bare_layers(p, m, src, sw, sh) : l6_part_layers(p, m, src, sw, sh)
      end
      part = l6_pane(p, part, sw, sh, lists[p].to_i) if L6_PANES.include?(p) && !still
      part = part.filter_map do |ly|
        if ly[:kind] == :region
          next nil if [ly[:y1], ly[:y2]].min >= sh || [ly[:x1], ly[:x2]].min >= sw

          ly.merge(y2: [ly[:y2], sh].min, x2: [ly[:x2], sw].min)
        else
          ly[:y].to_f >= sh || ly[:x].to_f >= sw ? nil : ly
        end
      end
      shift(part, x, y)
    end
  end

  # The smallest box, at 100% text, each part still says something in: its
  # title, a line under it and ten letters across, or what is named here.
  # Larger text stops growing in a part where its box would hold less.
  L6_ROOMY = [80, TITLE_H + ROW + 2].freeze
  L6_ROOMY_PARTS = {
    'creatures' => [150, 72], 'battle' => [160, 110], 'timers' => [100, 34], 'hands' => [100, 2 * ROW + 2], 'quick' => [80, QUICK_ROW + 2], 'room' => [110, 2 * ROW + 16],
    'prompt' => [80, 24], 'map' => [150, 90], 'inventory' => [130, 60], 'hotbar' => [70, 66], 'hotmagic' => [70, 80], 'hotfav' => [70, 66], 'hotmagic2' => [70, 80], 'hotmagic3' => [70, 80], 'bigshot' => [110, 60],
    'calendar' => [150, 90],
    'buffs' => [46, 58], 'debuffs' => [46, 58], 'rt' => [80, 50], 'bonuses' => [90, 60]
  }.freeze
  # m: the page's model, for CREATURES without its list.
  def self.l6_part_font(id, w, h, m = nil)
    return font_scale if font_scale <= 1
    return l6_brief_font(m, w, h) if id == 'creatures' && creatures_brief?(m)

    rw, rh = L6_ROOMY_PARTS[id] || L6_ROOMY
    k = [font_scale, [w / rw.to_f, h / rh.to_f].min.clamp(1.0, FONT_RANGE.last)].min.floor(2)
    id == 'creatures' ? l6_creatures_font(k, h, (m || {}).dig(:suite, :creatures)) : k
  end

  # The creatures' text, at most k: two rows (or as many as at 100%) always
  # stay under the target's, else there would be nothing to scroll.
  def self.l6_creatures_font(k, h, c = nil)
    bare = c && c.dig(:shows, 'bounty') == false
    under = ->(f) { with_font(f) { l6_creature_rows(h, bare ? creatures_extra(c, 0) : 0) - (target_row_h.to_f / cr_h(L3_WIDE[:creature_h])).ceil } }
    want = [under.(1.0), 2].min
    ([k] + FONT_STEPS.reverse.select { |f| f > 1 && f < k }).find { |f| under.(f) >= want } || 1.0
  end

  # CREATURES down to its counts, onslaught and bounty: chosen, and BATTLE is
  # there to show the creatures.
  def self.creatures_brief?(m) = m && m[:battle] && m.dig(:suite, :creatures, :brief) ? true : false

  # Its text then: the largest up to the size asked that keeps every count and the bounty's button inside.
  def self.l6_brief_font(m, w, h)
    was = Thread.current[:lode_chip]
    Thread.current[:lode_chip] = true # it is drawn with the larger chips
    c = m.dig(:suite, :creatures) || {}
    ([font_scale] + FONT_STEPS.reverse.select { |f| f > 1 && f < font_scale }).find { |f| with_font(f) { creature_lines(c, w, h)[:fits] } } || 1.0
  ensure
    Thread.current[:lode_chip] = was
  end

  def self.l6_creature_rows(h, extra = 0) = [(h - 2 - creatures_top(0, extra)) / cr_h(L3_WIDE[:creature_h]), 1].max

  # One part's layers from 0, 0: w by h, or a zoomed part at its own size.
  # The bars take their rows from bar_rows (l6_bars_fit's), else work it out.
  # Lists use as many columns as their items need, each at least L6_COL wide
  # and no more than fit; fewer columns leave the names wider.
  def self.l6_part_layers(id, m, src, w, h, bar_rows: nil)
    l = l6_part_drawn(id, m, src, w, h, bar_rows: bar_rows)
    return l unless part_mono?(id)

    chips = Thread.current[:lode_chips]
    plain = to_mono(l, [hex_rgb(m[:background]) || BG, hex_rgb((m[:styles] || {}).dig(id, 'tile')), Thread.current[:lode_back]])
    # A button's label is still a button's label.
    l.zip(plain) { |a, b| chips[b] = true if !a.equal?(b) && chips.key?(a) } if chips
    plain
  end

  def self.l6_part_drawn(id, m, src, w, h, bar_rows: nil)
    big_was = Thread.current[:lode_chip]
    Thread.current[:lode_chip] = true # L6's larger chips
    s = m[:suite] || {}
    lists = m[:lists] || {}
    l = []
    cols = ->(n, rows) { ((n + rows - 1) / [rows, 1].max).clamp(1, [w / wide_px(L6_COL), 1].max) }
    case id
    when 'gems' then killtracker_layers(l, src, s, 0, w: w, cols: l6_gem_cols(w, h), h: h)
    when 'room' then l6_room(l, s, w, h)
    when 'compass' then l6_compass(l, src, s)
    when 'players'
      players_layers(l, src, s, 0, [(h - (no_head?('players') ? 0 : title_px) - 2) / pc_row, 1].max, w: w, cols: [(w - 8) / wide_px(96), 1].max, filters: false,
                                                                     scroll: lists['players'].to_i)
    when *L6_FEEDS
      title, none = feed_words(id)
      feed_layers(l, src, 0, w, h, title, (s[:feed] || {})[id.to_sym], none, id.to_sym)
    when 'doll'
      d = []
      body = figure_layers(d, m, src, nerves_top: true, hurt_only: m[:doll_hurt] == true)
      body.each do |area, (name, cx, cy)|
        cmd, tip = doll_act(area, m)
        d << { kind: :region, key: area, x1: cx - 6, y1: cy - 6, x2: cx + 6, y2: cy + 6, label: tip || name, activates: !cmd.nil? }
      end
      l.concat(shift(d, 0, L6_DOLL_DY))
    when 'bars' then l6_bars(l, src, m, *(bar_rows || l6_bars_fit(m, w, h)[1, 2]))
    when 'buffs', 'debuffs'
      fx = s[:effects] || []
      debuffs = fx.select { |f| DEBUFF_COLORS.include?(f[:color]) }
      effects_layers(l, src, s, 0, [(h - title_px) / fx_row(id), 1].max, area_h: h - title_px, list: id == 'buffs' ? fx - debuffs : debuffs, title: id.upcase,
                                                                  key: id == 'buffs' ? 'fxb' : 'fxd', none: "No #{id}", w: w,
                                                                  scroll: lists[id].to_i, scroll_id: id)
    when 'hands' then l6_hands(l, src, s, w, h)
    when 'timers'
      tm = s[:timers] || {}
      fill = fill_of('timers')
      # A bar the browser counts down is a layer for each piece. When a long
      # list would pass what a part may hold, and lose its last rows, it is
      # drawn again with fewer pieces to a bar, then with plain bars.
      start = l.size
      TIMER_BAR_FITS.each do |steps|
        l.slice!(start..)
        @timer_bar_steps = steps
        if (n = timer_cols(w, h - 4, tm[:hide])).positive? && tm[:live] && !(tm[:rows] || []).empty?
          fill == 'across' ? timer_columns_across(l, tm, 2, w, h - 4, n) : timer_columns(l, tm, 2, w, h - 4, n)
        elsif timer_tiles?(tm, w, h - 4)
          timer_tiles(l, tm, 2, w, h - 4, down: fill == 'down')
        else
          timers_layers(l, src, tm, 2, w, h - 4)
        end
        break if l.size <= LAYER_LIMIT - TIMER_LAYER_ROOM
      end
      @timer_bar_steps = nil
    when 'bonuses' then combat_layers(l, src, s[:combat], w, h)
    when 'rt' then rt_layers(l, src, m[:rt], w, h)
    when 'battle' then battle_layers(l, src, m[:battle], w, h, m)
    when 'bigshot' then bigshot_layers(l, src, m[:bigshot], w, h)
    when 'calendar' then calendar_layers(l, src, m[:calendar], w, h)
    when 'inventory' then inventory_layers(l, src, m[:inventory], w, h)
    when 'hotbar' then hotbar_layers(l, src, m[:hotbar], w)
    when 'hotmagic' then hotmagic_layers(l, src, m[:hotmagic], w)
    when *HOT_SPLITS then hotmagic_layers(l, src, m[id.to_sym], w, id)
    when 'hotfav' then hotfav_layers(l, src, m[:hotfav], w)
    when 'hazards'
      s = { creatures: { hazards: hazard_test_arts.map { |art| hazard_test_name(art) } } } if m.dig(:hazard_corner, :test)
      count = ((s[:creatures] || {})[:hazards] || []).size
      row_h = src[:pics] ? hazard_row_h(count, h - title_px - 1, [w / wide_px(L6_COL), 1].max) : row_px
      rows = [(h - title_px - 1) / row_h, 1].max
      n = cols.(count, rows)
      hazards_layers(l, src, s, 0, rows, w: w, cols: n, col_w: w / n, scroll: lists['hazards'].to_i, row_h: row_h)
    when 'creatures'
      # As players: a column for every L6_COL pixels (wider for larger text), filled as its fill order says.
      rows = l6_creature_rows(h, creatures_extra(s[:creatures], w))
      n = [w / wide_px(L6_COL), 1].max
      creatures_layers(l, src, s, 0, L3_WIDE.merge(col_w: w / n, creatures: rows, brief: creatures_brief?(m), h: h), w: w, cols: n, scroll: lists['creatures'].to_i,
                                                                                   across: !fill_down?('creatures'))
    when 'treasure'
      rows = [(h - title_px - 1) / row_px, 1].max
      treasure_layers(l, src, s, 0, rows, w: w, cols: cols.(((s[:treasure] || {})[:loot] || []).size, rows),
                                          scroll: lists['treasure'].to_i)
    when 'story' then story_layers(l, src, w, h, (m[:story] || {})['story'], nil, id)
    when 'prompt' then prompt_layers(l, src, w, h)
    when 'quick' then quick_layers(l, m[:quick] || [], w, h)
    when 'map' then map_header_layers(l, src, m[:map], w)
    when /\Acs_\w+\z/ then story_layers(l, src, w, h, (m[:story] || {})[id], l6_name(m[:l6], id), id)
    end
    l
  ensure
    Thread.current[:lode_chip] = big_was
  end

  # The room on its own: L# and U#, then the title on as many lines as fit.
  # When the title fits beside the numbers (or there is only the one line),
  # it goes there, and the extra (go gate...) after it when that fits too.
  def self.l6_room(l, s, w, h)
    room = s[:room] || {}
    tw = w - 8
    section(l, 0, 'ROOM', w: w)
    nx = room_numbers(l, room, 4, title_px)
    title = room[:title].to_s.strip
    extra = room[:extra].to_s.strip
    rows = [(h - title_px) / row_px, 1].max
    beside = 4 + tw - nx
    if !title.empty? && beside.positive? && (rows == 1 || text_w(title, BODY_SIZE) <= beside)
      shown = clip_w(title, beside, BODY_SIZE)
      label(l, nx, title_px, beside, row_px, shown, VALUE, size: BODY_SIZE)
      used = 1
      unless extra.empty?
        ex = (nx + text_w(shown, BODY_SIZE) + 10).ceil
        if text_w(extra, BODY_SIZE) <= 4 + tw - ex
          label(l, ex, title_px, 4 + tw - ex, row_px, extra, CAPTION, size: BODY_SIZE)
        elsif rows >= 2
          label(l, 4, title_px + row_px, tw, row_px, clip_w(extra, tw, BODY_SIZE), CAPTION, size: BODY_SIZE)
          used = 2
        end
      end
      tip = [room[:title], room[:extra]].compact.join(' - ')
      l << { kind: :region, key: 'room_title', x1: 4, y1: title_px, x2: 4 + tw, y2: title_px + row_px * used, label: tip }
      return
    end
    top = title_px + row_px
    fit = [(h - top) / row_px, 1].max
    lines = wrap_w(room[:title], tw, BODY_SIZE)
    lines = lines.first(fit - 1) + [clip_w(lines[(fit - 1)..].join(' '), tw, BODY_SIZE)] if lines.size > fit
    lines.each_with_index { |text, i| label(l, 4, top + row_px * i, tw, row_px, text, VALUE, size: BODY_SIZE) }
    if room[:extra] && lines.size < fit
      label(l, 4, top + row_px * lines.size, tw, row_px, clip_w(room[:extra], tw, BODY_SIZE), CAPTION, size: BODY_SIZE)
    end
    tip = [room[:title], room[:extra]].compact.join(' - ')
    l << { kind: :region, key: 'room_title', x1: 4, y1: top, x2: 4 + tw, y2: top + row_px * fit, label: tip } unless tip.empty?
  end

  # Gemstones' columns in a part w by h: the fewest of 1, 2, 3 or 6 whose
  # rows fit its height and whose cells still hold a name and its count
  # (a part one row tall, wide enough, shows all six in one row); when none
  # fits both, the most that fit across.
  def self.l6_gem_cols(w, h)
    rows = [(h - title_px - 2) / gem_row(art, h), 1].max
    need = (gem_px ? (gem_px * 1.5).ceil + 3 : 0) + text_w('SINCE GEM', CAP_SIZE, strong: true) + 8 + text_w('9,999', BODY_SIZE) + 4
    across = [1, 2, 3, 6].select { |c| (w - 8) / c >= need }
    [1, 2, 3, 6].find { |c| (6 + c - 1) / c <= rows && across.include?(c) } || across.max || 1
  end

  BARS_NONE = 'Every bar is off'
  BARS_NONE_TIP = 'Right-click BARS, or SETTINGS, Bars, to turn them on'

  # What BARS has to place: how many lead (HEALTH to ENC), whether MIND is
  # there, how many are last (the resources), and how many chips.
  def self.l6_bar_shape(m, rows = vital_bar_rows(m)[0])
    lead = rows.count { |kind, key| kind == :pill && key != :mind }
    mind = rows.count { |_, key| key == :mind }
    { lead: lead, mind: mind, rest: rows.size - lead - mind, chips: (m[:bonuses] || []).size }
  end

  # The bars' rows and size in a part w by h: of every row count, the one
  # that lets them be drawn largest (more rows on a tie, so fewer columns);
  # the bonus chips in two rows (split) when that draws the bars no smaller.
  # @return [Array(Float, Integer, Boolean)] zoom (within L6_ZOOM_RANGE), rows, split
  def self.l6_bars_fit(m, w, h)
    shape = l6_bar_shape(m)
    nbars = shape.values_at(:lead, :mind, :rest).sum
    best = [1.0, 1, false] if nbars.zero? && shape[:chips].zero?
    (shape[:chips] > 2 ? [true, false] : [false]).each do |split|
      n = nbars + (split ? 2 : [shape[:chips], 1].min)
      n.downto(1) do |per|
        c = l6_bar_slots(shape, per, split: split)[1]
        z = [w.to_f / (c * L6_BAR_CELL[0]), h.to_f / (per * L6_BAR_CELL[1])].min
        best = [z, per, split] if best.nil? || z > best[0] + 1e-6
      end
    end
    [best[0].clamp(*L6_ZOOM_RANGE).floor(3), best[1], best[2]]
  end

  # Where each bar goes with per rows: down each column, then the next.
  # HEALTH, MANA, STAMINA, SPIRIT, STANCE and ENC first; MIND with the bonus
  # chips (LUM, FASH, RPA, 50%) under it; WEEKLY over the resource total,
  # always last. Those that are off leave no gap. Neither pair is split across columns. On one row MIND,
  # WEEKLY and the total end it, the chips just before MIND.
  # @return [Array(Hash, Integer)] { bar index or :chips => [column, row] }, columns
  def self.l6_bar_slots(shape, per, split: false)
    slots = {}
    col = row = 0
    place = lambda do |item|
      if row >= per
        col += 1
        row = 0
      end
      slots[item] = [col, row]
      row += 1
    end
    group = lambda do |items|
      if items.size <= per && row + items.size > per
        col += 1
        row = 0
      end
      items.each(&place)
    end
    lead, mind, rest = (0...shape.values_at(:lead, :mind, :rest).sum).to_a.then { |all| [all.shift(shape[:lead]), all.shift(shape[:mind]), all] }
    lead.each(&place)
    chip_rows = %i[chips chips2].first(split ? 2 : [shape[:chips], 1].min)
    if per == 1
      chip_rows.each(&place)
      (mind + rest).each(&place)
    else
      group.(mind + chip_rows)
      group.(rest) unless rest.empty?
    end
    [slots, col + 1]
  end

  # The bars in per rows, placed by l6_bar_slots (the chips in two rows with split).
  def self.l6_bars(l, src, m, per, split = false)
    rows, k = vital_bar_rows(m, src)
    shape = l6_bar_shape(m, rows)
    chips = shape[:chips].positive?
    if rows.empty? && !chips
      label(l, 4, 2, L3_BAR_W, row_px, clip_w(BARS_NONE, L3_BAR_W, BODY_SIZE), CAPTION, size: BODY_SIZE)
      return l << { kind: :region, key: 'bars_none', x1: 4, y1: 2, x2: 4 + L3_BAR_W, y2: 2 + row_px, label: "#{BARS_NONE}. #{BARS_NONE_TIP}" }
    end

    slots, = l6_bar_slots(shape, per, split: split)
    at = ->(item) { c, r = slots[item]; [2 + L6_BAR_CELL[0] * c, 2 + L6_BAR_CELL[1] * r] }
    with_font(k) do
      rows.each_with_index do |(kind, grad, name, frac, value, tip), i|
        x, y = at.(i)
        if bar_art?(src)
          bar_art(l, src, x, y - 1, frac, *bar_look(kind == :slim ? :resource : grad, name, m), value)
        else
          pill(l, src, x, y, L3_BAR_W, frac, grad, name, value)
        end
        l << { kind: :region, key: "bar_#{i}", x1: x, y1: y, x2: x + L3_BAR_W, y2: y + 13, label: tip } if tip
      end
    end
    return unless chips

    if split
      # Two a row: LUM and FASH, then RPA and 50%.
      %i[chips chips2].zip(m[:bonuses].each_slice(2).to_a) do |slot, two|
        next unless two

        x, y = at.(slot)
        bonus_chips(l, src, m.merge(bonuses: two), x, y + 2)
      end
    else
      x, y = at.(:chips)
      bonus_chips(l, src, m, x, y + 2)
    end
  end

  # Where the n-th row goes in two columns: RIGHT, LEFT, PREP and then FEET
  # down the left, R1-R3 down the right, and more at your feet under those.
  def self.hands_two(per)
    [0, 1, 2, per, per + 1, per + 2, *(3...per), *(per + 3...per * 2)]
  end

  # Hands and feet in a part w by h: RIGHT, LEFT, PREP, R1-R3, then FEET and
  # what is there (click one to pick it up), down each column and on into
  # the next (two columns: hands_two); as many columns as that takes (each at
  # least L6_HAND_W), and "+N more" when not every item fits.
  def self.l6_hands(l, _src, s, w, h)
    hands = s[:hands] || []
    feet = (s[:treasure] || {})[:feet] || []
    fit = [(h - 2) / row_px, 1].max
    n = hands.size + [feet.size, 1].max
    fit = [fit, (n / [w / wide_px(L6_HAND_W), 1].max.to_f).ceil].max if font_scale > 1 # l6_pane scrolls it
    cols = ((n + fit - 1) / fit).clamp(1, [w / wide_px(L6_HAND_W), 1].max)
    per = [(n + cols - 1) / cols, fit].min
    cells = per * cols
    cw = (w - 4) / cols
    nw = [30, (text_w('RIGHT', CAP_SIZE, strong: true) + 5).ceil].max
    order = cols == 2 && per >= 3 && hands.size == 6 ? hands_two(per) : (0...cells).to_a
    at = ->(i) { [4 + cw * (order[i] / per), 2 + row_px * (order[i] % per)] }
    hands.first(cells).each_with_index do |(name, value, tip), i|
      x, y = at.(i)
      label(l, x, y, nw, row_px, name, CAPTION, size: CAP_SIZE, strong: true)
      label(l, x + nw, y, cw - 4 - nw, row_px, value ? clip_w(value, cw - 6 - nw, BODY_SIZE) : '-', value ? VALUE : CAPTION, size: BODY_SIZE)
      l << { kind: :region, key: "hand_#{i}", x1: x, y1: y, x2: x + cw - 4, y2: y + row_px, label: tip } if tip
    end
    room = cells - hands.size
    return unless room.positive?

    x, y = at.(hands.size)
    label(l, x, y, nw, row_px, 'FEET', CAPTION, size: CAP_SIZE, strong: true)
    return label(l, x + nw, y, cw - 4 - nw, row_px, '-', CAPTION, size: BODY_SIZE) if feet.empty?

    shown = feet.size > room ? feet.first(room - 1) : feet
    shown.each_with_index do |it, j|
      x, y = at.(hands.size + j)
      label(l, x + nw, y, cw - 4 - nw, row_px, clip_w(it[:name], cw - 6 - nw, BODY_SIZE), VALUE, size: BODY_SIZE)
      l << { kind: :region, key: "getf_#{it[:id]}", x1: x, y1: y, x2: x + cw - 4, y2: y + row_px, label: "get #{it[:name]}", activates: true }
    end
    return unless feet.size > room

    x, y = at.(cells - 1)
    label(l, x + nw, y, cw - 4 - nw, row_px, "+#{feet.size - room + 1} more", CAPTION, size: BODY_SIZE)
  end

  # The compass on its own (L4's): up and down left of the nine.
  def self.l6_compass(l, src, s)
    exits = (s[:room] || {})[:exits] || []
    cw = 20
    ch = 17
    gx = 4 + cw + 3
    EXIT_GRID.each_with_index do |row, r|
      row.each_with_index { |dir, c| exit_cell(l, src, exits, dir, gx + (cw + 1) * c, 1 + (ch + 1) * r, cw, ch) }
    end
    exit_cell(l, src, exits, 'up', 4, 1, cw, ch)
    exit_cell(l, src, exits, 'down', 4, 1 + 2 * (ch + 1), cw, ch)
  end

  # While arranging: a part's frame, dimmed, with a strip along the top
  # naming it (and its size as it changes). Gold while it is being dragged.
  # left and right: how much of the strip the corner grips and the x cover.
  def self.l6_frame(l, name, w, h, live, note, left: 4, right: 18)
    l << { kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: rgb(12, 14, 18, 0.45) }
    color = live ? GOLD : rgb(150, 158, 172, 0.9)
    l << { kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: 12, color: PANEL_BG }
    l << { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: w - 1, h: h - 1, color: color, line_width: 1 }
    text = note ? "#{name.upcase}  #{note}" : name.upcase
    label(l, left, 1, [w - left - right, 1].max, 11, text, color, size: CHIP_SIZE, strong: true, fixed: true)
  end

  # ARRANGE's OPTIONS: the story's, the links', the highlights', the
  # triggers' and the macros' switches, in two columns of [heading,
  # [[setting, label, tooltip]...]]. A switch is on unless its setting is
  # false; those in L6_OPTIONS_OFF are off unless it is true.
  L6_OPTIONS = [
    [
      ['PARTS', [
        ['part-titles', 'Titles', "Each part's title (CREATURES, TREASURE...); off, the parts use that room"],
        ['part-dividers', 'Divider lines', 'The thin grey lines: under the titles, between the timers\' columns...'],
        ['part-outlines', 'An outline around each part', 'A thin border around each part, none between them (after DONE)']
      ]],
      ['STORY WINDOWS', [
        ['story-native', 'Story and feeds as scrolling windows',
         'Story, speech, thoughts, announcements and streams: select and copy, Ctrl+F, PgUp/PgDn, Esc back to live'],
        ['feed-pictures', 'Pictures in speech, thoughts and announcements',
         'Those three drawn with a picture before each line; the wheel scrolls them (no select, find or links there)'],
        ['story-split', 'Scrolling back splits the window', 'The lines you scrolled to above, the live ones below'],
        ['story-times', 'The time of each line', 'Each line in the story windows shows when it came'],
        ['story-prompt', 'The game\'s > prompt', 'The prompt after each reply, with its status (R> in roundtime), as Saga shows it'],
        ['death-lines', 'A line for each death the spam filter hides', 'NOUN DIES in place of a creature\'s death; off, the death is only hidden']
      ]],
      ['LINKS', [
        ['links', 'Clickable links and object menus', 'Alt+L too: off, linked text is plain and runs nothing'],
        ['link-colors', 'Keep link colors while links are off', 'Links off still show in their own colors'],
        ['link-underline', 'Always underline links', 'Else only under the pointer']
      ]],
      ['HIGHLIGHTS AND PRESETS', [
        ['toasts', 'Toasts for highlights set to notify', 'Saga\'s Notify: a toast with the line'],
        ['bold-over-highlights', 'Creatures stay bold over highlights', 'A creature keeps its bold color under a highlight'],
        ['room-brackets', 'Brackets around room names', '[Room Name] as the game sends it'],
        ['mono-presets', 'Color presets in fixed-width text', 'Speech, whispers, thoughts and watching in fixed-width text']
      ]]
    ],
    [
      ['TRIGGERS', [
        ['triggers-on', 'Triggers on', 'A command when the game says something (EDIT TRIGGERS)']
      ]],
      ['MACROS', [
        ['macros-on', 'Macros on', 'The macro keys (F-keys, numpad...) send their commands'],
        ['macros-numlock', 'Numpad macros with NumLock on', 'Else NumLock on types the digits, as in Saga'],
        ['tab-target', 'Tab targets the next creature', 'Tab in the command line sends TARGET NEXT, as in Wrayth and Saga']
      ]]
    ]
  ].freeze
  L6_OPTIONS_OFF = %w[story-times story-prompt link-colors link-underline bold-over-highlights macros-numlock part-outlines].freeze
  L6_OPTION_KEYS = L6_OPTIONS.flatten(1).flat_map { |_, rows| rows.map(&:first) }.freeze
  L6_OPT_ROW = 13
  L6_OPT_COL = 250
  L6_OPT_SIZE = 9 # its text at 100%; it grows with its menu
end
