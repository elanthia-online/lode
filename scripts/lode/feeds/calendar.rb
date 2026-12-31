# The GemStone IV events calendars: what the CALENDAR part shows, its
# alarms, the events you hide and the ones you add. From
# calendar_sagapanel.lic 1.10.1, its commands as *lode calendar (or *lode cal).

require 'net/http'
require 'uri'
require 'fileutils'
require 'tempfile'
require 'digest'

module Lode
  # tag: the [key] shown in front of every entry from that calendar.
  # same: an existing leading [key] that already names this calendar
  # (with the typos and variants found in the feeds), so it is not doubled.
  CAL_LIST = [
    { key: 'prime',     name: 'Prime',     id: 'pcab6kb6qe76j3fl2afq9q699s', tag: 'Prime',    same: /\bprime\b/i },
    { key: 'premium',   name: 'Premium',   id: 'j6q1n0lq7vf222o6kltaupa01s', tag: 'Premium',  same: /\bpremi/i },
    { key: 'platinum',  name: 'Platinum',  id: 'jv19jhbr7fepl3rfh474l5udgc', tag: 'Platinum', same: /\b(plat|patinum)/i },
    { key: 'general',   name: 'General',   id: 't1vglkquofrk91qkbo8stl756g', tag: 'General',  same: /\Ageneral\z/i },
    { key: 'houses',    name: 'Houses',    id: 'n058u7qetmcm2p49p7s650v5e0', tag: 'CHEs',     same: /\bches?\b/i },
    { key: 'mho',       name: 'MHO',       id: 'j92j2chtbqu5bob9scv0u2hlfo', tag: 'MHOs',     same: /\bmhos?\b/i },
    { key: 'towncrier', name: 'TownCrier', id: 'eg1304nmvgiad028n96rnqqb2c', tag: 'TC',       same: /\A(tc|towncrier)\z/i },
    { key: 'onslaught', name: 'Onslaught', id: nil, local: true,             tag: 'Onslaught', same: /\Aonslaughts?\z/i },
    { key: 'mine',      name: 'Mine',      id: nil, local: true,             tag: 'Mine', same: /\Amine\z/i }
  ].freeze
  CAL_KEYS = CAL_LIST.map { |c| c[:key] }.freeze
  CAL_FEEDS = CAL_LIST.reject { |c| c[:local] }.freeze # the calendars that are downloaded
  CAL_URL = 'https://calendar.google.com/calendar/ical/%s%%40group.calendar.google.com/public/basic.ics'.freeze
  CAL_AGENT = 'Lich5-lode-calendar/1.0'.freeze
  CAL_REFRESH = 6 * 60 * 60 # seconds between downloads
  CAL_RETRY = 10 * 60 # after one failed
  CAL_DAYS = 7 # UPCOMING's reach
  CAL_MAX = 40 # events UPCOMING lists
  CAL_HISTORY = 400 * 86_400 # one-time events that ended longer ago than this are dropped
  CAL_ALARM_MINUTES = [60, 45, 30, 15, 5].freeze # warnings before an alarmed event starts
  CAL_SUMMARY_AFTER = 60 # seconds after LODE starts: every alarm set, once
  CAL_VIEWS = %w[upcoming week month].freeze
  CAL_TITLE_MAX = 200 # characters of a title: the page takes 512 in a label, and whoever edits a calendar sets no limit
  CAL_RETRY_MAX = CAL_REFRESH # the longest wait before a calendar that keeps failing is tried again
  CAL_BOM = [0xEF, 0xBB, 0xBF].pack('C*').freeze # a byte order mark before a feed
  CAL_OLD_SCRIPTS = %w[calendar_sagapanel ecalendar_sagapanel].freeze # where its settings were kept before LODE

  # --- calendars on and off, and their order -------------------------------------

  # The calendars that are on: as you set them, else those of your game
  # instance (Prime/Premium or Platinum) and the shared ones.
  def self.cal_default_on?(key)
    plat = defined?(XMLData) && XMLData.game.to_s.match?(/plat/i)
    case key
    when 'prime', 'premium' then !plat
    when 'platinum' then plat
    else true
    end
  end

  def self.cal_on?(key)
    v = settings["cal-show-#{key}"]
    v.nil? ? cal_default_on?(key) : v == true
  end

  def self.cal_enabled = CAL_KEYS.select { |k| cal_on?(k) }

  def self.cal_find(word)
    w = word.to_s.strip.downcase
    CAL_LIST.find { |c| c[:key] == w || c[:name].casecmp?(w) }
  end

  def self.cal_show(word, on = nil)
    cal = cal_find(word)
    return msg("Calendar: there is no calendar named '#{word}'. They are #{cal_sentence(CAL_KEYS)}.") unless cal

    settings["cal-show-#{cal[:key]}"] = on.nil? ? !cal_on?(cal[:key]) : on
    save_settings
    cal_changed
    msg "Calendar: #{cal[:name]} is #{cal_on?(cal[:key]) ? 'shown' : 'hidden'}."
  end

  def self.cal_grouped? = settings['cal-grouped'] == true

  def self.cal_group(on)
    settings['cal-grouped'] = on ? true : false
    save_settings
    cal_changed
  end

  # Calendar keys in your order; new calendars go at the end.
  def self.cal_order
    saved = settings['cal-order']
    list = saved.is_a?(Array) ? (saved.map(&:to_s) & CAL_KEYS) : []
    list + (CAL_KEYS - list)
  end

  # Moves a calendar above the section shown just before it, so a click
  # always visibly moves it even when hidden or empty calendars sit between.
  def self.cal_move_up(word)
    cal = cal_find(word)
    return msg("Calendar: there is no calendar named '#{word}'.") unless cal

    shown = @cal_sections || []
    pos = shown.index(cal[:key])
    return msg("Calendar: #{cal[:name]} is already at the top.") if pos.nil? || pos.zero?

    list = cal_order
    list.delete(cal[:key])
    list.insert(list.index(shown[pos - 1]), cal[:key])
    settings['cal-order'] = list
    save_settings
    cal_changed
  end

  # --- what calendar_sagapanel kept, once ----------------------------------------

  # Its alarms, removed events, your own events and choices, read once from
  # the old panel's settings for this character (never written back).
  def self.cal_carry_over
    return if settings['cal-carried']

    settings['cal-carried'] = true
    old = CAL_OLD_SCRIPTS.lazy.map { |name| cal_old_settings(name) }.find { |h| h.is_a?(Hash) && !h.empty? }
    if old
      { 'alarms' => 'cal-alarms', 'hidden' => 'cal-hidden', 'my_events' => 'cal-mine', 'my_next_id' => 'cal-next-id',
        'order' => 'cal-order', 'grouped' => 'cal-grouped' }.each do |from, to|
        settings[to] = old[from] unless old[from].nil?
      end
      if old['calendars'].is_a?(Array)
        CAL_KEYS.each { |k| settings["cal-show-#{k}"] = old['calendars'].include?(k) }
      end
      msg 'Calendar: your alarms, removed events and own events came over from the calendar panel.'
    end
    save_settings
  rescue StandardError => e
    msg "Calendar: the calendar panel's settings could not be read (#{e.class}: #{e.message}); starting fresh."
  end

  def self.cal_old_settings(name)
    old = Lich::Common::Settings.current_script_settings(CharSettings.active_scope, script_name: name)
    old.is_a?(Hash) ? Marshal.load(Marshal.dump(cal_plain(old))) : nil
  rescue StandardError
    nil
  end

  # A plain Ruby copy of a value read from Lich's settings: some versions
  # hand back proxies, and writing into one tries to save it.
  def self.cal_plain(obj)
    case obj
    when Hash then obj.each_with_object({}) { |(k, v), h| h[cal_plain(k)] = cal_plain(v) }
    when Array then obj.map { |v| cal_plain(v) }
    when String then String.new(obj.to_str)
    else obj
    end
  end

  # --- downloads -------------------------------------------------------------------

  def self.cal_dir
    dir = File.join(DATA_DIR, 'lode', 'calendar')
    FileUtils.mkdir_p(dir)
    dir
  end

  def self.cal_file(cal) = File.join(cal_dir, "#{cal[:key]}.ics")

  def self.cal_get(url, limit = 4)
    uri = URI(url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
      req = Net::HTTP::Get.new(uri)
      req['User-Agent'] = CAL_AGENT
      http.request(req)
    end
    return cal_get(URI.join(url, response['location']).to_s, limit - 1) if response.is_a?(Net::HTTPRedirection) && limit.positive?
    raise "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    response.body.to_s.dup.force_encoding('UTF-8')
  end

  def self.cal_parse(body, cal)
    envelope = body.b.delete_prefix(CAL_BOM).strip
    raise 'incomplete calendar feed' unless envelope.match?(/\ABEGIN:VCALENDAR\r*\n(?:.*\n)?END:VCALENDAR\z/m)

    cutoff = Time.now - CAL_HISTORY
    LodeCalendarEngine.parse_ics(body, cal[:key]).select do |e|
      e.rrule || LodeCalendarEngine.end_time(e, LodeCalendarEngine.to_time(e.start)) > cutoff
    end
  end

  # An event whose repeat rule cannot be followed is left out when the part
  # is drawn, and the rest of its calendar shows. Each is named here, once.
  def self.cal_say_unread
    found = LodeCalendarEngine.unreadable
    told = @cal_unread_told.to_i
    return if found.size <= told

    @cal_unread_told = found.size
    found.to_a.drop(told).group_by { |(key, _uid), _| key }.each do |key, entries|
      names = entries.map { |_, title| cal_title_cut(LodeCalendarEngine.to_ascii(title.strip)) }
      cal = CAL_LIST.find { |c| c[:key] == key }
      msg "Calendar: #{names.size} event#{names.size == 1 ? '' : 's'} of the #{cal ? cal[:name] : key} calendar could not be read and " \
          "#{names.size == 1 ? 'is' : 'are'} left out: #{cal_sentence(names.first(3))}#{names.size > 3 ? ' and others' : ''}."
    end
  end

  def self.cal_events_by = (@cal_events ||= {})

  # The saved copies, read once: the calendars show at once, before any download.
  def self.cal_load!
    return if @cal_loaded

    @cal_loaded = true
    cal_carry_over
    CAL_FEEDS.each do |cal|
      path = cal_file(cal)
      unless File.exist?(path)
        cal_retries[cal[:key]] = [Time.now, 0]
        next
      end
      cal_events_by[cal[:key]] = cal_parse(File.binread(path), cal)
      @cal_loaded_at = [@cal_loaded_at, File.mtime(path)].compact.min
    rescue StandardError => e
      cal_retries[cal[:key]] = [Time.now, 0]
      msg "Calendar: skipped the saved #{cal[:name]} calendar (#{e.message})."
    end
    cal_events_by.each { |key, events| cal_reconcile_alarms!(key, events, events) }
    # Removed events that are over (some came from the calendar panel) are let go.
    cal_save_hidden(cal_hidden) if Array(settings['cal-hidden']).size != cal_hidden.size
    cal_changed
  end

  # A calendar that failed, by key: [when it is tried again, how often it failed in a row].
  def self.cal_retries = (@cal_retries ||= {})

  # The calendars to download now: all of them when the last round of all is
  # CAL_REFRESH old (or there was none), else only those that failed and
  # whose wait is over. One that keeps failing never has the others
  # downloaded again with it.
  def self.cal_due_feeds(now = Time.now)
    last = @cal_round_at || @cal_loaded_at
    return CAL_FEEDS if last.nil? || now - last > CAL_REFRESH

    CAL_FEEDS.select { |cal| (again = cal_retries[cal[:key]]) && now >= again[0] }
  end

  def self.cal_stale? = !@cal_downloading && !cal_due_feeds.empty?

  # The wait after a calendar failed +fails+ times in a row: 10 minutes,
  # then twice as long each time, CAL_RETRY_MAX at most.
  def self.cal_retry_wait(fails) = [CAL_RETRY * 2**[fails - 1, 0].max.clamp(0, 16), CAL_RETRY_MAX].min

  # The calendars that are due (all of them when asked for), each on a
  # thread of its own; what arrives is taken in by cal_poll! on the page's
  # thread.
  def self.cal_refresh!(announce: false)
    return msg('Calendar: the calendars are already being updated.') if @cal_downloading && announce
    return if @cal_downloading

    feeds = announce ? CAL_FEEDS : cal_due_feeds
    return if feeds.empty?

    @cal_downloading = true
    @cal_announce = announce
    @cal_round = feeds
    @cal_errors = []
    @cal_arrived = 0
    @cal_updated = 0
    arrivals = @cal_arrivals = Queue.new
    cal_changed
    @cal_thread = Thread.new do
      workers = feeds.map do |cal|
        Thread.new do
          body = cal_get(format(CAL_URL, cal[:id]))
          raise 'not a calendar' unless body.include?('BEGIN:VCALENDAR')

          arrivals << [cal, body, nil]
        rescue StandardError => e
          arrivals << [cal, nil, e.message]
        end
      end
      workers.each(&:join)
      arrivals << :done
    end
  end

  def self.cal_poll!
    return unless @cal_downloading

    while (item = (@cal_arrivals.pop(true) rescue nil))
      return cal_round_done! if item == :done

      cal, body, error = item
      @cal_arrived += 1
      if body
        begin
          parsed = cal_parse(body, cal)
        rescue StandardError => e
          error = e.message
        else
          # Another character's LODE may be saving the same calendar: what
          # was downloaded is shown either way, and the copy on disk is theirs.
          (cal_save_feed(cal, body) rescue nil)
          previous = cal_events_by[cal[:key]] || []
          cal_events_by[cal[:key]] = parsed
          @cal_updated += 1
          (@cal_fresh ||= {})[cal[:key]] = true
          cal_reconcile_alarms!(cal[:key], previous, parsed)
        end
      end
      @cal_errors << [cal, error] if error
      cal_changed
    end
  end

  # A round of downloads is over: the calendars that failed wait, longer
  # each time, and are named once until they work again.
  def self.cal_round_done!
    now = Time.now
    @cal_downloading = false
    @cal_loaded_at = now if @cal_updated.positive?
    @cal_round_at = now if @cal_round.size == CAL_FEEDS.size
    failed = @cal_errors.map { |cal, _| cal[:key] }
    said = (@cal_failing ||= {})
    back = @cal_round.map { |cal| cal[:key] }.select { |key| !failed.include?(key) && said.delete(key) }
    @cal_round.each { |cal| cal_retries.delete(cal[:key]) unless failed.include?(cal[:key]) }
    @cal_errors.each do |cal, _|
      fails = cal_retries.fetch(cal[:key], [nil, 0])[1] + 1
      cal_retries[cal[:key]] = [now + cal_retry_wait(fails), fails]
    end
    # An old alarm with no calendar goes only once every calendar was read.
    cal_clear_unmatched_alarms! if CAL_FEEDS.all? { |cal| (@cal_fresh || {})[cal[:key]] }
    news = @cal_errors.reject { |cal, _| said[cal[:key]] && !@cal_announce }
    news.each { |cal, _| said[cal[:key]] = true }
    unless news.empty?
      names = news.map { |cal, error| "#{cal[:name]} (#{error})" }
      msg "Calendar: could not update the #{cal_sentence(names)} #{names.size == 1 ? 'calendar' : 'calendars'}. The saved copies still show. " \
          "LODE tries #{names.size == 1 ? 'it' : 'them'} again by itself and says so when #{names.size == 1 ? 'it works' : 'they work'}."
    end
    unless back.empty? || @cal_announce
      names = CAL_FEEDS.select { |cal| back.include?(cal[:key]) }.map { |cal| cal[:name] }
      msg "Calendar: the #{cal_sentence(names)} #{names.size == 1 ? 'calendar is' : 'calendars are'} up to date again."
    end
    msg 'Calendar: all calendars are up to date.' if @cal_announce && @cal_errors.empty?
    cal_changed
  end

  # LODE stopped: a download or a gem install under way died with it. The
  # module stays between runs, so what said "under way" is taken back, or
  # the next start would wait for them for good.
  def self.cal_stop!
    @cal_thread&.kill
    @cal_zone_thread&.kill
    @cal_downloading = false
    @cal_thread = @cal_arrivals = @cal_zone_thread = @cal_zone_checked = @cal_zone_state = nil
    cal_changed
  end

  def self.cal_save_feed(cal, body)
    path = cal_file(cal)
    Tempfile.create(['.calendar-', '.ics'], File.dirname(path)) do |file|
      file.binmode
      file.write(body)
      file.close
      File.rename(file.path, path)
    end
  end

  # ["a", "b", "c"] -> "a, b and c"
  def self.cal_sentence(items)
    items = items.map(&:to_s)
    items.size < 2 ? items.join : "#{items[0..-2].join(', ')} and #{items[-1]}"
  end

  def self.cal_events = cal_enabled.flat_map { |k| cal_source(k) }

  # A calendar's events: your own, the Onslaught the game reports, or a downloaded feed.
  def self.cal_source(key)
    case key
    when 'mine' then cal_my_events
    when 'onslaught' then cal_onslaught_events
    else cal_events_by[key] || []
    end
  end

  # The Gem Onslaught, from what the game said (LodeCreatures). There is
  # only ever the one ahead, so its uid stays the same when the game moves
  # its start (see cal_onslaught_alarms!).
  def self.cal_onslaught_events
    times = defined?(LodeCreatures) && LodeCreatures.onslaught_event
    return [] unless times

    start, finish, where = times
    [LodeCalendarEngine::Event.new('onslaught', 'onslaught', 'Next Empyrean Attack',
                                   'From the game itself (GEM ONSLAUGHT), asked when LODE starts, when the skyships come or go, and every few hours.',
                                   where.to_s, [:utc, start.getutc], (finish - start).to_i, false, nil, nil, [], nil, false)]
  end

  # The Onslaught changed (a new answer, the skyships): the calendar is drawn again.
  def self.onslaught_seen
    sig = defined?(LodeCreatures) ? LodeCreatures.onslaught_signature : nil
    return if sig == @cal_onslaught_sig

    @cal_onslaught_sig = sig
    cal_onslaught_alarms!
    cal_changed
  end

  CAL_SAME_START = 120 # seconds

  # An alarm on the Onslaught ahead follows its start when the game gives
  # another (or goes, when it began early). Before the game has answered,
  # it stays as it is. The start is worked out from the seconds the game says are
  # left, so the same one can come out a minute either way: that is no move.
  def self.cal_onslaught_alarms!
    now = Time.now
    list = cal_alarms
    return if list.none? { |a| a['calendar'] == 'onslaught' && a['start'] > now.to_i }

    occ = LodeCalendarEngine.occurrences(cal_onslaught_events, now - 86_400, now + 60 * 86_400).first
    return unless occ

    updated = list.filter_map do |a|
      next a unless a['calendar'] == 'onslaught' && a['start'] > now.to_i
      next if occ.start <= now

      moved = (occ.start.to_i - a['start']).abs >= CAL_SAME_START
      msg "Calendar: the Onslaught moved to #{cal_alarm_when('start' => occ.start.to_i)}. Its alarm moved with it." if moved
      cal_alarm_record(occ, moved ? [] : a['fired'])
    end.uniq { |a| a['key'] }
    cal_save_alarms(updated) if updated != list
  end

  # Something the part shows changed: it is drawn again.
  def self.cal_changed = (@cal_rev = @cal_rev.to_i + 1)

  # --- what an event says --------------------------------------------------------

  # Windows spells zones out ("Central Standard Time"); shortened to "CST".
  def self.cal_zone(time)
    name = time.getlocal.strftime('%Z')
    name.size > 5 ? name.scan(/\b[A-Z]/).join : name
  end

  def self.cal_day_bounds(date)
    [Time.local(date.year, date.month, date.day), Time.local((date + 1).year, (date + 1).month, (date + 1).day)]
  end

  def self.cal_on_day(occs, date)
    from, to = cal_day_bounds(date)
    occs.select { |occ| LodeCalendarEngine.overlaps?(occ.start, occ.finish, from, to) }
  end

  # Every entry gets exactly one leading [key] naming its calendar:
  #   "Rogue Guild Night"            -> "[General] Rogue Guild Night"
  #   "[Cysaegir] Moot" (Prime)      -> "[Prime: Cysaegir] Moot"
  #   "[Prime] [EG] Script Swap"     -> "[Prime: EG] Script Swap"
  def self.cal_title(ev)
    cal = CAL_LIST.find { |c| c[:key] == ev.cal }
    rest = ev.summary.strip
    return cal_title_cut(LodeCalendarEngine.to_ascii(rest)) unless cal

    keys = []
    while (m = rest.match(/\A\[([^\]\}]*)[\]\}]\s*/))
      keys << m[1].strip
      rest = m.post_match
    end
    keys = keys.reject(&:empty?).uniq(&:downcase)
    own = keys.find { |k| k =~ cal[:same] }
    others = keys.reject { |k| k =~ cal[:same] }
    key = own || cal[:tag]
    key += ": #{others.join(', ')}" unless others.empty?
    cal_title_cut(LodeCalendarEngine.to_ascii("[#{key}] #{rest}"))
  end

  def self.cal_title_cut(text) = text.length > CAL_TITLE_MAX ? "#{text[0, CAL_TITLE_MAX - 3].rstrip}..." : text

  # A short name for one occurrence, the same each time it is drawn.
  def self.cal_ref(occ)
    Digest::SHA256.hexdigest([occ.event.cal, occ.event.uid, occ.start.to_i, occ.event.recurrence_id&.to_i].join("\0"))[0, 12]
  end

  # The occurrences the part drew last, by ref and in order (*lode calendar alarm 3).
  def self.cal_shown_occ(word)
    w = word.to_s.downcase
    list = @cal_shown || []
    w.match?(/\A\d{1,3}\z/) ? list[w.to_i - 1] : list.find { |occ| cal_ref(occ) == w }
  end

  def self.cal_ongoing?(occ) = occ.start < cal_day_bounds(Date.today).first && occ.finish > Time.now

  # The day an event is listed under: its start, or today when it began earlier and still runs.
  def self.cal_listing_date(occ) = cal_ongoing?(occ) ? Date.today : occ.start.getlocal.to_date

  # " (until Mon Dec 28)": all-day ends are exclusive, so the last day is the day before.
  def self.cal_until(occ)
    return '' unless cal_ongoing?(occ)

    last = occ.all_day ? (occ.finish - 1).getlocal : occ.finish.getlocal
    " (until #{occ.all_day ? last.strftime('%a %b %-d') : last.strftime('%a %b %-d %-I:%M %p')})"
  end

  def self.cal_time_label(occ, date = nil)
    return 'Ongoing' if (date.nil? || date == Date.today) && cal_ongoing?(occ)
    return 'All day' if occ.all_day
    return 'Continues' if date && occ.start.getlocal.to_date < date

    occ.start.getlocal.strftime('%-I:%M %p')
  end

  # --- removed events --------------------------------------------------------------

  # One removed occurrence per entry, keyed as alarms are (uid|start), so
  # removing one night of a weekly event leaves the other weeks alone.
  def self.cal_hidden
    list = settings['cal-hidden']
    return [] unless list.is_a?(Array)

    now = Time.now.to_i
    list.select { |h| h.is_a?(Hash) && h['key'] && h['start'] }.map { |h| h.merge('start' => h['start'].to_i) }
        .reject { |h| cal_hidden_end(h) <= now }
  end

  # When a removed event is over: its end, or an hour after its start when none was kept.
  def self.cal_hidden_end(h) = h['finish'] ? h['finish'].to_i : h['start'].to_i + 3600

  def self.cal_save_hidden(list)
    now = Time.now.to_i
    settings['cal-hidden'] = list.reject { |h| cal_hidden_end(h) <= now }
    save_settings
    cal_changed
  end

  # Every view reads occurrences through here, so removed events never show.
  def self.cal_visible(from, to)
    entries = cal_hidden
    occs = LodeCalendarEngine.occurrences(cal_events, from, to)
    return occs if entries.empty?

    by_key = entries.group_by { |e| e['key'] }
    occs.reject { |occ| Array(by_key[cal_alarm_key(occ)]).any? { |e| cal_matches?(e, occ) } }
  end

  def self.cal_hide(word)
    occ = cal_shown_occ(word)
    return msg('Calendar: that event is no longer shown. Pick it again.') unless occ

    name = cal_title(occ.event)
    list = cal_hidden
    unless list.any? { |e| cal_matches?(e, occ) }
      list << { 'key' => cal_alarm_key(occ), 'calendar' => occ.event.cal, 'title' => name, 'start' => occ.start.to_i, 'finish' => occ.finish.to_i }
      cal_save_hidden(list)
    end
    alarms = cal_alarms
    keep = alarms.reject { |e| cal_matches?(e, occ) }
    cal_save_alarms(keep) if keep.size != alarms.size
    msg "Calendar: #{name} on #{occ.start.getlocal.strftime('%a %b %-d')} is off your calendar. " \
        '*lode calendar hidden lists what you removed; *lode calendar unhide <#> brings one back.'
    cal_back! if @cal_view == 'event' && @cal_detail && cal_ref(@cal_detail) == cal_ref(occ)
  end

  def self.cal_list_hidden
    list = cal_hidden.sort_by { |h| h['start'] }
    return msg('Calendar: you have not removed any events.') if list.empty?

    msg "Calendar: you removed #{list.size} event#{list.size == 1 ? '' : 's'}:"
    list.each_with_index { |h, i| msg "  ##{i + 1}  #{Time.at(h['start']).strftime('%a %b %-d, %-I:%M %p')} - #{h['title']}" }
    msg '*lode calendar unhide <#> brings one back, or *lode calendar unhide all.'
  end

  def self.cal_unhide(which)
    list = cal_hidden.sort_by { |h| h['start'] }
    return msg('Calendar: you have not removed any events.') if list.empty?

    if which.to_s.casecmp?('all')
      cal_save_hidden([])
      return msg("Calendar: all #{list.size} removed event#{list.size == 1 ? '' : 's'} are back.")
    end
    entry = which.to_i.positive? ? list[which.to_i - 1] : nil
    return msg("Calendar: there is no removed event ##{which}. *lode calendar hidden lists them.") unless entry

    list.delete(entry)
    cal_save_hidden(list)
    msg "Calendar: #{entry['title']} is back on your calendar."
  end

  # --- room numbers ----------------------------------------------------------------

  # Room numbers as the calendars write them. Bare numbers need 6+ digits
  # (game room UIDs), so years like (2026) and street numbers are never taken.
  # :auto: 6+ digits is a game room UID, fewer a Lich room id.
  CAL_ROOMS = [
    [/\bLich\s*(?:ID|Room)?\s*[#:]?\s*#?\s*(\d{2,6})\b/i, :lich], # Lich 1234, Lich#1234, Lich ID: 1234
    [/\brn\s*[#:]?\s*(\d{2,8})\b/i, :auto], # (rn 1438): TownCrier's way
    [/\broom\s*#\s*(\d{2,8})\b/i, :auto], # room #1234
    [/\(Room\s*#?\s*(\d{2,8})\)/i, :auto], # (Room 1234)
    [/\bu(\d{4,8})\b/, :uid], # u7132103
    [/\((\d{6,8})\)/, :uid], # (3209357)
    [/\]\s*(\d{6,8})\b/, :uid], # [Place] 3209357
    [/\s-\s(\d{6,8})\s*\z/, :uid] # Place - 3209357
  ].freeze

  # The rooms a text names, in order: ['1438', 'u3209357'] (u: a game room UID).
  def self.cal_rooms_in(text)
    found = []
    CAL_ROOMS.each do |rx, kind|
      text.to_s.scan(rx) do
        num = Regexp.last_match(1)
        found << case kind
                 when :lich then num
                 when :uid then "u#{num}"
                 else num.size >= 6 ? "u#{num}" : num
                 end
      end
    end
    found.uniq
  end

  # A room's number on the clipboard, and go2 there when the map knows it.
  def self.cal_goto(ref)
    ref = ref.to_s.downcase
    return msg('Calendar: a room is a Lich room number (1438) or a game room number (u3209357).') unless ref.match?(/\Au?\d+\z/)

    uid = ref.start_with?('u')
    num = ref.delete('u').to_i
    label = uid ? "u#{num}" : num.to_s
    copied = cal_clipboard(label)
    ids = uid ? (Map.ids_from_uid(num) rescue []).to_a : ((Room[num] rescue nil) ? [num] : [])
    note = copied ? "Room #{label} is on your clipboard" : "Room #{label} could not be put on your clipboard"
    if ids.empty? then msg "Calendar: #{note}, but it is not in your map, so go2 cannot go there."
    elsif Script.running?('go2') then msg "Calendar: #{note}. go2 is already walking; stop it first to go there."
    else
      msg "Calendar: #{note}. go2 is on its way."
      start_script('go2', [label, '_disable_confirm_'])
    end
  end

  def self.cal_clipboard(text)
    cmd = case OS_KIND
          when :windows then 'clip'
          when :mac then 'pbcopy'
          else 'xclip -selection clipboard'
          end
    IO.popen(cmd, 'w') { |io| io.write(text.to_s) }
    $?.nil? || $?.success?
  rescue StandardError
    false
  end

  # --- alarms ----------------------------------------------------------------------

  def self.cal_alarm_key(occ) = "#{occ.event.uid}|#{occ.start.to_i}"

  def self.cal_matches?(record, occ)
    record['key'] == cal_alarm_key(occ) && (!record['calendar'] || record['calendar'] == occ.event.cal)
  end

  def self.cal_record_uid(record) = record['uid'] || record['key'].to_s.rpartition('|').first

  def self.cal_recurrence_start(occ)
    return occ.event.recurrence_id.to_i if occ.event.recurrence_id

    occ.start.to_i if occ.event.rrule
  end

  # A moved override keeps its original RECURRENCE-ID, even when it moves far
  # from the hour or day it was first shown at.
  def self.cal_find_occurrence(series, original_start, anchor)
    if anchor
      exception = series.find { |event| event.recurrence_id&.to_i == anchor }
      reference = exception ? LodeCalendarEngine.to_time(exception.start) : Time.at(anchor)
    else
      standalone = series.reject { |event| event.rrule || event.recurrence_id }
      event = standalone.find { |candidate| LodeCalendarEngine.to_time(candidate.start).to_i == original_start }
      event ||= standalone.first if standalone.one?
      return nil unless event

      reference = LodeCalendarEngine.to_time(event.start)
    end
    LodeCalendarEngine.occurrences(series, reference - 1, reference + 1).find do |occ|
      occ.start == reference && cal_recurrence_start(occ) == anchor
    end
  end

  def self.cal_alarm_anchor(alarm, series)
    return alarm['recurrence_start'] if alarm.key?('recurrence_start')

    override = series.find { |event| event.recurrence_id && LodeCalendarEngine.to_time(event.start).to_i == alarm['start'] }
    return override.recurrence_id.to_i if override

    alarm['start'] if series.any? { |event| event.rrule || event.recurrence_id }
  end

  def self.cal_alarms
    list = settings['cal-alarms']
    return [] unless list.is_a?(Array)

    list.select { |a| a.is_a?(Hash) && a['start'] }.map do |a|
      a.merge('start' => a['start'].to_i, 'fired' => a['fired'].is_a?(Array) ? a['fired'] : [])
    end
  end

  def self.cal_save_alarms(list)
    settings['cal-alarms'] = list
    save_settings
    cal_changed
  end

  # 'utc' marks an alarm set while the time zones were missing: its start is
  # the event's time read as UTC, and it is found again by its event once
  # the zones are there. Your own events are in your own time either way.
  def self.cal_alarm_record(occ, fired = [])
    record = { 'key' => cal_alarm_key(occ), 'calendar' => occ.event.cal, 'uid' => occ.event.uid,
               'recurrence_start' => cal_recurrence_start(occ), 'title' => cal_title(occ.event), 'start' => occ.start.to_i, 'fired' => fired }
    record['utc'] = true if LodeCalendarEngine.zoneless? && !%w[mine onslaught].include?(occ.event.cal)
    record
  end

  CAL_ZONE_REACH = 15 * 3600 # further than any zone is from UTC

  # The occurrence an alarm set without time zones was for: the event's
  # nearest one to the time it was read at.
  def self.cal_utc_occurrence(series, start)
    at = Time.at(start)
    LodeCalendarEngine.occurrences(series, at - CAL_ZONE_REACH, at + CAL_ZONE_REACH).reject(&:all_day).min_by { |occ| (occ.start - at).abs }
  end

  # A calendar read again: each alarm on it follows its event, or goes when the event did.
  # Not while the time zones are missing: every event would seem to have
  # moved or gone, and alarms set with the right times would be lost.
  def self.cal_reconcile_alarms!(calendar, previous, current)
    return if LodeCalendarEngine.zoneless?

    list = cal_alarms
    return if list.empty?

    old_series = previous.group_by(&:uid)
    new_series = current.group_by(&:uid)
    updated = list.filter_map do |alarm|
      uid = cal_record_uid(alarm)
      if alarm['calendar']
        next alarm unless alarm['calendar'] == calendar
      else
        # Older alarms did not save their calendar: taken only when this
        # feed knows the uid and no other feed does.
        next alarm unless old_series.key?(uid) || new_series.key?(uid)
        next alarm if cal_events_by.any? { |key, entries| key != calendar && entries.any? { |event| event.uid == uid } }
      end
      series = new_series.fetch(uid, [])
      # An event that could not be read this time is not one that went: its
      # alarm stays as it is until the event can be read again, or is gone.
      next alarm unless LodeCalendarEngine.followable?(series, Time.at([alarm['start'], Time.now.to_i].max) + CAL_ZONE_REACH)

      if alarm['utc']
        occ = cal_utc_occurrence(series, alarm['start'])
        next unless occ && occ.start > Time.now

        # Warnings given for the wrong time say nothing about the right one.
        next cal_alarm_record(occ, occ.start.to_i == alarm['start'] ? alarm['fired'] : [])
      end
      occ = cal_find_occurrence(series, alarm['start'], cal_alarm_anchor(alarm, old_series.fetch(uid, []) + series))
      unless occ && !occ.all_day
        msg "Calendar: #{alarm['title']} is no longer in the schedule. Its alarm is off." if alarm['start'] > Time.now.to_i
        next
      end
      next if occ.start <= Time.now

      moved = occ.start.to_i != alarm['start']
      revised = cal_alarm_record(occ, moved ? [] : alarm['fired'])
      msg "Calendar: #{revised['title']} moved to #{cal_alarm_when(revised)}. Its alarm moved with it." if moved
      revised
    end
    cal_save_alarms(updated) if updated != list
  end

  # An old alarm with no calendar goes only after every feed was read: a failed one may hold its event.
  def self.cal_clear_unmatched_alarms!
    list = cal_alarms
    return if list.none? { |alarm| alarm['calendar'].nil? }

    known = (cal_events_by.values.flatten + cal_my_events).map(&:uid)
    keep = list.reject do |alarm|
      gone = alarm['calendar'].nil? && !known.include?(cal_record_uid(alarm))
      msg "Calendar: #{alarm['title']} is no longer in the schedule. Its alarm is off." if gone && alarm['start'] > Time.now.to_i
      gone
    end
    cal_save_alarms(keep) if keep != list
  end

  def self.cal_alarm?(occ) = cal_alarms.any? { |alarm| cal_matches?(alarm, occ) }
  def self.cal_alarmable?(occ) = !occ.all_day && occ.start > Time.now

  def self.cal_toggle_alarm(word)
    occ = cal_shown_occ(word)
    return msg('Calendar: that event is no longer shown. Pick it again.') unless occ
    return msg('Calendar: alarms are for timed events that have not started yet.') unless cal_alarmable?(occ)

    list = cal_alarms
    name = cal_title(occ.event)
    if list.any? { |alarm| cal_matches?(alarm, occ) }
      list.reject! { |alarm| cal_matches?(alarm, occ) }
      msg "Calendar: the alarm for #{name} is off."
    else
      list << cal_alarm_record(occ)
      warn = cal_warn_minutes
      msg "Calendar: alarm set for #{name} at #{occ.start.getlocal.strftime('%-I:%M %p')}. " +
          (warn.empty? ? 'Every warning time is off in SETTINGS, Calendar.' : "You are told #{cal_sentence(warn.map { |m| cal_minutes(m) })} before it starts.")
    end
    cal_save_alarms(list)
  end

  def self.cal_alarm_when(alarm) = Time.at(alarm['start']).strftime('%a %b %-d, %-I:%M %p')

  def self.cal_list_alarms
    list = cal_alarms.sort_by { |a| a['start'] }
    return msg('Calendar: you have no alarms set.') if list.empty?

    msg "Calendar: you have #{list.size} alarm#{list.size == 1 ? '' : 's'} set:"
    list.each { |a| msg "  #{cal_alarm_when(a)} - #{a['title']}" }
  end

  def self.cal_minutes(mins) = mins >= 58 ? '1 hour' : "#{mins} minute#{mins == 1 ? '' : 's'}"

  def self.cal_time_until(seconds)
    mins = (seconds / 60.0).round
    return "in #{mins} min" if mins < 60

    hours = (mins / 60.0).round
    hours < 48 ? "in #{hours} hour#{hours == 1 ? '' : 's'}" : "in #{(hours / 24.0).round} days"
  end

  # Once, a minute after LODE starts: every event with an alarm, soonest first.
  def self.cal_alarm_summary
    now = Time.now.to_i
    list = cal_alarms.select { |a| a['start'] > now }.sort_by { |a| a['start'] }
    return if list.empty?

    msg "You have #{list.size} event alarm#{list.size == 1 ? '' : 's'} set:"
    list.each { |a| msg "  #{cal_alarm_when(a)} - #{a['title']} (#{cal_time_until(a['start'] - now)})" }
  end

  def self.cal_alarm_text(title, mins, start) = "CALENDAR ALARM: #{title} starts in #{cal_minutes(mins)} (#{Time.at(start).strftime('%-I:%M %p')})."

  # *lode calendar alarmtest: one warning, as a real one says it, for a
  # random event ahead (nothing saved): for trying highlights and the sound.
  def self.cal_alarm_test
    now = Time.now
    picks = cal_visible(now, now + 30 * 86_400).select { |o| cal_alarmable?(o) }
    return msg('Calendar: there are no timed events ahead to try an alarm with.') if picks.empty?

    occ = picks.sample
    msg cal_alarm_text(cal_title(occ.event), CAL_ALARM_MINUTES.sample, occ.start.to_i)
    alert('calendar')
  end

  # Each warning once; when several came due while Lich was not running, the latest.
  def self.cal_check_alarms!
    now = Time.now.to_i
    list = cal_alarms
    return if list.empty?

    changed = false
    rung = false
    list.each do |a|
      mins = (a['start'] - now) / 60.0
      due = CAL_ALARM_MINUTES.select { |m| mins <= m && !a['fired'].include?(m) }
      next if due.empty?

      a['fired'] = a['fired'] + due
      changed = true
      next if mins <= 0 || (due & cal_warn_minutes).empty?

      msg cal_alarm_text(a['title'], mins.round, a['start'])
      rung = true
    end
    alert('calendar') if rung
    started = list.select { |a| a['start'] <= now }
    cal_save_alarms(list - started) if changed || !started.empty?
  end

  # --- your own events ---------------------------------------------------------------

  CAL_REPEATS = { 'daily' => 'FREQ=DAILY', 'weekly' => 'FREQ=WEEKLY', 'monthly' => 'FREQ=MONTHLY', 'yearly' => 'FREQ=YEARLY' }.freeze
  CAL_DAY_NAMES = %w[sunday monday tuesday wednesday thursday friday saturday].freeze
  CAL_CLOCK = '(?:\d{1,2}:\d\d(?:\s*[ap]\.?m\.?(?!\w))?|\d{1,2}\s*[ap]\.?m\.?(?!\w))'.freeze
  CAL_ADD = /\A(?:(daily|weekly|monthly|yearly)\s+)?(\S+)\s+(all-?\s*day|#{CAL_CLOCK})(?:\s*(?:-|to)\s*(#{CAL_CLOCK}))?\s+(.+)\z/i.freeze
  CAL_ADD_USAGE = [
    'Calendar: to add your own event, type:',
    '  *lode calendar add <date> <time> <title>',
    '  *lode calendar add <date> <time> <title> @ <where>',
    '  *lode calendar add weekly <date> <time> <title>      (or daily, monthly, yearly)',
    'The date can be 2026-11-20, 11/20, today, tomorrow or a weekday such as fri.',
    'The time can be 8pm, 8:30 pm, 20:30 or allday; an end time as 8pm-10pm (else it lasts an hour).',
    'For example: *lode calendar add weekly fri 8pm-10pm Guild night @ Lich 1438',
    'Or + ADD in the CALENDAR part.'
  ].freeze

  def self.cal_my_list
    list = settings['cal-mine']
    list.is_a?(Array) ? list.select { |h| h.is_a?(Hash) && h['id'] && h['date'] } : []
  end

  def self.cal_save_my_list(list)
    settings['cal-mine'] = list
    save_settings
    @cal_mine = nil
    cal_changed
  end

  def self.cal_my_event(h)
    date = (Date.iso8601(h['date'].to_s) rescue nil)
    return nil unless date

    if h['time']
      hour, min = h['time'].to_s.split(':').map(&:to_i)
      start = [:local, [date.year, date.month, date.day, hour, min, 0], nil]
      length = [h['minutes'].to_i, 1].max * 60
    else
      start = [:date, date]
      length = 86_400
    end
    LodeCalendarEngine::Event.new("mine-#{h['id']}", 'mine', h['title'].to_s, '', h['where'].to_s, start, length,
                                  h['time'].nil?, nil, CAL_REPEATS[h['repeat']], [], nil, false)
  end

  def self.cal_my_events = (@cal_mine ||= cal_my_list.filter_map { |h| cal_my_event(h) })

  # "2026-11-20", "11/20", "11/20/27", "today", "tomorrow" or a weekday ("fri").
  def self.cal_parse_day(word)
    w = word.to_s.downcase
    today = Date.today
    return today if w == 'today'
    return today + 1 if w == 'tomorrow'

    if w =~ /\A[a-z]{3,}\z/
      i = CAL_DAY_NAMES.index { |d| d.start_with?(w) }
      return i && today + ((i - today.wday) % 7)
    end
    if w =~ /\A(\d{4})-(\d{1,2})-(\d{1,2})\z/
      y, m, d = Regexp.last_match.captures.map(&:to_i)
    elsif w =~ %r{\A(\d{1,2})/(\d{1,2})(?:/(\d{2}|\d{4}))?\z}
      m = Regexp.last_match(1).to_i
      d = Regexp.last_match(2).to_i
      y = Regexp.last_match(3)&.to_i || today.year
      y += 2000 if y < 100
      y += 1 if Regexp.last_match(3).nil? && Date.valid_date?(y, m, d) && Date.new(y, m, d) < today
    else
      return nil
    end
    Date.valid_date?(y, m, d) ? Date.new(y, m, d) : nil
  end

  # "8pm", "8:30 p.m.", "20:30" -> [hour, minute]
  def self.cal_parse_clock(text)
    m = text.to_s.strip.match(/\A(\d{1,2})(?::(\d\d))?\s*(?:([ap])\.?m\.?)?\z/i)
    return nil unless m

    hour = m[1].to_i
    min = m[2].to_i
    return nil if min > 59

    if m[3]
      return nil unless (1..12).cover?(hour)

      hour = hour % 12 + (m[3].casecmp?('p') ? 12 : 0)
    elsif hour > 23
      return nil
    end
    [hour, min]
  end

  def self.cal_my_when(h)
    date = Date.iso8601(h['date'])
    text = date.strftime('%a %b %-d, %Y')
    return "#{text} (all day)" unless h['time']

    hour, min = h['time'].split(':').map(&:to_i)
    "#{text}, #{Time.local(date.year, date.month, date.day, hour, min).strftime('%-I:%M %p')}"
  end

  # What is wrong with a line for *lode calendar add, or nil when it would be added.
  def self.cal_add_check(text) = cal_add(text, check: true)

  # One of your own events from what *lode calendar add (or + ADD) says.
  # @param check [Boolean] read the line only: nothing is added or said
  # @return [String, nil] what is wrong with it, or nil once it is added
  def self.cal_add(text, check: false)
    m = text.to_s.strip.match(CAL_ADD)
    return CAL_ADD_USAGE.join("\n") unless m

    repeat = m[1]&.downcase
    date = cal_parse_day(m[2])
    return "'#{m[2]}' is not a date LODE knows. Use 2026-11-20, 11/20, today, tomorrow or a weekday such as fri." unless date

    title, where = m[5].split(/\s+@\s*/, 2).map { |s| s.to_s.strip }
    return 'Give the event a title.' if title.empty?
    return "That title is too long: #{CAL_TITLE_MAX - 20} characters at most." if title.length > CAL_TITLE_MAX - 20
    return "That place is too long: #{CAL_TITLE_MAX} characters at most." if where.to_s.length > CAL_TITLE_MAX

    clock = nil
    minutes = 60
    unless m[3] =~ /\Aall/i
      clock = cal_parse_clock(m[3]) or return "'#{m[3]}' is not a time LODE knows. Try 8pm, 8:30 pm or 20:30."
      if m[4]
        finish = cal_parse_clock(m[4]) or return "'#{m[4]}' is not a time LODE knows. Try 8pm, 8:30 pm or 20:30."
        minutes = (finish[0] * 60 + finish[1]) - (clock[0] * 60 + clock[1])
        minutes += 1440 if minutes <= 0 # ends after midnight
      end
    end
    started = ->(d) { clock ? Time.local(d.year, d.month, d.day, *clock) <= Time.now : d < Date.today }
    if started.call(date)
      date += 7 if m[2] =~ /\A[a-z]{3,}\z/i && m[2] !~ /\Ato(day|morrow)\z/i # "fri" after this Friday's time
      return 'That time has passed. Pick a date and time still to come.' if started.call(date) && !repeat
    end
    return nil if check

    list = cal_my_list
    id = [settings['cal-next-id'].to_i, (list.map { |h| h['id'].to_i }.max || 0) + 1, 1].max
    entry = { 'id' => id, 'title' => LodeCalendarEngine.to_ascii(title), 'date' => date.iso8601 }
    entry['time'] = format('%02d:%02d', *clock) if clock
    entry['minutes'] = minutes if clock
    entry['where'] = LodeCalendarEngine.to_ascii(where) if where && !where.empty?
    entry['repeat'] = repeat if repeat
    settings['cal-next-id'] = id + 1
    settings['cal-show-mine'] = true
    cal_save_my_list(list + [entry])
    msg "Calendar: added #{entry['title']} on #{cal_my_when(entry)}#{repeat ? ", repeating #{repeat}" : ''}. " \
        "Click it in CALENDAR for an alarm; *lode calendar delete #{id} removes it."
    nil
  end

  def self.cal_list_mine
    list = cal_my_list.sort_by { |h| [h['date'], h['time'].to_s] }
    return msg('Calendar: you have not added any events. *lode calendar add shows how, or + ADD in the part.') if list.empty?

    msg "Calendar: you added #{list.size} event#{list.size == 1 ? '' : 's'}:"
    list.each do |h|
      extra = []
      extra << "at #{h['where']}" if h['where']
      extra << "repeats #{h['repeat']}" if h['repeat']
      msg "  ##{h['id']}  #{cal_my_when(h)} - #{h['title']}#{extra.empty? ? '' : " (#{extra.join(', ')})"}"
    end
    msg '*lode calendar delete <#> removes one.'
  end

  def self.cal_delete(id)
    list = cal_my_list
    entry = list.find { |h| h['id'].to_i == id.to_i }
    return msg("Calendar: you have no event ##{id}. *lode calendar mine lists yours.") unless entry

    cal_save_my_list(list - [entry])
    uid = "mine-#{entry['id']}"
    belongs = ->(record) { cal_record_uid(record) == uid && (!record['calendar'] || record['calendar'] == 'mine') }
    cal_save_alarms(cal_alarms.reject(&belongs))
    cal_save_hidden(cal_hidden.reject(&belongs))
    msg "Calendar: #{entry['title']} is deleted."
    cal_back! if @cal_view == 'event' && @cal_detail && @cal_detail.event.uid == uid
  end

  # --- where the part is ---------------------------------------------------------------

  def self.cal_view = @cal_view || 'upcoming'
  def self.cal_anchor = @cal_anchor || Date.today

  def self.cal_show_view(view)
    @cal_view = view
    @cal_stack = []
    @cal_anchor = Date.today
    cal_changed
  end

  def self.cal_step(direction)
    case cal_view
    when 'week' then @cal_anchor = cal_anchor + 7 * direction
    when 'month' then @cal_anchor = cal_anchor >> direction
    when 'day' then @cal_anchor = cal_anchor + direction
    else return
    end
    cal_changed
  end

  def self.cal_today!
    @cal_anchor = Date.today
    cal_changed
  end

  def self.cal_push
    (@cal_stack ||= []) << [cal_view, cal_anchor, @cal_detail]
    @cal_stack.shift while @cal_stack.size > 10
  end

  def self.cal_show_day(text)
    date = (Date.iso8601(text.to_s) rescue nil)
    return msg('Calendar: a day is YYYY-MM-DD, as *lode calendar day 2026-11-14.') unless date

    cal_push unless cal_view == 'day'
    @cal_view = 'day'
    @cal_anchor = date
    cal_changed
  end

  def self.cal_show_event(word)
    occ = cal_shown_occ(word)
    return msg('Calendar: that event is no longer shown. Pick it again.') unless occ

    cal_push
    @cal_detail = occ
    @cal_view = 'event'
    cal_changed
  end

  def self.cal_back!
    if (@cal_stack || []).empty?
      @cal_view = 'upcoming'
      @cal_anchor = Date.today
    else
      @cal_view, @cal_anchor, @cal_detail = @cal_stack.pop
    end
    cal_changed
  end

  # --- *lode calendar ----------------------------------------------------------------

  CAL_CMD = /\A\*lode\s+cal(?:endar)?(?:\s+(.*?))?\s*\z/i.freeze
  CAL_HELP = [
    '*lode calendar (or *lode cal)          the CALENDAR part, its UPCOMING view',
    '*lode calendar week | month | upcoming a view',
    '*lode calendar next | prev | today     a week, month or day on or back',
    '*lode calendar day YYYY-MM-DD          one day',
    '*lode calendar back                    back from an event or a day',
    '*lode calendar add <date> <time> <title> [@ <where>]   your own event (add alone: examples)',
    '*lode calendar mine | delete <#>       your own events',
    '*lode calendar alarm <n>               an alarm on or off (n: the event\'s place in the part)',
    '*lode calendar alarms | alarmtest      the alarms set, or a sample one',
    '*lode calendar hide <n> | hidden | unhide <#>|all   remove an event, or bring it back',
    '*lode calendar show <calendar> [on|off]  prime, premium, platinum, general, houses, mho, towncrier, mine',
    '*lode calendar group | combine         a section for each calendar, or all in one list',
    '*lode calendar up <calendar>           a calendar higher in the sections',
    '*lode calendar goto <room>             a room\'s number on the clipboard, and go2 there',
    '*lode calendar refresh                 download the calendars again now',
    'SETTINGS, Calendar turns each calendar on or off and sets the alarm sound.'
  ].freeze

  # The words after *lode calendar, on the page's thread.
  def self.cal_command(words)
    arg = words.to_s.strip
    cal_load!
    cal_reveal if arg.empty? || arg.match?(/\A(?:upcoming|week|month|day\b|event\b|back|next|prev|today)/i)
    case arg
    when '', /\Aupcoming\z/i then cal_show_view('upcoming')
    when /\Aweek\z/i then cal_show_view('week')
    when /\Amonth\z/i then cal_show_view('month')
    when /\Aday\s+(\S+)\z/i then cal_show_day(Regexp.last_match(1))
    when /\Aevent\s+(\S+)\z/i then cal_show_event(Regexp.last_match(1))
    when /\Aback\z/i then cal_back!
    when /\Acombine\z/i then cal_group(false)
    when /\Agroup\z/i then cal_group(true)
    when /\Agoto\s+(u?\d+)\z/i then cal_goto(Regexp.last_match(1))
    when /\Aup\s+(\S+)\z/i then cal_move_up(Regexp.last_match(1))
    when /\Anext\z/i then cal_step(1)
    when /\Aprev(?:ious)?\z/i then cal_step(-1)
    when /\Atoday\z/i then cal_today!
    when /\Ashow\s+(\S+)(?:\s+(on|off))?\z/i
      cal_show(Regexp.last_match(1), Regexp.last_match(2) && Regexp.last_match(2).casecmp?('on'))
    when /\Arefresh\z/i then cal_refresh!(announce: true)
    when /\Aalarm\s+(\S+)\z/i then cal_toggle_alarm(Regexp.last_match(1))
    when /\Aalarms\z/i then cal_list_alarms
    when /\Aalarm\s*test\z/i then cal_alarm_test
    when /\Aadd\z/i then CAL_ADD_USAGE.each { |line| msg line }
    when /\Aadd\s+(.+)\z/i
      error = cal_add(Regexp.last_match(1))
      error&.split("\n")&.each { |line| msg(line.start_with?('Calendar:') ? line : "Calendar: #{line}") }
    when /\A(?:mine|my\s*events)\z/i then cal_list_mine
    when /\A(?:delete|remove)\s+#?(\d+)\z/i then cal_delete(Regexp.last_match(1))
    when /\Ahide\s+(\S+)\z/i then cal_hide(Regexp.last_match(1))
    when /\Ahidden\z/i then cal_list_hidden
    when /\Aunhide\s+#?(\d+|all)\z/i then cal_unhide(Regexp.last_match(1))
    when /\Ahelp\z/i then CAL_HELP.each { |line| msg line }
    else msg("Calendar: '#{arg}' is not a calendar word. *lode calendar help lists them.")
    end
  end

  # *lode calendar with the part hidden: it is shown where it first goes.
  def self.cal_reveal
    return if l6_layout[0].key?('calendar')

    l6_save('calendar', on: true)
    msg 'Calendar: the CALENDAR part is shown. CUSTOMIZE LAYOUT moves it; its x hides it again.'
  end

  # Every pass of the page's loop: the saved copies once there is any use
  # for them, downloads when they are old, and the alarms.
  # --- time zones ----------------------------------------------------------
  # The calendars give their times in America/New_York. Lich's own Ruby has
  # the zone gems (tzinfo, tzinfo-data); a Ruby without them gets them here,
  # once, in the background, through Lich's own installer. Until then, or if
  # that fails, times show in UTC and the part says so.
  CAL_ZONE_GEMS = %w[tzinfo tzinfo-data].freeze
  CAL_ZONE_TEST = 'America/New_York'.freeze

  def self.cal_zones_check!
    return if @cal_zone_checked

    @cal_zone_checked = true
    LodeCalendarEngine.zone(CAL_ZONE_TEST)
    return unless LodeCalendarEngine.zoneless?
    # Found missing on an earlier start: an install that start began may have finished since.
    return cal_reparse! if LodeCalendarEngine.zones_again!

    unless defined?(Lich::Util) && Lich::Util.respond_to?(:install_gem_requirements)
      @cal_zone_state = :failed
      return cal_changed
    end
    @cal_zone_state = :installing
    msg 'Calendar: installing the time zone gems (tzinfo, tzinfo-data) so event times are right. Until then they show in UTC.'
    @cal_zone_thread = Thread.new do
      Lich::Util.install_gem_requirements(CAL_ZONE_GEMS.to_h { |g| [g, false] })
      :done
    rescue StandardError, LoadError => e
      e.message
    end
    cal_changed
  end

  def self.cal_zones_poll!
    t = @cal_zone_thread
    return unless t && !t.alive?

    @cal_zone_thread = nil
    result = begin
      t.value
    rescue StandardError => e
      e.message
    end
    ok = result == :done && LodeCalendarEngine.zones_again!
    @cal_zone_state = ok ? nil : :failed
    cal_reparse! if ok # their skipped dates, moved dates and lengths were read in UTC
    if ok
      msg 'Calendar: time zones installed. Event times are in your own time now.'
    else
      msg "Calendar: could not install the time zone gems (#{result == :done ? 'still not found' : result}). " \
          "Event times show in UTC. In the Lich folder, gem install #{CAL_ZONE_GEMS.join(' ')} fixes it."
    end
    cal_changed
  end

  # The saved calendars read again (as cal_load! does, alarms kept with
  # their events): parsing fixes each event's times as it goes.
  def self.cal_reparse!
    CAL_FEEDS.each do |cal|
      path = cal_file(cal)
      next unless File.exist?(path)

      old = cal_events_by[cal[:key]] || []
      now = cal_parse(File.binread(path), cal)
      cal_events_by[cal[:key]] = now
      cal_reconcile_alarms!(cal[:key], old, now)
    rescue StandardError => e
      msg "Calendar: could not read the saved #{cal[:name]} calendar again (#{e.message})."
    end
    @cal_mine = nil
  end

  # The part's line about it, or nil when zones work.
  def self.cal_zone_note
    return unless LodeCalendarEngine.zoneless? || @cal_zone_state

    @cal_zone_state == :installing ? 'Times are UTC while the time zone gems install...' : 'Times are UTC: the time zone gems are missing.'
  end

  def self.calendar_tick
    now = Time.now
    return if @cal_tick_at && now - @cal_tick_at < 1

    @cal_tick_at = now
    @cal_started ||= now
    cal_carry_over # before SETTINGS or a command can change what it would then write over
    wanted = @cal_part_on || @cal_loaded || !cal_alarms.empty?
    return unless wanted

    cal_zones_check! # first: alarms are matched to the saved copies only with zones
    cal_load!
    cal_zones_poll!
    cal_refresh! if cal_stale?
    cal_poll!
    cal_say_unread
    cal_check_alarms!
    if !@cal_summarized && now - @cal_started >= CAL_SUMMARY_AFTER
      @cal_summarized = true
      cal_alarm_summary if settings['cal-summary'] != false
    end
  end
end
