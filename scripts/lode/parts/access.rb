# The keyboard cursor: what it can stop at, and how it is drawn.

module Lode
  # --- the keyboard cursor --------------------------------------------------------
  # Every button, row and tip of the window for the keyboard and a screen
  # reader. The parts are drawings, drawn again several times a second, and
  # a drawing's button loses the focus each time. So the focus goes to one
  # real button instead, unseen over the control it stands for and named
  # after it: that one keeps the focus through every redraw. A ring and a
  # caption show where it is. Its key (Alt+K at first, a setting) turns it
  # on; Esc, or a click, goes back to the command line. The keys and what
  # they do are state/access.rb's.
  KB_FOCUS_REV = 1_300_000_000 # the focus revisions of its moves (the dialogs' are above, the command line's below)
  KB_RING = 3 # page pixels, with a black line inside and outside it
  KB_RING_COLOR = rgb(255, 214, 64)
  KB_TIME = /\A(?:\d+(?::\d\d)+|\d+[smhd])\z/ # 12:34, 1:02:03, 45s, 2m
  KB_NAME_MAX = 480 # a name's most characters (WebUI takes 512)
  KB_ABOUT_MAX = 1500
  KB_NATIVE = (FOCUS_TYPES + [:table]).freeze
  KB_OWN = %w[toolbar boxes prompt].freeze # what is no part: the toolbar, a box over the board, the command line's buttons

  # What the cursor can stop at, in reading order: the toolbar, a box that
  # is open, then each part from the top left, itself first and then what is
  # on it. Each stop: :part, :key, :kind (:part, :region, :info, :tab, :inv,
  # :native), its place on the page (:x, :y, :w, :h), :name and :about.
  # parts: render_l6's [id, x, y, w, h, zoom, pw, ph, layers]; at: board
  # pixels to a placement; bar: the toolbar's [layers, placement, scale].
  def self.kb_stops(v, parts, scale, at, bar, tabs, boxes, windows)
    stops = kb_regions('toolbar', bar[0].reject { |ly| ly[:key] == 'menu_off' }, bar[1], bar[2])
    boxes.each { |draft| stops.concat(kb_native('boxes', draft)) if draft.respond_to?(:children) }
    parts.reject { |id, *| id == 'prompt' }.sort_by { |_, x, y, *| [(y / 40.0).round, x] }.each do |id, x, y, w, h, z, _pw, _ph, layers|
      place = at.call(x, y)
      strip = tabs.find { |g| g[:on] == id }
      own = v[:arrange] ? [] : kb_regions(id, layers, place, scale * z)
      stops << kb_part(v, id, place, w * scale, h * scale, layers, own.size, windows.include?(id))
      stops.concat(kb_tabs(id, strip, v[:names] || {}, scale, at)) if strip && !v[:arrange]
      stops.concat(own)
    end
    seen = Hash.new(0)
    stops.each do |s|
      n = seen[[s[:part], s[:key]]] += 1
      s[:key] = "#{s[:key]}##{n}" if n > 1
    end
    stops
  end

  # A part's own stop: its name, how much is on it, and (about) the words it shows.
  def self.kb_part(v, id, place, w, h, layers, count, window)
    name = l6_name(v, id)
    said = if v[:arrange] then 'arrows move it, Shift and an arrow sizes it, Delete hides it, Enter types its size'
           elsif window then 'Page Up and Page Down scroll it'
           elsif id == 'map' then 'Shift and an arrow, Page Up and Page Down move it, Shift+Home goes back to your room'
           else count.zero? ? nil : "#{count} #{count == 1 ? 'item' : 'items'}, Tab for the first"
           end
    letter = kb_letter(id, name)
    { part: id, key: 'part', kind: :part, x: place[:x], y: place[:y], w: w, h: h, name: [name, said].compact.join(': ') + (letter ? ". Alt+#{letter}" : ''),
      about: window || v[:arrange] ? nil : kb_words(layers) }
  end

  # The words a drawing shows, line by line.
  def self.kb_words(layers)
    texts = layers.select { |ly| ly[:kind] == :label && ly[:text].to_s =~ /[[:alnum:]]/ }
    lines = texts.sort_by { |ly| [ly[:y].to_f.round(-1), ly[:x].to_f] }.chunk_while { |a, b| (a[:y].to_f - b[:y].to_f).abs < 5 }
    said = lines.map { |line| line.map { |ly| kb_word(ly) }.join(' ') }.join('. ')
    said.empty? ? nil : said[0, KB_ABOUT_MAX]
  end

  # A label's text; one the browser counts down has only its last word here,
  # so the time is worked out as the browser shows it.
  def self.kb_word(ly)
    ends = ly.dig(:countdown, :end) or return ly[:text].to_s.strip
    left = ((ends - (Time.now.to_f * 1000)) / 1000.0).ceil
    return ly[:text].to_s.strip unless left.positive?

    case ly[:countdown][:format].to_s
    when 'compact' then return left < 60 ? "#{left}s" : (left <= 3540 ? "#{(left / 60.0).ceil}m" : "#{(left / 3600.0).ceil}h")
    when 'seconds', '' then return left.to_s
    end
    left >= 3600 ? format('%d:%02d:%02d', left / 3600, left / 60 % 60, left % 60) : format('%d:%02d', left / 60, left % 60)
  end

  # A drawing's regions as stops: a button it can press, or a tip it reads.
  def self.kb_regions(part, layers, place, scale)
    layers.filter_map do |ly|
      next unless ly[:kind] == :region && ly[:label].to_s.strip != ''

      inv = ly[:key].to_s.start_with?('inv_')
      { part: part, key: ly[:key].to_s, kind: inv ? :inv : (ly[:activates] ? :region : :info),
        x: place[:x] + (ly[:x1] * scale), y: place[:y] + (ly[:y1] * scale),
        w: (ly[:x2] - ly[:x1]) * scale, h: (ly[:y2] - ly[:y1]) * scale, name: ly[:label].to_s, clock: kb_clock(layers, ly) }.compact
    end
  end

  # The time drawn on a region, if there is one.
  def self.kb_clock(layers, region)
    layers.find do |ly|
      next unless ly[:kind] == :label && (ly[:countdown] || ly[:text].to_s.match?(KB_TIME))

      x = ly[:x].to_f + (ly[:w].to_f / 2)
      y = ly[:y].to_f + (ly[:h].to_f / 2)
      x.between?(region[:x1], region[:x2]) && y.between?(region[:y1], region[:y2])
    end
  end

  # What is said of a stop: its name, and the time left on it as the cursor
  # came. Kept while it stays there, or a screen reader would say every second.
  def self.kb_spoken(kb, stop)
    return stop[:name] unless stop[:clock]

    mark = [kb[:n], stop[:part], stop[:key]]
    @kb_time = [mark, kb_word(stop[:clock])] unless @kb_time && @kb_time[0] == mark
    left = @kb_time[1]
    left.empty? || stop[:name].match?(/(?<!\w)#{Regexp.escape(left)}(?!\w)/) ? stop[:name] : "#{stop[:name][0, KB_NAME_MAX - 20]}, #{left} left"
  end

  def self.kb_tabs(part, group, names, scale, at)
    x, y, = group[:rect]
    tab_slots(group, names).map do |id, tx, tw|
      place = at.call(x + tx, y)
      { part: part, key: "tab_#{id}", kind: :tab, tab: id, x: place[:x], y: place[:y], w: tw * scale, h: group[:h] * scale,
        name: "#{l6_name({ names: names }, id)} tab#{group[:on] == id ? ', open' : ''}#{group[:news].include?(id) ? ', new lines' : ''}" }
    end
  end

  # The real controls of a box over the board: the focus goes to each itself.
  def self.kb_native(part, draft)
    draft.children.flat_map do |c|
      next [] if c.props[:hidden] || c.props[:disabled]
      next kb_native(part, c) unless KB_NATIVE.include?(c.type)

      [{ part: part, key: c.cid, kind: :native, cid: c.cid, name: (c.props[:a11y_label] || c.props[:label] || c.props[:tooltip]).to_s }]
    end
  end

  # The part the page keys scroll from a stop: its own, or in a module of
  # your own the one under it (else the first that scrolls); nil for none.
  def self.kb_wheel(stop, slots, parts, scale)
    return nil if KB_OWN.include?(stop[:part]) || stop[:kind] == :native

    id = stop[:part]
    return id if id == 'map' || l6_wheel?(id)
    return nil unless slots

    [kb_slot(stop, slots, parts, scale), *slots].find { |s| s && l6_wheel?(s[0]) }&.first
  end

  # In a module of your own: the place of the part a stop is on, nil for the module itself.
  def self.kb_slot(stop, slots, parts, scale)
    return nil if slots.nil? || %i[part native].include?(stop[:kind])

    _, x, y, _, _, z, = parts.find { |p, *| p == stop[:part] }
    px = ((stop[:x] + (stop[:w] / 2)) / scale - x) / z
    py = ((stop[:y] + (stop[:h] / 2)) / scale - l6_top - y) / z
    slots.find { |_, sx, sy, sw, sh| px >= sx && px < sx + sw && py >= sy && py < sy + sh }
  end

  # Each module's letter in its corner while the cursor is on, over the board as one picture.
  # parts: render_l6's; scale: board pixels to the page's.
  def self.kb_badges(b, parts, names, scale, page_w, page_h)
    size = (CAP_SIZE * font_scale * [scale, 1.0].max).round(1).clamp(11, 28)
    h = (size * 1.4).ceil
    l = parts.flat_map do |id, x, y, w, *|
      letter = kb_letter(id, l6_name({ names: names }, id)) or next []
      bw = (size * 1.5).ceil
      bx = ((x + (w / 2.0)) * scale - (bw / 2.0)).round.clamp(0, [page_w.floor - bw, 0].max)
      by = ((l6_top + y) * scale).round.clamp(0, [page_h.floor - h, 0].max)
      [{ kind: :rectangle, mode: :fill, x: bx, y: by, w: bw, h: h, color: rgb(0, 0, 0) },
       { kind: :rectangle, mode: :stroke, x: bx + 0.5, y: by + 0.5, w: bw - 1, h: h - 1, color: KB_RING_COLOR, line_width: 1 },
       { kind: :label, x: bx, y: by + ((h - (size * 1.25)) / 2).floor, w: bw, h: (size * 1.25).ceil, text: letter, align: :center, font_unit: :px, font_size: size,
         font_family: FONT, foreground: KB_RING_COLOR, emphasis: :strong }]
    end
    return if l.empty?

    b.composite(key: 'kb_keys', placement: { x: 0, y: 0, pass_through: true }, width: page_w.ceil, height: page_h.ceil, scale: 1, clip_layers: true, layers: trim(l))
  end

  # Where the cursor is among these stops: what a press just opened, else
  # where it was, else what opened that, else the nearest left in its part.
  def self.kb_find(kb, stops)
    return nil if stops.empty?

    at = kb[:at] or return 0
    mine = stops.each_index.select { |i| stops[i][:part] == at[:part] }
    if kb[:jump] && kb[:base] && (i = mine.find { |n| !kb[:base].include?(stops[n][:key]) })
      return i
    end

    mine.find { |i| stops[i][:key] == at[:key] } || mine.find { |i| stops[i][:key] == kb[:from] } ||
      mine[at[:nth].to_i.clamp(0, [mine.size - 1, 0].max)] || at[:i].to_i.clamp(0, stops.size - 1)
  end

  # The cursor, over everything: the button that has the focus, the ring and
  # the caption. @return [String, nil] the cid the focus goes to
  def self.kb_draw(b, events, kb, stop, menu, page_w, page_h)
    return stop[:cid] if stop[:kind] == :native

    x, y, w, h = %i[x y w h].map { |k| stop[k].round }
    x = x.clamp(0, [page_w.floor - 8, 0].max)
    y = y.clamp(0, [page_h.floor - 8, 0].max)
    w = w.clamp(8, [page_w.floor - x, 8].max)
    h = h.clamp(8, [page_h.floor - y, 8].max)
    ring = kb_ring_layers(w, h)
    spoken = kb_spoken(kb, stop)
    edge = KB_RING + 2
    fs = (BODY_SIZE * font_scale * [@l6_geometry[0], 1.0].max).round(1).clamp(12, 40)
    note, nw, nh = kb_note(stop, fs, page_w)
    nx = x.clamp(0, [page_w.floor - nw, 0].max)
    ny = y + h + edge + nh <= page_h ? y + h + edge : [y - edge - nh, 0].max
    go = proc { events << [:kb, :go, kb[:n], kb_mark(stop)] }
    cid = nil
    b.instance_exec do
      # The mouse goes through all three, to what is under them.
      group(key: 'kb', placement: { x: x, y: y, pass_through: true }, padding: 0, border_width: 0, radius: 0, margin: 0,
            **(menu ? { context_menu: menu } : {})) do
        cid = button(key: "kb_#{kb[:n]}", label: ' ', a11y_label: spoken[0, KB_NAME_MAX], width: w, min_height: h, opacity: 0.0,
                     **(stop[:about] ? { a11y_description: stop[:about] } : {}), on: { activate: go }).cid
      end
      composite(key: 'kb_ring', placement: { x: [x - edge, 0].max, y: [y - edge, 0].max, pass_through: true }, width: w + (2 * edge), height: h + (2 * edge),
                scale: 1, clip_layers: true, layers: Lode.shift(ring, x < edge ? x - edge : 0, y < edge ? y - edge : 0))
      composite(key: 'kb_note', placement: { x: nx, y: ny, pass_through: true }, width: nw, height: nh, scale: 1, layers: note)
    end
    cid
  end

  # Which control a stop stands for. (An inventory row's key is only its place; its name has the item.)
  def self.kb_mark(stop) = [stop[:part], stop[:key], (stop[:name] if stop[:kind] == :inv)]

  # Black, gold, black: seen on any background.
  def self.kb_ring_layers(w, h)
    edge = KB_RING + 2
    [[0.5, 1, rgb(0, 0, 0)], [1 + (KB_RING / 2.0), KB_RING, KB_RING_COLOR], [KB_RING + 1.5, 1, rgb(0, 0, 0)]].map do |inset, line, color|
      { kind: :rectangle, mode: :stroke, x: inset, y: inset, w: w + (2 * (edge - inset)), h: h + (2 * (edge - inset)), color: color, line_width: line }
    end
  end

  # The caption: the control's name, for who sees the ring and not the tip a mouse shows.
  # @return [Array] its layers, width and height
  def self.kb_note(stop, size, page_w)
    pad = 6
    room = [[page_w.floor - 8, (size * 34).floor].min, 80].max
    lines = with_font(1.0) { wrap_w(stop[:name], room - (2 * pad), size) }.first(4)
    lines = [' '] if lines.empty?
    w = [(with_font(1.0) { lines.map { |t| text_w(t, size) }.max } + (2 * pad) + 2).ceil, room].min
    row = (size * 1.35).ceil
    h = (row * lines.size) + pad
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: rgb(0, 0, 0) },
         { kind: :rectangle, mode: :stroke, x: 0.5, y: 0.5, w: w - 1, h: h - 1, color: KB_RING_COLOR, line_width: 1 }]
    lines.each_with_index do |t, i|
      l << { kind: :label, x: pad, y: (pad / 2) + (i * row), w: w - pad, h: row, text: t, align: :start, font_unit: :px, font_size: size,
             font_family: FONT, foreground: rgb(255, 255, 255), emphasis: :normal }
    end
    [l, w, h]
  end
end
