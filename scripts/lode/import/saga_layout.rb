# Saga's layouts as LODE's: each panel's place, from its export.

module Lode
  # The part that shows what a Saga panel (or a custom panel's piece) does.
  # A Saga file's own place for the part wins; one marked ? only stands in
  # when nothing else in that layout has it.
  SAGA_PARTS = {
    'story' => 'story', 'command' => 'prompt', 'vitals' => 'bars', 'status' => 'doll', 'doll' => 'doll', 'badge' => '?doll',
    'loadout' => 'hands', 'compass' => 'compass', 'roundtime' => 'rt', 'room' => 'room', 'minimap' => 'map', 'maps' => 'map',
    'speech' => 'speech', 'thoughts' => 'thoughts', 'announcements' => 'announcements', 'death' => '?announcements',
    'buffs' => 'buffs', 'debuffs' => 'debuffs', 'cooldowns' => 'timers', 'combotimers' => 'timers', 'activespells' => 'timers',
    'combatboard' => 'creatures', 'hotbar' => 'hotbar', 'spells' => 'hotmagic', 'combatactions' => '?hotbar',
    'container' => 'inventory', 'loot' => '?treasure', 'almanac' => '?calendar', 'worldevents' => '?calendar',
    'experience' => '?bars', 'stance' => '?bars', 'encumbrance' => '?bars', 'resources' => '?bars', 'familiar' => '?speech'
  }.freeze
  # Windows other scripts open in Saga, by what they are called.
  SAGA_POPUPS = [
    [/creature|target/i, 'creatures'], [/player/i, 'players'], [/treasure|loot/i, 'treasure'], [/hazard/i, 'hazards'],
    [/debuff/i, 'debuffs'], [/effect|buff/i, 'buffs'], [/calendar|event/i, 'calendar'], [/timer|spell/i, 'timers'],
    [/bigshot/i, 'bigshot'], [/\bgems\b|gemstones/i, 'gems'], [/inventory|container/i, 'inventory'], [/\bmap\b/i, 'map'],
    [/exit/i, '?compass'], [/exp/i, '?bars'], [/comm|speech|chat/i, '?speech']
  ].freeze
  # Panels LODE shows somewhere else, so nothing is missing without them.
  SAGA_COVERED = %w[indicators objectives pulsetimer activemagic].freeze
  SAGA_W = 1600 # a Saga window's width where the file has nothing to tell it by
  SAGA_W_RANGE = (1000..3840)
  SAGA_ASPECT = 0.6
  SAGA_LAP = 0.35 # how much of a part may be cut off where another starts
  SAGA_DRAWERS = { 'left' => 'leftPull', 'right' => 'rightPull', 'top' => 'pulldown' }.freeze
  SAGA_SAVED_MAX = 10 # named layouts taken from one file

  # The layouts in a Saga export: the one in use, a second one for each
  # side drawer that holds something, and the ones saved by name.
  # @param raw [Hash] the file
  # @param aspect [Float] the LODE window's height over its width
  # @return [Hash, nil] { data: as a LODE file's layout category, missing: [names] }
  def self.saga_layouts(raw, aspect = nil)
    c = raw['characterSettings'].is_a?(Hash) ? raw['characterSettings'] : raw
    return nil unless c['layout'].is_a?(Hash)

    aspect = SAGA_ASPECT unless aspect && aspect.between?(0.3, 2.5)
    who = raw['character'].to_s.split('|').first.to_s.gsub(/[^A-Za-z0-9 '-]/, '').capitalize[0, 14]
    sets = [["Saga#{" #{who}" unless who.empty?}", c['layout'], c]]
    saved = saga_dig(raw, 'globals', 'savedLayouts')
    names = []
    (saved.is_a?(Hash) ? saved : {}).first(SAGA_SAVED_MAX).each do |name, l|
      names << (name = saga_layout_name(name, names))
      sets << ["Saga: #{name}", l, l] if l.is_a?(Hash)
    end
    data = {}
    list = []
    missing = []
    sets.each do |name, layout, from|
      built = saga_layout(layout, from, c, aspect)
      next if built.nil? || data.value?(built[:main])

      missing |= built[:missing]
      built[:all].each do |drawer, rects|
        key = "custom#{list.size + 2}"
        data[key] = rects
        list << { 'key' => key, 'name' => drawer ? "#{name}#{DRAWER_NAMES[drawer]}" : name }
      end
    end
    return nil if list.empty?

    { data: data.merge('layouts' => list, 'design' => 'custom2'), missing: missing }
  end

  SAGA_NAME = 18 # characters of a saved layout's name

  # A saved layout's name, cut short; one the names before it have gets a number. Always
  # in the file's order, so the same file brought in again replaces the same layouts.
  def self.saga_layout_name(name, taken)
    name = name.to_s.strip
    [nil, *2..(taken.size + 1)].each do |n|
      short = "#{name[0, SAGA_NAME - (n ? n.to_s.size + 1 : 0)]}#{" #{n}" if n}"
      return short unless taken.include?(short)
    end
  end

  # One Saga layout. from holds its custom panels and windows; c the display choices.
  def self.saga_layout(layout, from, c, aspect)
    ctx = saga_context(layout, from, c)
    main = saga_places(layout['gridLayout'], ctx)
    return nil if main.empty?

    width = saga_width(main, ctx)
    bar = (TOOLBAR_H * L6_BAR_ZOOM).ceil
    size = [width, [(width * aspect).round - bar - 3, 300].max]
    missing = []
    rects = saga_fill(saga_rects(main, [0, 0, *size], ctx, missing), size)
    return nil unless rects.key?('story')

    all = [[nil, saga_arrangement(rects)]]
    SAGA_DRAWERS.each do |side, key|
      frac = layout["#{key}#{side == 'top' ? 'HeightFrac' : 'WidthFrac'}"]
      frac = 0.35 unless frac.is_a?(Numeric) && frac.between?(0.1, 0.9)
      box = saga_drawer_box(side, frac, size)
      own = saga_rects(saga_places(layout["#{key}GridLayout"], ctx), box, ctx, missing).except(*rects.keys)
      next if own.empty?

      own = saga_spread(own, box)
      all << [side, saga_arrangement(saga_clear(rects, side, box).merge(own))]
    end
    { main: all[0][1], all: all, missing: missing }
  end

  # What decides whether a panel shows, and what is in it.
  def self.saga_context(layout, from, c)
    prefs = c['displayPrefs'].is_a?(Hash) ? c['displayPrefs'] : {}
    hidden = Array(layout['hiddenTabs']).map(&:to_s)
    hidden += prefs['combineTimers'] == false ? ['combotimers'] : %w[buffs debuffs cooldowns]
    hidden << 'roundtime' unless prefs['rtDisplay'] == 'window'
    hidden << 'minimap' if layout['mapDetached'] == true
    hash = ->(k) { [from[k], c[k]].find { |h| h.is_a?(Hash) } || {} }
    { panels: layout['panels'].is_a?(Hash) ? layout['panels'] : {}, hidden: hidden, canvases: hash.('customPanels'),
      popups: hash.('permanentPopups'), streams: hash.('customStreams'), cols: layout['gridCols'].to_i.clamp(12, 1000) }
  end

  # A grid's panels that show: [[their tabs, the open one first], x, y, w, h],
  # as shares of the grid.
  def self.saga_places(grid, ctx)
    cells = Array(grid).filter_map do |g|
      next unless g.is_a?(Hash) && %w[x y w h].all? { |k| g[k].is_a?(Numeric) && g[k].between?(0, 10_000) }

      panel = ctx[:panels][g['i'].to_s]
      tabs = panel.is_a?(Hash) ? Array(panel['tabIds']).map(&:to_s) - ctx[:hidden] : []
      next if tabs.empty? || !g['w'].positive? || !g['h'].positive?

      tabs = [panel['activeTabId'].to_s] | tabs if tabs.include?(panel['activeTabId'].to_s)
      [tabs, g['x'].to_f, g['y'].to_f, g['w'].to_f, g['h'].to_f]
    end
    cols = [ctx[:cols], *cells.map { |r| r[1] + r[3] }].max.to_f
    rows = [cols / 2, *cells.map { |r| r[2] + r[4] }].max.to_f
    cells.map { |tabs, x, y, w, h| [tabs, x / cols, y / rows, w / cols, h / rows] }
  end

  # The Saga window's width: a custom panel keeps how wide it was in pixels.
  def self.saga_width(places, ctx)
    found = places.filter_map do |tabs, _, _, w, _|
      px = saga_dig(ctx[:canvases], tabs[0], 'canvasWidth')
      px.is_a?(Numeric) && w >= 0.1 ? px / w : nil
    end
    found.empty? ? SAGA_W : found.max.round.clamp(SAGA_W_RANGE.min, SAGA_W_RANGE.max)
  end

  # A value some hashes down, nil where the file has something else there.
  def self.saga_dig(from, *keys) = keys.reduce(from) { |at, k| at.is_a?(Hash) ? at[k] : nil }

  # The part for a tab: its id, '?id' to stand in, or nil when there is none.
  def self.saga_part(tab, ctx)
    return SAGA_PARTS[tab] if SAGA_PARTS.key?(tab)
    return "cs_#{tab}" if ctx[:streams].key?(tab) && tab.match?(/\A\w+\z/)
    return 'bars' if tab.start_with?('vital:')
    return 'hands' if tab.start_with?('loadout:')
    return 'rt' if tab.start_with?('ring:')
    return nil unless tab.start_with?('popup:')

    SAGA_POPUPS.find { |rx, _| saga_tab_name(tab, ctx).match?(rx) }&.last
  end

  def self.saga_tab_name(tab, ctx)
    pop = ctx[:popups][tab]
    title = pop.is_a?(Hash) ? pop['title'].to_s : ''
    title.empty? ? tab.split(':').last.to_s : title[0, 40]
  end

  # The parts of some panels inside box [x, y, w, h], in pixels.
  # missing collects the names of panels nothing here stands in for.
  def self.saga_rects(places, box, ctx, missing)
    out = {}
    spare = []
    put = lambda do |tab, rect|
      part = saga_part(tab, ctx)
      if part.nil?
        missing << saga_tab_name(tab, ctx).capitalize unless SAGA_COVERED.include?(tab) || tab.start_with?('gm')
      elsif part.start_with?('?') then spare << [part[1..], rect]
      elsif out.key?(part) then nil # the first place it has
      else out[part] = rect
      end
    end
    places.each do |tabs, x, y, w, h|
      rect = [box[0] + x * box[2], box[1] + y * box[3], w * box[2], h * box[3]]
      if (canvas = ctx[:canvases][tabs[0]]).is_a?(Hash)
        saga_canvas(canvas, rect, ctx).each { |tab, r| put.(tab, r) }
      elsif tabs.include?('story')
        put.('story', rect)
      else
        saga_tabs(tabs, rect, ctx).each { |tab, r| put.(tab, r) }
      end
    end
    spare.each { |part, rect| out[part] ||= rect }
    missing.uniq!
    saga_apart(out)
  end

  # Parts that lap a little over the next one (Saga lets a custom panel's
  # pieces do so) end where it starts: here each covers what is under it.
  def self.saga_apart(rects)
    rects.each do |id, (x, y, w, h)|
      rects.each do |other, (ox, oy, ow, oh)|
        next if id == other || ox >= x + w || ox + ow <= x || oy >= y + h || oy + oh <= y

        if oy > y && y + h - oy <= h * SAGA_LAP then rects[id] = [x, y, w, h = oy - y]
        elsif ox > x && x + w - ox <= w * SAGA_LAP then rects[id] = [x, y, w = ox - x, h]
        end
      end
    end
  end

  # A panel's tabs one above the other, not as tabs here: all of them show
  # when there is room, else the open one.
  def self.saga_tabs(tabs, rect, ctx)
    known = tabs.select { |t| saga_part(t, ctx) && !saga_part(t, ctx).start_with?('?') }.uniq { |t| saga_part(t, ctx) }
    known = [tabs[0]] if known.empty?
    known = known.first([(rect[3] / 90).floor, 1].max)
    h = rect[3] / known.size
    known.each_with_index.map { |t, i| [t, [rect[0], rect[1] + i * h, rect[2], h]] }
  end

  # A custom panel's pieces, those of one part together, over its panel.
  def self.saga_canvas(canvas, rect, ctx)
    ok = ->(w) { w.is_a?(Hash) && %w[x y w h].all? { |k| w[k].is_a?(Numeric) && w[k].between?(0, 10_000) } }
    pieces = Array(canvas['widgets']).select { |w| ok.(w) }
    return [] if pieces.empty?

    by = pieces.group_by { |w| (saga_part(w['widgetId'].to_s, ctx) || w['widgetId']).to_s.delete_prefix('?') }
    cols = [20, *pieces.map { |w| w['x'] + w['w'] }].max.to_f
    rows = [1, *pieces.map { |w| w['y'] + w['h'] }].max.to_f
    by.map do |_, list|
      x, y = %w[x y].map { |k| list.map { |w| w[k] }.min }
      r = list.map { |w| w['x'] + w['w'] }.max
      b = list.map { |w| w['y'] + w['h'] }.max
      strong = list.find { |w| !saga_part(w['widgetId'].to_s, ctx).to_s.start_with?('?') } || list[0]
      [strong['widgetId'].to_s, [rect[0] + x / cols * rect[2], rect[1] + y / rows * rect[3], (r - x) / cols * rect[2], (b - y) / rows * rect[3]]]
    end
  end

  # Room Saga gave to something with no part here goes to the parts beside
  # it, each growing until it meets another part or the edge.
  def self.saga_fill(rects, size)
    rects = rects.transform_values(&:dup)
    order = rects.keys.reject { |id| L6_NATURAL.key?(id) || %w[prompt quick rt].include?(id) }
    order.each do |id|
      saga_room(rects, id, size).each do |side, far|
        x, y, w, h = rects[id]
        rects[id] = case side
                    when :up then [x, far, w, y + h - far]
                    when :down then [x, y, w, far - y]
                    when :left then [far, y, x + w - far, h]
                    else [x, y, far - x, h]
                    end
      end
    end
    rects
  end

  # How far a part can grow, one side at a time.
  def self.saga_room(rects, id, size)
    %i[up down left right].each_with_object({}) do |side, out|
      x, y, w, h = rects[id]
      over = rects.except(id).values.select do |ox, oy, ow, oh|
        if %i[up down].include?(side) then ox < x + w - 1 && ox + ow > x + 1
        else oy < y + h - 1 && oy + oh > y + 1
        end
      end
      # Lengthwise first; sideways only after, with the height it now has.
      next if %i[left right].include?(side) && !out.empty?

      case side
      when :up
        far = over.map { |r| r[1] + r[3] }.select { |v| v <= y + 1 }.max || 0
        out[side] = far if y - far > 2
      when :down
        far = over.map { |r| r[1] }.select { |v| v >= y + h - 1 }.min || size[1]
        out[side] = far if far - (y + h) > 2
      when :left
        far = over.map { |r| r[0] + r[2] }.select { |v| v <= x + 1 }.max || 0
        out[side] = far if x - far > 2
      else
        far = over.map { |r| r[0] }.select { |v| v >= x + w - 1 }.min || size[0]
        out[side] = far if far - (x + w) > 2
      end
    end
  end

  def self.saga_drawer_box(side, frac, size)
    case side
    when 'left' then [0, 0, size[0] * frac, size[1]]
    when 'right' then [size[0] * (1 - frac), 0, size[0] * frac, size[1]]
    else [0, 0, size[0], size[1] * frac]
    end
  end

  # A drawer's parts grown to fill it.
  def self.saga_spread(rects, box)
    at = rects.transform_values { |x, y, w, h| [x - box[0], y - box[1], w, h] }
    saga_fill(at, box[2, 2]).transform_values { |x, y, w, h| [x + box[0], y + box[1], w, h] }
  end

  # The other parts with a drawer open: what it covers is cut off, and a
  # part left too small to read is hidden until it closes.
  def self.saga_clear(rects, side, box)
    rects.filter_map do |id, (x, y, w, h)|
      case side
      when 'left'
        cut = [box[2] - x, 0].max
        x += cut
        w -= cut
      when 'right' then w = [w, box[0] - x].min
      else
        cut = [box[3] - y, 0].max
        y += cut
        h -= cut
      end
      min = l6_min(id)
      nat = L6_NATURAL[id]
      least = nat ? nat.map { |n| n * L6_ZOOM_RANGE[0] } : [[min[0], 90].max, min[1]]
      w < least[0] || h < least[1] ? nil : [id, [x, y, w, h]]
    end.to_h
  end

  # As settings keeps a layout: every part placed, those not in it hidden.
  def self.saga_arrangement(rects)
    out = L6_IDS.reject { |id| rects.key?(id) }.to_h { |id| [id, l6_defaults.fetch(id, [0, 0, 300, 200]).map(&:to_i) + [false]] }
    rects.each do |id, (x, y, w, h)|
      if (nat = L6_NATURAL[id]) # drawn at one shape: the largest that fits, in the middle
        z = [w / nat[0], h / nat[1]].min.clamp(*L6_ZOOM_RANGE)
        x += [(w - nat[0] * z) / 2, 0].max
        y += [(h - nat[1] * z) / 2, 0].max
        w, h = nat.map { |n| n * z }
      end
      r = [x, y, x + w, y + h].map(&:round) # edges that met still meet
      out[id] = [r[0], r[1], r[2] - r[0], r[3] - r[1], true]
    end
    out
  end

  # --- drawers -----------------------------------------------------------------
  # Saga's side drawers are layouts of their own here, named after the
  # layout they open over: a macro ({left drawer}) switches to one and back.
  DRAWER_NAMES = { 'left' => ', left drawer', 'right' => ', right drawer', 'top' => ', top drawer' }.freeze

  def self.drawer_toggle(side)
    list = [['l6', 'Custom 1']] + layout_list
    now = list.find { |k, _| k == settings['design'] }&.last.to_s
    open = DRAWER_NAMES.find { |_, words| now.include?(words) }
    base = open ? now.sub(open[1], '') : now
    # The open drawer's own key closes it; another's opens that one instead.
    to = list.find do |_, name|
      open && open[0] == side ? name == base : name != base && name.include?(DRAWER_NAMES[side]) && name.sub(DRAWER_NAMES[side], '') == base
    end
    return @macro_note = "This layout has no #{side} drawer" unless to

    settings['design'] = to[0]
    save_settings
    @l6_arrange = @l6_menu = @l6_options = false
    @l6_drag = @l6_size = @l6_frozen = nil
  end

  # Shows or hides the map in the layout in use.
  def self.map_toggle
    return unless board?(settings['design'])

    LodeMap.click('map_toggle')
  end
end
