# The inventory manager.

module Lode
  # --- the inventory manager ---------------------------------------------------
  # A window (FIND in the Inventory part, *lode inventory, or the find items quick
  # link) that searches everything you wear, hold and carry, and shows what
  # LOOK, ANALYZE and RECALL say about the item picked. The game answers
  # those in one quiet request, as it does for Saga: nothing is typed, and
  # nothing shows in the story. Move uses inv_move, so it has the same rule
  # as a drag: never onto the ground.
  INV_CMD = /\A\*lode\s+inv(?:entory)?(?:\s+(\S.*?))?\s*\z/i.freeze
  INV_FIND_SHOWN = 200 # the most rows listed at once
  INV_VIEW_WAIT = 6 # seconds the game is given to answer about an item
  INV_VIEW_MAX = 60_000 # the longest answer kept
  INV_VIEW_HOOK = 'lode_item'.freeze
  INV_VIEW_END = '</inventoryViewItem>'.freeze

  # Opens the window, looking for text when given.
  def self.inv_find_open(text = nil)
    dialog_close if @dialog && @dialog[:kind] == 'inventory'
    dialog_open('inventory')
    @dialog[:focus_ed] = @dialog[:ed]
    @dialog[:draft]['query'] = text.to_s[0, 100]
    @inv_view = nil
    inv = inv_feed
    inv_refresh(inv, force: true) if inv
  end

  # Everything worn, held and inside those, in order, each under what holds it.
  # @return [Array<Hash>] id, name, where, weight, type, text (what a search reads), boxes (ids it is in), kind
  def self.inv_find_entries(snap)
    out = []
    seen = {}
    walk = lambda do |item, where, boxes, kind|
      id = item.id.to_s
      next if seen[id] || boxes.size > INV_DEPTH * 2

      seen[id] = true
      name = inv_name(item)
      type = item.type.to_s.tr(',', ' ').squeeze(' ').strip
      out << { id: id, name: name, where: where, weight: [item.total_weight.to_i, 0].max, type: type, kind: kind, boxes: boxes, box: item.container?,
               shut: item.locked? ? 'locked' : (item.closed? ? 'closed' : nil), count: item.locked? ? nil : item.contents.size,
               room: item.space_left, used: item.used_lbs, holds: item.capacity_lbs,
               text: [name, item.long, item.noun, type].compact.join(' ').downcase }.freeze
      item.contents.each { |kid| walk.(kid, name, boxes + [id], :in) }
    end
    top = snap.all.group_by { |it| it.relation.to_s }
    { 'righthand' => ['right hand', :held], 'lefthand' => ['left hand', :held], 'reserved' => ['in reserve', :reserve], 'worn' => ['worn', :worn] }
      .each { |rel, (where, kind)| top.fetch(rel, []).each { |it| walk.(it, where, [], kind) } }
    out.freeze
  end

  # The entries for a snapshot, read on a thread of their own (a first look
  # at every item's type takes a moment); the last ones until they are ready.
  def self.inv_find_index(snap)
    have, entries = @inv_index
    return entries if have.equal?(snap)

    unless @inv_index_thread&.alive?
      @inv_index_thread = Thread.new do
        @inv_index = [snap, inv_find_entries(snap)].freeze
      rescue StandardError => e
        debug "inventory manager: #{e.message}"
        @inv_index = [snap, entries || []].freeze
      end
    end
    entries
  end

  # Every word somewhere in the item's name, description or type.
  def self.inv_find_match(entries, query, show)
    words = query.to_s.downcase.split
    entries.select do |e|
      next false unless case show
                        when 'worn' then e[:kind] == :worn
                        when 'held' then e[:kind] == :held
                        when 'boxes' then e[:box]
                        when /\Abox(-?\d+)\z/ then e[:boxes].include?(Regexp.last_match(1))
                        else true
                        end

      words.all? { |w| e[:text].include?(w) }
    end
  end

  # Where the picked item could go: an empty hand, or an open container you
  # wear or hold that it is not in (nor is, nor holds).
  def self.inv_find_places(entries, item, hands)
    return [] if item.nil? || %i[worn reserve].include?(item[:kind])

    free = %w[right left].select { |side| hands[side].nil? }.map { |side| [side, "Your #{side} hand"] }
    boxes = entries.select { |e| e[:box] && !e[:shut] && e[:id] != item[:id] && e[:id] != item[:boxes].last && !e[:boxes].include?(item[:id]) }
    free + boxes.map { |e| [e[:id], "#{e[:name]}#{e[:room].positive? ? " (#{e[:room]} lb free)" : ' (full)' if e[:room]}"] }
  end

  def self.inv_find_view(dr)
    inv = inv_feed
    return { status: 'The inventory needs Lich 5.27 or later', rows: [] } unless inv

    inv_refresh(inv)
    snap = inv_view(inv)
    entries = snap && inv_find_index(snap)
    unless entries
      none = snap || inv.feed_available? ? 'Reading your inventory...' : 'Nothing yet: start the session as LODE, then press Refresh'
      return { status: none, rows: [], query: dr['query'], n: dr['n'] }
    end

    found = inv_find_match(entries, dr['query'], dr['show'])
    item = entries.find { |e| e[:id] == dr['pick'] }
    places = inv_find_places(entries, item, inv_hands)
    count = ->(n) { "#{n} item#{'s' unless n == 1}" }
    status = found.size == entries.size ? count.(entries.size) : "#{found.size} of #{count.(entries.size)}"
    status += ", the first #{INV_FIND_SHOWN} listed: type more to narrow it" if found.size > INV_FIND_SHOWN
    boxes = entries.select { |e| e[:box] && e[:count].to_i.positive? }.map { |e| ["box#{e[:id]}", "In #{e[:name]} (#{e[:count]})"] }
    shows = [%w[all Everything], ['held', 'In my hands'], ['worn', 'What I wear'], %w[boxes Containers]] + boxes
    { status: status, rows: found.first(INV_FIND_SHOWN).map { |e| e.slice(:id, :name, :where, :weight, :type) }, query: dr['query'], n: dr['n'],
      show: shows.any? { |k, _| k == dr['show'] } ? dr['show'] : 'all', shows: shows, item: item&.except(:text, :boxes), places: places,
      to: places.any? { |k, _| k == dr['to'] } ? dr['to'] : places.first&.first, busy: @inv_busy, note: inv_note,
      view: item && inv_view_state(item[:id]) }
  end

  # One event from the window: [:dialog, :inv, action, value].
  def self.inv_find_event(action, value = nil)
    dr = @dialog[:draft]
    case action
    when :query, :show
      return if dr[action.to_s] == value.to_s

      dr[action.to_s] = value.to_s[0, 100]
      dr['n'] += 1 # a new list: from its top
    when :clear
      dr['query'] = ''
      dr['show'] = 'all'
      dr['n'] += 1
      @dialog[:ed] = @dialog[:focus_ed] = @dialog[:ed] + 1 # an empty box, with the caret in it
    when :pick
      return unless value.to_s.match?(INV_ID)

      dr['pick'] = value.to_s
      inv_view_ask(dr['pick']) unless @inv_view && @inv_view[:exist] == dr['pick'] && @inv_view[:state] == :ready
    when :again then inv_view_ask(dr['pick']) if dr['pick']
    when :to then dr['to'] = value.to_s
    when :refresh
      inv = inv_feed
      inv_refresh(inv, force: true) if inv
    when :move
      id, to, name = value
      inv_move_start({ id: id, name: name }, to) if id.to_s.match?(INV_ID) && (%w[right left].include?(to) || to.to_s.match?(INV_ID))
    end
  end

  # What the window shows of the game's answer about an item.
  def self.inv_view_state(id)
    v = @inv_view
    return nil unless v && v[:exist] == id
    return { state: v[:state], results: v[:results] } unless v[:state] == :loading && l6_now - v[:at] > INV_VIEW_WAIT

    DownstreamHook.remove(INV_VIEW_HOOK) rescue nil
    @inv_view = v.merge(state: :failed)
    { state: :failed }
  end

  # Asks the game about one item, quietly. An item reached through a
  # container that only opens by a command of its own names that container.
  def self.inv_view_ask(id)
    item = inv_view(inv_feed)&.[](id)
    return unless item && id.match?(INV_ID)
    return @inv_view = { exist: id, state: :failed } if LodeCharManager.open?

    @inv_view_n = @inv_view_n.to_i + 1
    asked = "ubs#{Process.pid.to_s(36)}x#{@inv_view_n.to_s(36)}"
    @inv_view = { id: asked, exist: id, state: :loading, at: l6_now }
    hook = inv_view_hook(asked)
    DownstreamHook.remove(INV_VIEW_HOOK) rescue nil
    DownstreamHook.add(INV_VIEW_HOOK, hook, persist: false)
    via = inv_view_via(item)
    Game._puts("_inventory viewitem #{asked} #{id}#{" via #{via}" if via}")
  end

  def self.inv_view_via(item)
    64.times do
      item = item.parent_item
      return nil unless item
      return item.id if !item.in_selector.to_s.empty? && item.id.to_s.match?(INV_ID)
    end
    nil
  end

  # Takes our answer out of the game's text, however it is cut up; every
  # other line passes as it came. A prompt ends an answer with no end.
  def self.inv_view_hook(asked)
    start = /<inventoryViewItem\b[^>]*\bid=["']#{Regexp.escape(asked)}["'][^>]*>/
    buf = nil
    proc do |chunk|
      next chunk unless chunk.is_a?(String)

      before = ''
      if buf
        buf << chunk
      else
        at = chunk.index(start)
        next chunk unless at

        before = chunk[0...at]
        buf = +chunk[at..]
      end
      stop = buf.index(INV_VIEW_END)
      stop = stop ? stop + INV_VIEW_END.size : buf[%r{\A<[^>]*/>}]&.size
      stop ||= buf.index('<prompt') || (buf.size if buf.size > INV_VIEW_MAX)
      unless stop
        next before.delete("\x1f").strip.empty? ? nil : before
      end

      rest = before + buf[stop..]
      inv_view_take(asked, buf[0...stop])
      buf = nil
      DownstreamHook.remove(INV_VIEW_HOOK) rescue nil
      rest.delete("\x1f").strip.empty? ? nil : rest
    end
  end

  def self.inv_view_take(asked, xml)
    v = @inv_view
    return unless v && v[:id] == asked

    head = xml[/\A<[^>]*>/].to_s
    results = head.match?(/\bstate=/) ? [] : inv_view_results(xml)
    @inv_view = v.merge(state: results.empty? ? :failed : :ready, results: results)
  end

  # @return [Array<Hash>] { name: 'LOOK', text:, mono: } for each command the game answered
  def self.inv_view_results(xml)
    xml.scan(%r{<result\b([^>]*[^>/])>(.*?)</result>}m).filter_map do |attrs, body|
      name = StoryParser.attr(attrs, 'command').to_s.strip
      next if name.empty?

      text = body.gsub(%r{<br\s*/?>}i, "\n").gsub(/<[^>]*>/, '').gsub(/&(lt|gt|amp|quot|apos);/) { STORY_ENTITIES[Regexp.last_match(1)] }
      text = text.delete("\r\x1f").gsub(/[ \t]+$/, '').gsub(/\n{3,}/, "\n\n").sub(/\A\n+/, '').rstrip
      { name: name.split.first.upcase, text: text.empty? ? 'Nothing more.' : text[0, 8000], mono: body.match?(/<output class=["']mono/) }
    end
  end
end
