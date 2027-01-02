# The map: rooms, pictures and notes.

# --- the map: ;map's window as an L6 part -------------------------------------
# What ;map (elanthia-online's map.lic) shows and does, kept here and drawn by
# Lode.map_window: the map for your room, the ring on you, tag and
# location crosses, notes (shared with ;map, data/<game>/map_notes.json), the
# links between maps, Find room, fix mode, and every setting in ;map's menu.
# The first run starts from ;map's own saved settings. ;map typed while L6 is
# showing opens this one (--map-command=off lets it start ;map's own window).
module LodeMap
  DEFAULTS = {
    'follow' => true, 'keep_centered' => true, 'expanded_canvas' => true, 'dark_mode' => false, 'opacity' => 1.0,
    'global_scale' => 1.0, 'global_scale_enabled' => false, 'map_scale' => {}, 'hide_scrollbars' => false,
    'dynamic_indicator_size' => false, 'detached' => false, 'window_on_top' => false, 'exit_labels' => 'room',
    'exit_compass' => false, # the rooms your compass moves lead to, lit on the map
    'show_uid' => false, # the room's unique number in the heading, after Lich's
    'shift_keys' => true # Shift and an arrow move the map wherever the caret is (parts/map_window.rb)
  }.freeze
  # ;map's settings names, for the first run.
  IMPORT = {
    'follow_mode' => 'follow', 'keep_centered' => 'keep_centered', 'expanded_canvas' => 'expanded_canvas',
    'dark_mode' => 'dark_mode', 'opacity' => 'opacity', 'global_scale' => 'global_scale',
    'global_scale_enabled' => 'global_scale_enabled', 'hide_scrollbars' => 'hide_scrollbars',
    'dynamic_indicator_size' => 'dynamic_indicator_size'
  }.freeze
  # ;map's links between maps: [map, x1, x2, y1, y2, target map, target x, target y].
  MAP_LINKS = [
    ['TI-teras.gif', 1962, 2238, 68, 192, 'TI-wilds.gif', 840, 1252],
    ['TI-teras.gif', 710, 972, 2130, 2260, 'WL-wehnimers.gif', 2338, 1070],
    ['TI-wilds.gif', 1124, 1412, 604, 682, 'TI-vtull.gif', 2276, 1638],
    ['TI-wilds.gif', 678, 1006, 1218, 1296, 'TI-teras.gif', 2100, 130],
    ['TI-wilds.gif', 1448, 1776, 1386, 1464, 'EN-victory.gif', 660, 1340],
    ['TI-vtull.gif', 2156, 2380, 1556, 1636, 'TI-wilds.gif', 1246, 654],
    ['WL-wehntower.gif', 1448, 1738, 1284, 1414, 'WL-wehnimers.gif', 2182, 464],
    ['WL-wehnimers.gif', 2198, 2314, 364, 480, 'WL-wehntower.gif', 1622, 1332],
    ['WL-wehnimers.gif', 2296, 2380, 1020, 1104, 'TI-teras.gif', 858, 1010],
    ['EN-victory.gif', 548, 724, 1256, 1332, 'TI-wilds.gif', 1634, 1428],
    ['EN-dragonspine.gif', 2038, 2130, 2180, 2272, 'EN-victory.gif', 1654, 218],
    ['EN-victory.gif', 1628, 1720, 144, 236, 'EN-dragonspine.gif', 2092, 2218]
  ].freeze
  MARKER = 58 # ;map's fixed ring size
  MATE_TEXT = 11 # your other characters' names
  MATE_HIGH = 15
  MATE_MOST = 3 # of them in one room by name, then how many more
  MARKS_MAX = 400 # crosses drawn at most (a canvas takes 512 layers)
  CENTER_HOLD = 1.5 # seconds a request to centre rides on the renders
  USER_SCROLL_GRACE = 2.0 # Keep Centered waits this long after you pan
  MENU_FULL_SECS = 120 # the long menu lists stop being sent after this, if the menu never said it closed
  MAX_CANVAS = 32_768 # pixels a side, for the zoom ceiling
  CACHE = 'mapcache' # under data/lode: the maps the page has been given

  class << self
    attr_reader :map

    # A fresh start (Lich keeps module state between runs of a script).
    def start(events)
      @events = events
      @map = @fake_room = @followed_count = @active_tag = @active_location = @dialog = nil
      @center = @center_sig = @center_point = @note_target = @menu_full = @geom = nil
      @backdrop = @link_point = @menu_from = nil
      @fix_mode = @fix_click = @diag = @menu_open = @temp_unfollow = nil
      @exit_map = @exit_view = @exit_words = @ways = nil
      @menu_rev = @dialog_rev = @center_rev = 0
      @images = {}
      @rooms = {}
      @marks = {}
      @mapdata = nil
      @mapdata_lock ||= Mutex.new
      settings
      place!
      # The map list takes a pass over every room: read it now, off the loop.
      @mapdata_thread = Thread.new do
        mapdata
      rescue StandardError
        nil
      end
    end

    def stop
      @mapdata_thread&.kill
      @events = nil
    end

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    def suite = Lode.settings

    # This part's settings, inside the suite's. The first time, ;map's own.
    def settings
      suite['map'] = import_map_settings unless suite['map'].is_a?(Hash)
      s = suite['map']
      DEFAULTS.each { |k, v| s[k] = v.is_a?(Hash) ? v.dup : v if s[k].nil? }
      s
    end

    def save = Lode.save_settings

    def import_map_settings
      s = DEFAULTS.to_h { |k, v| [k, v.is_a?(Hash) ? v.dup : v] }
      old = (Lich::Common::Settings.db_adapter.get_settings('map', ':') rescue nil)
      return s unless old.is_a?(Hash) && !old.empty?

      IMPORT.each { |from, to| s[to] = old[from] unless old[from].nil? }
      s['opacity'] = s['opacity'].to_f.clamp(0.1, 1.0)
      s['global_scale'] = s['global_scale'].to_f.clamp(0.1, 10.0)
      if old['map_scale'].is_a?(Hash)
        s['map_scale'] = old['map_scale'].to_h { |k, v| [File.basename(k.to_s), v.to_f.clamp(0.1, 10.0)] }
      end
      Lode.msg "The map part starts from ;map's saved settings (zoom, follow, dark mode...)."
      s
    end

    # ;map's window size for this character, for the part's first size.
    def start_size
      old = (Lich::Common::Settings.db_adapter.get_settings('map', "#{XMLData.game}:#{Char.name}") rescue nil)
      w = old.is_a?(Hash) ? old['window_width'].to_i : 0
      h = old.is_a?(Hash) ? old['window_height'].to_i : 0
      w >= 200 && h >= 150 ? [w, h] : Lode::MAP_START
    end

    # The first time (or after a reset), into the largest free space of the
    # arrangement there is, so the other parts stay where they are.
    def place!(force: false, size: nil)
      slot = Lode.l6_slot
      saved = suite[slot].is_a?(Hash) ? suite[slot] : {}
      return if saved.key?('map') && !force
      # A resolution board starts with the map where it lays it out (Custom 1
      # and your own layouts: in the largest free space, as below).
      return (Lode.l6_save('map', Lode.l6_default('map'), on: true) if force) if slot.start_with?('board-')

      rects, = Lode.l6_framed(arrange: true)
      rects = rects.reject { |id, _| id == 'map' }
      Lode.l6_save('map', Lode.l6_free_spot(rects, *(size || start_size)), on: true)
    end

    def shown?
      slot = Lode.l6_slot
      r = suite[slot].is_a?(Hash) ? suite[slot]['map'] : nil
      r.is_a?(Array) ? r[4] != false : Lode.l6_default_on?('map')
    end

    # Behind another part's tab: MAP and ;map bring it to the front.
    def behind? = !detached? && Lode.tab_groups.any? { |g| g[:ids].include?('map') && g[:on] != 'map' }

    def show!
      return Lode.tab_select('map') if shown? && behind?
      return if shown?

      request_center if settings['keep_centered'] # open on you
      Lode.l6_save('map', on: true)
    end

    def hide!
      @dialog = nil
      @menu_open = false
      Lode.l6_save('map', on: false)
      Lode.prompt_refocus
    end

    # Whether the map has a window of its own (while it is shown).
    def detached? = suite['map'].is_a?(Hash) && suite['map']['detached'] == true

    def detach(on)
      settings['detached'] = on ? true : false
      @menu_open = false
      save
      request_center
      Lode.prompt_refocus
    end

    # The view on you again (Keep Centered), after its window changed size.
    def recenter = (request_center if settings['keep_centered'])

    def follow? = @temp_unfollow ? false : settings['follow'] ? true : false

    # Follow on or off as you chose it (saved); a found room turns it off for now only.
    def set_follow(on)
      settings['follow'] = on
      @temp_unfollow = false
      @fake_room = nil if on
      @followed_count = nil
      save
    end

    def scale_for(name)
      s = settings
      v = s['global_scale_enabled'] ? s['global_scale'] : (s['map_scale'][name] || s['global_scale'])
      v.to_f.clamp(0.1, max_scale(name))
    end

    # The most a map can be zoomed: 10x, or less where its canvas would pass
    # MAX_CANVAS pixels a side (a composite takes 65536 at most).
    def max_scale(name)
      img = name && image(name, settings['dark_mode'] ? true : false)
      return 10.0 unless img

      side = img[1].max * (settings['expanded_canvas'] ? 2 : 1)
      (MAX_CANVAS.to_f / side).clamp(0.1, 10.0)
    end

    def set_scale(v)
      v = v.to_f.clamp(0.1, max_scale(@map)).round(4)
      s = settings
      if s['global_scale_enabled']
        s['global_scale'] = v
      elsif @map
        s['map_scale'] = s['map_scale'].merge(@map => v)
      end
      save
      request_center
    end

    # Ctrl+wheel: ;map's 10% steps.
    def zoom(factor) = set_scale(scale_for(@map) * factor)

    # - and +: the Scale menu's steps, then 10% at a time past them.
    def step_zoom(up)
      cur = scale_for(@map)
      steps = Lode::MAP_SCALES
      nxt = up ? steps.find { |v| v > cur + 0.001 } : steps.reverse.find { |v| v < cur - 0.001 }
      set_scale(nxt || cur * (up ? 1.1 : 0.9))
    end

    def request_center = (@center_wanted = true)

    # --- rooms and maps ------------------------------------------------------
    def coords(room)
      return nil unless room

      if room.respond_to?(:image_coords) && room.image_coords
        room.image_coords
      elsif room.respond_to?(:map_x) && room.map_x && room.respond_to?(:map_y) && room.map_y
        size = room.respond_to?(:map_roomsize) && room.map_roomsize ? room.map_roomsize : 5
        [room.map_x - size, room.map_y - size, room.map_x + size, room.map_y + size]
      end
    end

    def rooms_on(name)
      @rooms[name] ||= Room.list.select { |r| r && r.image == name }.freeze
    end

    def room_at(x, y)
      return nil unless @map

      rooms_on(@map).find do |room|
        c = coords(room)
        c && x.between?(c[0], c[2]) && y.between?(c[1], c[3])
      end
    end

    def link_at(x, y)
      MAP_LINKS.find { |l| l[0] == @map && x.between?(l[1], l[2]) && y.between?(l[3], l[4]) }
    end

    # The room the ring is on: you, or the room found while not following.
    def marker_room
      return Room.current unless @fake_room

      Room[@fake_room]
    rescue StandardError
      nil
    end

    def change_map(name)
      return if name.nil? || name == @map

      @map = name
      @dialog = nil if @dialog && @dialog[:kind] == :note
      request_center
    end

    # Each new room while following: its map, centred on you.
    def tick_follow
      return unless follow?

      count = XMLData.room_count
      return if count == @followed_count

      @followed_count = count
      room = Room.current
      change_map(room.image) if room&.image
    end

    # Map names and the Maps menu, from the map tags in the rooms (as ;map does).
    def mapdata
      @mapdata_lock.synchronize { @mapdata ||= build_mapdata }
    end

    # The rooms have other pictures now (MapPack): what was remembered about them goes, here and in ;map.
    def pictures_changed(names)
      return unless @mapdata_lock

      menu = build_mapdata
      @mapdata_lock.synchronize { @mapdata = menu }
      @images&.delete_if { |(name, _dark), _| names.include?(name) }
      [@rooms, @marks, @tag_lists].each { |kept| kept&.clear }
      @exit_map = @exit_view = @exit_words = nil
      @map = nil if @map && rooms_on(@map).empty?
      @followed_count = nil # your room's map again
      ElanthiaMap::MapData.instance_variable_set(:@data, nil) if defined?(ElanthiaMap::MapData)
    end

    def map_key(file) = file.to_s.sub(/\.[^.]*\z/, '').sub(/-\d+\z/, '')

    def build_mapdata
      data = {}
      Room.list.each do |room|
        next unless room&.image

        key = map_key(room.image)
        map = (data[key] ||= { name: nil, shortname: nil, categories: {}, filename: room.image })
        Array(room.tags).each do |tag|
          next unless tag.is_a?(String)

          case tag
          when /\Ameta:mapname:(.*)\z/ then map[:name] ||= Regexp.last_match(1)
          when /\Ameta:mapshortname:(.*)\z/ then map[:shortname] ||= Regexp.last_match(1)
          when /\Ameta:mapcategory:(.*?)(?::(.*))?\z/ then map[:categories][Regexp.last_match(1)] = Regexp.last_match(2)
          end
        end
      end
      data.each do |key, map|
        map[:name] ||= key
        short = (map[:shortname] ||= map[:name])
        map[:categories].each_key { |k| map[:categories][k] ||= short }
      end
      title = ->(m) { (m[:shortname] || m[:name] || m[:filename]).to_s }
      entry = ->(m) { [title.(m), m[:filename]].freeze }
      sorted = ->(list) { list.sort_by { |m| title.(m).downcase }.map(&entry).freeze }
      maps = data.values.sort_by { |m| m[:name].to_s.downcase }
      cats = Hash.new { |h, k| h[k] = [] }
      maps.each { |m| m[:categories].each_key { |c| cats[c] << m } }
      {
        names: data.transform_values { |m| m[:name] }.freeze,
        menu: { categories: cats.keys.sort_by(&:downcase).map { |c| [c, sorted.(cats[c])].freeze }.freeze,
                all: maps.map(&entry).freeze,
                uncategorized: sorted.(maps.select { |m| m[:categories].empty? }) }.freeze
      }.freeze
    end

    def map_name(file)
      md = @mapdata
      (md && md[:names][map_key(file)]) || file
    end

    # The image the page shows: copied once into data/lode/mapcache
    # (WebUI only serves files from data), the dark one if Dark Mode and ;map
    # has it. @return [Array(String, Array), nil] url and natural size
    def image(name, dark)
      return @images[[name, dark]] || nil if @images.key?([name, dark])

      @images[[name, dark]] = begin
        src = File.join(MAP_DIR, name)
        file = name
        if dark
          d = src.sub(%r{[/\\]maps[/\\]}, '/maps-dark/')
          if d != src && File.file?(d)
            src = d
            file = "dark-#{name}"
          end
        end
        raise "no file #{src}" unless File.file?(src)

        dir = File.join(DATA_DIR, 'lode', CACHE)
        dest = File.join(dir, file)
        unless File.file?(dest) && File.size(dest) == File.size(src) && File.mtime(dest) >= File.mtime(src)
          FileUtils.mkdir_p(dir)
          FileUtils.cp(src, dest, preserve: true)
        end
        url = Lode.art[:prefix].to_s + "#{CACHE}/" + file.gsub(/[^A-Za-z0-9._-]/) { |c| c.bytes.map { |byte| format('%%%02X', byte) }.join }
        [url, Lich::WebUI::ImageSize.read(src)].freeze
      rescue StandardError => e
        Lode.debug "map image #{name}: #{e.message}"
        false
      end
      @images[[name, dark]] || nil
    end

    # --- what the part draws (the snapshot's map:) ----------------------------
    # behind: BATTLE draws the map behind its creatures, so it is wanted while the part is hidden too.
    def state(behind: false)
      @backdrop = nil
      return nil unless Lode.board?(suite['design']) && (shown? || behind)

      view = drawn
      @backdrop = view if behind
      shown? ? view : nil
    end

    # What state last made, for BATTLE's background (nil where it was not asked for that):
    # the same view, so the map, its zoom, FOLLOW and its menu are the part's own.
    def backdrop = @backdrop

    def drawn
      s = settings
      tick_follow
      @map ||= Room.current&.image
      room = marker_room
      view = { detached: detached?, follow: follow?, fix: @fix_mode ? true : false, hide_scrollbars: s['hide_scrollbars'] ? true : false,
               menu_key: "map_menu_#{@menu_rev}", menu_open: @menu_open ? true : false, dialog: @dialog,
               room: room&.id, uid: (heading_uid(room) if s['show_uid']), show_uid: s['show_uid'] ? true : false, shift_keys: s['shift_keys'] != false, file: @map, track: Lode.track_mode, apart: Lode.track_view, global: s['global_scale_enabled'] ? true : false, menu_from: @menu_from }
      img, plain = @map && map_picture(@map, s['dark_mode'] ? true : false)
      unless img
        @geom = nil
        view[:note] = @map ? "No map image for #{@map}" : 'No map for this room'
        return view.merge(menu: menu_state(room))
      end

      url, (nw, nh) = img
      scale = scale_for(@map)
      iw = [(nw * scale).to_i, 1].max
      ih = [(nh * scale).to_i, 1].max
      expanded = s['expanded_canvas'] ? true : false
      cw, ch = expanded ? [iw * 2, ih * 2] : [iw, ih]
      ox = (cw - iw) / 2
      oy = (ch - ih) / 2
      @geom = [scale, ox, oy]
      c = room && room.image == @map ? coords(room) : nil
      marker = c && marker_rect(c, scale, ox, oy)
      view.merge!(title: map_name(@map), src: url, size: [iw, ih], canvas: [cw, ch], offset: [ox, oy], zoom: scale,
                  opacity: s['opacity'].to_f, marker: marker, exits: exit_view(room, plain, scale, ox, oy), links: links(scale, ox, oy), notes: note_marks(scale, ox, oy),
                  tags: marks(:tag, @active_tag, scale, ox, oy), locations: marks(:location, @active_location, scale, ox, oy),
                  tip: "#{map_name(@map)} (#{@map})#{room ? " - room #{room.id}#{room.title&.first ? ": #{room.title.first}" : ''}" : ''}",
                  mates: mates(scale, ox, oy, cw, ch),
                  center: center(room, marker, scale, expanded, ox, oy, iw, ih), focus: focus(marker, scale, ox, oy, iw, ih))
      view.merge(menu: menu_state(room))
    end

    # Your other characters on this map: a ring for each room (none in your own,
    # which has yours) and their names under it, over it at the map's foot.
    # @return [Array<Hash>] ring: [x, y, w, h] or nil, plate: [x, y, w, h], names:, lost: one of them is apart from the group
    def mates(scale, ox, oy, cw, ch)
      mine = Room.current&.id
      Lode.track_spots.group_by { |_, id, _| id }.filter_map do |id, who|
        room = Room[id]
        c = room && room.image == @map ? coords(room) : nil
        next unless c

        x, y, w, h = id == mine ? marker_rect(c, scale, ox, oy) : box(c, scale, ox, oy).then { |bx, by, bw, bh| [[bx - 5, 0].max, [by - 5, 0].max, bw + 10, bh + 10] }
        who = who.sort_by { |name, _, lost| [lost ? 0 : 1, name] }
        all = who.map(&:first)
        names = all.size > MATE_MOST + 1 ? "#{all.first(MATE_MOST).join(', ')} and #{all.size - MATE_MOST} more" : all.join(', ')
        wide = (Lode.text_w(names, MATE_TEXT, strong: true) / Lode.font_scale).ceil + 8
        at = y + h + 2
        at = [y - MATE_HIGH - 2, 0].max if at + MATE_HIGH > ch
        { ring: id == mine ? nil : [x, y, w, h], plate: [(x + ((w - wide) / 2)).clamp(0, [cw - wide, 0].max), at, wide, MATE_HIGH], names: names, tip: (all.join(', ')[0, 400] if names != all.join(', ')), lost: who.any?(&:last) }
      end
    end

    # The spot BATTLE keeps in the middle of its background: the ring, else where
    # a link to this map led, else the middle of the map.
    def focus(marker, scale, ox, oy, iw, ih)
      return [marker[0] + (marker[2] / 2), marker[1] + (marker[3] / 2)] if marker
      return [(@link_point[1] * scale).to_i + ox, (@link_point[2] * scale).to_i + oy] if @link_point && @link_point[0] == @map

      [ox + (iw / 2), oy + (ih / 2)]
    end

    # ;map's ring: 58 pixels, or the room's own size grown when zoomed out.
    def marker_rect(c, scale, ox, oy)
      x1, y1, x2, y2 = c
      if settings['dynamic_indicator_size']
        bw = (x2 - x1) * scale
        bh = (y2 - y1) * scale
        boost = scale < 1.0 ? 1.0 + ((1.0 - scale) * 4.0) : 1.0
        mw = (bw * boost).to_i
        mh = (bh * boost).to_i
        mx = (x1 * scale).to_i - ((mw - bw) / 2).to_i + ox
        my = (y1 * scale).to_i - ((mh - bh) / 2).to_i + oy
      else
        mw = mh = MARKER
        mx = ((x1 + x2) / 2.0 * scale).to_i - (mw / 2) + ox
        my = ((y1 + y2) / 2.0 * scale).to_i - (mh / 2) + oy
      end
      mw = [mw, 10].max
      mh = [mh, 10].max
      [mx.clamp(0, 65_536), my.clamp(0, 65_536), mw, mh, ([mw, mh].min / 2.0 * 0.2).clamp(2, 8).round]
    end

    def box(c, scale, ox, oy)
      x1, y1, x2, y2 = c
      [((x1 * scale).to_i + ox).clamp(0, 65_536), ((y1 * scale).to_i + oy).clamp(0, 65_536),
       [((x2 - x1) * scale).to_i, 10].max, [((y2 - y1) * scale).to_i, 10].max]
    end

    # The rooms with the chosen tag (blue) or in the chosen location (green).
    def marks(kind, value, scale, ox, oy)
      return nil unless value && @map

      @marks.clear if @marks.size > 40 # one per zoom step and filter
      @marks[[kind, value, @map, scale, ox, oy]] ||= begin
        rooms = rooms_on(@map).select { |r| kind == :tag ? Array(r.tags).include?(value) : r.location.to_s == value }
        rooms.filter_map { |r| (c = coords(r)) && box(c, scale, ox, oy) }.first(MARKS_MAX).freeze
      end
    end

    # The tags and locations on this map, for their menus (;map's filters).
    def tag_lists
      return [nil, nil] unless @map

      @tag_lists ||= {}
      @tag_lists[@map] ||= begin
        rooms = rooms_on(@map)
        tags = rooms.flat_map { |r| Array(r.tags) }.compact.select { |t| t.is_a?(String) }
                    .reject { |t| t =~ /\A(silver-cost|meta:)/ }.uniq.sort_by(&:downcase)
        locs = rooms.map(&:location).compact.reject { |l| l == false }.map(&:to_s).uniq.sort_by(&:downcase)
        [tags.freeze, locs.freeze].freeze
      end
    end

    def links(scale, ox, oy)
      MAP_LINKS.select { |l| l[0] == @map }.map do |l|
        [(l[1] * scale).to_i + ox, (l[3] * scale).to_i + oy, (l[2] * scale).to_i + ox, (l[4] * scale).to_i + oy,
         "Click for #{map_name(l[5])}"]
      end
    end

    # --- notes (the same file ;map keeps) -------------------------------------
    def notes_path = File.join(DATA_DIR, XMLData.game.to_s, 'map_notes.json')

    def notes
      path = notes_path
      mt = File.file?(path) ? File.mtime(path) : nil
      return @notes if @notes && @notes_mtime == mt

      @notes_mtime = mt
      @notes = (mt && JSON.parse(File.read(path)) rescue nil)
      @notes = {} unless @notes.is_a?(Hash)
      @notes
    end

    def note_marks(scale, ox, oy)
      all = notes
      @note_marks = nil unless @note_marks && @note_marks[0] == [all.object_id, @map, scale, ox, oy]
      (@note_marks ||= [[all.object_id, @map, scale, ox, oy], all.filter_map do |id, text|
        room = Room[id.to_i]
        next unless room&.image == @map && (c = coords(room))

        x, y, w, h = box(c, scale, ox, oy)
        [x, y, w, h, text.to_s[0, 240]]
      end.first(MARKS_MAX / 2).freeze])[1]
    end

    def save_notes(all, room_id, deleted: false)
      FileUtils.mkdir_p(File.dirname(notes_path))
      File.write(notes_path, JSON.generate(all))
      @notes = nil
      respond "[map notes: #{deleted ? 'deleted' : 'saved'} for room #{room_id}]"
      true
    rescue StandardError => e
      respond "[map notes: error saving - #{e.message}]"
      false
    end

    # --- centring -------------------------------------------------------------
    # Keep Centered: on you, whenever you move or the map changes. A move made
    # within 2 seconds of panning waits until you have stopped for 2 seconds,
    # then centres on where you are (it is not dropped). Otherwise the middle
    # of a new map, or the spot a link between maps points at.
    def center(room, marker, scale, expanded, ox, oy, iw, ih)
      sig = [@map, room&.id, scale, expanded, settings['keep_centered']]
      panned = Lode.map_user_scroll_at
      settled = panned.nil? || now - panned > USER_SCROLL_GRACE
      if sig != @center_sig || @center_wanted || @center_point || (@center_waiting && settled)
        changed = @center_sig.nil? || @center_sig.values_at(0, 2, 3) != sig.values_at(0, 2, 3)
        @center_sig = sig
        target = if @center_point
                   [(@center_point[0] * scale).to_i + ox, (@center_point[1] * scale).to_i + oy]
                 elsif settings['keep_centered'] && marker
                   [marker[0] + (marker[2] / 2), marker[1] + (marker[3] / 2)]
                 elsif changed || @center_wanted
                   [ox + (iw / 2), oy + (ih / 2)]
                 end
        fresh = changed || @center_wanted || @center_point || settled
        @center_waiting = target && !fresh ? true : false
        @center = [target, @center_rev += 1, now + CENTER_HOLD] if target && fresh
        @center_wanted = false
        @center_point = nil
      end
      @center && now < @center[2] ? [*@center[0], @center[1]] : nil
    end

    # A step by the keyboard: dx, dy of -1, 0 or 1.
    def pan(dx, dy)
      to = Lode.map_step(dx, dy) or return
      @center = [to, @center_rev += 1, now + CENTER_HOLD]
      @center_waiting = false
    end

    # An arrow, or Home.
    def key(code) = code == 'Home' ? center_on_room : pan(*Lode::KB_MAP[code])

    # The view back on your room (or the one found), on its own map when another was picked.
    def center_on_room
      room = marker_room
      c = coords(room) or return
      change_map(room.image) if room.respond_to?(:image)
      @center_point = [(c[0] + c[2]) / 2.0, (c[1] + c[3]) / 2.0]
    end

    # The game's own number of a room (a room met from several sides has more: the first).
    def heading_uid(room)
      uid = Array(room&.uid).first
      uid && "u#{uid.to_s.sub(/\Au/i, '')}"
    rescue StandardError
      nil
    end

    # --- the menu ----------------------------------------------------------------
    def menu_state(room)
      s = settings
      full = @menu_full && now - @menu_full < MENU_FULL_SECS
      note_room = @note_target || room&.id
      m = { full: full ? true : false, keep_centered: s['keep_centered'] ? true : false, expanded: s['expanded_canvas'] ? true : false,
            dark: s['dark_mode'] ? true : false, dynamic: s['dynamic_indicator_size'] ? true : false,
            global: s['global_scale_enabled'] ? true : false, scale: scale_for(@map), opacity: s['opacity'].to_f,
            on_top: (detached? ? s['window_on_top'] : suite['on-top']) ? true : false, diag: @diag ? true : false,
            compass: s['exit_compass'] ? true : false, exit_labels: exit_mode, exit_choice: @map && exit_map(@map) ? true : false,
            track: Lode.track_mode, note_room: note_room, note_exists: note_room ? notes.key?(note_room.to_s) : false }
      return m unless full

      tags, locs = tag_lists
      m.merge(maps: @mapdata && @mapdata[:menu], tags: tags, locations: locs, active_tag: @active_tag, active_location: @active_location)
    end

    def menu_action(action, arg = nil)
      s = settings
      flip = ->(key) { s[key] = !s[key]; save }
      case action
      when :follow then set_follow(!follow?)
      when :keep_centered then flip.('keep_centered'); request_center
      when :expanded then flip.('expanded_canvas'); request_center
      when :dark then flip.('dark_mode')
      when :scrollbars then flip.('hide_scrollbars')
      when :show_uid then flip.('show_uid')
      when :shift_keys then flip.('shift_keys')
      when :compass then flip.('exit_compass')
      when :dynamic then flip.('dynamic_indicator_size')
      when :global_scale then flip.('global_scale_enabled'); request_center
      when :scale then set_scale(arg)
      when :opacity then s['opacity'] = arg.to_f.clamp(0.1, 1.0); save
      when :map then change_map(arg); request_center
      when :exit_labels then s['exit_labels'] = arg; save
      when :tag then @active_tag = arg
      when :location then @active_location = arg
      when :find then open_dialog(kind: :find)
      when :track then Lode.track_set(arg)
      when :track_call then Lode.track_call
      when :note then open_note(@note_target || marker_room&.id)
      when :on_top
        detached? ? s['window_on_top'] = !s['window_on_top'] : suite['on-top'] = !suite['on-top']
        save
      when :detached then detach(!detached?)
      when :fix then fix_mode(!@fix_mode)
      when :diag then @diag = !@diag
      when :reset then reset!
      when :hide then hide!
      end
    end

    def open_dialog(**d)
      @dialog = d.merge(rev: @dialog_rev += 1)
      @menu_open = false
      Lode.prompt_refocus
    end

    def close_dialog
      @dialog = nil
      Lode.prompt_refocus
    end

    def open_note(id)
      room = id && Room[id.to_i]
      return respond('[map notes: no room found at click position]') unless room

      open_dialog(kind: :note, room: room.id, title: room.title&.first, text: notes[room.id.to_s].to_s,
                  exists: notes.key?(room.id.to_s))
    end

    def fix_mode(on)
      # What fix mode sets is meant for the map database, and these maps are not in it.
      return respond('[map fix: switch the redrawn maps off first (SETTINGS, Map, or ;lode --regional-maps=off; and stop ;regional_maps if it runs)]') if on && Lode::MapPack.redrawn?

      @fix_mode = on ? true : false
      @fix_click = nil
      respond(on ? '[map fix: on. Ctrl+Shift+click two opposite corners of the room you are in (or the room found).]' : '[map fix: off]')
    end

    def reset!
      suite['map'] = DEFAULTS.to_h { |k, v| [k, v.is_a?(Hash) ? v.dup : v] }
      @fake_room = @active_tag = @active_location = @dialog = nil
      @temp_unfollow = false
      @followed_count = nil
      save
      place!(force: true, size: Lode::MAP_START)
      request_center
      respond '[map: All settings have been reset to defaults]'
    end

    # --- clicks on the map ---------------------------------------------------------
    def surface(p)
      x = p[:x].to_i
      y = p[:y].to_i
      g = @geom
      mx, my = g ? [(x - g[1]) / g[0].to_f, (y - g[2]) / g[0].to_f] : [nil, nil]
      if p[:button].to_s == 'secondary'
        # The browser opens the menu itself; this fills in its lists and the note's room.
        @menu_full = now
        @note_target = mx && room_at(mx, my)&.id
        return
      end
      return unless mx

      mods = Array(p[:modifiers]).map(&:to_s)
      respond "[map diag: click #{x},#{y} map #{mx.round(1)},#{my.round(1)} scale #{g[0]} #{mods.join('+')}]" if @diag
      ctrl = mods.include?('ctrl')
      shift = mods.include?('shift')
      if ctrl && shift && @fix_mode
        fix_click(mx, my)
      elsif ctrl
        respond "x: #{mx.round}, y: #{my.round}"
      elsif shift
        room = room_at(mx, my)
        return respond('[map: no matching room found]') unless room

        respond
        respond room
        respond
      elsif (link = link_at(mx, my))
        change_map(link[5])
        @center_point = [link[6], link[7]]
        @link_point = [link[5], link[6], link[7]]
      elsif (room = room_at(mx, my))
        start_script('go2', [room.id.to_s, '_disable_confirm_'])
      else
        respond '[map: no matching room found]'
      end
    end

    # ;map fix: two corners set the room's square on this map (in memory, as ;map does).
    def fix_click(x, y)
      # (asked again at every click: the redrawn maps may have been put on since fix mode began)
      if Lode::MapPack.redrawn?
        @fix_mode = false
        @fix_click = nil
        return respond('[map fix: off. The redrawn maps are on now: switch them off first (SETTINGS, Map, or ;lode --regional-maps=off; and stop ;regional_maps if it runs)]')
      end
      unless @fix_click
        @fix_click = [x, y, @map, marker_room]
        return respond("[map fix: First corner set at (#{x.round}, #{y.round}). Click second corner.]")
      end

      fx, fy, on, first = @fix_click
      @fix_click = nil
      return respond('[map fix: the map shown is another one now. Click the first corner again.]') unless on == @map

      room = marker_room
      return respond('[map fix: no room to set]') unless room
      # (both corners are one room's: you walked on, or the map database was read anew)
      return respond('[map fix: the room is another one now. Click the first corner again.]') unless room.equal?(first)

      size = (((x - fx).abs + (y - fy).abs) / 2).round
      respond "#{room.id}; x: #{((x + fx) / 2).round}, y: #{((y + fy) / 2).round}, size: #{size}"
      room.image = @map
      room.image_coords = [[fx.round, x.round].min, [fy.round, y.round].min, [fx.round, x.round].max, [fy.round, y.round].max]
      @rooms.delete(@map)
      @marks.clear
      respond '[map fix: Room coordinates set.]'
    end

    # Find room (and ;map <room>): show it, not following you until you ask.
    def show_room(text)
      room = (Room[text.to_s.strip] rescue nil)
      return 'No matching room.' unless room
      return "Room #{room.id} has no map image." unless room.image

      @fake_room = room.id
      @temp_unfollow = true
      change_map(room.image)
      request_center
      nil
    end

    def find(text)
      err = text.to_s.strip.empty? ? 'Type a room number or some words first.' : show_room(text)
      return close_dialog unless err

      @dialog = @dialog.merge(error: "#{err} Try again:", text: text.to_s, rev: @dialog_rev += 1) if @dialog
    end

    def note_save(text)
      d = @dialog
      return close_dialog unless d && d[:kind] == :note

      all = notes.dup
      text = text.to_s.strip
      text.empty? ? all.delete(d[:room].to_s) : all[d[:room].to_s] = text
      close_dialog if save_notes(all, d[:room])
    end

    def note_delete
      d = @dialog
      return close_dialog unless d && d[:kind] == :note

      all = notes.dup
      all.delete(d[:room].to_s)
      close_dialog if save_notes(all, d[:room], deleted: true)
    end

    # The strip's buttons, and MAP in the toolbar.
    def click(key)
      case key
      when 'map_toggle' then shown? && !behind? ? hide! : show!
      when 'map_close' then hide!
      when 'map_detach' then detach(!detached?)
      when 'map_follow' then set_follow(!follow?)
      when 'map_track', 'map_group' then Lode.track_click(key)
      when 'map_zoom_in' then step_zoom(true)
      when 'map_zoom_out' then step_zoom(false)
      when 'map_menu', 'bmap_menu'
        # (bmap_menu: MENU over BATTLE's background, where the menu then opens)
        @menu_from = key == 'bmap_menu' ? :battle : nil
        @menu_rev += 1
        @menu_open = true
        @menu_full = now
        @note_target = nil
      end
    end

    # From the run loop: [:map, kind, ...].
    def handle(ev)
      _map, kind, *a = ev
      case kind
      when :surface then surface(a[0] || {})
      when :zoom then zoom(a[0] == 'in' ? 1.1 : 0.9)
      when :key then key(a[0])
      when :menu
        menu_action(*a)
        @menu_open = false
      when :menu_closed
        # A new menu next time: the browser keeps an opened one's state.
        @menu_open = false
        @menu_full = nil
        @menu_rev += 1
      when :find then find(a[0])
      when :note_save then note_save(a[0])
      when :note_delete then note_delete
      when :dialog_cancel then close_dialog
      when :command then command(a[0])
      end
    end

    # --- ;map typed while the suite shows L6 ------------------------------------------
    # @return [String, nil] what followed ;map, or nil when this is not for the map part
    def typed(text)
      return nil unless Lode.board?(suite['design']) && suite['map-command'] != false && @events

      prefix = $lich_char_regex || Regexp.escape($lich_char || ';')
      m = text.to_s.strip.match(/\A(?:<c>)?(?:#{prefix})map(?:\s+(.*))?\z/i)
      m && m[1].to_s
    end

    def take(text)
      return false unless (arg = typed(text))

      @events << [:map, :command, arg]
      true
    end

    def command(arg)
      arg = arg.to_s.strip
      case arg.downcase
      when 'help' then help
      when 'reset' then reset!
      when 'fix' then show!; fix_mode(!@fix_mode)
      when 'trouble'
        @diag = !@diag
        respond "[map: click diagnostics #{@diag ? 'on' : 'off'}]"
      when 'hide', 'close' then hide!
      when ''
        show!
        set_follow(true) if @temp_unfollow
      else
        show!
        err = show_room(arg)
        respond "[map: #{err}]" if err
      end
    end

    def help
      respond "[map: the map is part of ;lode (v#{Lode::VERSION}). ;map here opens it, not ;map's window.]"
      respond '   ;map                        - show the map, following you'
      respond '   ;map <number>               - show that Lich room number'
      respond '   ;map u<number>              - show that unique (real) room number'
      respond '   ;map <text to search>       - show the first room whose title or description has it'
      respond '   ;map fix                    - coordinate fix mode (ctrl+shift+click two corners)'
      respond '   ;map trouble                - click diagnostics'
      respond '   ;map reset                  - map settings back to their defaults'
      respond '   ;map hide                   - hide it (MAP in the toolbar brings it back)'
      respond '   ;lode --map-command=off  - let ;map start its own window again'
      respond ''
      respond '   On the map: drag to pan, ctrl+wheel to zoom (or - and + in its strip), click a room'
      respond '   to walk there, shift+click to show it, ctrl+click for the coordinates, right-click'
      respond '   (or MENU) for maps, tags, locations, scale, notes and the rest. The corner grip sizes it.'
      respond '   DETACH in its strip opens it in a window of its own; ATTACH puts it back.'
    end
  end
end
