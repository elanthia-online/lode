# The simple page's options (the right-click menus as buttons) and its map in words.

module Lode
  # Entries that only change how the full window is drawn, or need its board.
  SIMPLE_MENU_SKIP = /\A(?:style|back|plain|st_|ink_|tile|target_row|cr_brief|cr_pics|battle-bars|battle-doll|battle-face|battle-form|battle-map|rts_|rtl_|doll|fill_|haz_|tab_|bar\z)/

  # Takes a right-click menu as it is built for the page, and keeps its
  # entries as a list: [:head, words] or [:pick, key, words, confirm, action].
  class SimpleMenu
    attr_reader :items

    def initialize(skip)
      @items = []
      @skip = skip
      @path = []
    end

    def group(key:, label: nil, **)
      @path.push(key)
      return if @path.size == 2 && @skip.match?(key.to_s)

      @items << [:head, label.to_s] if label
      yield
    ensure
      @path.pop
    end

    def button(key:, label:, disabled: false, indicator: nil, checked: nil, confirm: nil, on: {}, **)
      return if disabled || (@path.size < 2 && @skip.match?(key.to_s))

      state = case indicator
              when :check then checked ? ': on' : ': off'
              when :radio then checked ? ': chosen' : ''
              end
      @items << [:pick, [*@path, key].join('.'), "#{label.to_s.delete_suffix('...')}#{state}", confirm, on[:activate]]
    end

    def divider(**) = nil
  end

  # The options that are open: @simple_menu, { part:, region: (a hotbar's button) }.
  def self.simple_menu_state
    sm = simple? && @simple_menu or return nil
    hot_bars_in(sm[:part]).empty? ? sm : sm.merge(hot: hot_menu_of(sm[:part], sm[:region], 0, 0).merge(rev: -1))
  end

  # A part's options: a button that opens them, then each as a button of its own.
  # items: what simple_read says is on the part.
  def self.simple_options(b, m, src, events, id, items, inner)
    name = l6_name(m[:l6], id)
    now = m[:simple_menu]
    open = now && now[:part] == id
    fs = simple_px
    b.button(key: "sp_o_#{id}", label: "#{name} options#{': close' if open}", align: :start, font_size: fs, font_unit: :px,
             on: { activate: proc { events << [:simple, :options, id] } })
    return unless open

    region = now[:region] if items.any? { |it| it[3] == now[:region] }
    b.stack(key: "sp_os_#{id}", gap: 6) do
      Lode.simple_picks(self, "sp_m_#{id}", Lode.simple_menu_items(m, src, events, id, now, region), inner)
      Lode.simple_picks(self, "sp_n_#{id}", Lode.simple_item_menus(events, id, items, region), inner)
    end
  end

  def self.simple_menu_items(m, src, events, id, now, region)
    menu = SimpleMenu.new(SIMPLE_MENU_SKIP)
    if region && now[:hot] && now[:hot][:region]
      hot_button_menu(menu, events, now[:hot])
      return [[:head, "Options of #{now[:hot][:name]}"]] + menu.items
    end

    part_menus(menu, events, [id], m, src, opened: now[:hot])
    v = m[:l6] || {}
    own = (v[:rects] || {}).key?(id) || (v[:tabs] || []).any? { |g| g[:ids].include?(id) }
    menu.items.reject { |it| it[1] == "l6cm_#{id}_-1.hide" || it[1] == "l6cm_#{id}.hide" ? !own : false }
  end

  # The menus of what is on the part: each button of a hotbar, each container of the inventory.
  def self.simple_item_menus(events, id, items, region)
    picks = items.filter_map do |kind, words, _, key, event|
      next unless kind == :button

      if hot_bar_of(key.to_s) then [key, words, [:simple, :options, id, key]] unless key == region
      elsif event[1] == :inv && event[2] && event[2][:kind] == :box then [key, words, [:simple, :inv_menu, event[2]]]
      end
    end
    return [] if picks.empty?

    [[:head, id == 'inventory' ? 'Menu of a container' : 'Options of one button']] +
      picks.map { |key, words, event| [:pick, key, "Options: #{words}", nil, proc { events << event }] }
  end

  def self.simple_picks(b, key, items, inner)
    items.slice_when { |a, c| a[0] != c[0] }.each_with_index do |run, i|
      if run[0][0] == :head then b.text(key: "#{key}_h#{i}", content: run.last[1], emphasis: :strong, font_size: simple_px, font_unit: :px)
      else
        list = run.map { |_, k, words, ask, go| [k.to_s.gsub(/[^\w:.-]/, '_'), words, words, go, ask] }
        simple_buttons(b, "#{key}_g#{i}", list, inner)
      end
    end
  end

  # The modules that are off the layout, each to bring back.
  def self.simple_hidden(b, m, events, inner)
    v = m[:l6] || {}
    ids = (v[:hidden] || []).select { |id| SIMPLE_ORDER.include?(id) || id.start_with?('cs_', 'cp_') } - simple_ids(v)
    return if ids.empty?

    open = (m[:simple_open] || []).include?('hidden')
    fs = simple_px
    b.stack(key: 'sp_p_hidden', gap: 6) do
      Lode.simple_heading(self, 'sp_h_hidden', 'Hidden modules')
      button(key: 'sp_t_hidden', label: "#{open ? 'Close' : 'List'} the hidden modules (#{ids.size})", align: :start, font_size: fs, font_unit: :px,
             on: { activate: proc { events << [:simple, :toggle, 'hidden'] } })
      if open
        list = ids.map { |id| ["sp_w_#{id}", "Bring back #{Lode.l6_name(v, id)}", "Bring back #{Lode.l6_name(v, id)}", proc { events << [:region, "l6_show_#{id}"] }] }
        Lode.simple_buttons(self, 'sp_g_hidden', list, inner)
      end
    end
  end

  # The map in words: the room, its ways out and where each leads, and what the
  # map's menu does for a room. @return [String, nil] the open box's cid, to take the focus
  def self.simple_map(b, m, events, inner)
    mw = m[:map_words] || {}
    fs = simple_px
    say = ->(key, text) { b.text(key: key, content: text[0, 4000], font_size: fs, font_unit: :px) }
    act = ->(*a) { proc { events << [:map, :menu, *a] } }
    ways = []
    if mw[:room]
      title = mw[:title].to_s.empty? ? 'A room with no name' : mw[:title]
      say.('sp_map_room', "#{mw[:found] ? 'The room you looked up, not where you are' : 'You are here'}: #{title}, room #{mw[:room]}" \
                          "#{mw[:map] ? ", on the map #{mw[:map]}" : ', on no map'}")
      say.('sp_map_mates', "Your characters: #{mw[:mates].join('; ')}") if mw[:mates]&.any?
      say.('sp_map_note', "Your note: #{mw[:note]}") unless mw[:note].to_s.strip.empty?
      ways = mw[:ways].map { |id, said, to| ["sp_way_#{id}", "#{said}: #{to}", "#{said}: goes to #{to}", proc { events << [:simple, :walk, id] }] }
      say.('sp_map_none', 'The map knows no way out of it') if ways.empty?
      simple_buttons(b, 'sp_map_ways', ways, inner) unless ways.empty?
    else
      say.('sp_map_room', 'The map does not know this room')
    end
    tools = []
    if mw[:found]
      tools << ['sp_map_go', 'Walk there', "Walk there: to room #{mw[:room]}", proc { events << [:simple, :walk, mw[:room]] }]
      tools << ['sp_map_back', 'Back to my room', 'Back to my room: the map follows you again', act.(:follow)]
    end
    tools << ['sp_map_find', 'Find a room', 'Find a room by its number or words from its name', act.(:find)]
    if mw[:room]
      word = mw[:note].to_s.strip.empty? ? 'Add a note' : 'Edit the note'
      tools << ['sp_map_write', word, "#{word}: to room #{mw[:room]}", act.(:note)]
    end
    if (mode = mw[:track])
      together = mode == 'group'
      tools << ['sp_map_track', "Show my characters: #{mode == 'off' ? 'off' : 'on'}", "Show my characters on this computer: #{mode == 'off' ? 'off' : 'on'}", act.(:track, mode == 'off' ? 'track' : 'off')]
      tools << ['sp_map_group', "Keep my group together: #{together ? 'on' : 'off'}", "Keep my group together: #{together ? 'on' : 'off'}", act.(:track, together ? 'track' : 'group')]
      tools << ['sp_map_call', 'Bring my group to its leader now', 'Bring my group to its leader now', act.(:track_call)] if together
    end
    simple_buttons(b, 'sp_map_tools', tools, inner)
    return nil unless mw[:dialog]

    cid = nil
    b.overlay(key: 'sp_map_box', positioned: true, width: inner, height: mw[:dialog][:kind] == :find ? 110 : 220) do
      cid = Lode.map_dialog(self, mw[:dialog], Lode.map_procs(events), events, 0, 0, inner)
    end
    cid
  end
end
