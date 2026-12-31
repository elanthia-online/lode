# Where you were disarmed, and where things went.

module Lode
  # --- where you were disarmed --------------------------------------------------
  # Disarms, itch curse drops, thefts and whatever else the game says RECOVER
  # can bring back, kept with the room they came in (the newest 20,
  # in settings['disarms'], so they outlast a restart). A small box shows
  # them: *lode disarms or the last disarm quick link opens it, and a new disarm
  # does too when settings['disarm-box'] is on. Nothing is sent to the game
  # but the walk (go2) when you press Go.
  DISARM_HOOK = 'lode_disarms'.freeze
  DISARM_CMD = /\A\*lode\s+disarms?\s*\z/i.freeze
  DISARM_MAX = 20
  DISARM_SHOWN = 6
  DISARM_W = 600
  DISARM_QUICK = %r{your (?:grasp|hand)|</?(?:right|left)\b|RECOVER ITEM|and remove |\bitch}.freeze # on every game line, so cheap
  DISARM_ITEM = '\b[Yy]our <a exist="([^"]+)" noun="[^"]+">([^<]+)</a>'.freeze
  DISARM_RES = [
    /#{DISARM_ITEM} is knocked from your grasp/,
    /#{DISARM_ITEM} tears free from your hands and floats/,
    /#{DISARM_ITEM} at [^\r\n]+ is wrenched from your hand\.  It slides along the ground/,
    /#{DISARM_ITEM} [^\r\n]*one of the bony protrusions on [^\r\n]+ wrenched out of your grasp!/
  ].freeze
  # A gremlin or gremlock at your containers. One that got nothing says so
  # in the same words ("... and remove nothing."): no item went.
  DISARM_THEFT = /\AYou notice .+ reach into your .+? and remove (?!nothing\b)(.+?)\.?\s*\z/.freeze
  # The itch curse (715) makes you scratch, which empties your hands.
  DISARM_ITCH = /you itch away at it like mad!|extremely itchy\.  You scratch fiercely/.freeze
  # What the game adds whenever you lose an item you can RECOVER, however it went.
  # At the start of its line: the same words in somebody's speech are not the game's.
  DISARM_RECOVER = /\A(?:<[^>]+>|\s)*\[Use the (?:<d[^>]*>)?RECOVER ITEM\b/.freeze
  DISARM_HAND = %r{<(right|left)(?: exist="([^"]*)"[^>]*)?>([^<]*)</(?:right|left)>}.freeze
  DISARM_NEAR = 1.2 # seconds between the line and the hand emptying

  # Reads one piece of game text, in the hook. The lines that name the item
  # are noted at once; the others (the itch, RECOVER alone) are settled a
  # moment later from what left your hands.
  # @return [Array<Array>] the events for the main loop
  def self.disarm_scan(chunk, now = Process.clock_gettime(Process::CLOCK_MONOTONIC))
    return [] unless chunk.match?(DISARM_QUICK)

    chunk.each_line.filter_map do |line|
      line.scan(DISARM_HAND) { |side, id, name| disarm_hand(side, id, name, now) }
      here = [XMLData.room_id.to_i, XMLData.room_title.to_s, Time.now.to_i]
      if DISARM_RES.any? { |re| line.match(re) && (@disarm_hit = Regexp.last_match) }
        @disarm_named = now
        [:disarm, :new, @disarm_hit[2], *here, nil, @disarm_hit[1], now]
      elsif (theft = line.gsub(/<[^>]+>/, '').match(DISARM_THEFT))
        @disarm_named = now
        [:disarm, :new, theft[1].sub(/\A(?:an?|some|the) /, ''), *here, 'stolen']
      elsif (at = line =~ DISARM_ITCH) && !line[0...at].include?('"') # not in somebody's speech
        [:disarm, :check, 'itch', *here, now]
      elsif line.match?(DISARM_RECOVER)
        named = @disarm_named
        @disarm_named = nil
        named && now - named < 2 ? nil : [:disarm, :check, 'lost', *here, now]
      end
    end
  end

  # A hand's new contents: what was in it has left it.
  def self.disarm_hand(side, id, name, now)
    @disarm_hands ||= {}
    old = @disarm_hands[side]
    @disarm_hands[side] = id.to_s.empty? ? nil : [id, name]
    return if old.nil? || old[0] == id

    gone_from_hand(*old) if settings['item-log'] != false
    @disarm_left = ((@disarm_left || []) + [[*old, now]]).last(8)
  end

  # Whether an item is in a hand, worn, or in a container Lich can see.
  def self.disarm_have?(id)
    return true if (@disarm_hands || {}).any? { |_, item| item && item[0] == id }

    (Array(GameObj.inv) + GameObj.containers.values.flatten).any? { |o| o.id.to_s == id }
  rescue StandardError
    false
  end

  # Settles a line that does not say what went: what left your hands around
  # it and is not on you. With nothing found, only the game's own RECOVER
  # line is proof of a loss.
  def self.disarm_check(how, uid, title, at, seen)
    @disarm_claimed = (@disarm_claimed || {}).select { |_, t| (seen - t).abs < 3 }
    items = (@disarm_left || []).select { |id, _, t| (t - seen).abs <= DISARM_NEAR && !@disarm_claimed[id] && !disarm_have?(id) }.uniq(&:first)
    if items.any?
      items.each do |id, name, _|
        @disarm_claimed[id] = seen
        disarm_add(name, uid, title, at, how)
      end
    elsif how == 'lost' && @disarm_claimed.empty?
      disarm_add('an item', uid, title, at, how)
    else
      return false
    end
    true
  end

  # Ahead of other scripts' hooks, as ecleanse's is, so a filter cannot hide the line.
  def self.watch_disarms(events)
    @disarm_events = events
    @disarm_left = @disarm_claimed = @disarm_named = nil
    @disarm_hands = { 'right' => GameObj.right_hand, 'left' => GameObj.left_hand }
                    .transform_values { |o| o&.id.to_s.empty? ? nil : [o.id.to_s, o.name.to_s] }
    hook = proc do |chunk|
      begin
        if chunk.is_a?(String)
          found = disarm_scan(chunk)
          gone_hear(chunk) if settings['item-log'] != false
          found.each { |ev| events << ev if ev[1] == :new }
          later = found.select { |ev| ev[1] == :check }
          unless later.empty?
            Thread.new do
              sleep DISARM_NEAR + 0.1
              later.each { |ev| events << ev }
            end
          end
        end
      rescue StandardError
        nil
      end
      chunk
    end
    begin
      DownstreamHook.add(DISARM_HOOK, hook, priority: 100, persist: false)
    rescue ArgumentError
      DownstreamHook.add(DISARM_HOOK, hook)
    end
  end

  def self.stop_disarms
    DownstreamHook.remove(INV_VIEW_HOOK) rescue nil
    @inv_view = @inv_index = nil
    DownstreamHook.remove(DISARM_HOOK) rescue nil
    @disarm_events = @disarm_box = nil
    gone_stop
  end

  # Oldest first. Anything edited into something else is left out.
  def self.disarms
    list = settings['disarms']
    list.is_a?(Array) ? list.select { |d| d.is_a?(Hash) && d['item'].is_a?(String) && d['at'].is_a?(Integer) } : []
  end

  # Lich's number for the room the line came in: from the game's own room
  # number when one room has it, else where Lich has you, if you are still there.
  def self.disarm_room(uid)
    ids = uid.positive? && Room.respond_to?(:ids_from_uid) ? Array(Room.ids_from_uid(uid)) : []
    return ids.first if ids.size == 1

    uid == XMLData.room_id.to_i ? Room.current&.id : nil
  rescue StandardError
    nil
  end

  def self.disarm_add(item, uid, title, at, how = nil)
    entry = { 'item' => item.to_s, 'room' => disarm_room(uid), 'uid' => uid, 'title' => title.to_s.gsub(/\A\[+|\]+\z/, ''), 'at' => at, 'how' => how }
    settings['disarms'] = (disarms + [entry]).last(DISARM_MAX)
    save_settings
  end

  # @return [Boolean] whether there is anything new to draw
  def self.disarm_handle(ev)
    return gone_handle(ev) if ev[1].to_s.start_with?('gone')

    @gone_box = nil if ev[1] == :open
    case ev[1]
    when :new
      disarm_add(*ev[2, 5])
      (@disarm_claimed ||= {})[ev[7]] = ev[8] if ev[7]
      @disarm_box = true if settings['disarm-box'] != false
    when :check
      return false unless disarm_check(*ev[2, 5])

      @disarm_box = true if settings['disarm-box'] != false
    when :open then @disarm_box = true
    when :go
      @disarm_box = nil
      start_script('go2', [ev[2].to_s, '_disable_confirm_']) if ev[2].is_a?(Integer)
    when :clear
      settings['disarms'] = []
      save_settings
      @disarm_box = nil
    else @disarm_box = nil
    end
    true
  end

  def self.disarm_ago(seconds)
    minutes = [seconds, 0].max / 60
    if minutes < 1 then 'just now'
    elsif minutes < 60 then "#{minutes} min ago"
    elsif minutes < 1440 then "#{minutes / 60} hr ago"
    else "#{minutes / 1440} #{minutes < 2880 ? 'day' : 'days'} ago"
    end
  end

  # What the box shows, newest first; nil while it is closed.
  def self.disarm_state(now = Time.now.to_i)
    return unless @disarm_box

    disarms.last(DISARM_SHOWN).reverse.map do |d|
      room = d['room'].is_a?(Integer) ? d['room'] : nil
      number = room || (d['uid'].is_a?(Integer) && d['uid'].positive? ? "u#{d['uid']}" : nil)
      title = d['title'].to_s.empty? ? 'Unknown room' : d['title'].to_s
      how = { 'stolen' => ' (stolen)', 'itch' => ' (itch curse)' }[d['how']]
      { item: "#{d['item']}#{how}", room: room, where: number ? "#{title} (#{number})" : title, ago: disarm_ago(now - d['at']) }
    end
  end

  # The box, top middle and over the board. It never takes the focus, so it
  # can open in a fight without catching what you type.
  def self.disarm_box(b, events, rows, scale, page_w)
    width = [DISARM_W, [page_w.floor - 16, 200].max].min
    px = [((page_w - width) / 2).round, 0].max
    py = (l6_top * scale).round + 12
    b.instance_exec do
      group(key: 'da_box', placement: { x: px, y: py }, width: width, padding: 8, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        stack(key: 'da_all', gap: 5) do
          text(key: 'da_title', content: rows.empty? ? 'No disarms or lost items noted yet' : 'Where you last lost an item')
          rows.each_with_index do |r, i|
            text(key: 'da_before', content: 'Before that', tone: :neutral) if i == 1
            stack(key: "da_row#{i}", orientation: :horizontal, gap: 6) do
              if r[:room]
                button(key: "da_go#{i}", label: 'Go', variant: i.zero? ? :primary : :default,
                       on: { activate: proc { events << [:disarm, :go, r[:room]] } })
              end
              text(key: "da_text#{i}", content: "#{r[:item]}: #{r[:where]}, #{r[:ago]}#{' - not on the map' unless r[:room]}")
            end
          end
          stack(key: 'da_end', orientation: :horizontal, gap: 6) do
            button(key: 'da_close', label: 'Close', on: { activate: proc { events << %i[disarm close] } })
            button(key: 'da_gone', label: 'Everything that left me', on: { activate: proc { events << [:disarm, :gone, nil] } })
            button(key: 'da_clear', label: 'Clear list', on: { activate: proc { events << %i[disarm clear] } }) unless rows.empty?
          end
        end
      end
    end
  end

  # --- where things went --------------------------------------------------------
  # *lode gone: the items that left you, newest first, with the room and what the
  # game said. What you carry (InvLive) is compared with what you did a moment before; an
  # item that was in a hand has the room and the line from the moment it left
  # it. Kept in settings['gone'] (the newest GONE_MAX); one you get back in the
  # same session goes off the list.
  GONE_CMD = /\A\*lode\s+(?:gone|lost)(?:\s+(\S.*?))?\s*\z/i.freeze
  GONE_MAX = 150
  GONE_SHOWN = 8
  GONE_STILL = 4 # seconds nothing has moved before it is compared: what leaves a hand can turn up in a container a line or two later
  GONE_LINE = 3 # seconds around its leaving that a game line naming it counts
  GONE_USED = /\AYou (?:take a (?:bite|drink)|eat|drink|chew|swallow|munch)\b/i.freeze
  GONE_AMMO = /\b(?:arrows?|bolts?|darts?|quarrels?|coins?)\z/i.freeze
  GONE_LOCK = Mutex.new

  # In the hook: an item left a hand.
  def self.gone_from_hand(id, name)
    here = { name: name.to_s, uid: XMLData.room_id.to_i, title: XMLData.room_title.to_s, at: Time.now, said: nil }
    GONE_LOCK.synchronize do
      @gone_left ||= {}
      @gone_left.delete(id)
      here[:said] = @gone_heard[1] if @gone_heard && @gone_heard[0] == id && here[:at] - @gone_heard[2] < GONE_LINE
      @gone_left[id] = here
      @gone_left.shift while @gone_left.size > 200
    end
  end

  # In the hook: what the game says about an item in a hand, or just out of one.
  def self.gone_hear(chunk)
    return unless chunk.include?('exist="')

    held = (@disarm_hands || {}).values.filter_map { |item| item && item[0] }
    now = Time.now
    recent = GONE_LOCK.synchronize { (@gone_left || {}).select { |_, g| now - g[:at] < GONE_LINE }.keys }
    ids = (recent + held).uniq.select { |id| chunk.include?("exist=\"#{id}\"") }
    return if ids.empty?

    chunk.each_line do |line|
      next if line.match?(/<(?:inv|left|right|component|compDef|clearContainer)\b/)

      id = ids.find { |i| line.include?("exist=\"#{i}\"") } or next
      text = unentity(line.gsub(/<[^>]+>/, '')).strip[0, 160]
      next unless text.match?(/\A[A-Z]/) && !text.match?(/\b(?:says?|asks?|whispers?|exclaims?)\b.*"/)

      GONE_LOCK.synchronize do
        @gone_heard = [id, text, now]
        @gone_left[id][:said] = text if recent.include?(id) && @gone_left[id]
      end
    end
  end

  def self.gone_stop
    @gone_box = @gone_had = @gone_snap = @gone_live = nil
    GONE_LOCK.synchronize { @gone_left = @gone_heard = nil }
  end

  # What a snapshot lists on you: { id => [name, its container's id or nil, locked] }, a container before its contents.
  def self.gone_mine(snap)
    out = {}
    todo = snap.all.select { |it| INV_MINE.include?(it.relation.to_s) || it.relation.to_s == 'reserved' }.map { |it| [it, nil] }
    until todo.empty?
      it, box = todo.shift
      id = it.id.to_s
      next if out.key?(id)

      out[id] = [inv_name(it), box, it.locked? ? true : false]
      it.contents.each { |kid| todo << [kid, id] }
    end
    out
  end

  # For each drawing of the page: the list kept up, then its box.
  def self.gone_look(l6)
    gone_tick(l6)
    gone_state
  end

  # Compares what you carry with what you did when it was last still.
  def self.gone_tick(l6)
    inv = inv_feed
    return if settings['item-log'] == false || inv&.current.nil? || LodeCharManager.open?

    inv_refresh(inv) unless part_shown?(l6, 'inventory')
    return if inv_live.still < GONE_STILL

    snap = inv_view(inv)
    return if snap.nil? || snap.equal?(@gone_snap)

    @gone_snap = snap
    had = @gone_had || {}
    mine = @gone_had = gone_mine(snap)
    left = gone_take_left(Time.now - 1).reject { |id, _| mine.key?(id) }
    gone = had.keys - mine.keys - left.keys
    # New ids for everything: another session, not a loss.
    return @gone_live = nil if gone.size > 10 && gone.size > had.size / 2

    back = gone_back(mine)
    fresh = gone_entries(had, mine, left, gone)
    return if fresh.empty? && !back

    settings['gone'] = (gone_list + fresh).last(GONE_MAX)
    save_settings
  end

  # What left a hand before that inventory was read.
  def self.gone_take_left(read)
    GONE_LOCK.synchronize do
      done = (@gone_left || {}).select { |_, g| g[:at] < read }
      done.each_key { |id| @gone_left.delete(id) }
      done
    end
  end

  # Takes what you have again off the list. @return [Boolean] whether there was any
  def self.gone_back(mine)
    back = (@gone_live || {}).select { |id, _| mine.key?(id) }
    return false if back.empty?

    back.each_key { |id| @gone_live.delete(id) }
    settings['gone'] = gone_list.reject { |g| back.value?(g['k']) }
    true
  end

  # The containers an item was in, the nearest first.
  def self.gone_boxes(had, id)
    up = []
    up << id while (id = had.dig(id, 1)) && up.size < 64
    up
  end

  def self.gone_entries(had, mine, left, gone)
    lost = left.keys | gone
    inside = Hash.new(0)
    gone = gone.reject do |id|
      up = gone_boxes(had, id)
      top = (up & lost).last
      inside[top] += 1 if top # it went with its container
      top || up.any? { |box| mine.dig(box, 2) } # or is only out of sight, in one locked since
    end
    out = left.reject { |_, g| g[:name].match?(GONE_AMMO) || g[:said].to_s.match?(GONE_USED) }
              .map { |id, g| gone_entry(id, g[:name], g, inside[id]) }
    here = { uid: XMLData.room_id.to_i, title: XMLData.room_title.to_s, at: Time.now, seen: true }
    gone.reject { |id| had[id][0].match?(GONE_AMMO) }.group_by { |id| had[id][1] }.each do |box, ids|
      from = box && had.dig(box, 0)
      if ids.size > 3 && from # a pouch sold at the gem shop is one line
        names = ids.map { |id| had[id][0] }.tally.map { |n, c| c > 1 ? "#{c} #{n}" : n }
        out << gone_entry(ids.first, "#{ids.size} items from #{from} (#{names.join(', ')})"[0, 300], here, 0)
      else
        ids.each { |id| out << gone_entry(id, "#{had[id][0]}#{" (from #{from})" if from}", here, inside[id]) }
      end
    end
    out
  end

  def self.gone_entry(id, name, at, inside)
    key = "#{at[:at].to_i}-#{id}"
    (@gone_live ||= {})[id] = key
    more = " with #{inside} item#{'s' unless inside == 1} in it" if inside.positive?
    { 'k' => key, 'item' => "#{name}#{more}", 'room' => disarm_room(at[:uid]), 'uid' => at[:uid], 'title' => at[:title].gsub(/\A\[+|\]+\z/, ''),
      'at' => at[:at].to_i, 'said' => at[:said], 'seen' => at[:seen] }.compact
  end

  # Oldest first. Anything edited into something else is left out.
  def self.gone_list
    list = settings['gone']
    list.is_a?(Array) ? list.select { |g| g.is_a?(Hash) && g['item'].is_a?(String) && g['at'].is_a?(Integer) } : []
  end

  def self.gone_handle(ev)
    case ev[1]
    when :gone
      @disarm_box = nil
      @gone_box = { query: ev[2].to_s.strip[0, 60], page: 0 }
    when :gone_page then @gone_box = @gone_box&.merge(page: [@gone_box[:page] + ev[2].to_i, 0].max)
    when :gone_go
      @gone_box = nil
      start_script('go2', [ev[2].to_s, '_disable_confirm_']) if ev[2].is_a?(Integer)
    when :gone_clear
      settings['gone'] = []
      save_settings
      @gone_box = @gone_live = nil
    else @gone_box = nil
    end
    true
  end

  # What its box shows; nil while it is closed.
  def self.gone_state(now = Time.now.to_i)
    box = @gone_box or return
    words = box[:query].downcase.split
    all = gone_list.reverse
    list = all.select do |g|
      text = "#{g['item']} #{g['title']} #{g['said']}".downcase
      words.all? { |w| text.include?(w) }
    end
    last = [(list.size - 1) / GONE_SHOWN, 0].max
    page = box[:page].clamp(0, last)
    first = page * GONE_SHOWN
    rows = list[first, GONE_SHOWN].to_a.map { |g| gone_row(g, now) }
    title = if rows.any? then "Where it went#{": #{box[:query]}" if words.any?} (#{first + 1} to #{first + rows.size} of #{list.size}). *lode gone and a word searches"
            elsif settings['item-log'] == false then 'This list is off: SETTINGS, Disarms'
            else words.any? ? "Nothing on the list with #{box[:query].inspect}" : 'Nothing has left you since this list began'
            end
    { title: title, rows: rows, older: page < last, newer: page.positive?, any: all.any? }
  end

  def self.gone_row(entry, now)
    room = entry['room'].is_a?(Integer) ? entry['room'] : nil
    number = room || (entry['uid'].to_i.positive? ? "u#{entry['uid']}" : nil)
    title = entry['title'].to_s.empty? ? 'Unknown room' : entry['title'].to_s
    { item: entry['item'], room: room, said: entry['said'],
      where: "#{'noticed in ' if entry['seen']}#{title}#{" (#{number})" if number}, #{disarm_ago(now - entry['at'])}" }
  end

  # The box, where the disarm one goes; it never takes the focus either.
  def self.gone_draw(b, events, s, scale, page_w)
    width = [DISARM_W + 60, [page_w.floor - 16, 200].max].min
    px = [((page_w - width) / 2).round, 0].max
    py = (l6_top * scale).round + 12
    b.instance_exec do
      group(key: 'go_box', placement: { x: px, y: py }, width: width, padding: 8, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        stack(key: 'go_all', gap: 5) do
          text(key: 'go_title', content: s[:title])
          s[:rows].each_with_index do |r, i|
            stack(key: "go_row#{i}", orientation: :horizontal, gap: 6) do
              button(key: "go_go#{i}", label: 'Go', on: { activate: proc { events << [:disarm, :gone_go, r[:room]] } }) if r[:room]
              stack(key: "go_two#{i}", gap: 0) do
                text(key: "go_text#{i}", content: "#{r[:item]}: #{r[:where]}#{' - not on the map' unless r[:room]}")
                text(key: "go_said#{i}", content: r[:said], tone: :neutral) if r[:said]
              end
            end
          end
          stack(key: 'go_end', orientation: :horizontal, gap: 6) do
            button(key: 'go_close', label: 'Close', on: { activate: proc { events << %i[disarm gone_close] } })
            if s[:newer] || s[:older]
              button(key: 'go_newer', label: 'Newer', disabled: !s[:newer], on: { activate: proc { events << [:disarm, :gone_page, -1] } })
              button(key: 'go_older', label: 'Older', disabled: !s[:older], on: { activate: proc { events << [:disarm, :gone_page, 1] } })
            end
            button(key: 'go_disarms', label: 'Disarms', on: { activate: proc { events << %i[disarm open] } })
            button(key: 'go_clear', label: 'Clear list', confirm: 'Clear the whole list?', on: { activate: proc { events << %i[disarm gone_clear] } }) if s[:any]
          end
        end
      end
    end
  end
end
