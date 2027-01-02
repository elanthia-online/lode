# The keyboard cursor: its keys, and what they do.

module Lode
  # --- the keyboard cursor's keys ---------------------------------------------------
  # @kb, nil while it is off: :n (its moves: each has a button of its own, so
  # the focus moves and a screen reader speaks), :rev (when the focus is
  # asked for again), :at ({ part:, key:, nth: }), :from (the toolbar button
  # that opened the menu it is in), :base (that part's stops before then) and
  # :jump (it goes to the first new one).
  KB_KEYS = { ['Tab', 0] => :next, ['Tab', 1] => :back, ['ArrowRight', 0] => :next, ['ArrowLeft', 0] => :back, ['ArrowDown', 0] => :part_next,
              ['ArrowUp', 0] => :part_back, ['Home', 0] => :first, ['End', 0] => :last, ['Escape', 0] => :stop }.freeze
  KB_SCROLL = { ['PageDown', 0] => 1, ['PageUp', 0] => -1 }.freeze
  # While it is on, Alt and a letter goes to a module. Two with one letter
  # take turns, those of your own after these by their name's first letter.
  # (Alt and a digit stays the macro sets'.)
  KB_LETTERS = { 'announcements' => 'A', 'buffs' => 'B', 'bigshot' => 'B', 'battle' => 'B', 'creatures' => 'C', 'debuffs' => 'D', 'treasure' => 'E', 'hotfav' => 'F',
                 'gems' => 'G', 'hotbar' => 'H', 'hotmagic' => 'H', 'hotmagic2' => 'H', 'hotmagic3' => 'H', 'inventory' => 'I', 'doll' => 'J', 'calendar' => 'L', 'map' => 'M', 'hands' => 'N',
                 'compass' => 'O', 'players' => 'P', 'quick' => 'Q', 'room' => 'R', 'story' => 'S', 'timers' => 'T', 'rt' => 'U', 'bars' => 'V',
                 'speech' => 'W', 'bonuses' => 'X', 'thoughts' => 'Y', 'hazards' => 'Z',
                 **ESP_CHANNELS.transform_values { 'Y' } }.freeze
  # The map, by the cursor on it: a third of its window a press.
  KB_MAP = { 'ArrowLeft' => [-1, 0], 'ArrowRight' => [1, 0], 'ArrowUp' => [0, -1], 'ArrowDown' => [0, 1] }.freeze
  KB_MENU = [['ContextMenu', 0], ['F10', 1]].freeze
  # CUSTOMIZE LAYOUT: what the arrows do to the part the cursor is on.
  KB_ARROWS = { 'ArrowLeft' => [-1, 0], 'ArrowRight' => [1, 0], 'ArrowUp' => [0, -1], 'ArrowDown' => [0, 1] }.freeze
  KB_NUDGE = 10 # board pixels a press
  KB_PAGE = 300 # a page, in the wheel's pixels
  KB_KEY_CHOICES = ['Alt+K', 'F6', 'F7', 'F8', 'F9', 'Alt+B', 'Alt+J', 'Ctrl+Alt+K', 'Shift+F6', ''].freeze
  KB_KEY_ABOUT = 'For playing without a mouse, or with a screen reader. The key turns it on: Tab or the arrows move it, Page Up and Page Down scroll, ' \
                 'Enter presses, the Menu key or Shift+F10 opens the right-click menu, Esc goes back to the command line. A macro on the same key wins. ' \
                 'While it is on, Alt and the letter shown on a module goes straight to it.'.freeze
  # The events after which the focus is asked for again: a menu, a box or a dialog may have had it.
  KB_AFTER = %i[dialog quick story_menu story_verb story_menu_closed macro_menu macro_pick macro_menu_closed map disarm].freeze

  # Its key: [code, state], or nil while a macro has it or the box is empty.
  def self.kb_key_set
    text = settings['access-key'].to_s
    @kb_key_set = [text, macro_key(text)&.first(2)] unless @kb_key_set && @kb_key_set[0] == text
    @kb_key_set[1]
  end

  # A module's letter; the cursor's own key keeps its letter, and K stands in for it.
  def self.kb_letter(id, name = nil)
    letter = KB_LETTERS[id] || (id == 'prompt' ? nil : name.to_s.upcase[/[A-Z]/]) or return
    letter == kb_own_letter ? 'K' : letter
  end

  def self.kb_own_letter = (k = kb_key_set) && k[1] == 8 ? k[0][/\AKey([A-Z])\z/, 1] : nil

  # What SETTINGS says of it: the keys, then each module's letter.
  def self.kb_about
    modules = KB_LETTERS.keys.group_by { |id| kb_letter(id) }.sort
    "#{KB_KEY_ABOUT} " + modules.map { |letter, ids| "#{letter} #{ids.map { |id| L6_NAMES[id] }.join(' then ')}" }.join(', ') + '.'
  end

  # Alt and a letter: to the module that has it, the next one each time it is
  # pressed. Behind a tab it is opened, in a module of your own its first
  # button is found; one that is hidden is only named.
  def self.kb_jump(letter)
    d = @kb_drawn or return
    v = l6_view || {}
    names = v[:names] || {}
    shown = (v[:rects] || {}).keys | (v[:tabs] || []).flat_map { |g| g[:ids] }
    panel = shown.select { |id| id.start_with?('cp_') }.flat_map { |id| Array((v[:panels] || {}).dig(id, :parts)).map { |part| [part, id] } }.to_h
    all = (L6_IDS + names.keys).uniq.select { |id| kb_letter(id, l6_name(v, id)) == letter }
    here = all.select { |id| shown.include?(id) || panel.key?(id) }
    if here.empty?
      gone = all.map { |id| l6_name(v, id) }
      return kb_say(gone.empty? ? "No module has the letter #{letter}" : "#{gone.join(' and ')}: not on this layout")
    end

    now = kb_now || {}
    id = here[((here.index(now[:in]) || here.index(now[:part]) || -1) + 1) % here.size]
    at = shown.include?(id) ? id : panel[id]
    tab_select(at)
    inside = at != id && d[:stops].index { |s| s[:part] == at && s[:in] == id }
    kb_go_to(inside ? kb_at(d[:stops], inside) : { part: at, key: 'part', i: d[:i].to_i, nth: 0 })
  end

  def self.kb_key_name = (k = kb_key_set) && macro_key_name(*k)
  def self.kb_state = @kb && @kb.slice(:n, :rev, :at, :from, :base, :jump)

  # The last page's stops and which one was shown: the render's word to these.
  def self.kb_drawn(stops, index, menu_key)
    @kb_drawn = { stops: stops, i: index, menu: menu_key }.freeze
  end

  def self.kb_now = (d = @kb_drawn) && d[:stops][d[:i].to_i]

  # Its keys for the page's keymap facility; the rest stay the macros'.
  def self.kb_keymap(map)
    return [{ code: 'Escape', state: 0, in_text: true }] if @l6_arrange && @l6_size

    map = map_keys_keymap(map)
    key = kb_key_set
    return map unless key || @kb # its key set to none while it is on: Esc still turns it off

    mine = key ? [{ code: key[0], state: key[1], in_text: true }] : []
    if @kb
      mine += KB_KEYS.keys.map { |code, state| { code: code, state: state, in_text: %w[Tab Escape].include?(code) } }
      mine += KB_SCROLL.keys.map { |code, state| { code: code, state: state } } if kb_scrolls(kb_now)
      mine += KB_MENU.map { |code, state| { code: code, state: state } } if (@kb_drawn || {})[:menu]
      mine += ('A'..'Z').reject { |c| c == kb_own_letter }.map { |c| { code: "Key#{c}", state: 8 } }
      mine += (KB_MAP.keys + ['Home']).map { |code| { code: code, state: 1 } } if !@l6_arrange && kb_scrolls(kb_now) == 'map'
      if @l6_arrange
        mine += KB_ARROWS.keys.map { |code| { code: code, state: 1 } } + [{ code: 'Delete', state: 0 }]
      end
    elsif map.any? { |k| k[:code] == key[0] && k[:state] == key[1] }
      return map # a macro has it
    end
    mine + map.reject { |k| mine.any? { |m| m[:code] == k[:code] && m[:state] == k[:state] } }
  end

  # A key from the page. @return [Boolean] whether it was the cursor's
  def self.kb_key(code, state)
    key = [code.to_s, state.to_i]
    if @l6_size && key == ['Escape', 0] # a part's size box, open: shut it, nothing changed
      @l6_size = nil
      return true
    end
    return map_keys_do(key[0]) if map_keys_key?(key) && !(@kb && kb_scrolls(kb_now) == 'map') # (on the map's own part the cursor has them)
    unless @kb
      return false unless key == kb_key_set && !macro_has?(key)

      kb_start
      return true
    end
    return kb_stop if key == kb_key_set
    return true if @l6_arrange && kb_arrange(key)

    if (what = KB_KEYS[key]) then what == :stop ? kb_stop : kb_step(what)
    elsif (way = KB_SCROLL[key]) then kb_scroll(way)
    elsif KB_MENU.include?(key) then kb_menu
    elsif key[1] == 8 && (letter = key[0][/\AKey([A-Z])\z/, 1]) then kb_jump(letter)
    elsif key[1] == 1 && kb_scrolls(kb_now) == 'map' && (KB_MAP.key?(key[0]) || key[0] == 'Home')
      LodeMap.key(key[0])
    else return false
    end
    true
  end

  def self.macro_has?(key) = (macros_on? && macro_bindings.key?(key)) || (hot_keys_on? && hot_keys.key?(key)) ? true : false

  # On, where it was last, or at the first stop.
  def self.kb_start = kb_go_to(@kb_last)

  # Off, and typing goes to the command line again.
  def self.kb_stop
    kb_leave
    prompt_refocus
    true
  end

  # Off, the focus being somewhere already (the command line was clicked).
  def self.kb_leave
    @kb_last = @kb[:at] if @kb
    @kb = nil
  end

  def self.kb_go_to(at, **more)
    @kb_n = @kb_n.to_i + 1
    @kb_rev = @kb_rev.to_i + 1
    @kb = { n: @kb_n, rev: @kb_rev, at: at, **more }
  end

  # After a menu, a box or a dialog had the focus it comes back to the cursor.
  def self.kb_touch
    @kb = @kb.merge(rev: @kb_rev = @kb_rev.to_i + 1) if @kb
  end

  def self.kb_at(stops, index)
    s = stops[index]
    { part: s[:part], key: s[:key], i: index, nth: stops[0, index].count { |o| o[:part] == s[:part] } }
  end

  def self.kb_step(what)
    d = @kb_drawn or return
    stops = d[:stops]
    i = d[:i].to_i
    n = stops.size
    to = case what
         when :next then (i + 1) % n
         when :back then (i - 1) % n
         when :first then 0
         when :last then n - 1
         else
           heads = stops.each_index.select { |k| k.zero? || stops[k][:part] != stops[k - 1][:part] }
           now = heads.rindex { |k| k <= i } || 0
           # Back from the middle of a part is to its own start first.
           back = heads[now] < i ? now : now - 1
           heads[(what == :part_next ? now + 1 : back) % heads.size]
         end
    kb_go_to(kb_at(stops, to), **@kb.slice(:from, :base))
  end

  # Enter or Space on the button drawn as n over that control. A press that
  # comes as the control goes does nothing: never the one that took its place.
  def self.kb_press(n, mark)
    return unless @kb && @kb[:n] == n && (s = kb_now) && kb_mark(s) == mark

    d = @kb_drawn
    base = d[:stops].select { |o| o[:part] == s[:part] }.map { |o| o[:key] }
    opened = @kb[:base] && !@kb[:base].include?(s[:key])
    at = kb_at(d[:stops], d[:i].to_i)
    case s[:kind]
    when :region
      handle_region(s[:key].sub(/#\d+\z/, ''))
      # In the toolbar a press can open a menu: the cursor goes into it, and after a pick back to what opened it.
      return kb_go_to(at, from: opened ? @kb[:from] : s[:key], base: opened ? @kb[:base] : base, jump: !opened && s[:key] != 'l6_arrange') if s[:part] == 'toolbar' && @kb
    when :tab then tab_select(s[:tab])
    when :inv then kb_inventory(s)
    when :part then l6_size_open(s[:part]) if @l6_arrange
    end
    kb_go_to(at) if @kb # spoken again: it may be on now, or its name another
  end

  # An inventory row: what a click in its middle does, REFRESH and FIND too.
  # On a container Enter opens its list; its menu is Shift+F10's.
  def self.kb_inventory(stop, menu: false)
    x = stop[:x] + (stop[:w] / 2)
    y = stop[:y] + (stop[:h] / 2)
    row = inv_hit(inv_local(x, y)) or return
    row = row.merge(toggle: true) if row[:kind] == :box && !menu && row[:shut] != 'locked'
    inv_click(row, x.round, y.round)
  end

  # What the page keys scroll: the part, or in a module of your own the one
  # the cursor is over. (Lich's own story windows take the keys themselves.)
  def self.kb_scrolls(stop) = stop && stop[:scroll]

  def self.kb_scroll(way)
    id = kb_scrolls(kb_now) or return
    if id == 'map' then LodeMap.pan(0, way)
    elsif l6_story_id?(id) then story_scroll(id, way * KB_PAGE)
    elsif L6_LISTS.include?(id) || L6_PANES.include?(id) then list_scroll(id, way * KB_PAGE)
    elsif id == 'timers' then timers_scroll(way * 3)
    elsif id == 'bonuses' then bonus_scroll(way * 3)
    else feed_scroll(id.to_sym, way * 3)
    end
  end

  # The menu key on a hotbar's button or an inventory row (the other parts' menus open by themselves).
  def self.kb_menu
    s = kb_now or return
    if s[:key].start_with?('inv_r_') then kb_inventory(s, menu: true)
    else hot_menu_open(s[:part], s[:kind] == :part ? nil : s[:key], s[:x].round, (s[:y] + s[:h]).round)
    end
  end

  # CUSTOMIZE LAYOUT without a mouse. @return [Boolean] whether the key was for it
  def self.kb_arrange(key)
    code, state = key
    s = kb_now
    return false unless s && s[:kind] == :part

    id = s[:part]
    if code == 'Delete' && state.zero?
      handle_region("l6_hide_#{id}")
      kb_go_to(@kb[:at]) # the next one, spoken
      return true
    end
    dx, dy = KB_ARROWS[code]
    return false unless dx && state <= 1

    rects, = l6_layout
    x, y, w, h = rects[id]
    return false unless x

    if state.zero?
      l6_save(id, [(x + (dx * KB_NUDGE)).clamp(0, L6_MAX), (y + (dy * KB_NUDGE)).clamp(0, L6_MAX), w, h])
    else
      kb_size(id, [x, y, w, h], dx, dy)
    end
    kb_say("#{l6_name({ names: custom_names }, id)}: #{(l6_layout[0][id] || []).then { |a, b, c, e| "#{a} across, #{b} down, #{c} by #{e}" }}")
    true
  end

  # A part that keeps its shape grows or shrinks by a 5% step, the rest by KB_NUDGE.
  def self.kb_size(id, rect, dx, dy)
    x, y, w, h = rect
    if (nat = L6_NATURAL[id])
      lo, hi = L6_ZOOM_RANGE
      z = ((l6_zoom(id, w) + (0.05 * (dx + dy))) * 20).round / 20.0
      z = z.clamp(lo, hi)
      return l6_save(id, [x, y, (nat[0] * z).round, (nat[1] * z).round])
    end
    least = l6_min(id)
    l6_save(id, [x, y, (w + (dx * KB_NUDGE)).clamp(least[0], L6_MAX), (h + (dy * KB_NUDGE)).clamp(least[1], L6_MAX)])
  end

  # Said by a screen reader (the page's own live region), once.
  def self.kb_say(text)
    @kb_said_n = @kb_said_n.to_i + 1
    @kb_said = { n: @kb_said_n, reader: @reader_n.to_i, text: text.to_s[0, 300] }
  end

  def self.kb_said = @kb_said

  # One event. @return [Boolean] whether the page is to be drawn again
  def self.kb_handle(ev)
    case ev[1]
    when :go then kb_press(ev[2], ev[3])
    when :leave
      return false unless @kb

      kb_leave
    end
    true
  end
end
