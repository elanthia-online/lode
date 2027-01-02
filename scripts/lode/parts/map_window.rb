# The map in a window of its own (DETACH).

module Lode
  # --- the detached map --------------------------------------------------------
  # A second page beside the suite's, open while the map is shown and
  # settings['map']['detached'] is on. It draws what the part would
  # (map_header_layers, map_window) from the same model, and its size and
  # place are kept in settings['map']['window']. Closing it hides the map, as
  # its x does: MAP in the toolbar, or ;map, opens it again.
  MAP_WINDOW = [760, 560].freeze # its size the first time
  MAP_WINDOW_MIN_W = 300 # board pixels its strip needs; a narrower window draws it smaller
  MAP_KEYS_EVERY = 1.0 # seconds between two looks at which keys the macros use

  def self.map_page = @map_page
  def self.map_page_draw(ui, events) = map_page_render(ui, @map_page_view, art, events)

  # From the run loop: opens, redraws or closes the window as the model asks.
  def self.map_page_tick(events, owner)
    view = map_page_view
    return map_page_close unless view

    map_page_save if @map_page_moved && l6_now - @map_page_moved > 2
    return map_page_open(view, events, owner) unless @map_page
    return if view == @map_page_view

    @map_page_view = view
    map_page_refresh
  end

  # What the window draws, or nil when there is none.
  def self.map_page_view
    m = model || {}
    mv = m[:map]
    return nil unless mv && mv[:detached]

    if macro_keys? && (@map_page_keys_at.nil? || l6_now - @map_page_keys_at >= MAP_KEYS_EVERY)
      @map_page_keys_at = l6_now
      @map_page_keys = map_keymap(macro_keymap)
    end
    m.slice(:background, :font, :icons, :icon_color)
     .merge(map: mv, scale: (@l6_geometry || [m[:scale] || 1.0])[0].to_f, size: @map_page_size || MAP_WINDOW,
            keys: m[:dialog] ? nil : @map_page_keys)
  end

  def self.map_page_open(view, events, owner)
    saved = window_clean(settings.dig('map', 'window'))
    saved = nil if saved == :bad
    @map_page_size = saved ? saved.values_at('width', 'height') : MAP_WINDOW
    @map_page_view = view.merge(size: @map_page_size)
    @map_page_first = true
    map_viewers_forget
    token = @map_page_token = Object.new
    props = { bare: true, theme: :dark, size: @map_page_size }
    props[:position] = saved['position'] if saved && saved['position']
    props[:icon] = "#{art[:prefix]}#{AppIcon::FILE}" if AppIcon.page_icon? && File.file?(File.join(DATA_DIR, 'lode', AppIcon::FILE))
    on = { close: proc { events << [:map_win, :closed, token] },
           configure: proc { |ev| events << [:map_win, :configure, token, ev.payload] } }
    if macro_keys?
      on[:keymap] = proc do |ev|
        code = ev.payload[:code].to_s
        state = ev.payload[:state].to_i
        events << (Lode.map_key?(code, state) ? [:map, :key, code] : [:keymap, code, state])
      end
    end
    @map_page = Lich::API.webui_page(owner: owner, id: 'lode_map', title: "#{Char.name} - LODE Map", props: props, on: on) do |ui|
      Lode.map_page_draw(ui, events) # Lich runs this block on its builder: no instance variables of ours here
    end
    Lich::API.webui_refresh(@map_page)
    raise 'the browser did not start' unless Lich::API.webui_open(page: @map_page)
  rescue StandardError => e
    # Back in the suite's window rather than nowhere, and not tried again each pass.
    map_page_close
    LodeMap.detach(false)
    Lich.log "lode: map window: #{e.class}: #{e.message}" rescue nil
    msg 'Could not open a window for the map, so it is back in this one. The reason is in the Lich log.'
  end

  # Shift and an arrow move the map in its own window, Shift+Home goes back to your room, unless a macro has the key.
  # --- the map's keys, wherever the caret is ------------------------------------
  # Shift and an arrow move the map, in the MAP part and behind BATTLE's
  # creatures alike; Shift+Home, or Shift+C while you are not typing, puts it
  # back on you. (Shift+C in a text field stays a capital C.) A macro on one of
  # them keeps it. Off in the map's menu (its setting shift_keys).
  MAP_KEYS_HOME = %w[Home KeyC].freeze

  def self.map_keys?
    return false if LodeMap.settings['shift_keys'] == false || @l6_arrange || simple?

    l6 = model && model[:l6]
    part_shown?(l6, 'map') || battle_map?(l6)
  rescue StandardError
    false
  end

  def self.map_keys_key?(key) = key[1] == 1 && (KB_MAP.key?(key[0]) || MAP_KEYS_HOME.include?(key[0])) && map_keys? && !macro_has?(key)

  # The page's keymap with them in it.
  def self.map_keys_keymap(map)
    return map unless map_keys?

    mine = (KB_MAP.keys + MAP_KEYS_HOME).reject { |code| macro_has?([code, 1]) }.map { |code| { code: code, state: 1, in_text: code != 'KeyC' } }
    mine + map.reject { |k| mine.any? { |m| m[:code] == k[:code] && m[:state] == k[:state] } }
  end

  def self.map_keys_do(code)
    l6 = model && model[:l6]
    if MAP_KEYS_HOME.include?(code)
      LodeMap.center_on_room if part_shown?(l6, 'map')
      battle_map_pan_home
    else
      LodeMap.pan(*KB_MAP[code]) if part_shown?(l6, 'map')
      battle_map_pan_step(*KB_MAP[code]) if battle_map?(l6)
    end
    true
  end

  def self.map_key?(code, state) = state == 1 && (KB_MAP.key?(code) || code == 'Home') && !macro_has?([code, state])

  def self.map_keymap(keys)
    keys + (KB_MAP.keys + ['Home']).select { |code| map_key?(code, 1) }.map { |code| { code: code, state: 1 } }
  end

  # Redraws it. A view Lich refuses leaves the last one up, said once.
  def self.map_page_refresh
    Lich::API.webui_refresh(@map_page)
  rescue StandardError => e
    raise unless e.class.name.to_s.end_with?('SchemaViolationError')

    msg "LODE could not draw the map window (#{e.message.to_s[0, 300]}). Please report it." unless @map_page_refused == e.message
    @map_page_refused = e.message
  end

  # @return [Boolean] whether the suite's own page needs a redraw
  def self.map_page_event(ev)
    _win, kind, token, g = ev
    return false unless @map_page && token.equal?(@map_page_token) # one already closed

    if kind == :closed
      map_page_close
      LodeMap.hide!
      return true
    end
    size = [g[:width].to_i, g[:height].to_i]
    return false unless size.min >= 50 # minimized

    # A new size has a new middle; the first report also means the page is up to be centred.
    changed = @map_page_first || size != @map_page_size
    LodeMap.recenter if changed
    @map_page_first = false
    @map_page_size = size
    @map_page_place = { 'width' => size[0], 'height' => size[1], 'position' => g[:position].to_a.map(&:to_i) }
    @map_page_moved ||= l6_now
    changed
  end

  def self.map_page_save
    @map_page_moved = nil
    return unless @map_page_place && settings['map'].is_a?(Hash)

    settings['map']['window'] = @map_page_place
    save_settings
  end

  def self.map_page_close
    page = @map_page
    return unless page

    map_page_save if @map_page_moved
    @map_page = @map_page_view = @map_page_token = @map_page_size = @map_page_place = @map_page_refused = nil
    map_viewers_forget
    Lich::WebUI.close(page)
    nil
  end

  # The map moved to another page: its box there has viewers of its own.
  def self.map_viewers_forget
    @map_viewers_lock.synchronize { @map_viewers.clear }
    @map_requested = @map_user_scroll = @map_at = @map_box = nil
  end

  def self.map_page_render(ui, v, src, events)
    return ui.text(key: 'wait', content: 'Opening the map...') unless v

    mv = v[:map]
    ui.presentation(always_on_top: true) if (mv[:menu] || {})[:on_top]
    ww, wh = v[:size]
    scale = [v[:scale], ww.to_f / MAP_WINDOW_MIN_W].min.clamp(0.25, 8.0).round(3)
    w = [(ww / scale).floor, 1].max
    h = [((wh - 1) / scale).floor, 1].max # a pixel for WebUI's hidden screen-reader line
    bg = hex_rgb(v[:background]) || BG
    click = { region_activate: proc { |ev| events << [:region, ev.payload[:region].to_s] } }
    focus = nil
    with_look(v) do
      with_font(l6_part_font('map', w, h)) do
        strip = [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: title_px, color: bg }] + l6_part_layers('map', v, src, w, h)
        ui.group(key: 'mapwin', padding: 0, border_width: 0, radius: 0, margin: 0, background: bg) do
          overlay(key: 'mapwin_o', positioned: true, clip_children: true) do
            composite(key: 'back', placement: { x: 0, y: 0 }, width: w, height: h, scale: scale, clip_layers: true,
                      layers: [{ kind: :rectangle, mode: :fill, x: 0, y: 0, w: w, h: h, color: bg }])
            composite(key: 'strip', placement: { x: 0, y: 0 }, width: w, height: Lode.title_px, scale: scale, clip_layers: true,
                      layers: Lode.trim(strip), on: click)
            focus = Lode.map_window(self, events, mv, 0, 0, w, h, scale, bg, nil, top: 0)
          end
          at = [((w - 180) * scale).round.clamp(0, 65_536), (Lode.title_px * scale).round]
          Lode.map_menu(self, events, mv, at)
        end
      end
    end
    if focus
      ui.facility(:focus, focus)
      ui.facility(:focus_revision, mv[:dialog][:rev].to_i.clamp(1, 2_147_483_647))
      ui.facility(:focus_home, focus) if focus_home?
    end
    ui.facility(:keymap, v[:keys]) if v[:keys]
  end
end
