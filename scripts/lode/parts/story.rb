# The story window, command line and quick links, drawn.

module Lode
  # --- the story and the command line (L6) -----------------------------------
  # The story is drawn as the feeds are: wrapped lines from the newest up,
  # the wheel to scroll back, NEWER to come back. Each run of a line keeps
  # its own colour, background and weight, placed by the character, so the
  # font must be monospaced: Fira Code when the system has it (0.6 of the
  # size per character), else Consolas on Windows (0.55), or Menlo (Mac) or
  # DejaVu Sans Mono (Linux), both 0.602.
  STORY_CHAR = { fira: 0.6, consolas: 0.5498, mono: 0.6021 }.freeze
  STORY_PROMPT_H = 36 # the command line's height to start with: room for the page's 32 pixel text box
  PROMPT_BOX_H = 32 # the text box and its buttons, as the page draws them (page pixels, at any scale)
  PROMPT_BUTTON = [30, 34].freeze

  def self.story_char = STORY_CHAR[@story_font || story_font_fallback] || 0.5498
  # The font the story falls back to without Fira Code: Consolas on Windows,
  # the system's fixed-width font elsewhere.
  def self.story_font_fallback = OS_KIND == :windows ? :consolas : :mono

  # Breaks runs into rows of at most cols characters, at a space when one is
  # in the second half of the row. @return [Array<Array>] rows of runs
  def self.story_wrap(runs, cols)
    text = runs.map(&:first).join
    return [runs] if text.length <= cols

    cuts = []
    at = 0
    while text.length - at > cols
      cut = at + cols
      space = text.rindex(' ', cut)
      cut = space + 1 if space && space > at + cols / 2
      cuts << cut
      at = cut
    end
    bounds = [0] + cuts + [text.length]
    bounds.each_cons(2).map do |from, to|
      row = []
      pos = 0
      runs.each do |r|
        s = r[0]
        a = [from - pos, 0].max
        b = [to - pos, s.length].min
        row << [s[a...b], *r[1..]] if b > a
        pos += s.length
      end
      row
    end
  end

  def self.story_rgb(hex)
    @story_rgb ||= {}
    @story_rgb[hex] ||= if hex.to_s =~ /\A#(\h{2})(\h{2})(\h{2})(\h{2})?\z/
                          m = Regexp.last_match
                          rgb(m[1].hex, m[2].hex, m[3].hex, m[4] ? (m[4].hex / 255.0).round(3) : 1.0)
                        end
  end

  # One story window from 0, 0: w by h, with a title (a custom stream's
  # name) or none (the story itself). Scrolled back with a split (Saga's
  # Scroll to Split Story), the lines scrolled to fill the band above the
  # split and the live ones keep coming in below it. The way back to the
  # newest is the page's button over the window (story_live_button).
  def self.story_layers(l, _src, w, h, view, title, _id)
    view ||= {}
    lines = view[:lines] || []
    back = view[:back].to_i
    total = view[:total].to_i
    section(l, 0, title.upcase, w: w) if title
    top = title ? title_px : 2
    size = [(BODY_SIZE * font_scale).round(2), 6].max
    row_h = (size * 1.25).ceil
    body_h = [h - top - 2, 0].max # a low tab can be no taller than its title
    fit = { cw: size * story_char, row_h: row_h, size: size, text_w: w - 12 } # the scroll bar keeps the last 6 pixels
    fit[:cols] = [((fit[:text_w] - 4) / fit[:cw]).floor, 8].max
    live = view[:live] if back.positive? && view[:split]
    band = body_h
    if live
      # At least a row on each side of the split.
      band = (body_h * view[:split].to_f).floor.clamp([row_h, 1].max, [body_h - row_h - 3, row_h].max)
    end
    drawn = story_rows(l, lines, top, band, fit)
    if drawn.zero?
      label(l, 4, top, w - 8, row_h, title ? 'Nothing here yet' : 'The story starts with the next thing the game says.', CAPTION, size: BODY_SIZE)
    end
    if live
      seam = top + band + 1
      l << { kind: :rectangle, mode: :fill, x: 0, y: seam, w: w, h: 1, color: rgb(232, 196, 96, 0.55) }
      story_rows(l, live, seam + 2, body_h - band - 3, fit)
    end
    return unless total > (band / row_h) / 2 || back.positive?

    # Where this view sits in the session: the thumb is the shown share of it.
    track_h = band
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: top, w: 2, h: track_h, color: track }
    shown = [drawn.to_f / [total, 1].max, 1.0].min
    thumb = [(track_h * shown).round, 6].max
    pos = total.positive? ? (1.0 - (back.to_f / total)) : 1.0
    ty = top + ((track_h - thumb) * pos).round
    l << { kind: :rectangle, mode: :fill, x: w - 5, y: ty, w: 2, h: thumb, color: rgb(150, 158, 172, 0.7) }
  end

  # Lines into a band from y0, band_h tall: as many of the last as fit,
  # wrapped, from the top. @return [Integer] the rows drawn
  def self.story_rows(l, lines, y0, band_h, fit)
    row_h = fit[:row_h]
    cw = fit[:cw]
    room = [band_h / row_h, 1].max
    rows = []
    lines.reverse_each do |bg, runs|
      rows = story_wrap(runs, fit[:cols]).map { |r| [bg, r] } + rows
      break if rows.size >= room
    end
    rows = rows.last(room)
    rows.each_with_index do |(bg, runs), i|
      y = y0 + row_h * i
      l << { kind: :rectangle, mode: :fill, x: 0, y: y, w: fit[:text_w] + 2, h: row_h, color: story_rgb(bg) } if story_rgb(bg)
      col = 0
      runs.each do |text, fg, rbg, bold, ital|
        x = 4 + col * cw
        n = text.length
        col += n
        if (c = story_rgb(rbg))
          l << { kind: :rectangle, mode: :fill, x: x.floor, y: y, w: (n * cw).ceil, h: row_h, color: c }
        end
        next if text.strip.empty?

        ly = { kind: :label, x: x.round, y: y, w: (n * cw).ceil + 2, h: row_h, text: text, align: :start, font_unit: :px,
               font_size: fit[:size], font_family: FONT, foreground: story_rgb(fg) || VALUE, emphasis: bold ? :strong : :normal }
        ly[:font_style] = :italic if ital
        l << ly
      end
    end
    rows.size
  end

  # Lich's story window over a story part (or a custom stream's, under its
  # title), in page pixels: the browser scrolls it (smoothly, with a split
  # and the way back to live, Escape, PageUp/PageDown, Ctrl+End), selects
  # and copies its text, finds in it (Ctrl+F), shows the times and sends
  # link clicks here (story_link). Each viewer keeps its own scrollback.
  def self.story_window(b, events, id, view, x, y, w, h, scale, bg, top: nil, style: nil, menu: nil)
    view ||= {}
    st = style.is_a?(Hash) ? style : {}
    top ||= id == 'story' ? 0 : title_px
    rules = (story_rules rescue nil) || {}
    presets = rules[:presets] || {}
    @story_link_proc = nil unless @story_link_queue.equal?(events)
    @story_link_queue = events
    # The same callback every render, so a click as the page redraws still counts.
    @story_link_proc ||= proc { |ev| @story_link_queue << [:story_link, ev.payload] }
    @story_history_procs = nil unless @story_link_queue.equal?(@story_history_queue)
    @story_history_queue = events
    @story_history_procs ||= {}
    @story_history_procs[id] ||= proc { |ev| @story_history_queue << [:story_history, id, ev.payload[:from]] }
    props = {
      key: "l6n_#{id}", placement: { x: (x * scale).round, y: ((Lode.l6_top + y + top) * scale).round },
      width: [(w * scale).round, 1].max, height: [((h - top) * scale).round, 1].max,
      lines: view[:wire] || [], serial: view[:serial].to_i.clamp(0, 2_147_483_647), epoch: story_epoch,
      floor: (view[:floor] || view[:serial]).to_i.clamp(0, 2_147_483_647),
      max_lines: STORY_NATIVE_KEEP, split: settings['story-split'] != false, timestamps: settings['story-times'] == true || id == 'announcements',
      forward_typing: true, # typing after selecting story text goes to the command line
      font_family: style_font(st['font']) || FONT,
      font_size: (BODY_SIZE * font_scale * scale * (style_factor(st) || 1)).round(2).clamp(6, 96),
      foreground: hex_rgb(st['color']) || story_rgb(rules[:text]) || VALUE, background: bg,
      link_color: hex_rgb(st['link']) || story_rgb(presets.dig('links', 'color')) || STYLE_LINK, accent: rgb(232, 196, 96, 0.55),
      placeholder: id == 'story' ? 'The story starts with the next thing the game says.' : story_placeholder(id),
      on: { link: @story_link_proc, history: @story_history_procs[id] }
    }
    # The fixed-width font, where Lich's story window has it.
    (mono = style_font(st['fixed'])) && story_prop?(:mono_family) && (props[:mono_family] = mono)
    unless menu
      b.instance_exec { story(**props) }
      return
    end
    # In a group that has the part's right-click menu (a link's own menu still comes first).
    place = props.delete(:placement)
    b.instance_exec do
      group(key: "l6ng_#{id}", placement: place, padding: 0, border_width: 0, radius: 0, margin: 0, context_menu: menu) do
        story(**props)
      end
    end
  end

  # Whether this Lich's story window takes a property (newer Lich versions add some).
  def self.story_prop?(name)
    defined?(Lich::WebUI::Contract::BASE_SCHEMAS) && Lich::WebUI::Contract::BASE_SCHEMAS.dig(:story, :properties)&.key?(name) ? true : false
  end

  # What an empty story window says: a feed's own words, else a stream's.
  def self.story_placeholder(id)
    l4_feed_boxes.find { |kind, *| kind.to_s == id }&.last || 'Nothing here yet'
  end

  STORY_LIVE_BUTTON = 34 # the page's button, square, in page pixels

  # Saga's Return to Live Story button: over a story window's top right
  # while it is scrolled back, in page pixels (the page draws buttons at a
  # fixed size), kept inside the page. Ctrl+End presses the story's.
  # @return [String, nil] the button's cid
  def self.story_live_button(b, events, id, view, x, y, w, scale, page_w, page_h, titled)
    back = (view || {})[:back].to_i
    return nil unless back.positive?

    size = STORY_LIVE_BUTTON
    bx = ((x + w) * scale).round - size - 10
    by = ((Lode.l6_top + y + (titled ? title_px : 0)) * scale).round + 6
    bx = bx.clamp(0, [page_w.floor - size, 0].max)
    by = by.clamp(0, [page_h.floor - 1 - size, 0].max)
    tip = "Return to live (#{back} newer line#{back == 1 ? '' : 's'})#{id == 'story' ? ' - Ctrl+End' : ''}"
    cid = nil
    b.instance_exec do
      cid = button(key: "story_live_#{id}", label: U8[0x2913], tooltip: tip, width: size,
                   placement: { x: bx, y: by }, on: { activate: proc { events << [:story_scroll, id, nil] } }).cid
    end
    cid
  end

  # The command line's canvas, under its text box: a field and the prompt mark.
  # Where each quick link sits in a part w wide: [key, text, x, y, width],
  # in rows that wrap as Wrayth's bar does.
  def self.quick_slots(keys, w)
    x = 2
    y = 1
    keys.filter_map do |key|
      key, text, = quick_entry(key)
      next unless text

      sw = (text_w(text, QUICK_SIZE) + 14).ceil
      if x + sw > w && x > 2
        x = 2
        y += quick_row
      end
      slot = [key, text, x, y, sw]
      x += sw
      slot
    end
  end

  # Wrayth's quick links: plain words in a row, a line between them.
  def self.quick_layers(l, keys, w, h)
    slots = quick_slots(keys, w)
    if slots.empty?
      label(l, 6, 1, w - 12, quick_row, 'No quick links: SETTINGS shows them, a right-click adds your own', CAPTION, size: QUICK_SIZE)
      return
    end
    sep = rgb(150, 158, 172, 0.35)
    slots.each_with_index do |(key, text, x, y, sw), i|
      next if y + quick_row > h + 2

      l << { kind: :rectangle, mode: :fill, x: x, y: y + 4, w: 1, h: quick_row - 8, color: sep } if i.positive? && x > 2
      label(l, x + 1, y, sw - 1, quick_row, text, VALUE, align: :center, size: QUICK_SIZE)
      _, _, _, tip = quick_entry(key)
      l << { kind: :region, key: "ql_#{key}", x1: x, y1: y, x2: x + sw, y2: y + quick_row, label: spoken_tip(text, tip), activates: true }
    end
  end

  def self.prompt_layers(l, _src, w, h)
    l << { kind: :rectangle, mode: :fill, x: 2, y: 2, w: w - 4, h: h - 4, color: track }
    l << { kind: :rectangle, mode: :stroke, x: 2.5, y: 2.5, w: w - 5, h: h - 5, color: rgb(150, 158, 172, 0.35), line_width: 1 }
    label(l, 6, 0, 12, h, '>', GOLD, size: BODY_SIZE, strong: true)
  end

  # The text box and the earlier / later buttons over the command line, in
  # page pixels. Each command gets a new box (cmd_<rev>): the page keeps what
  # is typed in a box, so a fresh one is how it starts empty (or holds the
  # command brought back), and the focus moves to it.
  # @return [String, nil] the text box's cid, for the focus
  def self.prompt_controls(b, m, events, x, y, w, h, scale, page_h = nil)
    pr = m[:prompt] || {}
    rev = pr[:rev].to_i.clamp(1, 2_147_483_647)
    fs = (BODY_SIZE * font_scale * scale).round(1).clamp(6, PROMPT_BOX_H * 0.7)
    bw, bh = PROMPT_BUTTON
    left = ((x + 16) * scale).round
    # The macro set's button, when Lich hands keys to the page: its name.
    sw = pr[:set] ? [[([pr[:set].to_s.size, 12].min + 5) * 9, 3 * bw].max, 8 * bw].min : 0
    tw = [((x + w) * scale).round - left - 3 * bw - sw - 6, 40].max
    py = (Lode.l6_top + y) * scale
    top = (py + ((h * scale) - PROMPT_BOX_H) / 2.0).round
    # The page draws the box and its buttons at a fixed size; scaled down, a
    # command line at the bottom would reach past the page, and the window
    # would scroll by the difference, carrying everything up with it.
    bottom = page_h && (page_h.floor - 1)
    top = top.clamp(0, [bottom - PROMPT_BOX_H, 0].max) if bottom
    box = nil
    b.instance_exec do
      plain = Lode.respond_to?(:macro_keys?) && Lode.macro_keys?
      older, newer = plain ? %w[Up Down] : %w[Ctrl+Up Ctrl+Down]
      hint = pr[:ask] ? "The macro asks: #{pr[:ask]} - type it, Enter (Esc: cancel)"[0, 200] : "Type a command (#{older} / #{newer}: earlier ones#{"; #{Lode.kb_key_name}: every button by keyboard" if plain && Lode.kb_key_name})"
      box = text_input(key: "cmd_#{rev}", value: pr[:text].to_s, placeholder: hint,
                       a11y_label: 'Command line', change_mode: :input, has_frame: false, font_family: FONT, font_size: fs, font_unit: :px, width: tw,
                       placement: { x: left, y: top },
                       on: { change: proc { |ev| Lode.prompt_typed(ev.payload[:value]) },
                             submit: proc { events << [:prompt, :submit, Lode.prompt_text.dup] },
                             **(m[:kb] ? { focus: proc { events << [:kb, :leave] } } : {}) })
      bx = left + tw + 2
      by = (py + ((h * scale) - bh) / 2.0).round
      by = by.clamp(0, [bottom - bh, 0].max) if bottom
      up = button(key: 'cmd_up', label: U8[0x25B2], tooltip: "An earlier command (#{older})", width: bw,
                  placement: { x: bx, y: by }, on: { activate: proc { events << [:prompt, :recall, -1] } })
      down = button(key: 'cmd_down', label: U8[0x25BC], tooltip: "A later command (#{newer})", width: bw,
                    placement: { x: bx + bw, y: by }, on: { activate: proc { events << [:prompt, :recall, 1] } })
      # Saga's Enable Clickable Links, and its Alt+L.
      on = Lode.links_on?
      links = button(key: 'cmd_links', label: on ? 'L' : U8[0x2298], width: bw, placement: { x: bx + 2 * bw, y: by },
                     tooltip: on ? 'Links are on: click (or Alt+L) to show linked text as plain text' : 'Links are off: click (or Alt+L) to turn them on',
                     on: { activate: Lode.links_proc(events) })
      if pr[:set]
        sx = bx + 3 * bw
        name = pr[:set].to_s
        label = name.size > 14 ? "#{name[0, 13]}#{U8[0x2026]}" : name
        tip = pr[:macros] ? "Macro set: #{name}. Click for the sets (Alt+0 to Alt+9 pick one)" : 'Macros are off: click to turn them on'
        button(key: 'cmd_macros', label: pr[:macros] ? label : 'Macros off', width: sw, tooltip: tip, placement: { x: sx, y: by },
               on: { activate: Lode.macro_menu_proc(events, sx, by + bh) })
      end
      Lode.instance_variable_set(:@prompt_buttons, [up.cid, down.cid, links.cid])
    end
    box&.cid
  end

  # The macro set button's callback, the same while it stays put.
  def self.macro_menu_proc(events, x, y)
    key = [events.object_id, x, y]
    @macro_menu_proc = nil unless @macro_menu_key == key
    @macro_menu_key = key
    @macro_menu_proc ||= proc { events << [:macro_menu, x, y] }
  end

  # The links button's callback, the same every render.
  def self.links_proc(events)
    @links_proc = nil unless @links_queue.equal?(events)
    @links_queue = events
    @links_proc ||= proc { events << [:links_toggle] }
  end

  # The BG button's palette, while it is open: the palette SETTINGS picks
  # (modern or classic, as every other color choice shows), the background in
  # use framed, and 'usual' for the first background. Its regions are
  # bg_<rrggbb> (modern), bg_<row>_<col> (classic) and bg_default.
  def self.bg_palette(m)
    return [] unless m[:bg_menu]

    style = m[:palette] == 'classic' ? 'classic' : 'modern'
    usual = [['usual', 'pal_default', "The usual background (#{BACKGROUNDS.first})"]]
    pal = if style == 'classic'
            dialog_palette_layers(m[:background].to_s.downcase, false, usual: true, style: 'classic')
          else
            modern_palette_layers(m[:background].to_s.downcase, usual)
          end
    pal = pal.map { |ly| ly[:kind] == :region ? ly.merge(key: ly[:key].to_s.sub(/\Apal_/, 'bg_')) : ly }
    w, h = palette_size(style)
    [{ kind: :rectangle, mode: :fill, x: 2, y: 15, w: w + 8, h: h + 8, color: PANEL_BG.merge(a: 1.0) },
     { kind: :rectangle, mode: :stroke, x: 2.5, y: 15.5, w: w + 7, h: h + 7, color: PANEL_EDGE, line_width: 1 }] + shift(pal, 6, 19)
  end

  # The background a BG palette region picks, or nil.
  def self.bg_pick(region)
    case region
    when 'bg_default' then BACKGROUNDS.first
    when /\Abg_(\h{6})\z/ then "##{Regexp.last_match(1).downcase}"
    when /\Abg_(\d+)_(\d+)\z/ then DIALOG_PALETTE.dig(Regexp.last_match(1).to_i, Regexp.last_match(2).to_i)
    end
  end

  LAYER_LIMIT = 512 # the most layers a composite takes

  # Over the limit, hover-only regions go first, then whatever is drawn last.
  def self.trim(layers)
    return layers if layers.size <= LAYER_LIMIT

    extra = layers.size - LAYER_LIMIT
    layers.reject { |ly| ly[:kind] == :region && !ly[:activates] && (extra -= 1) >= 0 }.first(LAYER_LIMIT)
  end

  def self.render(ui, m, src, events)
    return ui.text(key: 'wait', content: 'Waiting for the game...') unless m

    shown = {}
    shown[:always_on_top] = true if m[:on_top]
    ui.presentation(**shown) unless shown.empty?
    apply_icon_sizes(m)
    return with_look(m) { render_simple(ui, m, src, events) } if m[:simple]

    scale, cw, ch, = fit(m)
    handler = { region_activate: proc { |ev| events << [:region, ev.payload[:region].to_s] } }
    with_look(m) { render_l6(ui, m, src, events, handler, scale, cw, ch) }
  end

  # Draws with the background, text size and icon look the page asks for.
  def self.with_look(m)
    Thread.current[:lode_track] = track_for(hex_rgb(m[:background]) || BG)
    Thread.current[:lode_font] = (m[:font] || 1.0).to_f.clamp(*FONT_RANGE)
    Thread.current[:lode_status] = status_mode(m[:icons]) || 'icons'
    Thread.current[:lode_mono] = status_ink(m[:icon_color]) == 'bw'
    yield
  ensure
    Thread.current[:lode_track] = nil
    Thread.current[:lode_font] = nil
    Thread.current[:lode_status] = nil
    Thread.current[:lode_mono] = nil
  end
end
