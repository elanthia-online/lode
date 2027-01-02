# The CALENDAR part: the GemStone IV events calendars (feeds/calendar.rb).

module Lode
  CAL_START = [300, 320].freeze # its size when first shown
  CAL_BELL = U8[0x25CF] # an alarm that is set
  CAL_REMOVE = U8[0x25BC] # remove the event from your calendar
  CAL_UP = U8[0x25B2] # this calendar higher in the sections
  CAL_DESCRIPTION_LINES = 60

  # The part's state while it shows (nil otherwise). Built again only when
  # something it shows changed, or the minute did (its clock line).
  def self.calendar_state(l6)
    @cal_part_on = part_on_board?(l6, 'calendar')
    return nil unless part_read?(l6, 'calendar')

    cal_load!
    key = [@cal_rev, Time.now.to_i / 60, @cal_arrived, cal_enabled, cal_grouped?, cal_order, Date.today, (story_rules rescue nil).object_id]
    return @cal_model if @cal_model && @cal_model_key == key

    @cal_model_key = key
    @cal_shown = []
    @cal_sections = []
    @cal_model = cal_build
  end

  def self.cal_build
    view = cal_view
    now = Time.now
    status = if @cal_downloading then "Downloading calendars (#{@cal_arrived.to_i}/#{(@cal_round || CAL_FEEDS).size})..."
             elsif @cal_loaded_at then "updated #{((now - @cal_loaded_at) / 60).round} min ago"
             else 'not downloaded yet'
             end
    m = { view: view, grouped: cal_grouped?, nav: %w[week month day].include?(view), back: %w[day event].include?(view),
          group_chip: %w[upcoming week day].include?(view), downloading: @cal_downloading ? true : false,
          status: "#{now.strftime('%-I:%M %p')} #{cal_zone(now)}, #{status}", zone_note: cal_zone_note, lines: [], rev: @cal_rev.to_i, tools_open: @cal_tools_open ? true : false }
    m[:back] = false if view == 'day' && (@cal_stack || []).empty?
    case view
    when 'week' then cal_build_week(m)
    when 'month' then cal_build_month(m)
    when 'day' then cal_build_day(m)
    when 'event' then cal_build_event(m)
    else cal_build_upcoming(m)
    end
    m
  end

  # A calendar whose events have a picture either side of the name.
  CAL_ART = { 'onslaught' => 'portal.onslaught' }.freeze

  def self.cal_event_line(occ, date = nil)
    @cal_shown << occ
    note = date.nil? || date == Date.today ? cal_until(occ) : ''
    title = cal_title(occ.event) + note
    { k: :event, ref: cal_ref(occ), time: cal_time_label(occ, date), title: title, note: note,
      art: CAL_ART[occ.event.cal], alarm: cal_alarmable?(occ) ? cal_alarm?(occ) : nil, **cal_highlight(title) }
  end

  # The player's text highlights on an event's line: { bg: a whole-line
  # highlight's background, styles: each character's, as feed_text draws them }.
  # Colors only: a highlight's sound and toast are for lines as they arrive.
  def self.cal_highlight(title)
    painted = feed_paint_line(title, [[title, nil]], story_rules)
    return {} unless painted.is_a?(Hash)

    { bg: painted[:bg], styles: painted[:runs].flat_map { |r| [r[1..].freeze] * r[0].length } }
  rescue StandardError
    {}
  end

  def self.cal_day_line(date)
    { k: :day, date: date.iso8601, text: date.strftime('%a %b %-d') + (date == Date.today ? ' (today)' : '') }
  end

  def self.cal_days_lines(occs)
    occs.group_by { |o| cal_listing_date(o) }.sort_by(&:first).flat_map do |date, list|
      [cal_day_line(date)] + list.map { |o| cal_event_line(o) } + [{ k: :gap }]
    end
  end

  def self.cal_week_lines(occs, first, show_empty: true)
    (0..6).flat_map do |i|
      date = first + i
      list = cal_on_day(occs, date)
      next [] if list.empty? && !show_empty

      [cal_day_line(date)] + (list.empty? ? [{ k: :text, text: '(nothing scheduled)' }] : list.map { |o| cal_event_line(o, date) }) + [{ k: :gap }]
    end
  end

  # A section for each calendar on that has events; the ones with none named at the end.
  def self.cal_grouped_lines(occs, nothing_from)
    lines = []
    quiet = []
    cal_order.each do |key|
      next unless cal_on?(key)

      cal = CAL_LIST.find { |c| c[:key] == key }
      list = occs.select { |o| o.event.cal == key }
      next quiet << cal[:name] if list.empty?

      lines << { k: :section, key: key, text: cal[:name], up: !@cal_sections.empty? }
      @cal_sections << key
      lines.concat(yield(list))
    end
    lines << { k: :text, text: "Nothing #{nothing_from} from #{cal_sentence(quiet)}." } unless quiet.empty?
    lines
  end

  def self.cal_nothing_yet
    cal_events_by.empty? && cal_my_events.empty? ? 'Downloading the calendars: a few seconds the first time...' : nil
  end

  def self.cal_build_upcoming(m)
    now = Time.now
    all = cal_visible(now, now + CAL_DAYS * 86_400)
    m[:heading] = "Next #{CAL_DAYS} days"
    if all.empty?
      m[:lines] << { k: :text, text: cal_nothing_yet || "Nothing scheduled in the next #{CAL_DAYS} days." }
    elsif m[:grouped]
      m[:lines] = cal_grouped_lines(all, "in the next #{CAL_DAYS} days") { |list| cal_days_lines(list.first(CAL_MAX)) }
    else
      m[:lines] = cal_days_lines(all.first(CAL_MAX))
    end
  end

  def self.cal_build_week(m)
    first = cal_anchor - cal_anchor.wday
    m[:heading] = "Week of #{first.strftime('%b %-d')} - #{(first + 6).strftime('%b %-d, %Y')}"
    occs = cal_visible(cal_day_bounds(first).first, cal_day_bounds(first + 7).first)
    m[:lines] = if m[:grouped] then cal_grouped_lines(occs, 'this week') { |list| cal_week_lines(list, first, show_empty: false) }
                else cal_week_lines(occs, first)
                end
  end

  def self.cal_build_month(m)
    first = Date.new(cal_anchor.year, cal_anchor.month, 1)
    last = Date.new(cal_anchor.year, cal_anchor.month, -1)
    occs = cal_visible(cal_day_bounds(first).first, cal_day_bounds(last + 1).first)
    m[:heading] = first.strftime('%B %Y')
    m[:month] = { lead: first.wday, days: (first..last).map { |d| [d.day, cal_on_day(occs, d).size, d == Date.today, d.iso8601] } }
  end

  def self.cal_build_day(m)
    m[:heading] = cal_anchor.strftime('%A, %B %-d, %Y')
    from, to = cal_day_bounds(cal_anchor)
    occs = cal_visible(from, to)
    m[:lines] = if occs.empty? then [{ k: :text, text: '(nothing scheduled)' }]
                elsif m[:grouped] then cal_grouped_lines(occs, 'on this day') { |list| list.map { |o| cal_event_line(o, cal_anchor) } + [{ k: :gap }] }
                else occs.map { |o| cal_event_line(o, cal_anchor) }
                end
  end

  # One event in full. Found again in its calendar, so it shows as the
  # calendar says now (moved, changed or gone).
  def self.cal_build_event(m)
    saved = @cal_detail
    source = saved && Array(cal_source(saved.event.cal))
    series = Array(source).select { |event| event.uid == saved.event.uid }
    occ = saved && cal_find_occurrence(series, saved.start.to_i, cal_recurrence_start(saved))
    m[:heading] = 'Event'
    return m[:lines] << { k: :text, text: 'This event is no longer on the calendar.' } unless occ

    @cal_detail = occ
    @cal_shown << occ
    ev = occ.event
    cal = CAL_LIST.find { |c| c[:key] == ev.cal }
    s = occ.start.getlocal
    when_text = if occ.all_day
                  last = (occ.finish - 1).getlocal.to_date
                  last > s.to_date ? "#{s.strftime('%a %b %-d')} - #{last.strftime('%a %b %-d, %Y')} (all day)" : "#{s.strftime('%a %b %-d, %Y')} (all day)"
                else
                  "#{s.strftime('%a %b %-d, %Y, %-I:%M %p')} - #{occ.finish.getlocal.strftime('%-I:%M %p')} #{cal_zone(s)}"
                end
    description = LodeCalendarEngine.plain_text(ev.description).split("\n").map(&:rstrip)
    m[:detail] = { ref: cal_ref(occ), title: cal_title(ev), when: when_text, where: ev.location.to_s,
                   calendar: "#{cal ? cal[:name] : ev.cal}#{ev.rrule ? ' (repeats)' : ''}",
                   alarm: cal_alarmable?(occ) ? cal_alarm?(occ) : nil, mine: ev.cal == 'mine' ? ev.uid.delete_prefix('mine-') : nil,
                   rooms: cal_rooms_in("#{ev.location}\n#{description.join("\n")}").first(6),
                   description: description.first(CAL_DESCRIPTION_LINES) }
  end

  # --- drawn -----------------------------------------------------------------------

  # Chips left to right, onto the next row when one does not fit. @return the y under them
  # How many rows cal_chips takes for list at width w.
  def self.cal_chip_rows(list, w)
    x = 4
    rows = 1
    list.each do |text, *|
      cw = chip_width(text) + 6
      if x > 4 && x + cw > w - 4
        x = 4
        rows += 1
      end
      x += cw + 4
    end
    rows
  end

  def self.cal_chips(l, src, y, w, list)
    x = 4
    list.each do |text, key, tip, lit|
      cw = chip_width(text) + 6
      if x > 4 && x + cw > w - 4
        x = 4
        y += chip_h + 4
      end
      chip(l, src, x, y, cw, text, lit ? true : false, key: key, tip: tip)
      x += cw + 4
    end
    y + chip_h + 4
  end

  def self.calendar_layers(l, src, m, w, _h)
    section(l, 0, 'CALENDAR', w: w)
    return unless m

    y = no_titles? ? 2 : title_px + 2
    rh = row_px
    view = m[:view]
    views = CAL_VIEWS.map { |v| [v.upcase, "cal_v_#{v}", "The #{v} view", v == view] }
    tools = views + [['+ ADD', 'cal_add', 'Add an event of your own'],
                     [m[:downloading] ? 'UPDATING' : 'REFRESH', 'cal_refresh', 'Download the calendars again now'],
                     ['OPTIONS', 'cal_options', 'Which calendars show, alarms, removed events and your own events']]
    nav = []
    nav << ['BACK', 'cal_back', 'Back to where you were'] if m[:back]
    nav.concat([['<', 'cal_prev', 'Back one'], %w[TODAY cal_today Today], ['>', 'cal_next', 'On one']]) if m[:nav]
    nav << ['BY CALENDAR', m[:grouped] ? 'cal_combine' : 'cal_group', m[:grouped] ? 'All calendars in one list' : 'A section for each calendar', m[:grouped]] if m[:group_chip]
    # Too narrow for the buttons in two rows: they fold behind MENU, which
    # shares a row with BACK and the others, so the events show. Measured
    # with UPDATING, the wider word, so a download does not fold them.
    if cal_chip_rows(tools.map { |t| t[1] == 'cal_refresh' ? ['UPDATING'] : t }, w) > 2
      menu = ['MENU', 'cal_tools', m[:tools_open] ? 'Fold the views, + ADD, REFRESH and OPTIONS away' : 'The views, + ADD, REFRESH and OPTIONS', m[:tools_open]]
      y = cal_chips(l, src, y, w, [menu] + (m[:tools_open] ? tools : nav))
      y = cal_chips(l, src, y, w, nav) if m[:tools_open] && !nav.empty?
    else
      # Wide enough: the buttons, the heading and the time are one row, and the events get the two rows under it.
      status = m[:status].to_s
      row = tools + nav
      x = row.sum(4) { |text, *| chip_width(text == 'REFRESH' ? 'UPDATING' : text) + 10 } + 6
      hw = text_w(m[:heading].to_s, BODY_SIZE, strong: true).ceil
      sw = text_w(status, CAP_SIZE).ceil
      if x + hw + 12 + sw <= w - 4
        cal_chips(l, src, y, w, row)
        label(l, x, y, hw + 2, chip_h, m[:heading].to_s, VALUE, size: BODY_SIZE, strong: true)
        label(l, x + hw + 12, y, sw + 2, chip_h, status, CAPTION, size: CAP_SIZE)
        y += chip_h + 4
        return calendar_body(l, src, m, y, w)
      end
      y = cal_chips(l, src, y, w, tools)
      y = cal_chips(l, src, y, w, nav) unless nav.empty?
    end
    label(l, 4, y, w - 8, rh, clip_w(m[:heading].to_s, w - 8, BODY_SIZE, strong: true), VALUE, size: BODY_SIZE, strong: true)
    y += rh
    status = m[:status].to_s
    # Where it does not fit, the clock stays and the rest shows on the mouse.
    shown = text_w(status, CAP_SIZE) > w - 8 ? status.split(', ').first.to_s : status
    label(l, 4, y, w - 8, rh, clip_w(shown, w - 8, CAP_SIZE), CAPTION, size: CAP_SIZE)
    l << { kind: :region, key: 'cal_status', x1: 4, y1: y, x2: w - 4, y2: y + rh, label: status } if shown != status
    y += rh
    calendar_body(l, src, m, y, w)
  end

  # Under the buttons, the heading and the time: the note on your time zone, and the view.
  def self.calendar_body(l, src, m, y, w)
    rh = row_px
    if m[:zone_note]
      label(l, 4, y, w - 8, rh, clip_w(m[:zone_note], w - 8, CAP_SIZE), GOLD, size: CAP_SIZE)
      y += rh
    end
    y += 2
    if m[:month] then cal_month_layers(l, m[:month], y, w)
    elsif m[:detail] then cal_detail_layers(l, src, m[:detail], y, w)
    else cal_lines_layers(l, m[:lines], y, w, src)
    end
  end

  CAL_TITLE_MIN = 40 # narrowest an event's title is put beside its time

  def self.cal_lines_layers(l, lines, y, w, src = nil)
    rh = row_px
    time_w = text_w('12:00 PM', BODY_SIZE).ceil + 6
    mark_w = (rh * 0.9).round
    # A day, or an event over several days, can be listed more than once: each
    # line's keys end with its place (_n3), which a click drops again.
    lines.each_with_index do |ln, n|
      case ln[:k]
      when :gap then y += rh / 3
      when :day
        label(l, 4, y, w - 8, rh, ln[:text], GOLD, size: BODY_SIZE, strong: true)
        l << { kind: :region, key: "cal_d_#{ln[:date]}_n#{n}", x1: 4, y1: y, x2: w - 4, y2: y + rh, label: spoken_tip(ln[:text], 'Show this day'), activates: true }
        y += rh
      when :section
        label(l, 4, y, w - 8 - mark_w, rh, clip_w(ln[:text], w - 12 - mark_w, BODY_SIZE, strong: true), VALUE, size: BODY_SIZE, strong: true)
        if ln[:up]
          ux = 8 + text_w(ln[:text], BODY_SIZE, strong: true).ceil
          label(l, ux, y, mark_w, rh, CAL_UP, CAPTION, align: :center, size: 9, fixed: true)
          l << { kind: :region, key: "cal_up_#{ln[:key]}_n#{n}", x1: ux, y1: y, x2: ux + mark_w, y2: y + rh, label: "#{ln[:text]} higher", activates: true }
        end
        hairline(l, 4, y + rh - 1, w - 8)
        y += rh + 1
      when :text
        wrap_words(ln[:text], w - 12, CAP_SIZE).each do |t|
          label(l, 8, y, w - 12, rh, t, CAPTION, size: CAP_SIZE)
          y += rh
        end
      when :event
        x = 4
        # Too narrow for the title beside the time: it goes on the line under.
        narrow = w - (x + mark_w + 2 + time_w) - mark_w - 6 < CAL_TITLE_MIN
        cal_line_back(l, ln, y, w, rh) unless narrow
        unless ln[:alarm].nil?
          label(l, x, y, mark_w, rh, ln[:alarm] ? CAL_BELL : '+', ln[:alarm] ? GOLD : CAPTION, align: :center, size: BODY_SIZE, strong: true)
          l << { kind: :region, key: "cal_a_#{ln[:ref]}_n#{n}", x1: x, y1: y, x2: x + mark_w, y2: y + rh,
                 label: ln[:alarm] ? 'Alarm set: click to turn it off' : 'Set an alarm', activates: true }
        end
        x += mark_w + 2
        rx = w - mark_w - 4
        label(l, x, y, [[time_w, rx - x - 2].min, 1].max, rh, ln[:time], CAPTION, size: BODY_SIZE)
        x += time_w
        room = w - x - mark_w - 6
        if narrow
          label(l, rx, y, mark_w, rh, CAL_REMOVE, TIMER_RED, align: :center, size: 7, fixed: true)
          l << { kind: :region, key: "cal_h_#{ln[:ref]}_n#{n}", x1: rx, y1: y, x2: rx + mark_w, y2: y + rh, label: 'Remove from your calendar', activates: true }
          y += rh
          x = 8
          room = [w - 12, 1].max
          cal_line_back(l, ln, y, w, rh)
        end
        if ln[:art] && src && src[:prefix] && !text_mode? && (tag = ln[:title][/\A\[[^\]]*\] /])
          cal_art_title(l, src, ln, tag, x, y, room, rh)
        else
          feed_text(l, x, y, room, clip_w(ln[:title], room, BODY_SIZE), ln[:styles])
        end
        l << { kind: :region, key: "cal_e_#{ln[:ref]}_n#{n}", x1: x, y1: y, x2: x + room, y2: y + rh, label: ln[:title], activates: true }
        unless narrow
          label(l, rx, y, mark_w, rh, CAL_REMOVE, TIMER_RED, align: :center, size: 7, fixed: true)
          l << { kind: :region, key: "cal_h_#{ln[:ref]}_n#{n}", x1: rx, y1: y, x2: rx + mark_w, y2: y + rh, label: 'Remove from your calendar', activates: true }
        end
        y += rh
      end
    end
  end

  # A whole-line highlight's background, under the event's row.
  def self.cal_line_back(l, ln, y, w, rh)
    color = story_rgb(ln[:bg])
    l << { kind: :rectangle, mode: :fill, x: 0, y: y, w: w, h: rh, color: color } if color
  end

  # [Onslaught] (picture) Next Empyrean Attack (picture) (in 2h): as much as fits in room.
  def self.cal_art_title(l, src, ln, tag, x, y, room, rh)
    note = ln[:note].to_s
    name = ln[:title][tag.size...(ln[:title].size - note.size)].to_s.strip
    px = [rh - 2, 4].max
    tx = x
    # Where the tag, the name and the note start in the title: their highlights.
    starts = { 0 => 0, 2 => ln[:title].index(name, tag.size), 4 => ln[:title].size - note.lstrip.size }
    [tag.rstrip, ln[:art], name, ln[:art], note.strip].each_with_index do |part, i|
      left = x + room - tx
      if i.odd?
        break if left < px

        icon(l, src, part, tx + 1, y + (rh - px) / 2, px)
        tx += px + 3
      elsif !part.empty?
        break if left < 8

        text = clip_w(part, left, BODY_SIZE)
        styles = ln[:styles] && ln[:styles][starts[i], text.length]
        feed_text(l, tx, y, left, text, styles)
        tx += text_w(text, BODY_SIZE, strong: styles&.any? { |st| st[2] }).ceil + 3
      end
    end
  end

  def self.cal_month_layers(l, month, y, w)
    cw = [(w - 8) / 7, 1].max
    rh = row_px
    ch = rh * 2
    %w[Su Mo Tu We Th Fr Sa].each_with_index { |d, i| label(l, 4 + i * cw, y, cw, rh, d, CAPTION, align: :center, size: CAP_SIZE, strong: true) }
    y += rh
    month[:days].each_with_index do |(day, count, today, iso), i|
      place = month[:lead] + i
      cx = 4 + (place % 7) * cw
      cy = y + (place / 7) * ch
      l << { kind: :rectangle, mode: :stroke, x: cx + 0.5, y: cy + 0.5, w: cw - 1, h: ch - 1, color: today ? GOLD : EDGE_DIM, line_width: 1 }
      label(l, cx, cy + 1, cw, rh, day.to_s, today ? GOLD : VALUE, align: :center, size: BODY_SIZE, strong: today)
      label(l, cx, cy + rh - 2, cw, rh, "(#{count})", GOLD, align: :center, size: CAP_SIZE) if count.positive?
      l << { kind: :region, key: "cal_d_#{iso}", x1: cx, y1: cy, x2: cx + cw, y2: cy + ch,
             label: count.positive? ? "#{count} event#{count == 1 ? '' : 's'}" : 'Nothing scheduled', activates: true }
    end
    y += ((month[:lead] + month[:days].size + 6) / 7) * ch + 2
    label(l, 4, y, w - 8, rh, clip_w('(n): events that day. Click a day to see them.', w - 8, CAP_SIZE), CAPTION, size: CAP_SIZE)
  end

  def self.cal_detail_layers(l, src, d, y, w)
    rh = row_px
    wrap_words(d[:title], w - 8, BODY_SIZE).each do |t|
      label(l, 4, y, w - 8, rh, t, VALUE, size: BODY_SIZE, strong: true)
      y += rh
    end
    lines = [d[:when]]
    lines << "Where: #{d[:where]}" unless d[:where].empty?
    lines << "Calendar: #{d[:calendar]}"
    lines.each do |text|
      wrap_words(text, w - 8, CAP_SIZE).each do |t|
        label(l, 4, y, w - 8, rh, t, CAPTION, size: CAP_SIZE)
        y += rh
      end
    end
    y += 2
    acts = []
    acts << [d[:alarm] ? "#{CAL_BELL} ALARM ON" : '+ ALARM', "cal_a_#{d[:ref]}", d[:alarm] ? 'Turn the alarm off' : 'Warn me before it starts', d[:alarm]] unless d[:alarm].nil?
    acts << ['REMOVE', "cal_h_#{d[:ref]}", 'Remove it from your calendar (*lode calendar unhide brings it back)']
    acts << ['DELETE', "cal_del_#{d[:mine]}", 'Delete this event of yours'] if d[:mine]
    d[:rooms].uniq.each { |r| acts << ["GO2 #{r}", "cal_go_#{r}", "Room #{r}: on the clipboard, and go2 there"] }
    y = cal_chips(l, src, y, w, acts) + 2
    d[:description].each do |line|
      if line.strip.empty?
        y += rh / 2
        next
      end
      wrap_words(line, w - 8, CAP_SIZE).each do |t|
        label(l, 4, y, w - 8, rh, t, CAPTION, size: CAP_SIZE)
        y += rh
      end
    end
  end

  # A click in the part.
  def self.cal_click(region)
    key = region.to_s.sub(/_n\d+\z/, '')
    # MENU opens and folds; any other button folds it again.
    if key == 'cal_tools' || @cal_tools_open
      @cal_tools_open = key == 'cal_tools' && !@cal_tools_open
      cal_changed
    end
    case key
    when /\Acal_v_(\w+)\z/ then cal_show_view(Regexp.last_match(1)) if CAL_VIEWS.include?(Regexp.last_match(1))
    when 'cal_prev' then cal_step(-1)
    when 'cal_next' then cal_step(1)
    when 'cal_today' then cal_today!
    when 'cal_back' then cal_back!
    when 'cal_group' then cal_group(true)
    when 'cal_combine' then cal_group(false)
    when 'cal_refresh' then cal_refresh!(announce: true)
    when 'cal_add' then cal_add_open
    when 'cal_options' then settings_at('Calendar')
    when /\Acal_d_(\d{4}-\d\d-\d\d)\z/ then cal_show_day(Regexp.last_match(1))
    when /\Acal_e_(\h{12})\z/ then cal_show_event(Regexp.last_match(1))
    when /\Acal_a_(\h{12})\z/ then cal_toggle_alarm(Regexp.last_match(1))
    when /\Acal_h_(\h{12})\z/ then cal_hide(Regexp.last_match(1))
    when /\Acal_go_(u?\d+)\z/ then cal_goto(Regexp.last_match(1))
    when /\Acal_up_(\w+)\z/ then cal_move_up(Regexp.last_match(1))
    when /\Acal_del_(\d+)\z/ then cal_delete(Regexp.last_match(1))
    end
  end

  # --- + ADD -----------------------------------------------------------------------

  CAL_REPEAT_OPTIONS = [{ value: 'once', label: 'Once' }] + %w[daily weekly monthly yearly].map { |r| { value: r, label: r.capitalize } }

  def self.cal_add_open
    @cal_add_rev = @cal_add_rev.to_i + 1
    @quick_box = { cal_add: true, rev: @cal_add_rev, rect: l6_framed[0]['calendar'], error: nil }
  end

  # From the box: its fields made into what *lode calendar add reads.
  def self.cal_add_submit(date, time, title, where, repeat)
    parts = [date, time, title].map { |v| v.to_s.strip }
    return 'Give the event a date, a time and a title.' if parts.any?(&:empty?)

    text = parts.join(' ')
    text = "#{repeat} #{text}" if CAL_REPEATS.key?(repeat.to_s)
    text += " @ #{where.strip}" unless where.to_s.strip.empty?
    cal_add(text)
  end

  def self.cal_add_handle(ev)
    case ev[1]
    when :add
      error = cal_add_submit(*ev[2, 5])
      @quick_box = error && @quick_box ? @quick_box.merge(error: error.split("\n").first) : nil
    else @quick_box = nil
    end
  end

  # The box + ADD opens. @return [String] the first field's cid
  def self.cal_add_box(b, events, s, scale, page_w, page_h)
    x, y, = s[:rect] || [0, 0]
    width = 460
    px = ((x + 14) * scale).round.clamp(0, [page_w.floor - width, 0].max)
    py = ((Lode.l6_top + y) * scale + 40).round.clamp(0, [page_h.floor - 150, 0].max)
    title = s[:error] || 'An event of your own: date (12/24, fri, tomorrow), time (8pm, 8pm-10pm, allday), title, and where'
    cid = nil
    b.instance_exec do
      group(key: 'cal_box', placement: { x: px, y: py }, width: width, padding: 6, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        text(key: 'cal_box_title', content: title, tone: s[:error] ? :caution : :neutral)
        fields = []
        go = proc { |ev| events << [:calendar, :add, *fields.map { |f| ev.submission[f.cid].to_s }] }
        stack(key: 'cal_box_row1', orientation: :horizontal, gap: 4) do
          fields << text_input(key: "cal_box_d#{s[:rev]}", a11y_label: 'Date', value: '', max_length: 12, width: 90, placeholder: 'date', on: { submit: go })
          fields << text_input(key: "cal_box_t#{s[:rev]}", a11y_label: 'Time', value: '', max_length: 20, width: 100, placeholder: 'time', on: { submit: go })
          fields << text_input(key: "cal_box_n#{s[:rev]}", a11y_label: 'Title', value: '', max_length: 80, width: 240, placeholder: 'title', on: { submit: go })
        end
        stack(key: 'cal_box_row2', orientation: :horizontal, gap: 4) do
          fields << text_input(key: "cal_box_w#{s[:rev]}", a11y_label: 'Where', value: '', max_length: 80, width: 200, placeholder: 'where (Lich 1438)', on: { submit: go })
          fields << select(key: "cal_box_r#{s[:rev]}", options: Lode::CAL_REPEAT_OPTIONS, value: 'once')
          fields.first(4).each { |f| submit(f, fields) }
          button(key: 'cal_box_add', label: 'Add', variant: :primary, submit: fields, on: { activate: go })
          button(key: 'cal_box_cancel', label: 'Cancel', on: { activate: proc { events << [:calendar, :cancel] } })
        end
        cid = fields.first.cid
      end
    end
    cid
  end
end
