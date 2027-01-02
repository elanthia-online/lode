# The map behind BATTLE's creatures.

module Lode
  # --- the map behind the creatures ---------------------------------------------
  # The map LodeMap keeps (its picture, your ring, the ways out of your room,
  # its notes and crosses), drawn under the creatures' side of BATTLE and
  # nowhere else of the part: it fills that side whatever its size, held on
  # your room, and everything of BATTLE is painted over it. A strip along its
  # top names it and holds MENU, FOLLOW, where clicks go, how strong it is
  # drawn and its zoom. Clicks and hovers go to the creatures, or (CLICKS: MAP)
  # to the map: a click then walks you to that room, as on MAP. The map is the
  # MAP part's own, so its menu, its zoom and FOLLOW are shared with it; the
  # part itself need not show.
  BATTLE_MAP_OPACITY = [10, 100].freeze # percent
  BATTLE_MAP_STEP = 10
  BATTLE_MAP_CLICKS = { 'creatures' => 'Clicks and hovers go to the creatures', 'map' => 'Clicks and hovers go to the map (a click walks you to that room)' }.freeze
  BATTLE_MAP_LEAST = [120, 60].freeze # the creatures' side is at least this for it
  BATTLE_MAP_MARKS = 120 # the most of the map's own marks drawn with it
  BATTLE_MAP_TIPS = 60 # and of the places on it that say something
  BATTLE_MAP_PLATE = 0.72 # how much of what is under them the plates behind the words hide
  BATTLE_MAP_MARK_LEAST = 0.45 # the map's marks are never fainter than this share of their own
  BATTLE_MAP_AREA = 'bmap_area'.freeze # the region that says where clicks are the map's

  # The part's own background, letting a little of the map through: behind the strip and the words.
  def self.battle_map_back = (Thread.current[:lode_back] || BG).merge(a: BATTLE_MAP_PLATE)

  # What goes with the map behind the creatures.
  # @param mv [Hash, nil] LodeMap's view (the model's battle_map)
  # @param box [Array] the creatures' side of the part: x, y, w, h
  # @param part [Array] the part's own w and h
  # @return [Hash, nil] under: the layers beneath everything of the part; strip: its row of buttons, over the part;
  #   tips: the map's places that say something, for when clicks are its own; high: the strip's height; plate: the color behind words
  def self.battle_map(src, bt, mv, box, part)
    set = bt[:map]
    fx, fy, fw, fh = box
    return nil unless set && mv && !bt[:whole] && fw >= BATTLE_MAP_LEAST[0] && fh >= BATTLE_MAP_LEAST[1]

    out = { under: [], tips: [], strip: shift(battle_map_strip(src, set, mv, fw), fx, fy), high: title_px, clicks: set[:clicks] == 'map',
            plate: set[:plates] ? battle_map_back : nil }
    return out unless mv[:src]

    ox, oy = mv[:offset]
    iw, ih = mv[:size]
    mx, my = mv[:focus] || [ox + (iw / 2), oy + (ih / 2)]
    # Moved off your room by the keys or a drag, as far as the map goes; on you again with each new room.
    px, py = battle_map_pan_in([mv[:src], mx, my], [[ox, iw, mx, fw], [oy, ih, my, fh]])
    dx = battle_map_fit(fx, fw, ox, iw, mx + px)
    dy = battle_map_fit(fy, fh, oy, ih, my + py)
    out[:under] << { kind: :image, src: mv[:src], x: ox + dx, y: oy + dy, w: iw, h: ih, opacity: set[:opacity] }
    tips, marks = battle_map_marks(map_layers(mv).drop(1), [dx, dy], [fx, fy + title_px, fx + fw, fy + fh], set[:opacity]).partition { |ly| ly[:kind] == :region }
    # Where the page has no room for them all, the crosses go first: the ring and the ways out are what you are here for.
    crosses, rest = marks.partition { |ly| ly[:kind] == :marker && ly[:shape] == :cross }
    rest = rest.last(BATTLE_MAP_MARKS)
    out[:under].concat(crosses.first(BATTLE_MAP_MARKS - rest.size), rest)
    out[:tips] = tips.first(BATTLE_MAP_TIPS) if out[:clicks]
    out[:under].concat(battle_map_covers([ox + dx, oy + dy, iw, ih], box, part))
    out
  end

  # How many layers that is.
  def self.battle_map_size(back) = back ? back[:under].size + back[:strip].size + back[:tips].size + 1 : 0

  # How far a map size long, lying from at, is moved for a side room long from
  # from: its middle mid in the side's middle, but never so far that the side
  # shows past the map's end; a map shorter than the side lies in its middle.
  def self.battle_map_fit(from, room, at, size, mid)
    return (from + ((room - size) / 2) - at).round if size < room

    (from + (room / 2) - mid).round.clamp(from + room - size - at, from - at)
  end

  # The map's own layers moved by by, those left that lie wholly in box (a
  # region: as much of it as does). All but the ring on your room are fainter
  # with the map, though never as faint as it.
  def self.battle_map_marks(layers, by, box, strength)
    dx, dy = by
    x1, y1, x2, y2 = box
    fade = BATTLE_MAP_MARK_LEAST + ((1 - BATTLE_MAP_MARK_LEAST) * strength.to_f.clamp(0.0, 1.0))
    faint = ->(color) { color.is_a?(Hash) && color.key?(:a) ? color.merge(a: (color[:a] * fade).round(3)) : color }
    layers.filter_map do |ly|
      if ly[:kind] == :region
        a, b = [[ly[:x1], ly[:x2]].min + dx, x1].max, [[ly[:x1], ly[:x2]].max + dx, x2].min
        c, d = [[ly[:y1], ly[:y2]].min + dy, y1].max, [[ly[:y1], ly[:y2]].max + dy, y2].min
        next b - a < 1 || d - c < 1 ? nil : ly.merge(x1: a, y1: c, x2: b, y2: d)
      end
      x = ly[:x] + dx
      y = ly[:y] + dy
      next if x < x1 || y < y1 || x + ly[:w].to_f > x2 || y + ly[:h].to_f > y2

      at = ly.merge(x: x, y: y)
      next at if ly[:kind] == :marker && ly[:shape] == :ring

      at[:color] = faint.(ly[:color]) if ly.key?(:color)
      at[:foreground] = faint.(ly[:foreground]) if ly.key?(:foreground)
      at
    end
  end

  # The part's background again over what of the map's picture (pic: x, y, w, h)
  # lies outside the creatures' side: the heading, your doll's column, your bars.
  def self.battle_map_covers(pic, box, part)
    fx, fy, fw, fh = box
    w, h = part
    px, py, pw, ph = pic
    back = Thread.current[:lode_back] || BG
    [[0, 0, w, fy], [0, fy, fx, h - fy], [fx + fw, fy, w - fx - fw, h - fy], [fx, fy + fh, fw, h - fy - fh]].filter_map do |x, y, cw, ch|
      next unless cw.positive? && ch.positive? && px < x + cw && px + pw > x && py < y + ch && py + ph > y

      { kind: :rectangle, mode: :fill, x: x, y: y, w: cw, h: ch, color: back }
    end
  end

  # The strip along the top of the map, w wide from 0, 0: x (take the map away),
  # then right to left the zoom, how strong it is drawn, where clicks go,
  # FOLLOW and MENU, and the map's name and your room in what is left. What
  # has no room is left out, the name first: BATTLE's menu has it all too.
  def self.battle_map_strip(src, set, mv, w)
    s = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: title_px, color: battle_map_back }]
    x = w - 14
    s << { kind: :rectangle, mode: :fill, x: x, y: 2, w: 12, h: 10, color: rgb(196, 72, 83, 0.55) }
    label(s, x, 2, 12, 10, 'x', VALUE, align: :center, size: 7, strong: true, fixed: true)
    s << { kind: :region, key: 'bmap_off', x1: x, y1: 0, x2: x + 12, y2: title_px, activates: true,
           label: "Take the map from behind the creatures (BATTLE's menu and SETTINGS bring it back)" }
    tool = lambda do |text, lit, key, tip, cw = fixed_chip_width(text)|
      next false if x - cw - 3 < 2

      x -= cw + 3
      chip(s, src, x, 0, cw, text, lit, key: key, tip: tip, fixed: true)
      true
    end
    # - 66% +, with its name before it where there is room.
    steps = lambda do |word, says, keys, tips|
      pw = fixed_chip_width('100%')
      next if x - ((fixed_chip_width('+') + 3) * 2) - pw - 1 < 2

      tool.('+', false, keys[1], tips[1])
      x -= pw + 1
      label(s, x, 3, pw, 9, says, CAPTION, align: :center, size: CHIP_SIZE, strong: true, fixed: true)
      s << { kind: :region, key: keys[2], x1: x, y1: 0, x2: x + pw, y2: title_px, label: tips[2] }
      tool.('-', false, keys[0], tips[0])
      ww = (text_w(word, CHIP_SIZE, strong: true) / font_scale).ceil + 3
      next if x - ww - 5 < 2

      x -= ww
      label(s, x, 3, ww, 9, word, CAPTION, size: CHIP_SIZE, strong: true, fixed: true)
      x -= 5 # (its name belongs to what follows it, not to what stands before)
    end
    if mv[:src]
      steps.('ZOOM', "#{(mv[:zoom].to_f * 100).round}%", %w[map_zoom_out map_zoom_in bmap_zoom_now],
             ['Zoom the map out', 'Zoom the map in', mv[:global] ? 'Zoom, the same for every map (MENU > Scale > Global Scale)' : 'Zoom for this map, as on MAP'])
    end
    seen = (set[:opacity].to_f * 100).round
    steps.('OPACITY', "#{seen}%", %w[bmap_less bmap_more bmap_now],
           ['The map fainter, so the creatures stand out more', 'The map stronger', "How strong the map is drawn behind the creatures: #{seen}%"])
    aim = set[:clicks] == 'map'
    tool.(aim ? 'CLICKS: MAP' : 'CLICKS: CREATURES', aim, 'bmap_clicks',
          if aim then 'Clicks and hovers here go to the map (a click walks you to that room): click for the creatures again'
          else 'Clicks and hovers here go to the creatures: click for the map (a click then walks you to that room)'
          end, fixed_chip_width('CLICKS: CREATURES'))
    tool.('FOLLOW', mv[:follow], 'map_follow',
          mv[:follow] ? 'Following you from room to room: click to stay on this map' : 'Not following you: click to follow again')
    tool.('MENU', mv[:menu_open], 'bmap_menu', 'Every map option: maps, tags, scale, notes...')
    title = ['MAP', mv[:src] ? mv[:title] : (mv[:note] || 'No map for this room'), mv[:room] ? "##{mv[:room]}" : nil, mv[:uid]].compact.join('  ')
    tw = x - 8
    if tw >= 24
      label(s, 4, 0, tw, title_px - 2, clip_w(title, tw, CAP_SIZE, strong: true), CAPTION, size: CAP_SIZE, strong: true)
      s << { kind: :region, key: 'bmap_title', x1: 4, y1: 0, x2: 4 + tw, y2: title_px, label: clip(mv[:tip], 200) } if mv[:tip]
    end
    s
  end

  # A dark plate the size of the words, behind them, while the map is under
  # BATTLE: its lines do not run through what you read. (Called before the label.)
  def self.battle_plate(l, x, y, w, h, text, align: :center, strong: false)
    color = Thread.current[:lode_plate]
    return unless color && !text.to_s.empty?

    tw = [text_w(text, BODY_SIZE, strong: strong).ceil + 6, w + 4].min
    px = { start: x - 2, end: x + w + 2 - tw }[align] || (x + ((w - tw) / 2.0))
    l << { kind: :rectangle, mode: :fill, x: px.round(1), y: y, w: tw, h: h, color: color }
  end

  # The same behind a box of them (one of the players along the top).
  def self.battle_plate_box(l, x, y, w, h)
    color = Thread.current[:lode_plate] or return

    l << { kind: :rectangle, mode: :fill, x: x - 2, y: y, w: w + 4, h: h, color: color }
  end

  # BATTLE's layers once the field is on them, where clicks are the map's: the
  # creatures' and hazards' own places (all regions from top down) make way for
  # the map's, and a region of its own says where a click is the map's.
  # @param drawn [Array] the field's layers, in the part; side: its x and w; high: the part's foot
  def self.battle_map_aimed(drawn, back, side, top, high)
    x0, wide = side
    return drawn unless back[:clicks] && high - top >= 8

    kept = drawn.reject { |ly| ly[:kind] == :region && [ly[:y1], ly[:y2]].min >= top }
    tips = back[:tips].filter_map { |ly| ly[:y2] - top < 1 ? nil : ly.merge(y1: [ly[:y1], top].max) }
    kept.concat(tips) << { kind: :region, key: BATTLE_MAP_AREA, x1: x0, y1: top, x2: x0 + wide, y2: high }
  end

  # Where the map lies in the part as it was last drawn (its layers, after any
  # move of them), for the clicks on it.
  def self.battle_map_seen(layers, mv)
    area = layers.find { |ly| ly[:kind] == :region && ly[:key] == BATTLE_MAP_AREA }
    pic = area && mv && mv[:src] && layers.find { |ly| ly[:kind] == :image && ly[:src] == mv[:src] }
    @battle_map_at = pic ? [pic[:x] - mv[:offset][0], pic[:y] - mv[:offset][1], *area.values_at(:x1, :y1, :x2, :y2)].freeze : nil
    # Its buttons too (wounds, TEND, the heading's): while a drag moves the map their presses come through the same holder.
    @battle_map_buttons = area ? layers.filter_map { |ly| ly.values_at(:key, :x1, :y1, :x2, :y2) if ly[:kind] == :region && ly[:activates] }.freeze : nil
  end

  # A click on BATTLE as the map takes one (LodeMap.surface): nil for one that is not the map's.
  def self.battle_map_point(payload)
    dx, dy, x1, y1, x2, y2 = @battle_map_at
    x = payload[:x].to_f
    y = payload[:y].to_f
    return nil unless dx && payload[:button].to_s == 'primary' && x.between?(x1, x2) && y.between?(y1, y2)

    { x: (x - dx).round, y: (y - dy).round, button: 'primary', modifiers: Array(payload[:modifiers]) }
  end

  # --- moving the map behind the creatures -------------------------------------
  # It lies with your room in the middle. Shift and an arrow move it a third of
  # the creatures' side (parts/map_window.rb has the keys), and while clicks
  # are the map's a drag moves it with the pointer. The centre key, or your
  # next room, puts it back on you.
  BATTLE_MAP_DRAG = 4 # part pixels the pointer goes before a press is a drag, not a click
  BATTLE_MAP_KEYS = { 'shift' => 1, 'meta' => 2, 'ctrl' => 4, 'alt' => 8 }.freeze # the page's bits for the keys held with a press
  BATTLE_MAP_DRAG_MS = 400 # a click this soon after a drag ended is the drag's own

  def self.battle_map_pan = @battle_map_pan || [0, 0]

  # The move in use for the map as it lies now. what: its picture and your room's
  # place on it; axes: for across and down, where the map starts, its size,
  # your place on it and the side's room.
  def self.battle_map_pan_in(what, axes)
    @battle_map_pan = nil unless @battle_map_pan_for == what
    @battle_map_pan_for = what
    # (the middle of the side never leaves the map: the same ends battle_map_fit keeps)
    @battle_map_room = axes.map { |at, size, mid, room| size < room ? [0, 0] : [at + (room / 2) - mid, at + size - (room / 2) - mid].minmax }
    @battle_map_step = axes.map { |_, _, _, room| (room / 3.0).round }
    @battle_map_pan = battle_map_pan.zip(@battle_map_room).map { |by, (low, high)| by.clamp(low, high) }
  end

  # By the keys: dx, dy of -1, 0 or 1. Nothing before the map was drawn.
  def self.battle_map_pan_step(dx, dy)
    return false unless @battle_map_room

    battle_map_pan_to(battle_map_pan[0] + (dx * @battle_map_step[0]), battle_map_pan[1] + (dy * @battle_map_step[1]))
  end

  # @return [Boolean] whether it moved
  def self.battle_map_pan_to(x, y)
    to = [x, y].zip(@battle_map_room || [[0, 0], [0, 0]]).map { |by, (low, high)| by.round.clamp(low, high) }
    return false if to == battle_map_pan

    @battle_map_pan = to
    true
  end

  def self.battle_map_pan_home = battle_map_pan_to(0, 0)

  # For the pointer: the part's place on the page and the page pixels a part pixel takes.
  def self.battle_map_geometry(place, zoom) = @battle_map_geo = [place[:x].to_f, place[:y].to_f, zoom.to_f].freeze

  # The part's pointer handlers while clicks are the map's. The same procs on
  # every render: WebUI keeps a drag going across repaints only while its
  # callbacks are unchanged.
  def self.battle_map_pointer(events)
    @battle_map_pointer = nil unless @battle_map_pointer && @battle_map_pointer[:queue].equal?(events)
    (@battle_map_pointer ||= { queue: events })[:on] ||= {
      pointer_press: proc { |ev| Lode.battle_map_press(ev.payload[:x].to_f, ev.payload[:y].to_f, ev.payload[:button], ev.payload[:state]) },
      pointer_motion: proc { |ev| events << [:battle] if Lode.battle_map_drag(ev.payload[:x].to_f, ev.payload[:y].to_f) },
      pointer_release: proc { |_ev| (click = Lode.battle_map_let_go) && events << click }
    }.freeze
  end

  # A press of the main button on the map starts what may become a drag.
  def self.battle_map_press(x, y, button, state = 0)
    gx, gy, zoom = @battle_map_geo
    _, _, x1, y1, x2, y2 = @battle_map_at
    @battle_map_held = nil
    return unless zoom&.positive? && x1 && button.to_i == 1 # (the main button)

    lx = (x - gx) / zoom
    ly = (y - gy) / zoom
    # (the one drawn last lies on top)
    on = (@battle_map_buttons || []).reverse_each.find { |_, ax, ay, bx, by| lx.between?(*[ax, bx].minmax) && ly.between?(*[ay, by].minmax) }
    return @battle_map_held = { x: x, y: y, zoom: zoom, moved: false, button: on[0] } if on

    keys = BATTLE_MAP_KEYS.select { |_, bit| state.to_i.anybits?(bit) }.keys
    @battle_map_held = { x: x, y: y, zoom: zoom, from: battle_map_pan, moved: false, at: [lx, ly], keys: keys } if lx.between?(x1, x2) && ly.between?(y1, y2)
  end

  # The pointer moved with the button down: the map goes with it.
  # @return [Boolean] whether the map moved
  def self.battle_map_drag(x, y)
    held = @battle_map_held or return false
    dx = (x - held[:x]) / held[:zoom]
    dy = (y - held[:y]) / held[:zoom]
    held[:moved] ||= dx.abs >= BATTLE_MAP_DRAG || dy.abs >= BATTLE_MAP_DRAG
    held[:moved] && !held[:button] && battle_map_pan_to(held[:from][0] - dx, held[:from][1] - dy)
  end

  # The button is up. The page keeps the pointer from the press on, so the canvas hears no click
  # of its own: a press that went nowhere is the click, and comes back as the map takes one.
  # @return [Array, nil] that click as the main loop takes it (the map's, or a button's), nil after a drag
  def self.battle_map_let_go
    held = @battle_map_held
    @battle_map_held = nil
    return nil unless held
    if held[:moved]
      @battle_map_dragged = battle_now unless held[:button]
      return nil
    end
    return [:region, held[:button].to_s] if held[:button]

    @battle_map_clicked = battle_now
    at = battle_map_point({ x: held[:at][0], y: held[:at][1], button: 'primary', modifiers: held[:keys] })
    at && [:map, :surface, at]
  end

  # Whether the canvas's own click is one the release has sent already.
  def self.battle_map_clicked? = !@battle_map_clicked.nil? && battle_now - @battle_map_clicked < BATTLE_MAP_DRAG_MS

  # Whether the click that just came is the end of a drag, not a walk to that room.
  def self.battle_map_dragged? = !@battle_map_dragged.nil? && battle_now - @battle_map_dragged < BATTLE_MAP_DRAG_MS

  # What BATTLE's canvas reports through while clicks are the map's.
  def self.battle_map_procs(events)
    @battle_map_procs = nil unless @battle_map_procs && @battle_map_procs[:queue].equal?(events)
    @battle_map_procs ||= {
      queue: events,
      surface_activate: proc { |ev| !battle_map_dragged? && !battle_map_clicked? && (at = battle_map_point(ev.payload)) && events << [:map, :surface, at] },
      zoom: proc { |ev| events << [:map, :zoom, ev.payload[:direction].to_s] }
    }
  end
end
