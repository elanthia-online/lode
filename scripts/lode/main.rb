# The page's model, and the main loop.

module Lode
  # The window's size and place, to open at next time. After a new scale
  # (SETTINGS Size, --scale) only the place, until LODE starts again: the
  # size the window has now is the old scale's, and would win over the new.
  # An imported window waiting for the next start is kept too.
  def self.remember_window(g)
    return if @window_kept

    at = g[:position].to_a
    wide, high = window_lock || [g[:width].to_i, g[:height].to_i] # a locked window opens at its own size, whatever it was left at
    settings['window'] = @scale_changed && !window_lock ? { 'position' => at } : { 'width' => wide, 'height' => high, 'position' => at }
  end

  def self.snapshot
    s = settings
    l6 = l6_view
    esp = esp_view(l6) # before the feeds are read: THOUGHTS leaves a channel to its own module
    suite = suite_state
    {
      esp: esp,
      scale: s['scale'].to_f, on_top: s['on-top'] ? true : false, window: s['auto-resize'] ? @window : nil, # (unticked in SETTINGS: at its own size at once)
      inner: s['auto-resize'] ? nil : @window,
      background: s['background'], palette: s['palette'], bg_menu: @bg_menu ? true : false, design_menu: @design_menu ? true : false,
      bonuses: exp_bonuses&.reject { |key,| bars_off.include?(key) }, bars_off: bars_off,
      show: { room: s['display-room'], silver: s['display-silver'], bounty: s['display-bounty'],
              atp: s['display-atp'], tp: s['display-tp'], percentcap: s['display-percentcap'] },
      today: UserVars.uberbar_xp_per_day.to_i, per_hour: @exp[:per_hour], pulse: @exp[:last_pulse] + @asc[:pulse],
      room: s['display-room'] ? (Room.current&.id rescue nil) : nil,
      silver: s['display-silver'] ? daily_silvers : 0, bounty: s['display-bounty'] ? bounty_points : 0,
      favor: s['display-favor'] && Society.status.to_s =~ /Voln/ ? Resources.voln_favor.to_i : nil,
      **vitals_state(l6),
      atp_next: @asc[:next_atp], atp_total: @asc[:total_points], tp_value: @exp[:value], tp_text: @exp[:text],
      percentcap: s['display-percentcap'] ? (Experience.txp.to_f / 7_572_500 * 100).round(2) : nil,
      resources: bar_group_on?('display-resources') && @resources_known ? [Resources.weekly.to_i, Resources.total.to_i] : nil,
      essence: s['display-shadow-essence'] && Stats.prof == 'Sorcerer' ? Resources.shadow_essence.to_i : nil,
      wounds: wounds, bleed: safely('bleeding', nil) { bleed_state(l6) }, font: s['font-scale'].to_f, suite: suite, reader: reader_state, kb: kb_state, kb_said: kb_said, simple: simple?, simple_open: simple_open, simple_menu: safely('options', nil) { simple_menu_state },
      track: safely('your characters', nil) { track_view },
      map_words: simple? && simple_open.include?('map') ? safely('map in words', nil) { LodeMap.words } : nil,
      hazard_corner: hazard_corner_state, creature_art: CreatureArt.view, custom_art: (CustomArt.view if @quick_box), map_pack: MapPack.view,
      design: s['design'], layouts: layout_list, l6: l6, rt: safely('rt', nil) { rt_state(l6) }, battle: safely('battle', nil) { battle_state(l6, suite[:creatures], suite[:players]) }, bigshot: safely('bigshot', nil) { bigshot_state(l6) }, calendar: safely('calendar', nil) { calendar_state(l6) }, inventory: safely('inventory', nil) { inventory_state(l6) }, hotbar: safely('hotbar', nil) { hotbar_state(l6) }, hotmagic: safely('magic hotbar', nil) { hotmagic_state(l6) },
      **HOT_SPLITS.to_h { |part| [part.to_sym, safely('magic hotbar', nil) { hotmagic_state(l6, part) }] }, hotfav: safely('favorites hotbar', nil) { hotfav_state(l6) }, quick: quick_shown, quick_box: @quick_box, hot_menu: hot_menu_state, disarm_box: safely('disarms', nil) { disarm_state }, gone_box: safely('where it went', nil) { gone_look(l6) }, wheel: s['wheel-scroll'] != false, styles: style_view, fill: fill_view(s), fill_bottom: bottom_view(s), dialog: board?(s['design']) ? dialog_view : nil, lists: board?(s['design']) ? list_view : nil, story: story_state, story_menu: story_menu_state, prompt: prompt_state, map: safely('map', nil) { LodeMap.state(behind: battle_map?(l6)) }, battle_map: (LodeMap.backdrop if battle_map?(l6)), icons: s['icons'], icon_color: s['icon-color'], doll: s['doll'], doll_hurt: s['doll-hurt-only'] == true, look: @look, gender: character_gender, race: character_race, story_native: story_native?, feed_pictures: feed_pictures?, icon_sizes: { effects: s['effect-icons'], creatures: s['creature-icons'], players: s['player-icons'], gems: s['gem-icons'] }, grind: grind_state, resource_type: (Resources.type.to_s rescue nil), profession: (Stats.prof.to_s rescue nil)
    }
  end

  REFUSED_EVERY = 60 # seconds between two reports of the same refused page

  # Draws the page again. A page Lich refuses (a size or a text outside what
  # the WebUI takes) used to end LODE, and with it the session of someone
  # playing in LODE's window alone. The last page that was taken stays up
  # instead, and the story says so: the window may look frozen until what
  # was refused is gone.
  # @return [Boolean] whether the page was taken
  def self.redraw(page)
    Lich::API.webui_refresh(page)
    @refused = nil
    true
  rescue StandardError => e
    raise unless page_refused?(e)

    now = Time.now
    if @refused.nil? || @refused[0] != e.message || now - @refused[1] >= REFUSED_EVERY
      @refused = [e.message, now]
      msg "LODE could not draw its window (#{e.message.to_s[0, 300]}). It shows what it last could and may look frozen. " \
          'Hiding the part named there, or ;lode after ;kill lode, usually clears it. Please report it.'
      Lich.log "lode: page refused: #{e.message}" rescue nil
    end
    false
  end

  # Whether Lich would not take the page for what is on it: a bad value, or a picture that is not there.
  def self.page_refused?(error)
    error.class.name.to_s.end_with?('SchemaViolationError') || error.message.to_s.include?('image source is not a registered served file')
  end

  # Everything the page draws with: made where it is missing, and served to it.
  def self.prepare_art(owner)
    dir = File.join(DATA_DIR, 'lode')
    @doll_src = custom_doll_path
    names = Art.ensure(dir, doll: @doll_src)
    lines = hot_lines
    traced = Traced::MSG.keys.map { |k| File.join(MSG_DIR, 'line', "#{k}.png") }
    unless (lines.map { |n| Line.file_name(n) } + RtArt.names + traced).all? { |n| File.exist?(File.join(dir, n)) }
      msg 'Drawing the icons (first run only, a few seconds)...'
    end
    lines.each { |n| Line.ensure(dir, n) }
    (0..Icons::RING_STEPS).each { |k| Icons.ensure_ring(dir, k) }
    RtArt.ensure(dir)
    safely('grayscale pictures', nil) { Pictures.ensure_gray(dir) }
    safely('grayscale custom pictures', nil) { CustomArt.ensure_gray }
    safely('traced art', nil) do
      Traced.ensure_msg(dir)
    end
    safely('app icon', nil) { AppIcon.ensure(dir) }
    who = who_name.gsub(/[^A-Za-z0-9_-]/, '')
    prefix = Lich::WebUI.service.register_files("lode_#{who}", dir, owner: owner)
    pics = Lich::WebUI.service.register_files("lode_pics_#{who}", Pictures::DIR, owner: owner, script_root: Pictures::DIR)
    self.art = names.transform_values { |n| prefix + n }
                    .merge(prefix: prefix, pics: pics, race_dolls: race_dolls?, looks: race_dolls?, msg: true)
  end

  # The size the window opens with: the locked one, or the one it had; nil for the layout's own.
  def self.window_first
    saved = settings['window']
    window_lock || (saved && saved['width'].to_i.positive? ? [saved['width'].to_i, saved['height'].to_i] : nil)
  end

  # The window's page, drawn and ready to open.
  def self.make_page(owner, events)
    auto = settings['auto-resize']
    lock = window_lock
    saved = settings['window'] if auto || lock
    props = { bare: true, theme: :dark, size: @window || lock || page_size(model) }
    props[:position] = saved['position'] if saved && saved['position']
    props[:icon] = "#{art[:prefix]}#{AppIcon::FILE}" if AppIcon.page_icon? && File.file?(File.join(DATA_DIR, 'lode', AppIcon::FILE))
    handlers = { close: proc { events << [:close] } }
    # Macro keys come from the page (the keymap facility); a macro's later steps
    # (after \p) come back through the queue.
    handlers[:keymap] = proc { |ev| events << [:keymap, ev.payload[:code].to_s, ev.payload[:state].to_i] } if macro_keys?
    # With a configure handler the page owns its geometry: Lich stops saving
    # it, so the size and position are kept in this script's settings.
    handlers[:configure] = proc { |ev| events << [:configure, ev.payload] } if auto || lock
    # The title names the suite, so Task Manager (expand the browser) and the
    # taskbar tell this window from an ordinary browser one.
    page = Lich::API.webui_page(owner: owner, id: 'lode', title: window_title, props: props, on: handlers) do |ui|
      m = Lode.model
      Lode.render(ui, m, Lode.art, m && m[:early] ? DEAD_EVENTS : events)
    end
    Lich::API.webui_refresh(page)
    Lich::API.webui_start
    page
  end

  def self.run
    early = early_take
    page = early && early[:page]
    @asc = { total_points: 0, experience: 0, pulse: 0, next_atp: 50_000 }
    @exp = { first: true, start: Time.now, old: 0, value: 0, text: '', per_hour: 0, last_pulse: 0, total: 0,
             seen_text: nil }
    reset_day_if_needed
    reconnect_begin
    @resources_known = resources_known?

    owner = Script.current
    prepare_art(owner) unless early
    safely('frontends entry', nil) { frontend_first_start }
    @looks_dir = File.join(DATA_DIR, 'lode')
    @looks_wanted = true

    events = early ? early[:events] : Queue.new
    @story_font = fira_installed? ? :fira : story_font_fallback
    watch_feet
    watch_disarms(events)
    start_messaging
    watch_feed
    watch_story(events)
    watch_exp
    LodeCharManager.start
    start_creatures
    safely('map start', nil) { LodeMap.start(events) }
    safely('redrawn maps', nil) { MapPack.start }
    watch_commands
    filters_tick
    experience_tick
    quiet_job { periodic_checks } unless LodeCharManager.open? || Script.running?('go2')
    last_check = Time.now
    auto = settings['auto-resize']
    @window = (auto ? window_first : nil) unless early && early[:geometry]
    self.model = snapshot
    @macro_events = events
    geometry_dirty = nil
    early ? redraw(page) : page = make_page(owner, events)
    @suite_page = page
    unless Lich::API.webui_open(page: page)
      msg 'Could not open the window. The reason is in the Lich log (look for "unable to open WebUI window").'
      # With no front end nothing else would show the game: log out rather
      # than leave the character connected with no window.
      @end_session = sole_frontend?
      return
    end
    # Only once the window is open: a refused window leaves Saga's panels running.
    stop_saga_panels

    loop do
      safely('map window', nil) { map_page_tick(events, owner) }
      safely('map centre', nil) { map_push(map_page || page) }
      safely('window lock', nil) { window_lock_tick }
      safely('your characters', nil) { track_tick(events) }
      safely('window', nil) { window_goal_tick }
      ev = events.pop(timeout: 0.25)
      if ev
        if ev[0] == :close
          @end_session = sole_frontend?
          break
        end

        if ev[0] == :configure
          g = ev[1]
          next unless g[:width].to_i >= 50 && g[:height].to_i >= 50

          @window = [g[:width].to_i, g[:height].to_i]
          remember_window(g)
          geometry_dirty ||= Time.now
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :story
          story_take
          fresh = story_state
          said = reader_state
          # A busy story can keep the loop below from running: the roundtime counts down here too.
          rt = safely('rt', nil) { rt_state(model[:l6]) }
          next if fresh == model[:story] && said == model[:reader] && rt == model[:rt] && !toast_pending?

          self.model = model.merge(story: fresh, reader: said, rt: rt)
          redraw(page)
          next
        end
        kb_touch if KB_AFTER.include?(ev[0]) # what had the focus may be gone: back to the keyboard cursor
        if ev[0] == :story_link
          story_link(ev[1])
          next
        end
        if %i[story_menu story_verb story_menu_closed links_toggle].include?(ev[0])
          ev[0] == :links_toggle ? links_toggle : (ev[0] == :story_menu || story_menu_event(*ev))
          self.model = model.merge(story: story_state, story_menu: story_menu_state)
          redraw(page)
          next
        end
        if %i[keymap macro_menu macro_pick macro_menu_closed macro_line].include?(ev[0])
          case ev[0]
          # While a dialog is open the keys are its own; Esc closes it.
          when :keymap
            if @dialog && board?(settings['design'])
              (@dialog[:prompt] ? dialog_handle([:dialog, :prompt_cancel]) : dialog_close) if ev[1] == 'Escape'
            else
              kb_key(ev[1], ev[2]) || macro_pressed(ev[1], ev[2])
            end
          when :macro_menu then macro_menu_open(ev[1], ev[2])
          when :macro_line then prompt_set(ev[1], ev[2])
          else macro_menu_event(*ev)
          end
          break if @end_session

          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :simple
          safely('simple page', nil) { simple_handle(ev) }
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :kb
          next unless kb_handle(ev)

          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :story_history
          story_history_request(ev[1], ev[2])
          self.model = model.merge(story: story_state)
          redraw(page)
          next
        end
        if ev[0] == :story_scroll
          story_scroll(ev[1], ev[2], at: ev[3])
          self.model = model.merge(story: story_state)
          redraw(page)
          next
        end
        if ev[0] == :prompt
          ev[1] == :submit ? prompt_submit(ev[2]) : prompt_recall(ev[2])
          break if @end_session

          self.model = model.merge(prompt: prompt_state)
          redraw(page)
          next
        end
        if ev[0] == :dialog
          hot_menu_shut
          dialog_handle(ev)
          hl_preview_sync
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :l6
          case l6_handle(ev)
          when :view then self.model = model.merge(l6: l6_view)
          when :dialog then self.model = model.merge(dialog: dialog_view)
          when :saved then self.model = snapshot
          else next
          end
          redraw(page)
          next
        end
        if ev[0] == :inv
          next unless safely('inventory', false) { inv_handle(ev) }

          # The dialog too: FIND opens one, and a busy story would keep it waiting for the next full redraw.
          self.model = model.merge(inventory: safely('inventory', nil) { inventory_state(model[:l6]) }, dialog: dialog_view)
          redraw(page)
          next
        end
        if ev[0] == :battle
          # Health and the damage at once: a fight does not wait for the next full look.
          suite = (model[:suite] || {}).merge(creatures: safely('creatures', {}) { creatures_state })
          fresh = model.merge(suite: suite, battle: safely('battle', nil) { battle_state(model[:l6], suite[:creatures], suite[:players]) })
          next if fresh == model && !toast_pending? # (nothing of it shows: nothing is drawn again)

          self.model = fresh
          redraw(page)
          next
        end
        if ev[0] == :disarm
          next unless safely('disarms', false) { disarm_handle(ev) }

          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :calendar
          safely('calendar', nil) { ev[1] == :command ? cal_command(ev[2]) : cal_add_handle(ev) }
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :quick
          safely('quick links', nil) { quick_handle(ev) }
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :track
          fresh = snapshot
          next if fresh == model && !toast_pending? # (they are on other maps)

          self.model = fresh
          redraw(page)
          next
        end
        if ev[0] == :map_win
          next unless safely('map window', false) { map_page_event(ev) }

          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :map
          safely('map', nil) { LodeMap.handle(ev) }
          self.model = snapshot
          redraw(page)
          next
        end
        if ev[0] == :list_scroll
          next unless list_scroll(ev[1], ev[2]) # nothing moved: nothing to draw

          self.model = snapshot
          redraw(page)
          next
        end
        if %i[feed timers bonuses].include?(ev[0])
          case ev[0]
          when :feed then feed_scroll(ev[1], ev[2])
          when :timers then timers_scroll(ev[1])
          else bonus_scroll(ev[1])
          end
          self.model = snapshot
          redraw(page)
        end
        if ev[0] == :region
          handle_region(ev[1])
          self.model = snapshot
          redraw(page)
        end
        next
      end
      if geometry_dirty && Time.now - geometry_dirty > 2
        geometry_dirty = nil
        save_settings
      end
      # No quiet game commands while go2 walks or the character manager is
      # open; the display keeps updating. They run on a thread of their own
      # (quiet_job), so a slow answer never holds up what you type.
      if !Script.running?('go2') && !LodeCharManager.open? && Time.now - last_check > settings['silent-check-interval'].to_i &&
         quiet_job { periodic_checks }
        last_check = Time.now
      end
      # The race dolls are made at the start, when the doll's menu asks again, and in new clothes.
      if looks_due? && !Script.running?('go2') && !LodeCharManager.open? && quiet_job { safely('your doll', nil) { load_looks } }
        @looks_wanted = false
      end
      saga_panels_tick
      friends_tick
      experience_tick
      creatures_tick
      filters_tick
      timers_tick
      combat_tick
      safely('battle', nil) { battle_tick(events) }
      safely('group', nil) { group_tick }
      safely('bleeding', nil) { bleed_tick }
      story_menu_tick
      safely('calendar', nil) { calendar_tick }
      fresh = snapshot
      next if fresh == model && !toast_pending?

      self.model = fresh
      redraw(page)
    end
  ensure
    reconnect_end rescue nil
    stop_commands rescue nil
    script_stop(quiet: true) rescue nil
    @quiet_job&.kill rescue nil
    @friends_thread&.kill rescue nil
    @friends_due = nil
    LodeCharManager.stop rescue nil
    LodeCombatStats.stop rescue nil
    battle_stop rescue nil
    group_stop rescue nil
    track_end(stops: true) rescue nil
    bleed_stop rescue nil
    voice_shutdown rescue nil
    map_page_close rescue nil
    MapPack.stop rescue nil
    LodeMap.stop rescue nil
    DownstreamHook.remove(FEET_HOOK) rescue nil
    stop_disarms rescue nil
    pick_stop rescue nil
    @mp3_thread&.kill rescue nil
    DownstreamHook.remove(FEED_HOOK) rescue nil
    DownstreamHook.remove(CREATURE_HOOK) rescue nil
    DownstreamHook.remove(EXP_HOOK) rescue nil
    LodeMessaging.stop rescue nil
    save_settings if geometry_dirty
    Lich::WebUI.close(page) rescue nil if page
  end
end
