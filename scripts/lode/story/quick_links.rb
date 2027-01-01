# Quick links of your own.

module Lode
  # --- quick links of your own -------------------------------------------------
  # Added from the part's right-click menu (Add your own link...), kept in
  # settings['quick-own'] as [{ 'text' =>, 'command' => }] and drawn after
  # the game's. A click sends the command as if typed (a ;script too).
  QUICK_OWN_MAX = 20
  QUICK_OWN_TEXT = 24 # letters a link's text can have
  QUICK_OWN_COMMAND = 200

  # One line of a link, as it is kept: no control characters (a command is
  # sent as typed, so never a second line), no ends, cut to size.
  def self.quick_clean(text, most) = text.to_s.gsub(/[[:cntrl:]]/, ' ').strip[0, most].to_s.strip

  def self.quick_own(list = settings['quick-own'])
    return [] unless list.is_a?(Array)

    list.first(QUICK_OWN_MAX).filter_map do |ln|
      next unless ln.is_a?(Hash)

      text = quick_clean(ln['text'], QUICK_OWN_TEXT)
      command = quick_clean(ln['command'], QUICK_OWN_COMMAND)
      text.empty? || command.empty? ? nil : { 'text' => text, 'command' => command }
    end
  end

  # A link by its key or as the model carries one of your own:
  # [key, text, what it does, tip], nil when there is none.
  def self.quick_entry(key)
    return key if key.is_a?(Array)

    QUICK_LINKS.find { |k, *| k == key } ||
      ((i = key.to_s[/\Aown(\d+)\z/, 1]) && (ln = quick_own[i.to_i]) && ["own#{i}", ln['text'], ln['command'], "Sends: #{ln['command']}"])
  end

  # The links the part shows: the game's that are ticked, by key, then your own.
  def self.quick_shown
    quick_keys + quick_own.each_with_index.map { |ln, i| ["own#{i}", ln['text'], ln['command'], "Sends: #{ln['command']}"] }
  end

  # @return [String, nil] why the link was not added, nil when it was
  def self.quick_add(text, command)
    text = quick_clean(text, QUICK_OWN_TEXT)
    command = quick_clean(command, QUICK_OWN_COMMAND)
    return 'Give the link a name and a command' if text.empty? || command.empty?

    own = quick_own
    return "No more than #{QUICK_OWN_MAX} links of your own" if own.size >= QUICK_OWN_MAX
    return "You already have a link named #{text}" if own.any? { |ln| ln['text'].casecmp?(text) }

    settings['quick-own'] = own + [{ 'text' => text, 'command' => command }]
    save_settings
    nil
  end

  def self.quick_remove(key, text)
    own = quick_own
    i = key.to_s[/\Aown(\d+)\z/, 1]&.to_i
    return false unless i && own[i] && own[i]['text'] == text.to_s

    own.delete_at(i)
    settings['quick-own'] = own
    save_settings
    true
  end

  # From the part's menu and the box it opens.
  def self.quick_handle(ev)
    return hot_handle(ev) if ev[1].to_s.start_with?('hot_')

    case ev[1]
    when :open
      @quick_rev = @quick_rev.to_i + 1
      @quick_box = { rev: @quick_rev, rect: l6_framed[0]['quick'], error: nil }
    when :add
      error = quick_add(ev[2], ev[3])
      @quick_box = error && @quick_box ? @quick_box.merge(error: error) : nil
    when :remove then quick_remove(ev[2], ev[3])
    else @quick_box = nil
    end
  end

  # The box Add your own link... opens: what the link says and what it
  # sends. @return [String] the name box's cid
  def self.quick_box(b, events, s, scale, page_w, page_h, src: nil)
    return hot_box(b, events, s, page_w, page_h, src || {}) if s[:hot]
    return hot_key_box(b, events, s, page_w, page_h) if s[:key_for]
    return cal_add_box(b, events, s, scale, page_w, page_h) if s[:cal_add]

    x, y, = s[:rect] || [0, 0]
    width = 420
    px = ((x + 14) * scale).round.clamp(0, [page_w.floor - width, 0].max)
    py = ((Lode.l6_top + y) * scale - 96).round.clamp(0, [page_h.floor - 96, 0].max)
    title = s[:error] || 'Your own quick link: its name, and the command it sends (a ;script too)'
    cid = nil
    b.instance_exec do
      group(key: 'ql_box', placement: { x: px, y: py }, width: width, padding: 6, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        text(key: 'ql_box_title', content: title, tone: s[:error] ? :caution : :neutral)
        stack(key: 'ql_box_row', orientation: :horizontal, gap: 4) do
          tb = cb = nil
          go = proc { |ev| events << [:quick, :add, ev.submission[tb.cid].to_s, ev.submission[cb.cid].to_s] }
          tb = text_input(key: "ql_box_t#{s[:rev]}", a11y_label: 'Name of the link', value: '', max_length: Lode::QUICK_OWN_TEXT, width: 110, placeholder: 'name',
                          on: { submit: go })
          cb = text_input(key: "ql_box_c#{s[:rev]}", a11y_label: 'Command it sends', value: '', max_length: Lode::QUICK_OWN_COMMAND, width: 170,
                          placeholder: 'command', on: { submit: go })
          submit(tb, [tb, cb])
          submit(cb, [tb, cb])
          button(key: 'ql_box_add', label: 'Add', variant: :primary, submit: [tb, cb], on: { activate: go })
          button(key: 'ql_box_cancel', label: 'Cancel', on: { activate: proc { events << [:quick, :cancel] } })
          cid = tb.cid
        end
      end
    end
    cid
  end

  # The quick links shown (ADVANCED turns each on or off).
  def self.quick_keys = QUICK_LINKS.map(&:first).select { |k| settings["quick-#{k}"] != false }

  # A quick link clicked: its command as if typed, the game's menu under
  # it, or the GOALS menu.
  def self.quick_link(key)
    _, _text, what, = quick_entry(key)
    case what
    when String then do_client(what.dup)
    when :goals then goals_menu(key)
    when :disarms then disarm_handle(%i[disarm open])
    when :find_items then inv_find_open
    when :gone then disarm_handle([:disarm, :gone, nil])
    when Array then story_menu_request(what[1], '', *quick_menu_at(key), quick: true)
    end
  end

  # The GOALS menu under its link, drawn as the game's menus are.
  def self.goals_menu(key)
    @menu_rev = (@menu_rev || 0) + 1
    @menu_pending = nil
    @story_menu = { rev: @menu_rev, items: GOALS_MENU.map(&:dup), pos: quick_menu_at(key) }
  end
end
