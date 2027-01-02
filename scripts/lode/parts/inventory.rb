# The inventory part: containers, and items dragged between them.

module Lode
  # --- inventory (L6): containers, and items dragged between them -------------
  # What you wear and hold that holds things: one of Lich's Inventory snapshots
  # (the game's inventory feed, which a session started as LODE or Saga
  # has), kept up from the game's own lines after that (InvLive). Click a container to open or shut its list. With SETTINGS >
  # Inventory's drag option on, an item is dragged onto a container, or onto
  # an empty hand.
  #
  # A move never puts an item on the ground. The only commands it sends are
  # "_drag #item RIGHT|LEFT" (take it into an empty hand, as Saga does) and
  # "put #item in #container", and only for a container you wear or hold that
  # is open, in a snapshot asked for just before. Let go anywhere else and
  # nothing is sent; refused by the game, the item stays in your hand.
  INV_START = [260, 300].freeze # its size when first shown
  INV_INDENT = 10 # pixels a container's contents sit right of it
  INV_WAIT = 3 # seconds the game is given to answer each step of a move
  INV_REFRESH = 3 # seconds between inventory requests
  INV_PROBE = 30 # seconds between requests while the game has sent none
  INV_STILL = 2 # seconds nothing has moved before LODE asks by itself
  INV_QUIET = 10 # the same, for what something just put on holds
  INV_SLOP = 4 # page pixels the pointer moves before a press is a drag
  INV_DEPTH = 8 # containers inside containers that are listed
  INV_MINE = %w[worn righthand lefthand].freeze
  INV_ID = /\A-?\d+\z/.freeze

  def self.inv_feed = defined?(Lich::Common::Inventory) ? Lich::Common::Inventory : nil
  def self.inv_live = (@inv_live ||= InvLive.new)
  def self.inv_open = (@inv_open ||= {})
  def self.item_drag? = settings['item-drag'] == true

  # Whether the list starts with your hands. Off, it is what you wear and what is in it;
  # a container you hold is still listed, and the hands part shows what you hold.
  INV_HANDS_NAME = 'Your hands at the top (RIGHT and LEFT)'
  def self.inventory_hands? = settings['inventory-hands'] != false

  # Where an item can be let go, in words.
  def self.inv_places = inventory_hands? ? 'a container or an empty hand' : 'a container'

  def self.inventory_hands_set(on)
    settings['inventory-hands'] = on ? true : false
    save_settings
  end

  def self.inv_name(item) = item.name.to_s.sub(/\A(?:an?|some|the)\s+/i, '')

  # What each hand holds, live: { 'right' => { id:, name: } or nil, 'left' => ... }.
  def self.inv_hands
    %w[right left].to_h do |side|
      obj = side == 'right' ? GameObj.right_hand : GameObj.left_hand
      id = obj&.id.to_s
      name = obj&.name.to_s
      noun = obj.respond_to?(:noun) ? obj.noun.to_s : ''
      [side, id.empty? || name.empty? || name == 'Empty' ? nil : { id: id, name: name.sub(/\A(?:an?|some|the)\s+/i, ''), noun: noun }]
    end
  end

  # A line under the title for a few seconds: what a move did, or why not.
  def self.inv_say(text, seconds = 8)
    @inv_note = text.to_s.empty? ? nil : [text.to_s, l6_now + seconds]
  end

  def self.inv_note
    text, till = @inv_note
    text && l6_now < till ? text : nil
  end

  # What you carry now; nil until a snapshot has been read this session.
  # @return [InvLive::View, nil]
  def self.inv_view(inv) = inv&.current ? inv_live.view : nil

  # Asks the game for a snapshot, one request at a time. A snapshot is one
  # look, not something to follow what you carry with (InvLive does that from
  # the lines the game sends anyway), and one that is asked for while a script
  # empties a box can put what it took back in Lich's list of the box. So
  # only: for the first look, for REFRESH and the inventory manager (force),
  # after INVENTORY QUANTITY, and once when you put on something the game has
  # not said the contents of or a shop buys what is in a container. All but
  # force wait for a moment nothing moves.
  def self.inv_refresh(inv, force: false)
    return if @inv_thread&.alive? || inv_reading?

    now = l6_now
    return unless force || (now >= @inv_next.to_f && inv_wanted?(inv, now))

    @inv_ask = false
    @inv_next = now + INV_REFRESH
    @inv_thread = Thread.new { inv_read(inv) rescue nil }
  end

  def self.inv_wanted?(inv, now)
    still = inv_live.still
    return false if still < INV_STILL
    return @inv_ask || (!inv_live.unsure.nil? && still >= INV_QUIET) if inv_view(inv)
    return false if now < @inv_probe.to_f

    @inv_probe = now + INV_PROBE
    true
  end

  @inv_reads ||= Mutex.new
  def self.inv_reading? = @inv_reads.locked?

  # Waits for a snapshot and starts the live list again from it. One at a
  # time: the end of one request drops the lines another is keeping. A look
  # or a check of the ground is dropped while one is out (inv_reading?); a
  # move, which needs a list of its own, waits its turn here.
  # @return the snapshot, or nil when the game did not send one
  def self.inv_read(inv)
    @inv_reads.synchronize do
      had = inv.current
      inv_live.asking
      snap = inv.refresh
      # With no feed Lich hands back the last one it had.
      next if snap.nil? || snap.equal?(had)

      inv_live.start(snap)
      snap
    ensure
      inv_live.no_answer
    end
  end

  # How many items you carry. The feed lists all but what is inside locked
  # containers, so when the game answers INVENTORY QUANTITY the difference is
  # kept (with the locked containers it was for) and added from then on.
  INV_TOLD_RE = /\A(?:<[^>]*>|\s)*You are carrying ([\d,]+) items?\.\s*\z/.freeze
  INV_TOLD_WAIT = 8 # seconds the feed is given to answer after the game's own count

  # @return [Array] the items the snapshot lists on you, and the locked containers' names
  def self.inv_tally(snap)
    have, tally = @inv_tally
    return tally if have.equal?(snap)

    seen = {}
    locked = []
    todo = snap.all.select { |it| INV_MINE.include?(it.relation.to_s) || it.relation.to_s == 'reserved' }
    until todo.empty?
      it = todo.pop
      next if seen[it.id.to_s]

      seen[it.id.to_s] = true
      locked << inv_name(it) if it.locked?
      todo.concat(it.contents)
    end
    tally = [seen.size, locked.sort].freeze
    @inv_tally = [snap, tally].freeze
    tally
  end

  # A line from the game: what moved, or its own count.
  def self.inv_line(line)
    begin
      inv_live.feed(line)
    rescue StandardError => e
      debug "inventory: #{e.class}: #{e.message}"
    end
    return unless line.include?('You are carrying ') && (n = line[INV_TOLD_RE, 1])

    @inv_told = [n.delete(',').to_i, Time.now]
    @inv_ask = true
  end

  # Once the feed has answered after the game's count, keeps the difference.
  def self.inv_settle(snap)
    told = @inv_told
    return unless told
    return @inv_told = nil if Time.now - told[1] > INV_TOLD_WAIT

    read = inv_live.started
    return unless read && read > told[1]

    @inv_told = nil
    listed, locked = inv_tally(snap)
    unseen = { 'n' => told[0] - listed, 'locked' => locked }
    return if settings['inv-unseen'] == unseen

    settings['inv-unseen'] = unseen
    save_settings
  end

  # @return [Hash] n: how many items, sure: false when a locked container may hold more
  def self.inv_count(snap)
    listed, locked = inv_tally(snap)
    unseen = settings['inv-unseen']
    known = unseen.is_a?(Hash) ? Array(unseen['locked']) : nil
    return { n: listed, sure: locked.empty? } unless known && (known.tally.all? { |name, n| locked.count(name) >= n })

    { n: [listed + unseen['n'].to_i, 0].max, sure: locked.size == known.size }
  end

  # The count at the part's top right, there however far the list is scrolled.
  def self.inv_count_layers(st, w, scrolled)
    @inv_count_box = nil
    count = (st || {})[:count]
    return [] unless count

    text = "#{commas(count[:n])}#{'+' unless count[:sure]} item#{'s' unless count[:n] == 1}"
    tw = text_w(text, CAP_SIZE, strong: true).ceil + 8
    x = w - tw - 6
    return [] if x < 60

    y, h = no_titles? ? [2, chip_h] : [0, title_px - 2]
    tip = if count[:sure] then "You are carrying #{commas(count[:n])} item#{'s' unless count[:n] == 1}. Click to ask the game (INVENTORY QUANTITY)"
          else "At least #{commas(count[:n])}: what is in a locked container is not listed. Click to ask the game (INVENTORY QUANTITY), and its count is kept"
          end
    l = []
    l << { kind: :rectangle, mode: :fill, x: x, y: y, w: tw, h: h, color: rgb(20, 23, 30) } if scrolled
    label(l, x, y, tw - 4, h, text, GOLD, align: :end, size: CAP_SIZE, strong: true)
    l << { kind: :region, key: 'inv_count', x1: x, y1: y, x2: x + tw, y2: y + h, label: tip }
    @inv_count_box = [x, y, x + tw, y + h].freeze
    l
  end

  # The rows: your hands, then every container you hold or wear, an open
  # one followed by what is in it.
  def self.inv_rows(snap, hands)
    rows = %w[right left].map do |side|
      held = hands[side] || {}
      { kind: :hand, side: side, id: held[:id], name: held[:name], noun: held[:noun].to_s, depth: 0 }
    end
    walk = lambda do |box, depth, seen, parent|
      shut = box.locked? ? 'locked' : (box.closed? ? 'closed' : nil)
      kids = box.contents
      open = !box.locked? && inv_open[box.id.to_s] == true
      rows << { kind: :box, id: box.id.to_s, name: inv_name(box), noun: box.noun.to_s, depth: depth, count: box.locked? ? nil : kids.size, shut: shut, open: open,
                box: parent }
      next unless open && depth < INV_DEPTH

      kids.each do |kid|
        kid_id = kid.id.to_s
        next if seen[kid_id]

        seen[kid_id] = true
        if kid.container? then walk.(kid, depth + 1, seen, box.id.to_s)
        else rows << { kind: :item, id: kid_id, name: inv_name(kid), noun: kid.noun.to_s, depth: depth + 1, box: box.id.to_s }
        end
      end
    end
    held = hands.values.compact.filter_map { |hd| snap[hd[:id]] }
    (held + Array(snap.worn)).select(&:container?).uniq { |box| box.id.to_s }.each { |box| walk.(box, 0, { box.id.to_s => true }, nil) }
    rows
  end

  # Opens the list of every container you hold or wear and of those inside
  # them (not locked ones: the game does not say what they hold).
  def self.inv_open_all
    snap = inv_view(inv_feed)
    return unless snap

    seen = {}
    walk = lambda do |box, depth|
      id = box.id.to_s
      next if seen[id] || box.locked? || depth > INV_DEPTH

      seen[id] = true
      inv_open[id] = true
      box.contents.select(&:container?).each { |kid| walk.(kid, depth + 1) }
    end
    held = inv_hands.values.compact.filter_map { |hd| snap[hd[:id]] }
    (held + Array(snap.worn)).select(&:container?).each { |box| walk.(box, 0) }
  end

  def self.inventory_state(l6)
    return nil unless part_read?(l6, 'inventory')

    d = @inv_drag
    base = { drag_on: item_drag?, busy: @inv_busy, note: inv_note,
             drag: d && d[:live] ? { id: d[:id], name: d[:name], x: d[:x], y: d[:y], over: d[:over] } : nil }
    inv = inv_feed
    return base.merge(rows: [], none: 'The inventory needs Lich 5.27 or later') unless inv

    inv_refresh(inv)
    snap = inv_view(inv)
    unless snap
      return base.merge(rows: [], none: inv.feed_available? ? 'Reading your inventory...' : 'Nothing yet: start the session as LODE, then REFRESH')
    end

    inv_settle(snap)
    rows = inv_rows(snap, inv_hands)
    rows = rows.reject { |r| r[:kind] == :hand } unless inventory_hands?
    base.merge(rows: rows, count: inv_count(snap))
  end

  # Whether a row can be picked up: something in a hand or inside a container.
  def self.inv_draggable?(row)
    case row && row[:kind]
    when :hand then !row[:id].nil?
    when :item then true
    when :box then !row[:box].nil?
    else false
    end
  end

  # Where a drag let go over a row would go: a container's id, 'right' or
  # 'left' for an empty hand, nil for anywhere that takes nothing.
  def self.inv_target(row, from)
    return nil unless row && from

    to = case row[:kind]
         when :hand then row[:id] ? nil : row[:side]
         when :box then row[:id]
         when :item then row[:box]
         end
    to && to != from[:id] && to != from[:box] ? to : nil
  end

  def self.inventory_layers(l, src, st, w, _h)
    st ||= {}
    section(l, 0, 'INVENTORY', w: w)
    y = no_titles? ? 2 : title_px + 2
    hits = []
    cw = chip_width('REFRESH') + 8
    chip(l, src, 4, y, cw, 'REFRESH', false, key: 'inv_refresh', tip: 'Ask the game for your inventory again', activates: false)
    hits << [4, y, 4 + cw, y + chip_h, { kind: :refresh }]
    fw = chip_width('FIND') + 8
    chip(l, src, 8 + cw, y, fw, 'FIND', false, key: 'inv_find', tip: 'Search everything you wear, hold and carry, and see what an item does (*lode inventory)', activates: false)
    hits << [8 + cw, y, 8 + cw + fw, y + chip_h, { kind: :find }]
    cw += fw + 4
    # Every container's list at once, the ones inside other containers too.
    [['+ ALL', :open_all, 'List what is in every container'], ['- ALL', :shut_all, 'Hide every container\'s list']].each do |text, kind, tip|
      aw = chip_width(text) + 8
      break if 8 + cw + aw > w - 4

      chip(l, src, 8 + cw, y, aw, text, false, key: "inv_#{kind}", tip: tip, activates: false)
      hits << [8 + cw, y, 8 + cw + aw, y + chip_h, { kind: kind }]
      cw += aw + 4
    end
    sw = w - cw - 14 - (no_titles? && st[:count] ? text_w('99,999+ items', CAP_SIZE, strong: true).ceil + 10 : 0)
    status = st[:busy] || st[:note] || (st[:drag_on] ? 'Drag an item onto a container' : 'Dragging is off: SETTINGS > Inventory')
    label(l, cw + 10, y, sw, chip_h, clip_w(status, sw, BODY_SIZE), st[:busy] ? GOLD : CAPTION, size: BODY_SIZE) if sw > 12
    y += chip_h + 4
    rows = Array(st[:rows])
    label(l, 4, y, w - 8, row_px, clip_w(st[:none].to_s, w - 8, BODY_SIZE), CAPTION, size: BODY_SIZE) if rows.empty? && st[:none]
    drag = st[:drag]
    rows.each_with_index do |r, i|
      x = 4 + INV_INDENT * r[:depth].to_i
      rw = [w - x - 6, 20].max
      mine = r[:kind] == :hand ? r[:side] : r[:id]
      l << { kind: :rectangle, mode: :fill, x: 2, y: y, w: w - 6, h: row_px, color: rgb(232, 200, 120, 0.22) } if drag && r[:kind] != :item && drag[:over] == mine
      moving = drag && drag[:id] && drag[:id] == r[:id]
      case r[:kind]
      when :hand
        label(l, x, y, 40, row_px, r[:side].upcase, CAPTION, size: CAP_SIZE, strong: true)
        label(l, x + 42, y, rw - 42, row_px, clip_w(r[:name] || 'empty', rw - 42, BODY_SIZE), r[:name] && !moving ? VALUE : CAPTION, size: BODY_SIZE)
        tip = r[:name] ? "In your #{r[:side]} hand: #{r[:name]}. Click for its menu" : "Your #{r[:side]} hand is empty"
      when :box
        side = r[:shut] || r[:count].to_s
        sw = text_w(side, CAP_SIZE).ceil + 4
        label(l, x, y, 10, row_px, r[:shut] == 'locked' ? ' ' : (r[:open] ? '-' : '+'), GOLD, size: BODY_SIZE, strong: true)
        label(l, x + 10, y, rw - 10 - sw, row_px, clip_w(r[:name], rw - 10 - sw, BODY_SIZE, strong: true), moving ? CAPTION : GOLD, size: BODY_SIZE, strong: true)
        label(l, x + rw - sw, y, sw, row_px, side, CAPTION, align: :end, size: CAP_SIZE)
        tip = if r[:shut] == 'locked' then "#{r[:name]}: locked. Click for its menu"
              else "#{r[:name]}: #{r[:count]} inside#{r[:shut] ? ', closed' : ''}. Click + or - to #{r[:open] ? 'hide' : 'list'} them, the name for its menu"
              end
        unless r[:shut] == 'locked'
          hits << [x - 2, y, x + 12, y + row_px, r.merge(toggle: true)]
          hits << [x + rw - sw, y, w, y + row_px, r.merge(toggle: true)]
        end
      else
        label(l, x, y, rw, row_px, clip_w(r[:name], rw, BODY_SIZE), moving ? CAPTION : VALUE, size: BODY_SIZE)
        tip = st[:drag_on] ? "#{r[:name]}: click for its menu, or drag it onto #{inv_places}" : "#{r[:name]}: click for its menu"
      end
      l << { kind: :region, key: "inv_r_#{i}", x1: 0, y1: y, x2: w - 4, y2: y + row_px, label: tip }
      hits << [0, y, w, y + row_px, r]
      y += row_px
    end
    @inv_drawn = hits.freeze
    return unless drag

    # What is being dragged, beside the pointer.
    text = clip_w(drag[:name].to_s, 160, BODY_SIZE)
    gw = text_w(text, BODY_SIZE).ceil + 10
    gx = (drag[:x].to_i + 10).clamp(0, [w - gw - 4, 0].max)
    gy = (drag[:y].to_i - row_px / 2).clamp(0, [y - row_px, 0].max)
    l << { kind: :rectangle, mode: :fill, x: gx, y: gy, w: gw, h: row_px, color: rgb(20, 23, 30, 0.92) }
    l << { kind: :rectangle, mode: :stroke, x: gx + 0.5, y: gy + 0.5, w: gw - 1, h: row_px - 1, color: GOLD, line_width: 1 }
    label(l, gx + 5, gy, gw - 10, row_px, text, VALUE, size: BODY_SIZE)
  end

  # Where the part was last drawn on the page and how much it is zoomed,
  # for the pointer: [page x, page y, page pixels a part pixel, w, h].
  def self.inv_geometry(place, zoom, w, h)
    @inv_geo = [place[:x].to_f, place[:y].to_f, zoom.to_f, w, h].freeze
  end

  # The part's pointer handlers. The same procs on every render: WebUI keeps
  # a drag going across repaints only while its callbacks are unchanged.
  def self.inv_pointer(events, wheel)
    @inv_pointers = { queue: events } unless @inv_pointers && @inv_pointers[:queue].equal?(events)
    base = @inv_pointers[:base] ||= {
      pointer_press: proc do |ev|
        events << [:inv, :press, ev.payload[:x].to_i, ev.payload[:y].to_i, ev.payload[:button].to_i, ev.payload[:click_count].to_i]
      end,
      pointer_motion: proc { |ev| Lode.inv_motion(events, ev.payload[:x].to_i, ev.payload[:y].to_i) },
      pointer_release: proc { |ev| events << [:inv, :release, ev.payload[:x].to_i, ev.payload[:y].to_i] }
    }.freeze
    return base unless wheel

    @inv_pointers[:wheel] ||= base.merge(scroll: proc do |ev|
      dy = ev.payload[:delta_y].to_f
      events << [:list_scroll, 'inventory', dy] unless dy.zero?
    end).freeze
  end

  # Keeps only the newest position, and queues one event for however many
  # arrive before it is drawn.
  def self.inv_motion(events, x, y)
    l6_lock.synchronize do
      events << [:inv, :motion] unless @inv_motion
      @inv_motion = [x, y]
    end
  end

  def self.inv_take_motion
    l6_lock.synchronize do
      m = @inv_motion
      @inv_motion = nil
      m
    end
  end

  # A page position as the part drew it: [x, y] in its own pixels (scrolled
  # as it is), nil outside the part.
  def self.inv_local(x, y)
    gx, gy, zoom, w, h = @inv_geo
    return nil unless zoom&.positive?

    lx = (x - gx) / zoom
    ly = (y - gy) / zoom
    return nil if lx.negative? || ly.negative? || lx >= w || ly >= h

    [lx, ly + list_tops['inventory'].clamp(0, list_max['inventory'] || 0)]
  end

  def self.inv_hit(at)
    return nil unless at

    x1, y1, x2, y2 = @inv_count_box
    top = at[1] - list_tops['inventory'].clamp(0, list_max['inventory'] || 0)
    return { kind: :count } if x1 && at[0] >= x1 && at[0] < x2 && top >= y1 && top < y2

    hit = Array(@inv_drawn).find { |x1, y1, x2, y2, _| at[0] >= x1 && at[0] < x2 && at[1] >= y1 && at[1] < y2 }
    hit && hit[4]
  end

  # One pointer event. @return [Boolean] whether the part is to be redrawn
  def self.inv_handle(ev)
    case ev[1]
    when :press
      _inv, _press, x, y, button, clicks = ev
      inv_take_motion
      @inv_drag = nil
      return false unless button == 1 && clicks.to_i < 2

      row = inv_hit(inv_local(x, y))
      @inv_drag = { row: row, id: row[:id], name: row[:name], x0: x, y0: y, live: false } if row
      false
    when :motion
      x, y = inv_take_motion
      d = @inv_drag
      return false unless d && x

      unless d[:live]
        return false if (x - d[:x0]).abs <= INV_SLOP && (y - d[:y0]).abs <= INV_SLOP
        return false unless item_drag? && !@inv_busy && inv_draggable?(d[:row])

        d[:live] = true
      end
      wait = L6_PAINT - (l6_now - @inv_painted.to_f)
      sleep(wait) if wait.positive?
      x, y = inv_take_motion || [x, y]
      at = inv_local(x, y)
      gx, gy, zoom, = @inv_geo
      d[:x] = ((x - gx) / zoom).round
      d[:y] = ((y - gy) / zoom).round + list_tops['inventory'].clamp(0, list_max['inventory'] || 0)
      d[:over] = inv_target(inv_hit(at), d[:row])
      @inv_painted = l6_now
      true
    when :release
      inv_take_motion
      d = @inv_drag
      @inv_drag = nil
      return false unless d
      return inv_click(d[:row], ev[2], ev[3]) unless d[:live]

      to = inv_target(inv_hit(inv_local(ev[2], ev[3])), d[:row])
      to ? inv_move_start(d[:row], to) : inv_say("Not moved: let go over #{inv_places}.")
      true
    else false
    end
  end

  # A row clicked: REFRESH asks again, a container's + or - opens or shuts
  # its list, and an item (a container's name too) opens the game's own
  # menu for it where it was clicked (page pixels), with recall added.
  def self.inv_click(row, x = 0, y = 0)
    if row[:kind] == :refresh
      inv = inv_feed
      inv_refresh(inv, force: true) if inv
    elsif row[:kind] == :find then inv_find_open
    elsif row[:kind] == :open_all then inv_open_all
    elsif row[:kind] == :shut_all then inv_open.clear
    elsif row[:kind] == :count then do_client(+'inventory quantity')
    elsif row[:kind] == :box && row[:toggle]
      inv_open[row[:id]] ? inv_open.delete(row[:id]) : inv_open[row[:id]] = true
    elsif row[:id].to_s.match?(INV_ID)
      story_menu_request(row[:id].to_s, row[:noun].to_s, x, y, extra: [['recall', "recall ##{row[:id]}"]])
    else
      return false
    end
    true
  end

  # Whether an item is yours to move: worn, in a hand, or inside something that is.
  def self.inv_mine?(item)
    64.times do
      rel = item.relation.to_s
      return true if INV_MINE.include?(rel)
      return false unless %w[in on].include?(rel)

      item = item.parent_item
      return false unless item
    end
    false
  end

  # Whether box is the item itself or somewhere inside it.
  def self.inv_inside?(box, item)
    64.times do
      return true if box.id.to_s == item.id.to_s

      box = box.parent_item
      return false unless box
    end
    true
  end

  # What a move sends, worked out before anything is sent.
  # @param snap the inventory snapshot to check against
  # @param id [String] the item
  # @param to [String] a container's id, 'right' or 'left'
  # @param hands [Hash] inv_hands
  # @return [Hash] { steps: [[command, what to wait for, what to say if it does not come]], done: } or { no: why }
  def self.inv_plan(snap, id, to, hands)
    id = id.to_s
    item = snap[id]
    return { no: 'Not moved: that is no longer in your inventory.' } unless item && id.match?(INV_ID)

    name = inv_name(item)
    return { no: "Not moved: #{name} is not something you wear, hold or carry." } unless inv_mine?(item)

    held = %w[right left].find { |side| hands[side] && hands[side][:id] == id }
    take = ->(side) { ["_drag ##{id} #{side.upcase}", side, "Not moved: the game would not let you take #{name}. It is where it was."] }
    if %w[right left].include?(to)
      return { no: "Not moved: #{name} is already in your #{to} hand." } if held == to
      return { no: "Not moved: your #{to} hand is not empty." } if hands[to]

      return { steps: [take.(to)], done: "#{name} is in your #{to} hand." }
    end
    box = snap[to]
    return { no: 'Not moved: that container is no longer in your inventory.' } unless box&.container? && box.id.to_s.match?(INV_ID)

    into = inv_name(box)
    return { no: "Not moved: #{into} is not something you wear or hold." } unless inv_mine?(box)
    return { no: "Not moved: #{into} is locked." } if box.locked?
    return { no: "Not moved: #{into} is closed. Open it first." } if box.closed?
    return { no: "Not moved: #{name} cannot go inside itself." } if inv_inside?(box, item)
    return { no: "#{name} is already in #{into}." } if item.relation.to_s == 'in' && item.parent_id.to_s == box.id.to_s

    steps = []
    unless held
      free = %w[right left].find { |side| hands[side].nil? }
      return { no: 'Not moved: both hands are full. Empty one first.' } unless free

      steps << take.(free)
    end
    steps << ["put ##{id} in ##{box.id}", :gone, "#{name} is still in your hand: #{into} would not take it."]
    { steps: steps, done: "Moved #{name} into #{into}." }
  end

  # want: 'right' or 'left' for that hand holding it, :gone for neither.
  def self.inv_step_done?(id, want)
    hands = inv_hands
    return hands.values.none? { |hd| hd && hd[:id] == id.to_s } if want == :gone

    hd = hands[want.to_s]
    !hd.nil? && hd[:id] == id.to_s
  end

  def self.inv_move_start(row, to)
    return inv_say('Wait: the last move has not finished.') if @inv_busy

    @inv_busy = "Moving #{row[:name]}..."
    Thread.new do
      inv_say(inv_move(row[:id], to))
    rescue StandardError => e
      inv_say("Not moved: #{e.message}")
    ensure
      @inv_busy = nil
    end
  end

  # Moves one item, a step at a time: each step waits for the hands to
  # show it worked before the next is sent, and stops the move if they do not.
  # @return [String] what happened, for the part's status line
  def self.inv_move(id, to)
    inv = inv_feed
    snap = inv && inv_read(inv)
    return 'Not moved: the game did not send your inventory, so nothing was sent.' unless snap

    plan = inv_plan(snap, id, to, inv_hands)
    return plan[:no] if plan[:no]

    plan[:steps].each do |command, want, failed|
      waitrt?
      put command
      ends = l6_now + INV_WAIT
      sleep 0.05 until inv_step_done?(id, want) || l6_now >= ends
      return failed unless inv_step_done?(id, want)
    end
    plan[:done]
  end
end
