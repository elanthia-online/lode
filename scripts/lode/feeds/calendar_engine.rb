# The calendars' own reading: iCalendar (.ics) feeds parsed, recurring
# events expanded, and their text made plain. Plain Ruby, no Lich calls:
# from calendar_sagapanel.lic 1.10.1 (Claude Code, Codex, RuseofFools).

require 'date'
require 'time'
require 'cgi'

module LodeCalendarEngine
  Event = Struct.new(:uid, :cal, :summary, :description, :location, :start, :finish, :all_day,
                     :tzid, :rrule, :exdates, :recurrence_id, :cancelled)
  Occurrence = Struct.new(:event, :start, :finish, :all_day)

  WEEKDAYS = { 'SU' => 0, 'MO' => 1, 'TU' => 2, 'WE' => 3, 'TH' => 4, 'FR' => 5, 'SA' => 6 }.freeze
  MAX_STEPS = 6000

  # ---------- ICS parsing ----------

  # Any run of CRs before a newline counts as one line break, and stray CRs are
  # dropped: a cache saved by an older version in Windows text mode has
  # "\r\r\n" endings, which left a CR mid-description that cut the text off.
  def self.unfold(text)
    text.gsub(/\r*\n/, "\n").delete("\r").gsub(/\n[ \t]/, '').split("\n")
  end

  def self.unescape(value)
    value.gsub(/\\([nN,;\\])/) do
      ch = Regexp.last_match(1)
      ch.casecmp?('n') ? "\n" : ch
    end
  end

  # Returns [kind, value]: [:date, Date], [:utc, Time] or [:local, [y, m, d, h, mi, s], tzid]
  def self.parse_time(params, value)
    value = value.strip
    if params['VALUE'] == 'DATE' || value =~ /\A\d{8}\z/
      raise ArgumentError, 'invalid calendar date' unless value.match?(/\A\d{8}\z/)

      [:date, Date.strptime(value, '%Y%m%d')]
    else
      match = value.match(/\A(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)(Z)?\z/)
      raise ArgumentError, 'invalid calendar date-time' unless match

      parts = match.captures.first(6).map(&:to_i)
      match[7] ? [:utc, Time.utc(*parts)] : [:local, parts, params['TZID']]
    end
  end

  # A named zone (America/New_York), or nil when it is unknown or the tzinfo
  # gem or its zone data is missing (then such times are read as UTC; zoneless? says so).
  def self.zone(tzid)
    @zones ||= {}
    return @zones[tzid] if @zones.key?(tzid)

    @zones[tzid] = begin
      require 'tzinfo'
      TZInfo::Timezone.get(tzid)
    rescue LoadError
      @zoneless = true
      nil
    rescue StandardError => e
      # tzinfo without its zone data (no tzinfo-data, no system zoneinfo) knows no zone at all.
      @zoneless = true if e.class.name == 'TZInfo::DataSourceNotFound'
      nil
    end
  end

  def self.zoneless? = @zoneless ? true : false

  # After the zone gems are installed: zones looked up again, the zone data
  # loaded. @return [Boolean] whether zones work now
  def self.zones_again!
    @zones = nil
    @zoneless = nil
    Gem.refresh if defined?(Gem) && Gem.respond_to?(:refresh)
    begin
      require 'tzinfo'
      require 'tzinfo/data'
      TZInfo::DataSource.set(:ruby)
    rescue LoadError, StandardError
      nil # zoneinfo of the system's own, if it has one
    end
    zone('America/New_York') && !zoneless? ? true : false
  end

  # Wall-clock time in a zone -> UTC Time.
  def self.local_to_utc(parts, tzid)
    return Time.local(*parts) unless tzid # floating time: the viewer's own clock

    tz = zone(tzid)
    naive = Time.utc(*parts)
    return naive unless tz

    tz.local_to_utc(naive, true) rescue tz.local_to_utc(naive)
  rescue StandardError
    naive
  end

  def self.to_time(parsed)
    case parsed[0]
    when :date  then Time.local(parsed[1].year, parsed[1].month, parsed[1].day)
    when :utc   then parsed[1]
    else local_to_utc(parsed[1], parsed[2])
    end
  end

  def self.parse_ics(text, cal)
    events = []
    cur = nil
    unfold(text.dup.force_encoding('UTF-8').scrub('?')).each do |line|
      if line == 'BEGIN:VEVENT'
        raise 'nested calendar event' if cur

        cur = { exdates: [] }
        next
      elsif line == 'END:VEVENT'
        raise 'unexpected end of calendar event' unless cur

        ev = build_event(cur, cal)
        events << ev if ev
        cur = nil
        next
      end
      next unless cur && line =~ /\A([A-Z-]+)((?:;[^:]*)?):(.*)\z/

      name = Regexp.last_match(1)
      params = Regexp.last_match(2).split(';').reject(&:empty?).map { |p| p.split('=', 2) }.to_h
      value = Regexp.last_match(3)
      case name
      when 'UID', 'SUMMARY', 'DESCRIPTION', 'LOCATION', 'STATUS', 'RRULE' then cur[name] = value
      when 'DTSTART', 'DTEND', 'RECURRENCE-ID' then cur[name] = parse_time(params, value)
      when 'EXDATE' then value.split(',').each { |v| cur[:exdates] << parse_time(params, v) }
      end
    end
    raise 'unterminated calendar event' if cur

    events
  end

  def self.build_event(h, cal)
    cancelled = h['STATUS'] == 'CANCELLED'
    start = h['DTSTART'] || (h['RECURRENCE-ID'] if cancelled)
    return nil if cancelled && start.nil?
    raise 'calendar event missing DTSTART' unless start

    all_day = start[0] == :date
    finish = h['DTEND']
    duration = if all_day
                 (finish ? (finish[1] - start[1]).to_i : 1) * 86_400
               else
                 finish ? to_time(finish) - to_time(start) : 0
               end
    Event.new(h['UID'], cal, unescape(h['SUMMARY'].to_s), unescape(h['DESCRIPTION'].to_s),
              unescape(h['LOCATION'].to_s), start, duration, all_day,
              start[0] == :local ? start[2] : nil, h['RRULE'],
              h[:exdates].map { |x| to_time(x) },
              h['RECURRENCE-ID'] ? to_time(h['RECURRENCE-ID']) : nil,
              cancelled)
  end

  # Keep the Event layout compatible with records already loaded in Lich.
  # The short-lived duration field used days for all-day events. The finish
  # field stores seconds, which are converted back to calendar days here.
  def self.end_time(event, start)
    seconds_based = event.respond_to?(:finish)
    duration = seconds_based ? event.finish : event.duration
    return start + duration unless event.all_day

    days = seconds_based ? (duration / 86_400.0).round : duration
    date = start.to_date + days
    Time.local(date.year, date.month, date.day)
  end

  def self.overlaps?(start, finish, from, to)
    start < to && (finish > from || (start == finish && start == from))
  end

  # ---------- recurrence ----------

  def self.parse_rrule(str)
    str.split(';').map { |p| p.split('=', 2) }.to_h
  end

  # The event's start as wall-clock [Date, h, mi, s] in its own zone, so
  # recurrences keep their local time across daylight-saving changes.
  def self.wall_start(ev)
    case ev.start[0]
    when :date  then [ev.start[1], 0, 0, 0]
    when :utc   then t = ev.start[1]; [Date.new(t.year, t.month, t.day), t.hour, t.min, t.sec]
    else p = ev.start[1]; [Date.new(p[0], p[1], p[2]), p[3], p[4], p[5]]
    end
  end

  def self.occurrence_time(ev, date, h, mi, s)
    case ev.start[0]
    when :date  then Time.local(date.year, date.month, date.day)
    when :utc   then Time.utc(date.year, date.month, date.day, h, mi, s)
    else local_to_utc([date.year, date.month, date.day, h, mi, s], ev.tzid)
    end
  end

  # nth weekday of a month: nth 1..5 or -1..-5; nil if it doesn't exist.
  def self.nth_weekday(year, month, wday, nth)
    if nth > 0
      first = Date.new(year, month, 1)
      d = first + ((wday - first.wday) % 7) + 7 * (nth - 1)
      d.month == month ? d : nil
    else
      last = Date.new(year, month, -1)
      d = last - ((last.wday - wday) % 7) - 7 * (-nth - 1)
      d.month == month ? d : nil
    end
  end

  def self.byday_dates(year, month, byday, fallback_day)
    return [Date.new(year, month, fallback_day)] if byday.nil? && Date.valid_date?(year, month, fallback_day)
    return [] if byday.nil?

    byday.split(',').flat_map do |token|
      m = token.match(/\A([+-]?\d+)?([A-Z]{2})\z/)
      next [] unless m && WEEKDAYS[m[2]]

      wday = WEEKDAYS[m[2]]
      if m[1]
        [nth_weekday(year, month, wday, m[1].to_i)].compact
      else
        (1..Date.new(year, month, -1).day).map { |d| Date.new(year, month, d) }.select { |d| d.wday == wday }
      end
    end.sort
  end

  # Yields each candidate date of the rule, in order, starting at the event's first date.
  def self.each_rule_date(rule, first)
    interval = [rule['INTERVAL'].to_i, 1].max
    case rule['FREQ']
    when 'DAILY'
      MAX_STEPS.times { |k| yield first + k * interval }
    when 'WEEKLY'
      wkst = WEEKDAYS[rule['WKST'] || 'MO']
      days = (rule['BYDAY'] || %w[SU MO TU WE TH FR SA][first.wday]).split(',').map { |d| WEEKDAYS[d[-2, 2]] }.compact
      week0 = first - ((first.wday - wkst) % 7)
      MAX_STEPS.times do |k|
        ws = week0 + 7 * interval * k
        days.map { |wd| ws + ((wd - wkst) % 7) }.sort.each { |d| yield d if d >= first }
      end
    when 'MONTHLY'
      MAX_STEPS.times do |k|
        m = first >> (interval * k)
        dates = if rule['BYMONTHDAY']
                  rule['BYMONTHDAY'].split(',').map(&:to_i).filter_map do |md|
                    md = Date.new(m.year, m.month, -1).day + md + 1 if md.negative?
                    Date.valid_date?(m.year, m.month, md) ? Date.new(m.year, m.month, md) : nil
                  end
                else
                  byday_dates(m.year, m.month, rule['BYDAY'], first.day)
                end
        dates.sort.each { |d| yield d if d >= first }
      end
    when 'YEARLY'
      months = rule['BYMONTH'] ? rule['BYMONTH'].split(',').map(&:to_i) : [first.month]
      (MAX_STEPS / 12).times do |k|
        year = first.year + interval * k
        months.sort.each do |mo|
          byday_dates(year, mo, rule['BYDAY'], first.day).each { |d| yield d if d >= first }
        end
      end
    end
  end

  def self.expand(ev, from, to, overridden)
    return [] if ev.cancelled

    unless ev.rrule
      s = to_time(ev.start)
      finish = end_time(ev, s)
      return overlaps?(s, finish, from, to) ? [Occurrence.new(ev, s, finish, ev.all_day)] : []
    end

    rule = parse_rrule(ev.rrule)
    until_t = rule['UNTIL'] ? to_time(parse_time({}, rule['UNTIL'])) : nil
    count = rule['COUNT'] ? rule['COUNT'].to_i : nil
    exset = ev.exdates.map(&:to_i)
    first, h, mi, sec = wall_start(ev)
    out = []
    n = 0
    each_rule_date(rule, first) do |date|
      t = occurrence_time(ev, date, h, mi, sec)
      break if until_t && t > until_t
      break if count && n >= count
      break if t >= to

      n += 1
      next if exset.include?(t.to_i)
      next if overridden.include?([ev.cal, ev.uid, t.to_i])

      finish = end_time(ev, t)
      out << Occurrence.new(ev, t, finish, ev.all_day) if overlaps?(t, finish, from, to)
    end
    out
  end

  # All occurrences overlapping [from, to), sorted by start.
  def self.occurrences(events, from, to)
    overridden = {}
    events.each { |e| overridden[[e.cal, e.uid, e.recurrence_id.to_i]] = true if e.recurrence_id }
    events.flat_map do |e|
      expand(e, from, to, e.recurrence_id ? {} : overridden)
    rescue StandardError
      # One event that cannot be read (a repeat rule nobody could follow):
      # the others still show, and this one is kept by name to be told of.
      unreadable[[e.cal, e.uid]] ||= e.summary.to_s
      []
    end.sort_by { |o| [o.start, o.all_day ? 0 : 1, o.event.summary] }
  end

  # Whether every one of these events can be read as far as this time. Asked
  # afresh each time: an event that was unreadable once may have been put right.
  def self.followable?(events, upto)
    events.each { |e| expand(e, upto - 1, upto, {}) }
    true
  rescue StandardError
    false
  end

  # The events left out so far, in the order they were met: { [calendar, uid] => title }.
  def self.unreadable = (@unreadable ||= {})

  # ---------- text ----------

  # Codepoints, not literals, so this file stays pure ASCII (repository.lic
  # rejects non-ASCII source).
  ASCII_MAP = {
    0x2018 => "'", 0x2019 => "'", 0x201C => '"', 0x201D => '"', 0x2013 => '-', 0x2014 => '--',
    0x2026 => '...', 0x00A0 => ' ', 0x2022 => '*', 0x00D7 => 'x', 0x200B => '', 0xFEFF => ''
  }.freeze

  def self.to_ascii(text)
    text.to_s.dup.force_encoding('UTF-8').scrub('?').gsub(/[^\x00-\x7F]/) do |c|
      ASCII_MAP[c.ord] || begin
        plain = c.unicode_normalize(:nfkd).gsub(/[^\x00-\x7F]/, '')
        plain.empty? ? '?' : plain
      end
    end
  end

  # Google Calendar descriptions are HTML fragments.
  def self.plain_text(html)
    text = html.gsub(%r{<br\s*/?>}i, "\n").gsub(%r{</(p|div|li)>}i, "\n").gsub(/<li[^>]*>/i, '- ')
               .gsub(/<a [^>]*href="([^"]*)"[^>]*>(.*?)<\/a>/im) do
                 href = Regexp.last_match(1)
                 label = Regexp.last_match(2).gsub(/<[^>]+>/, '').strip
                 label.empty? || label == href || href.include?(label) ? href : "#{label} (#{href})"
               end
               .gsub(/<[^>]+>/, '')
    CGI.unescapeHTML(text).gsub(/[ \t]+\n/, "\n").gsub(/\n{3,}/, "\n\n").strip
  end
end
