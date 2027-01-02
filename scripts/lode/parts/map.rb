# The map part and its menu.

module Lode
  # --- the map (L6) ----------------------------------------------------------
  # The ;map window as one of L6's parts; LodeMap (below the runtime
  # marker) keeps its state and m[:map] carries what to draw. A strip along
  # the top names the map and your room and holds MENU, FOLLOW, the zoom and
  # x (hide). Under it the map scrolls in a box of its own: drag to pan,
  # Ctrl+wheel to zoom, click a room to walk there, Shift+click to show it,
  # Ctrl+click for the map coordinates, right-click (or MENU) for the rest.
  # The grip in its corner sizes it at any time, not only while arranging.
  # DETACH opens it in a window of its own (parts/map_window.rb).
  MAP_GRIP = 12 # the size grip in the map's corner, board pixels
  MAP_RING = rgb(255, 0, 0, 0.8) # ;map's red ring on your room
  MAP_COMPASS = rgb(255, 58, 58) # the rooms your compass moves lead to: the ring's red, sharp on a dimmed map
  MAP_TAG = rgb(0, 0, 255, 0.8) # blue crosses: rooms with the chosen tag
  MAP_LOCATION = rgb(0, 255, 0, 0.8) # green crosses: rooms in the chosen location
  MAP_MATE = rgb(70, 200, 255) # your other characters
  MAP_MATE_BACK = rgb(10, 12, 16, 0.85)
  MAP_MATE_LOST = rgb(255, 150, 40) # one that is apart from the group
  MAP_APART = rgb(150, 22, 30, 0.94) # the warning over the map
  MAP_APART_MOST = 4 # lines of it
  MAP_TRACK_CHIPS = [['GROUP', 'map_group'], ['TRACK', 'map_track']].freeze # right to left
  MAP_TRACK_TITLE = 90 # while it is off, they leave the map's name this much (its menu has them too)
  MAP_EXIT_BACK = rgb(10, 12, 16, 0.9)
  MAP_EXIT_TEXT = rgb(236, 235, 231) # a way off this map: no room here to match
  # One for each way out of your room: its words, its dots and the room it
  # leads to. No red: that is the ring round you.
  MAP_EXIT_COLORS = [rgb(255, 176, 46), rgb(53, 214, 200), rgb(255, 134, 211), rgb(111, 224, 111), rgb(96, 170, 255),
                     rgb(255, 238, 100), rgb(181, 139, 255), rgb(190, 150, 110)].freeze
  MAP_START = [400, 300].freeze # the part's size when it first appears, as ;map's window
  MAP_MIN_SPOT = [240, 180].freeze # the smallest free space it is put in

  # Where a new part of up to want_w x want_h fits among rects without
  # covering any of them: the largest such space on the board (top left
  # first on a tie), else to the right of everything.
  # @param rects [Hash{String => Array}] [x, y, w, h] per part, board pixels
  # @return [Array(Integer, Integer, Integer, Integer)]
  def self.l6_free_spot(rects, want_w, want_h)
    boxes = rects.values
    bw = [boxes.map { |x, _, w, _| x + w }.max.to_i, L6_MIN_W].max
    bh = [boxes.map { |_, y, _, h| y + h }.max.to_i, want_h].max
    xs = ([0] + boxes.map { |x, _, w, _| x + w + 2 }).uniq.select { |x| x < bw }.sort
    ys = ([0] + boxes.map { |_, y, _, h| y + h + 2 }).uniq.select { |y| y < bh }.sort
    bottoms = (boxes.map { |_, y, _, _| y - 2 } + [bh]).uniq.sort
    best = nil
    xs.each do |x|
      ys.each do |y|
        bottoms.each do |b|
          next if b - y < MAP_MIN_SPOT[1]

          right = bw
          clear = boxes.all? do |rx, ry, rw, rh|
            next true if ry + rh <= y || ry >= b || rx + rw <= x # above, below or left of it

            next false if rx <= x # covers x itself

            right = [right, rx - 2].min
            true
          end
          next unless clear && right - x >= MAP_MIN_SPOT[0]

          w = [right - x, want_w].min
          h = [b - y, want_h].min
          score = [w * h, -y, -x]
          best = [score, [x, y, w, h]] if best.nil? || (score <=> best[0]) == 1
        end
      end
    end
    best ? best[1] : [bw + 2, 0, want_w, want_h]
  end

  # The strip along the map's top: x, then + zoom - right to left, FOLLOW,
  # MENU, and the title (map name, room) in what is left.
  def self.map_header_layers(l, src, mv, w)
    mv ||= {}
    x = w - 14
    l << { kind: :rectangle, mode: :fill, x: x, y: 2, w: 12, h: 10, color: rgb(196, 72, 83, 0.55) }
    label(l, x, 2, 12, 10, 'x', VALUE, align: :center, size: 7, strong: true, fixed: true)
    l << { kind: :region, key: 'map_close', x1: x, y1: 0, x2: x + 12, y2: title_px, activates: true,
           label: 'Hide the map (MAP in the toolbar, or ;map, brings it back)' }
    tool = lambda do |text, lit, key, tip|
      cw = fixed_chip_width(text)
      x -= cw + 3
      chip(l, src, x, 0, cw, text, lit, key: key, tip: tip, fixed: true)
    end
    if mv[:src]
      tool.('+', false, 'map_zoom_in', 'Zoom in (or Ctrl+wheel over the map)')
      pw = fixed_chip_width('200%')
      x -= pw + 1
      label(l, x, 3, pw, 9, "#{(mv[:zoom].to_f * 100).round}%", CAPTION, align: :center, size: CHIP_SIZE, strong: true, fixed: true)
      l << { kind: :region, key: 'map_zoom_now', x1: x, y1: 0, x2: x + pw, y2: title_px,
             label: mv[:global] ? 'Zoom, the same for every map (Scale > Global Scale)' : 'Zoom for this map' }
      tool.('-', false, 'map_zoom_out', 'Zoom out (or Ctrl+wheel over the map)')
    end
    tool.('FOLLOW', mv[:follow], 'map_follow',
          mv[:follow] ? 'Following you from room to room: click to stay on this map' : 'Not following you: click to follow again')
    tool.('MENU', mv[:menu_open], 'map_menu', 'Every map option: maps, tags, scale, notes... (or right-click the map)')
    tool.(mv[:detached] ? 'ATTACH' : 'DETACH', false, 'map_detach',
          mv[:detached] ? 'Put the map back in the LODE window' : 'Open the map in a window of its own')
    least = %w[track group].include?(mv[:track]) ? 2 : MAP_TRACK_TITLE + MAP_TRACK_CHIPS.sum { |text, _| fixed_chip_width(text) + 3 }
    map_track_chips(mv[:track]) { |text, lit, key, tip| tool.(text, lit, key, tip) if x - fixed_chip_width(text) - 3 >= 2 } if x >= least
    title = ['MAP', mv[:title], mv[:room] ? "##{mv[:room]}" : nil, mv[:uid], mv[:fix] ? 'FIX MODE' : nil].compact.join('  ')
    tw = [x - 8, 1].max
    label(l, 4, 0, tw, title_px - 2, clip_w(title, tw, CAP_SIZE, strong: true), mv[:fix] ? GOLD : CAPTION, size: CAP_SIZE, strong: true)
    hairline(l, 4, title_px - 2, w - 8)
    l << { kind: :region, key: 'map_title', x1: 4, y1: 0, x2: 4 + tw, y2: title_px, label: clip(mv[:tip], 200) } if mv[:tip]
  end

  # TRACK and GROUP, for the strip over the map and BATTLE's.
  def self.map_track_chips(mode)
    mode ||= 'off'
    tips = { 'map_track' => mode == 'off' ? 'Show all your characters on this computer on the map' : 'Your characters are on the map, each by name: click to stop (for all of them)',
             'map_group' => if mode == 'group' then 'Keeping your group together: click to only show them (for all of them)'
                            else 'Keep your group together: who is left behind stops its scripts, walks back to the leader and joins again'
                            end }
    MAP_TRACK_CHIPS.each { |text, key| yield text, key == 'map_group' ? mode == 'group' : %w[track group].include?(mode), key, tips[key] }
  end

  # Who is apart from your group, w wide from 0, 0 and no more than room high: nil when nobody is.
  # @return [Array, nil] the layers and how high they are
  def self.map_apart(apart, w, room)
    return nil unless apart && w >= 60

    lost = apart[:lost] || []
    lines = lost.any? ? ['YOUR GROUP IS SEPARATED', *lost] : apart[:quiet].to_a
    return nil if lines.empty?

    most = [(room - 4) / row_px, MAP_APART_MOST].min.floor.clamp(1, MAP_APART_MOST)
    lines = most == 1 ? lines.first(1) : [*lines.first(most - 1), "and #{lines.size - most + 1} more"] if lines.size > most
    high = [(lines.size * row_px) + 4, [room, 1].max].min
    l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: high, color: lost.any? ? MAP_APART : MAP_EXIT_BACK }]
    lines.each_with_index do |words, i|
      head = lost.any? && i.zero?
      label(l, 4, 2 + (i * row_px), w - 8, row_px, clip_w(words, w - 8, BODY_SIZE, strong: head), lost.any? ? MAP_EXIT_TEXT : CAPTION, align: :center, size: BODY_SIZE, strong: head)
    end
    [l, high]
  end

  # The map canvas: the image, links to other maps, tag and location
  # crosses, note pins (hover for the note), the commands out of your room
  # in the colours of the rooms they lead to (hover another room for its own)
  # and the ring on your room.
  def self.map_layers(mv)
    ox, oy = mv[:offset]
    iw, ih = mv[:size]
    l = [{ kind: :image, src: mv[:src], x: ox, y: oy, w: iw, h: ih, opacity: mv[:opacity].to_f.clamp(0.1, 1.0) }]
    (mv[:links] || []).each_with_index do |(x1, y1, x2, y2, tip), i|
      l << { kind: :region, key: "map_link_#{i}", x1: x1, y1: y1, x2: x2, y2: y2, label: tip }
    end
    exits = mv[:exits] || {}
    (exits[:tips] || []).each_with_index { |(x1, y1, x2, y2, words), i| l << { kind: :region, key: "map_exit_#{i}", x1: x1, y1: y1, x2: x2, y2: y2, label: words } }
    (exits[:dots] || []).each { |x, y, c| l << { kind: :rectangle, mode: :fill, x: x, y: y, w: 3, h: 3, color: c ? MAP_EXIT_COLORS[c] : MAP_EXIT_TEXT } }
    (exits[:compass] || []).each { |x, y, w, h, number| map_exit_room(l, x, y, w, h, MAP_COMPASS, number, mv[:zoom].to_f) }
    (exits[:rooms] || []).each { |x, y, w, h, c, number| map_exit_room(l, x, y, w, h, MAP_EXIT_COLORS[c], number, mv[:zoom].to_f) }
    { tags: MAP_TAG, locations: MAP_LOCATION }.each do |k, color|
      (mv[k] || []).each { |x, y, w, h| l << { kind: :marker, shape: :cross, x: x, y: y, w: w, h: h, line_width: 2, color: color } }
    end
    (mv[:notes] || []).each_with_index do |(x, y, w, h, text), i|
      l << { kind: :region, key: "map_note_#{i}", x1: x, y1: y, x2: x + w, y2: y + h, label: text }
      l << { kind: :label, x: [x + w - 10, 0].max, y: [y - 12, 0].max, w: 24, h: 24, text: U8[0x2691], font_unit: :px, font_size: 18,
             align: :center }
    end
    if (mk = mv[:marker])
      x, y, w, h, lw = mk
      l << { kind: :marker, shape: :ring, x: x, y: y, w: w, h: h, line_width: lw, color: MAP_RING }
    end
    (mv[:mates] || []).each_with_index do |one, i|
      color = one[:lost] ? MAP_MATE_LOST : MAP_MATE
      x, y, w, h = one[:ring]
      l << { kind: :marker, shape: :ring, x: x, y: y, w: w, h: h, line_width: 3, color: color } if x
      x, y, w, h = one[:plate]
      l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: MAP_MATE_BACK }
      label(l, x, y, w, h, one[:names], color, align: :center, size: LodeMap::MATE_TEXT, strong: true, fixed: true)
      l << { kind: :region, key: "map_mate_#{i}", x1: x, y1: y, x2: x + w, y2: y + h, label: one[:tip] } if one[:tip]
    end
    (exits[:labels] || []).each do |x, y, w, h, words, c|
      l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: MAP_EXIT_BACK }
      label(l, x, y, w, h, words, c ? MAP_EXIT_COLORS[c] : MAP_EXIT_TEXT, align: :center, size: exits[:size], strong: true, fixed: true)
    end
    trim(l)
  end

  # A room one of your exits leads to: filled in its colour (no frame round it: the room
  # itself is lit), and the number printed on it (a shop's) written again.
  def self.map_exit_room(l, x, y, w, h, color, number, zoom)
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: w, h: h, color: color }
    size = 13 * zoom
    label(l, x, y, w, h, number.to_s, MAP_EXIT_BACK, align: :center, size: size, strong: true, fixed: true) if number && size >= 6
  end

  # The handlers the map's canvas and box report through.
  def self.map_procs(events)
    @map_procs = nil unless @map_procs && @map_procs[:queue].equal?(events)
    @map_procs ||= {
      queue: events,
      surface: proc { |ev| events << [:map, :surface, ev.payload] },
      zoom: proc { |ev| events << [:map, :zoom, ev.payload[:direction].to_s] },
      scrolled: proc { |ev| Lode.map_scrolled(ev.payload, ev.viewer_id, ev.component&.cid) },
      dismiss: proc { events << [:map, :menu_closed] },
      cancel: proc { events << [:map, :dialog_cancel] },
      delete: proc { events << [:map, :note_delete] }
    }
  end

  # Where the box was last asked to scroll, and when the player last moved
  # it themselves (Keep Centered leaves the view alone for 2 seconds after).
  # Also notes which viewers show the box, for map_push.
  def self.map_scrolled(payload, viewer = nil, cid = nil)
    if viewer && cid
      @map_viewers_lock.synchronize do
        seen = @map_viewers[viewer.to_s]
        # A new viewer, or the box under a new id: send it the request again.
        @map_viewers[viewer.to_s] = [cid.to_s, seen && seen[0] == cid.to_s ? seen[1] : nil]
      end
    end
    want = @map_requested
    @map_at = [payload[:position_x].to_i, payload[:position].to_i]
    at = [payload[:position_x].to_i, payload[:position].to_i]
    return if want && (at[0] - want[0]).abs <= 3 && (at[1] - want[1]).abs <= 3

    @map_user_scroll = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  def self.map_user_scroll_at = @map_user_scroll

  # Where a step of the keyboard takes the middle of the map's box, a third of
  # the box each: [x, y] of the canvas, or nil before the box was drawn.
  def self.map_step(dx, dy)
    bw, bh, cw, ch = @map_box
    return nil unless bw

    x, y = @map_at || @map_requested || [0, 0]
    x = (x + (dx * bw / 3.0)).round.clamp(0, [cw - bw, 0].max)
    y = (y + (dy * bh / 3.0)).round.clamp(0, [ch - bh, 0].max)
    @map_at = [x, y]
    @map_user_scroll = Process.clock_gettime(Process::CLOCK_MONOTONIC) # Keep Centered waits, as after a drag
    [x + (bw / 2.0), y + (bh / 2.0)]
  end

  @map_viewers = {}
  @map_viewers_lock = Mutex.new
  @map_push_req = @map_requested = nil

  # Sends the newest request to centre the map to each viewer. A scroll box's
  # position is the viewer's own state: Lich takes it from the page only the
  # first time it sees the box, so later requests must be set per viewer.
  def self.map_push(page)
    want = @map_push_req
    return unless want

    jobs = @map_viewers_lock.synchronize { @map_viewers.reject { |_v, (_cid, sent)| sent == want[2] }.to_a }
    jobs.each do |viewer, (cid, _sent)|
      { scroll_position: want[0], scroll_position_x: want[1], scroll_revision: want[2], scroll_revision_x: want[2] }.each do |k, v|
        page.set(cid, k, v, viewer: viewer)
      end
      @map_viewers_lock.synchronize { @map_viewers[viewer][1] = want[2] if @map_viewers[viewer]&.first == cid }
    rescue StandardError => e
      # Gone: forget it. Not drawn yet (or under a new id): try again next pass.
      if e.message.include?('not attached')
        @map_viewers_lock.synchronize { @map_viewers.delete(viewer) }
      end
    end
  end

  # The map's box, canvas, dialog and corner grip, in page pixels, under its
  # strip. @return [String, nil] the dialog's text box, to take the focus
  # top: where the board starts, board pixels; grip: nil in the map's own window, which its edges size.
  def self.map_window(b, events, mv, x, y, w, h, scale, bg, grip, top: Lode.l6_top)
    mv ||= {}
    pr = map_procs(events)
    bw = [(w * scale).round, 1].max
    bh = [((h - title_px) * scale).round, 1].max
    px = (x * scale).round
    py = ((top + y + title_px) * scale).round
    if mv[:src]
      cw, ch = mv[:canvas]
      @map_box = [bw, bh, cw, ch].freeze
      box = { key: 'l6map', placement: { x: px, y: py }, width: bw, height: bh, scrollbars: !mv[:hide_scrollbars],
              on: { scrolled: pr[:scrolled] } }
      if (c = mv[:center])
        sx = (c[0] - bw / 2.0).round.clamp(0, [cw - bw, 0].max)
        sy = (c[1] - bh / 2.0).round.clamp(0, [ch - bh, 0].max)
        box.merge!(scroll_position: sy, scroll_position_x: sx, scroll_revision: c[2], scroll_revision_x: c[2])
        @map_requested = @map_at = [sx, sy]
        @map_push_req = [sy, sx, c[2]].freeze
      end
      canvas = { key: 'l6map_canvas', width: cw, height: ch, scale: 1.0, clip_layers: true, layers: map_layers(mv),
                 surface_events: true, context_menu: mv[:menu_key], on: { surface_activate: pr[:surface], zoom: pr[:zoom] } }.compact
      b.instance_exec { scroll(**box) { composite(**canvas) } }
    else
      # No map to show: say why; right-click or MENU still picks one.
      nw = [(bw / scale).floor, 1].max
      nh = [(bh / scale).floor, 1].max
      l = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: nw, h: nh, color: bg }]
      label(l, 6, 4, nw - 12, row_px * 2, mv[:note] || 'No map for this room', CAPTION, size: BODY_SIZE)
      hint = 'Right-click here or click MENU to pick a map.'
      small = font_scale > 1 ? [(nw - 12) / [text_w(hint, BODY_SIZE), 1].max, 1.0].min : 1.0 # larger text: the whole hint, however wide the box
      label(l, 6, 4 + row_px * 2, nw - 12, row_px, hint, CAPTION, size: BODY_SIZE * small)
      b.instance_exec do
        composite(key: 'l6map_none', placement: { x: px, y: py }, width: nw, height: nh, scale: scale, clip_layers: true, layers: l,
                  surface_events: true, on: { surface_activate: pr[:surface] }, **{ context_menu: mv[:menu_key] }.compact)
      end
    end
    if (apart, high = map_apart(mv[:apart], w, h - title_px))
      # Over the box, so it stays while the map scrolls; clicks go through to the map.
      b.instance_exec { composite(key: 'l6map_apart', placement: { x: px, y: py, pass_through: true }, width: w, height: high, scale: scale, clip_layers: true, layers: apart) }
    end
    corner = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: MAP_GRIP, h: MAP_GRIP, color: rgb(12, 14, 18, 0.7) },
              { kind: :rectangle, mode: :fill, x: 8, y: 2, w: 2, h: 8, color: GOLD },
              { kind: :rectangle, mode: :fill, x: 2, y: 8, w: 8, h: 2, color: GOLD },
              { kind: :region, key: 'map_grip', x1: 0, y1: 0, x2: MAP_GRIP, y2: MAP_GRIP, label: 'Drag to make the map bigger or smaller' }]
    b.instance_exec do
      next unless grip

      overlay(key: 'l6g_map', placement: { x: ((x + w - MAP_GRIP) * scale).round, y: ((top + y + h - MAP_GRIP) * scale).round },
              pointer_events: true, pointer_tracking: true, on: grip) do
        composite(key: 'l6gc_map', width: MAP_GRIP, height: MAP_GRIP, scale: scale, layers: corner)
      end
    end
    map_dialog(b, mv[:dialog], pr, events, px + 4, py + 4, [[bw - 8, 200].max, 460].min)
  end

  # Find room, or a room's note, over the top of the map.
  # @return [String, nil] the cid of its text box
  def self.map_dialog(b, d, pr, events, px, py, width)
    return nil unless d

    cid = nil
    b.instance_exec do
      group(key: 'l6map_dialog', placement: { x: px, y: py }, width: width, padding: 6, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        if d[:kind] == :find
          text(key: 'find_title', content: d[:error] || 'Find a room: its number, u and its unique number, or words from its title',
               tone: d[:error] ? :caution : :neutral)
          stack(key: 'find_row', orientation: :horizontal, gap: 4) do
            q = nil
            go = proc { |ev| events << [:map, :find, ev.submission[q.cid].to_s] }
            q = text_input(key: "find_q#{d[:rev]}", a11y_label: 'Find a room', value: d[:text].to_s, placeholder: '1234, u7120025 or town square',
                           max_length: 200, width: [width - 170, 80].max, on: { submit: go })
            submit(q, [q])
            button(key: 'find_go', label: 'Find', variant: :primary, submit: [q], on: { activate: go })
            button(key: 'find_cancel', label: 'Cancel', on: { activate: pr[:cancel] })
            cid = q.cid
          end
        else
          text(key: 'note_title', content: "Note for room #{d[:room]}#{d[:title] ? " - #{d[:title]}" : ''}")
          t = textarea(key: "note_t#{d[:rev]}", a11y_label: 'Note for this room', value: d[:text].to_s, rows: 4, max_length: 4000)
          cid = t.cid
          stack(key: 'note_row', orientation: :horizontal, gap: 4) do
            button(key: 'note_save', label: 'Save', variant: :primary, submit: [t],
                   on: { activate: proc { |ev| events << [:map, :note_save, ev.submission[t.cid].to_s] } })
            button(key: 'note_delete', label: 'Delete note', variant: :danger, confirm: 'Delete this note?', on: { activate: pr[:delete] }) if d[:exists]
            button(key: 'note_cancel', label: 'Cancel', on: { activate: pr[:cancel] })
          end
        end
      end
    end
    cid
  end

  # The map's menu: what ;map's right-click menu has, grouped by what it is
  # for. Maps, Tags and Locations fill in only while the menu is open (they
  # run to hundreds of entries). pos opens it there (MENU was clicked).
  def self.map_menu(b, events, mv, pos, tabbed: false)
    mn = mv[:menu] || {}
    pr = map_procs(events)
    act = ->(*a) { proc { events << [:map, :menu, *a] } }
    props = { key: mv[:menu_key], menu: :context, on: { dismiss: pr[:dismiss] } }
    props.merge!(open: true, popup_position: pos) if mv[:menu_open] && pos
    file = mv[:file]
    to_settings = Lode.part_settings_proc(events, 'map')
    b.instance_exec do
      check = ->(key, text, on, *a) { button(key: key, label: text, indicator: :check, checked: on ? true : false, on: { activate: act.(*a) }) }
      pick = ->(key, text, on, *a) { button(key: key, label: text, indicator: :radio, checked: on ? true : false, on: { activate: act.(*a) }) }
      waiting = ->(text) { button(key: 'wait', label: text, disabled: true) }
      list = lambda do |entries|
        entries.each_with_index { |(name, f), j| pick.("m#{j}", name, f == file, :map, f) }
      end
      group(**props) do
        check.('follow', 'Follow', mv[:follow], :follow)
        check.('centered', 'Keep Centered', mn[:keep_centered], :keep_centered)
        button(key: 'find', label: 'Find room...', on: { activate: act.(:find) })
        divider(key: 'd1')
        group(key: 'maps', menu: :submenu, label: 'Maps') do
          maps = mn[:maps]
          if maps.nil?
            waiting.(mn[:full] ? 'Reading the map list...' : '...')
          else
            maps[:categories].each_with_index do |(cat, entries), i|
              group(key: "c#{i}", menu: :submenu, label: cat) { list.(entries) }
            end
            divider(key: 'd_all')
            group(key: 'all', menu: :submenu, label: 'All Maps') { list.(maps[:all]) }
            unless maps[:uncategorized].empty?
              divider(key: 'd_unc')
              group(key: 'unc', menu: :submenu, label: 'Uncategorized Maps') { list.(maps[:uncategorized]) }
            end
          end
        end
        { 'tags'      => ['Tags', :tag, mn[:tags], mn[:active_tag], 'Clear Tag Markers'],
          'locations' => ['Locations', :location, mn[:locations], mn[:active_location], 'Clear Location Markers'] }.each do |key, (title, kind, names, active, clear)|
          group(key: key, menu: :submenu, label: title) do
            if !file
              waiting.('(No map loaded)')
            elsif names.nil?
              waiting.('...')
            elsif names.empty?
              waiting.("(No #{title.downcase} on this map)")
            else
              button(key: 'clear', label: clear, disabled: active.nil?, on: { activate: act.(kind, nil) })
              divider(key: 'd')
              names.each_with_index { |name, j| pick.("t#{j}", name, name == active, kind, name) }
            end
          end
        end
        divider(key: 'd2')
        group(key: 'scale', menu: :submenu, label: 'Scale') do
          check.('global', 'Global Scale', mn[:global], :global_scale)
          divider(key: 'd')
          Lode::MAP_SCALES.each_with_index do |v, j|
            pick.("s#{j}", "#{(v * 100).to_i}%", (mn[:scale].to_f - v).abs < 0.001, :scale, v)
          end
        end
        group(key: 'opacity', menu: :submenu, label: 'Opacity') do
          Lode::MAP_OPACITIES.each_with_index do |v, j|
            pick.("o#{j}", "#{(v * 100).round}%", (mn[:opacity].to_f - v).abs < 0.001, :opacity, v)
          end
        end
        group(key: 'exit_labels', menu: :submenu, label: 'Exit labels (go, climb...)') do
          if mn[:exit_choice]
            { 'room' => 'The room you are in', 'all' => 'Every room', 'none' => 'None' }.each do |v, words|
              pick.("e_#{v}", words, mn[:exit_labels] == v, :exit_labels, v)
            end
          else
            waiting.('(printed on this map)')
          end
        end
        group(key: 'track', menu: :submenu, label: 'My characters on this computer') do
          Lode::TRACK_MODES.each { |v, words| pick.("k_#{v}", words, mn[:track] == v, :track, v) }
          divider(key: 'd')
          button(key: 'k_call', label: 'Bring my group to its leader now', on: { activate: act.(:track_call) })
        end
        check.('compass', 'Compass: the rooms north, south, east... of you, in red', mn[:compass], :compass)
        check.('dark', 'Dark Mode', mn[:dark], :dark)
        check.('expanded', 'Expanded Canvas', mn[:expanded], :expanded)
        check.('scrollbars', 'Hide Scrollbars', mv[:hide_scrollbars], :scrollbars)
        check.('show_uid', "The room's unique number (u...) in the heading", mv[:show_uid], :show_uid)
        check.('shift_keys', 'Shift+arrows move the map, Shift+Home (or Shift+C while not typing) is back on you', mv[:shift_keys], :shift_keys)
        check.('dynamic', 'Dynamic Indicator Size', mn[:dynamic], :dynamic)
        check.('detached', 'In its own window', mv[:detached], :detached)
        check.('on_top', mv[:detached] ? 'Keep the map window on top' : 'Keep window on top', mn[:on_top], :on_top)
        Lode.tab_menu_entries(self, events, 'map', tabbed) unless mv[:detached]
        divider(key: 'd3')
        if mn[:note_room]
          button(key: 'note', label: "#{mn[:note_exists] ? 'Edit' : 'Add'} Note (room #{mn[:note_room]})...", on: { activate: act.(:note) })
        else
          button(key: 'note', label: 'Add/Edit Note (right-click a room)', disabled: true)
        end
        divider(key: 'd4')
        group(key: 'advanced', menu: :submenu, label: 'Advanced') do
          check.('fix', 'Fix coordinates (Ctrl+Shift+click two corners)', mv[:fix], :fix)
          check.('diag', 'Click diagnostics', mn[:diag], :diag)
          divider(key: 'd')
          button(key: 'reset', label: 'Reset map settings', confirm: 'Put every map setting back to its default?', on: { activate: act.(:reset) })
        end
        divider(key: 'd5')
        button(key: 'settings', label: Lode.part_settings_label('map'), on: { activate: to_settings })
        button(key: 'hide', label: Lode::HIDE_PART, on: { activate: act.(:hide) })
      end
    end
  end

  MAP_SCALES = [0.10, 0.25, 0.33, 0.50, 0.66, 0.75, 0.90, 1.0, 1.10, 1.25, 1.33, 1.50, 1.66, 1.75, 1.90, 2.0].freeze # ;map's Scale menu
  MAP_OPACITIES = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0].freeze
end
