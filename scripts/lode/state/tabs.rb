# Parts attached to one another as tabs.

module Lode
  # --- tabs --------------------------------------------------------------------
  # A layout keeps its groups in settings[slot]['tabs'] = [{ 'ids' => [in the
  # tabs' order], 'host' => id, 'on' => the open one }]. The host is the part
  # the others were attached to: the group sits where it does, and CUSTOMIZE
  # LAYOUT moves and sizes the group by it. Every other part keeps its own
  # saved place, where it goes back to when it is unattached.
  TAB_H = 16 # the strip of tabs, board pixels at 100% text
  TAB_JITTER = 4 # a press that moves less is a click
  TAB_NEVER = %w[prompt].freeze # the command line is always in view

  # The groups as they are now: only parts that are shown, two or more, each
  # in one group. shown: the shown parts' ids.
  # @return [Array<Hash>] { ids:, host:, on: }
  def self.tab_groups(shown = l6_layout[0].keys)
    saved = settings[l6_slot]
    tabs_clean(saved.is_a?(Hash) ? saved['tabs'] : nil, shown).map { |g| { ids: g['ids'], host: g['host'], on: g['on'] } }
  end

  # Groups as they may be saved (a file's too). among: the ids allowed, nil for any.
  def self.tabs_clean(list, among = nil)
    seen = TAB_NEVER.dup
    Array(list.is_a?(Array) ? list : nil).filter_map do |g|
      next unless g.is_a?(Hash) && g['ids'].is_a?(Array)

      ids = g['ids'].grep(String).uniq - seen
      ids &= among if among
      next if ids.size < 2

      seen.concat(ids)
      host = ids.include?(g['host']) ? g['host'] : ids.first
      { 'ids' => ids, 'host' => host, 'on' => ids.include?(g['on']) ? g['on'] : host } # the open one gone: the host opens
    end
  end

  # Saved groups with a part taken out of its own.
  def self.tabs_without(list, id)
    tabs_clean(Array(list).map { |g| g.is_a?(Hash) && g['ids'].is_a?(Array) ? g.merge('ids' => g['ids'] - [id]) : g })
  end

  def self.tabs_save(groups)
    slot = l6_slot
    all = settings[slot].is_a?(Hash) ? settings[slot].dup : {}
    list = tabs_clean(groups.map { |g| g.transform_keys(&:to_s) })
    list.empty? ? all.delete('tabs') : all['tabs'] = list
    settings[slot] = all
    save_settings
  end

  # The places as they are drawn: each group's open part in the group's place,
  # under its strip. While arranging, the host alone, for the whole group.
  # @param raw [Hash] l6_layout's rects
  # @return [Array(Hash, Array<Hash>)] the rects, and the groups with their
  #   place (rect:) and strip (h:)
  def self.l6_framed(raw = l6_layout[0], arrange: @l6_arrange)
    groups = tab_groups(raw.keys)
    return [raw, []] if groups.empty?

    out = LodeMap.detached? ? ['map'] : [] # in a window of its own: no tab here
    groups = groups.filter_map do |g|
      rect = raw[g[:host]]
      next g.merge(rect: rect, h: 0) if arrange

      ids = g[:ids] - out
      next if ids.empty?

      h = (TAB_H * settings['font-scale'].to_f.clamp(1.0, FONT_RANGE.last)).round.clamp(TAB_H, [rect[3] / 3, TAB_H].max)
      g.merge(ids: ids, on: ids.include?(g[:on]) ? g[:on] : ids.first, rect: rect, h: h)
    end
    by = groups.flat_map { |g| (g[:ids] | [g[:host]]).map { |id| [id, g] } }.to_h
    rects = raw.each_with_object({}) do |(id, r), all|
      if (g = by[id])
        next unless id == g[:host]

        arrange ? all[id] = r : all[g[:on]] = tab_body(g)
      else
        all[id] = r
      end
    end
    [rects, groups]
  end

  # The open part's place, under the strip: a part of one shape as large as fits,
  # in the middle. Never past the group's own place: what does not fit is cut off.
  def self.tab_body(g)
    x, y, w, h = g[:rect]
    y += g[:h]
    h = [h - g[:h], 1].max
    return [x, y, w, h] unless (nat = L6_NATURAL[g[:on]])

    z = [w.to_f / nat[0], h.to_f / nat[1]].min.clamp(*L6_ZOOM_RANGE)
    nw = (nat[0] * z).floor
    [x + [(w - nw) / 2, 0].max, y, nw, [(nat[1] * z).floor, h].min]
  end

  # The group a part is in, from the view.
  def self.tab_group_of(l6, id) = ((l6 || {})[:tabs] || []).find { |g| g[:ids].include?(id) }

  # Whether a part is on the board: drawn, or behind another part's tab, by itself or in a module of your own.
  def self.part_on_board?(l6, id)
    return true if part_shown?(l6, id) || tab_group_of(l6, id)

    ((l6 || {})[:panels] || {}).any? { |panel, pn| Array(pn[:parts]).include?(id) && tab_group_of(l6, panel) }
  end

  # What the strips show besides: the lines that came while a tab was behind,
  # and the tab being dragged.
  def self.tabs_view(groups)
    @tab_seen ||= {}
    groups.map do |g|
      news = g[:ids].select do |id|
        next false unless l6_story_id?(id) || L6_FEEDS.include?(id)

        n = story_serial[id]
        @tab_seen[id] = n if id == g[:on] || n < (@tab_seen[id] ||= n)
        n > @tab_seen[id]
      end
      d = @tab_drag
      drag = d && g[:ids].include?(d[:id]) && d[:moved] ? { id: d[:id], x: d[:dx] } : nil
      g.merge(news: news, ids: drag ? (d[:order] & g[:ids]) | g[:ids] : g[:ids], drag: drag, from: drag ? d[:from] : nil)
    end
  end

  # Attaches a part to another as a tab: into its group, or a new one there.
  # What was open there stays open.
  def self.tab_attach(id, to)
    id = id.to_s
    to = to.to_s
    raw, = l6_layout
    return if id == to || ([id, to] & TAB_NEVER).any? || !raw.key?(id) || !raw.key?(to)

    groups = tab_groups(raw.keys)
    return if groups.any? { |g| ([id, to] - g[:ids]).empty? }

    # Taken from a group it was the host of: the rest stay where they are, by the first
    # that can take its place. The doll and the compass keep a shape of their own, so a
    # group of those two goes to where the first of them was.
    if (left = groups.find { |g| g[:host] == id }) && left[:ids].size > 2
      rest = left[:ids] - [id]
      heir = rest.find { |i| !L6_NATURAL.key?(i) } || rest.first
      l6_save(heir, raw[id]) unless L6_NATURAL.key?(heir)
      left[:host] = heir
    end
    groups.each { |g| g[:ids] -= [id] }
    if (g = groups.find { |x| x[:ids].include?(to) })
      # One of two whose other left it alone is a group again with the new one.
      g[:ids] += [id]
    else
      groups << { ids: [to, id], host: to, on: to }
    end
    tabs_save(groups)
    names = { names: custom_names }
    msg "#{l6_name(names, id)} is a tab on #{l6_name(names, to)} now. Drag the tab to move it; right-click it to make it separate again."
  end

  # Makes a part separate again, where it was before (the one the others were
  # attached to keeps its place).
  def self.tab_out(id)
    id = id.to_s
    return unless tab_groups.any? { |g| g[:ids].include?(id) }

    tabs_save(tab_groups.map { |g| g.merge(ids: g[:ids] - [id]) })
    l6_save(id) # last, so over anything put there meanwhile
    LodeMap.recenter if id == 'map'
  end

  def self.tab_select(id)
    groups = tab_groups
    g = groups.find { |x| x[:ids].include?(id) }
    return if g.nil? || g[:on] == id

    (@tab_seen ||= {})[g[:on]] = story_serial[g[:on]]
    g[:on] = id
    tabs_save(groups)
    LodeMap.recenter if id == 'map' # drawn anew: on you again
  end

  # --- the tabs under the mouse ---------------------------------------------------
  # @return [Symbol, nil] as l6_handle
  def self.tab_handle(ev)
    case ev[1]
    when :press
      _l6, _press, id, _tab, x, _y, scale, button = ev
      g = tab_groups.find { |t| t[:ids].include?(id) }
      return nil unless g && button == 1 && scale.to_f.positive?

      l6_take_motion
      _, tabs = l6_framed
      drawn = tabs.find { |t| t[:ids].include?(id) } or return nil
      slots = tab_slots(drawn, custom_names)
      @tab_drag = { id: id, x0: x.to_i, scale: scale.to_f, slots: slots, from: slots.find { |s| s[0] == id }[1], dx: 0, moved: false, order: drawn[:ids] }
      nil
    when :motion
      wait = L6_PAINT - (l6_now - @l6_painted.to_f)
      sleep(wait) if wait.positive?
      x, = l6_take_motion
      return nil unless x && tab_drag_to(x)

      @l6_painted = l6_now
      :view
    when :release
      l6_take_motion
      tab_drag_to(ev[2])
      d = @tab_drag
      @tab_drag = nil
      unless d[:moved]
        tab_select(d[:id])
        return :saved
      end

      groups = tab_groups
      g = groups.find { |t| t[:ids].include?(d[:id]) } or return :view
      g[:ids] = (d[:order] & g[:ids]) | g[:ids]
      tabs_save(groups)
      :saved
    end
  end

  # The dragged tab with the pointer at x: past the middle of the next one, they change places.
  # @return [Boolean] whether it moved
  def self.tab_drag_to(x)
    d = @tab_drag
    dx = ((x.to_i - d[:x0]) / d[:scale]).round
    return false if dx == d[:dx] || (!d[:moved] && dx.abs < TAB_JITTER)

    d[:moved] = true
    d[:dx] = dx
    left = d[:from] + dx
    at = 0
    before = d[:slots].reject { |id, *| id == d[:id] }.count do |_, _, w|
      middle = at + (w / 2.0)
      at += w
      middle < left
    end
    d[:order] = (d[:slots].map(&:first) - [d[:id]]).insert(before, d[:id])
    true
  end

  # --- Attach to another module... --------------------------------------------------
  def self.tab_menu_open(id)
    @tab_menu = l6_layout[0].key?(id.to_s) ? { id: id.to_s, rev: @tab_menu_rev = @tab_menu_rev.to_i + 1 } : nil
  end

  def self.tab_menu_shut(rev) = (@tab_menu = nil if @tab_menu && @tab_menu[:rev] == rev)

  # The open list: the parts one can be attached to, the story first, then by name.
  def self.tab_menu_view(raw, names)
    mn = @tab_menu
    return nil unless mn && raw.key?(mn[:id]) && !@l6_arrange

    mine = tab_groups(raw.keys).find { |g| g[:ids].include?(mn[:id]) }
    ids = raw.keys - TAB_NEVER - (mine ? mine[:ids] : [mn[:id]]) - (LodeMap.detached? ? ['map'] : [])
    list = ids.map { |id| [id, l6_name({ names: names }, id)] }.sort_by { |id, name| [id == 'story' ? 0 : 1, name.downcase] }
    mn.merge(name: l6_name({ names: names }, mn[:id]), list: list.first(100))
  end

  # From the menus: [:dialog, :tab, what, ...].
  def self.tab_menu_event(what, *args)
    case what
    when :pick then tab_menu_open(args[0])
    when :attach
      @tab_menu = nil
      tab_attach(args[0], args[1])
    when :out then tab_out(args[0])
    when :closed then tab_menu_shut(args[0])
    end
  end
end
