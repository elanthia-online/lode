# Macros: keys that send commands, in sets.

module Lode
  # --- macros: keys that send commands, in sets (Saga's macros) ----------------
  # The Macros tab of the setup window holds them as text, a set to a section:
  #   [Default]                  a set; Alt+0 picks the first, Alt+1 the next...
  #   Num8 => north              the key sends the command (\r between commands)
  #   F3 ~> put @ in my backpack the text goes into the command line, the caret at @
  #   Ctrl+Enter => {repeat last}   one of MACRO_FUNCS
  #   # a line starting with # is off
  # Keys: Ctrl+ Alt+ Shift+ Meta+ before F1-F24, A-Z, 0-9, Num0-Num9, Num. Num+
  # Num- Num* Num/ NumEnter, Enter, Esc, Tab, Space, Up, Home... or a
  # KeyboardEvent.code (NumpadAdd). A ! after the key makes a plain key work
  # while you type in the command line too (Saga's "run while typing"); keys
  # with Ctrl, Alt or Meta, the F-keys and the numpad always do. The browser
  # takes them only when Lich's WebUI passes keys (macro_keys?).
  MACRO_MODS = { 'shift' => 1, 'meta' => 2, 'win' => 2, 'cmd' => 2, 'ctrl' => 4, 'control' => 4, 'alt' => 8 }.freeze
  MACRO_MOD_NAMES = [[4, 'Ctrl'], [8, 'Alt'], [1, 'Shift'], [2, 'Meta']].freeze
  MACRO_KEYS = {
    'num.' => 'NumpadDecimal', 'num+' => 'NumpadAdd', 'num-' => 'NumpadSubtract', 'num*' => 'NumpadMultiply',
    'num/' => 'NumpadDivide', 'numenter' => 'NumpadEnter', 'enter' => 'Enter', 'esc' => 'Escape', 'escape' => 'Escape',
    'tab' => 'Tab', 'space' => 'Space', 'backspace' => 'Backspace', 'del' => 'Delete', 'delete' => 'Delete',
    'ins' => 'Insert', 'insert' => 'Insert', 'home' => 'Home', 'end' => 'End', 'pgup' => 'PageUp', 'pageup' => 'PageUp',
    'pgdn' => 'PageDown', 'pagedown' => 'PageDown', 'up' => 'ArrowUp', 'down' => 'ArrowDown', 'left' => 'ArrowLeft',
    'right' => 'ArrowRight', '`' => 'Backquote', '-' => 'Minus', '=' => 'Equal', '[' => 'BracketLeft',
    ']' => 'BracketRight', '\\' => 'Backslash', ';' => 'Semicolon', "'" => 'Quote', ',' => 'Comma', '.' => 'Period',
    '/' => 'Slash', 'pause' => 'Pause', 'scrolllock' => 'ScrollLock'
  }.freeze
  MACRO_KEY_NAMES = { 'NumpadDecimal' => 'Num.', 'NumpadAdd' => 'Num+', 'NumpadSubtract' => 'Num-', 'NumpadMultiply' => 'Num*',
                      'NumpadDivide' => 'Num/', 'NumpadEnter' => 'NumEnter', 'Escape' => 'Esc', 'PageUp' => 'PgUp',
                      'PageDown' => 'PgDn', 'ArrowUp' => 'Up', 'ArrowDown' => 'Down', 'ArrowLeft' => 'Left',
                      'ArrowRight' => 'Right', 'Delete' => 'Del', 'Insert' => 'Ins' }.freeze
  # What a {name} macro does; Saga's own function names, for its import.
  MACRO_FUNCS = {
    'clear' => 'systemEscape', 'repeat last' => 'repeatLast', 'repeat second' => 'repeatSecondToLast',
    'return or repeat' => 'returnOrRepeatLast', 'links' => 'toggleLinks', 'toasts' => 'toggleToasts',
    'next set' => 'nextMacroSet', 'previous set' => 'prevMacroSet', 'pause script' => 'pauseScript',
    'left drawer' => 'toggleLeftPull', 'right drawer' => 'toggleRightPull', 'top drawer' => 'togglePulldown', 'map' => 'toggleMinimap',
    'edit highlights' => 'openHighlights', 'edit macros' => 'openMacros', 'import' => 'openImport',
    **(0..9).to_h { |i| ["set #{i}", "macroSet#{i}"] }
  }.freeze
  MACRO_FUNC_ALSO = { 'toggleMap' => 'map' }.freeze # other Saga functions one of these does
  MACRO_DIALOGS = { 'edit highlights' => 'highlights', 'edit macros' => 'macros', 'import' => 'transfer' }.freeze
  # These work from any set, unless the set gives the key something else (as in Saga).
  MACRO_SYSTEM = ['clear', 'next set', 'previous set', *(0..9).map { |i| "set #{i}" }].freeze
  MACRO_MAX_SENDS = 20 # commands one macro sends
  MACRO_SAGA_ONLY = /\{(?:Rest|Upload|ScriptCapture)\}/i
  # Saga's default set (0.11.6): the numpad walks and looks, and the command keys.
  MACRO_DEFAULTS = <<~MACROS.freeze
    [Default]
    Num7 => northwest
    Num8 => north
    Num9 => northeast
    Num4 => west
    Num5 => out
    Num6 => east
    Num1 => southwest
    Num2 => south
    Num3 => southeast
    Num0 => down
    Num. => up
    Num- => info
    Num+ => look
    Num/ => health
    Num* => exp
    Esc => {clear}
    NumEnter => {return or repeat}
    Ctrl+Enter => {repeat last}
    Ctrl+NumEnter => {repeat last}
    Alt+Enter => {repeat second}
    Alt+NumEnter => {repeat second}
    #{(0..9).map { |i| "Alt+#{i} => {set #{i}}" }.join("\n")}
  MACROS

  # Whether this Lich's WebUI hands keys to the page (the keymap facility).
  def self.macro_keys?
    defined?(Lich::WebUI::Contract::FACILITIES) && Lich::WebUI::Contract::FACILITIES.key?(:keymap) ? true : false
  end

  # Whether this Lich's WebUI can send a click back to the command line (focus_home).
  def self.focus_home?
    defined?(Lich::WebUI::Contract::FACILITIES) && Lich::WebUI::Contract::FACILITIES.key?(:focus_home) ? true : false
  end

  def self.macros_on? = settings['macros-on'] != false

  # Tab in the command line: TARGET NEXT, as in Wrayth and Saga (a macro on Tab wins).
  def self.tab_target? = settings['tab-target'] != false

  # "Ctrl+Num8" => ['Numpad8', 4, false]; nil when it names no key.
  def self.macro_key(text)
    rest = text.to_s.strip
    typing = rest.end_with?('!') && rest.size > 1
    rest = rest[0..-2] if typing
    state = 0
    while (m = rest.match(/\A(ctrl|control|alt|shift|meta|win|cmd)\+(?=.)/i))
      state |= MACRO_MODS[m[1].downcase]
      rest = m.post_match
    end
    low = rest.downcase
    code = MACRO_KEYS[low] ||
           (low =~ /\Anum([0-9])\z/ && "Numpad#{$1}") || (low =~ /\Af([1-9]|1[0-9]|2[0-4])\z/ && "F#{$1}") ||
           (low =~ /\A[a-z]\z/ && "Key#{low.upcase}") || (low =~ /\A[0-9]\z/ && "Digit#{low}") ||
           (rest =~ /\A(?:Key[A-Z]|Digit[0-9]|Numpad(?:[0-9]|Decimal|Add|Subtract|Multiply|Divide|Enter)|F(?:[1-9]|1[0-9]|2[0-4]))\z/ && rest) ||
           (MACRO_KEYS.value?(rest) && rest)
    code ? [code, state, typing] : nil
  end

  # ['Numpad8', 4] => "Ctrl+Num8", as the Macros tab writes it.
  def self.macro_key_name(code, state, typing = false)
    name = MACRO_KEY_NAMES[code] || code.sub(/\AKey(?=[A-Z]\z)/, '').sub(/\ADigit(?=\d\z)/, '').sub(/\ANumpad(?=\d\z)/, 'Num')
    name = MACRO_KEYS.key(code) if name == code && MACRO_KEYS.key(code) && MACRO_KEYS.key(code).size == 1
    mods = MACRO_MOD_NAMES.filter_map { |bit, n| n if state.to_i & bit != 0 }
    "#{(mods + [name]).join('+')}#{typing ? '!' : ''}"
  end

  # One line of the Macros tab: a Hash, :blank, or an error message.
  def self.macro_parse(line)
    text = line.to_s.chomp
    return :blank if text.strip.empty? || text.lstrip.start_with?('#')
    return { set: Regexp.last_match(1).strip[0, 40] } if text =~ /\A\s*\[(.+)\]\s*\z/

    m = text.match(/\A\s*(\S+?)\s*(=>|~>) ?(.*)\z/)
    return 'needs key => command' unless m

    key = macro_key(m[1])
    return "#{m[1]} is not a key" unless key

    cmd = m[3]
    cmd = cmd.rstrip if m[2] == '=>'
    func = cmd.strip =~ /\A\{([a-z0-9 ]+)\}\z/i ? Regexp.last_match(1).downcase.squeeze(' ') : nil
    return "{#{func}} is not a macro function" if func && !MACRO_FUNCS.key?(func)
    return 'has no command' if cmd.strip.empty?

    { code: key[0], state: key[1], typing: key[2], cmd: func ? nil : cmd, func: func, send: m[2] == '=>' }
  end

  # The sets: [[name, {[code, state] => macro}], ...], from the Macros tab.
  def self.macro_sets
    text = settings['macros']
    text = MACRO_DEFAULTS if text.nil? || text.strip.empty?
    cached = @macro_sets
    return cached[1] if cached && cached[0].equal?(text)

    sets = []
    text.to_s.each_line do |line|
      r = macro_parse(line)
      next unless r.is_a?(Hash)

      if r[:set]
        sets << [r[:set], {}]
        next
      end
      sets << ['Default', {}] if sets.empty?
      sets.last[1][[r[:code], r[:state]]] ||= r # the first for a key, as Saga looks them up
    end
    @macro_sets = [text, sets]
    sets
  end

  # Lines of the box that cannot be read, for the setup window.
  def self.macro_errors(text)
    text.to_s.lines.each_with_index.filter_map do |line, i|
      r = macro_parse(line)
      "line #{i + 1}: #{r}" if r.is_a?(String)
    end
  end

  def self.macro_set_index
    sets = macro_sets
    sets.index { |name, _| name == settings['macro-set'] } || 0
  end

  def self.macro_set_name = macro_sets.dig(macro_set_index, 0) || 'Default'

  # The keys of the set in use, and the system keys of the others.
  def self.macro_bindings
    sets = macro_sets
    cached = @macro_bindings
    key = [sets.object_id, macro_set_index]
    return cached[1] if cached && cached[0] == key

    own = (sets.dig(macro_set_index, 1) || {}).dup
    sets.each do |_, list|
      list.each { |k, mac| own[k] ||= mac if MACRO_SYSTEM.include?(mac[:func]) }
    end
    @macro_bindings = [key, own]
    own
  end

  # Up and Down in the command line: the commands sent before, older and
  # newer, as in Saga. A macro on the plain key wins.
  PROMPT_RECALL_KEYS = { 'ArrowUp' => -1, 'ArrowDown' => 1 }.freeze

  # The page's keymap facility: what the browser hands over. recall: the
  # command line has the focus (not the map's Find or note box, whose
  # caret the arrows move), so plain Up and Down recall.
  def self.macro_keymap(recall: false)
    numlock = settings['macros-numlock'] == true
    map = (macros_on? ? macro_bindings.first(500) : []).map do |(code, state), mac|
      { code: code, state: state, numlock: numlock, in_text: mac[:func] || mac[:typing] ? true : false,
        pass: mac[:func] == 'clear' }
    end
    if hot_keys_on?
      mine = hot_keymap
      map = (mine + map.reject { |k| mine.any? { |h| h[:code] == k[:code] && h[:state] == k[:state] } }).first(500)
    end
    if recall
      PROMPT_RECALL_KEYS.each_key do |code|
        map << { code: code, state: 0, in_text: true } if map.none? { |k| k[:code] == code && k[:state].zero? }
      end
      map << { code: 'Tab', state: 0, in_text: true } if tab_target? && map.none? { |k| k[:code] == 'Tab' && k[:state].zero? }
    end
    # While a macro asks (\?), Esc gives up, and while a script runs, Esc stops
    # it: whatever the set says, with macros off too, and while you type.
    if @macro_ask || script_running?
      map = map.reject { |k| k[:code] == 'Escape' && k[:state].zero? } << { code: 'Escape', state: 0, in_text: true, pass: true }
    end
    # Ctrl on its own hushes the voice, as screen readers do; the key still works as Ctrl.
    %w[ControlLeft ControlRight].each { |c| map << { code: c, state: 4, in_text: true, pass: true } } if reader_voice?
    map
  end

  # A key from the page.
  def self.macro_pressed(code, state)
    return voice_stop if code.to_s.start_with?('Control')

    return hot_key_pick(code.to_s, state.to_i) if @quick_box && @quick_box[:key_for]

    if code.to_s == 'Escape' && state.to_i.zero?
      stopped = script_stop
      # A press that stops a script or gives up a macro's question never runs what
      # Esc is set to, but one set to clear the command line does that as well.
      return macro_func('clear') if @macro_ask || (stopped && macros_on? && macro_bindings.dig(['Escape', 0], :func) == 'clear')
      return if stopped
    end
    region = hot_keys[[code.to_s, state.to_i]]
    if region && hot_keys_on?
      # Removed from its bar, a button's key does nothing either.
      return hot_list(hot_bar_of(region), :hidden).include?(region) ? nil : hot_press(region)
    end
    mac = macro_bindings[[code.to_s, state.to_i]]
    mac = nil unless macros_on?
    step = PROMPT_RECALL_KEYS[code.to_s]
    return prompt_recall(step) if mac.nil? && step && state.to_i.zero?
    return macro_send('target next') if mac.nil? && code.to_s == 'Tab' && state.to_i.zero? && tab_target?
    return unless mac

    mac[:func] ? macro_func(mac[:func]) : macro_run(mac[:cmd], mac[:send])
  rescue StandardError => e
    msg "That macro failed: #{e.message}"
  end

  def self.macro_func(name)
    h = prompt_history
    case name
    when 'clear'
      script_stop
      @macro_ask = nil
      prompt_set('')
    when 'repeat last' then macro_send(h[-1]) if h[-1]
    when 'repeat second' then macro_send(h[-2]) if h[-2]
    when 'return or repeat'
      if @macro_ask || !prompt_text.strip.empty? then prompt_submit
      elsif h[-1] then macro_send(h[-1])
      end
    when 'links' then links_toggle
    when 'pause script' then script_pause
    when 'map' then map_toggle
    when /\A(left|right|top) drawer\z/ then drawer_toggle(Regexp.last_match(1))
    when *MACRO_DIALOGS.keys then dialog_open(MACRO_DIALOGS[name])
    when 'toasts'
      settings['toasts'] = settings['toasts'] == false
      save_settings
      msg(settings['toasts'] ? 'Toasts are on.' : 'Toasts are off.')
    when 'next set', 'previous set'
      n = macro_sets.size
      macro_use((macro_set_index + (name == 'next set' ? 1 : -1)) % n) if n.positive?
    when /\Aset (\d)\z/ then macro_use(Regexp.last_match(1).to_i)
    end
  end

  # Switches to the set at index i (when there is one) and says so.
  def self.macro_use(i)
    set = macro_sets[i]
    return unless set

    settings['macro-set'] = set[0]
    save_settings
    @macro_menu = nil
    @macro_note = "Macro set: #{set[0]}"
  end

  def self.take_macro_note = @macro_note.tap { @macro_note = nil }

  # The command line holds text, with the caret at caret (nil: the end).
  def self.prompt_set(text, caret = nil)
    @prompt_text = text.to_s.dup
    @prompt_caret = caret || @prompt_text.size
    @prompt_at = nil
    @prompt_rev = prompt_rev + 1
    prompt_refocus
  end

  def self.macro_send(text)
    text = text.to_s.strip
    return if text.empty?

    script_named(text) ? script_start(text) : do_client(text.dup)
  end

  # Your target's name for \a ("" with none), as Saga gives it.
  def self.macro_target
    id = XMLData.current_target_id.to_s
    return '' if id.empty?

    obj = GameObj.npcs.find { |o| o.id.to_s == id } || GameObj[id]
    obj ? obj.name.to_s.sub(/\A(?:a|an|the|some)\s+/i, '') : ''
  rescue StandardError
    ''
  end

  # Saga's macro text: \r (or \n) is Enter, \p waits a second, \x clears what
  # is gathered (and the command line), \a is your target, \? asks first.
  # A sending macro ends with an Enter; one that does not leaves its text in
  # the command line, the caret at its @. The macro's own text is cut into
  # commands before its %variables% go in, as in Saga: a value, which a script
  # may have set, is only ever part of one command.
  def self.macro_run(cmd, send, answer = nil)
    text = cmd.to_s
    text = text.gsub('\a') { macro_target } if text.include?('\a')
    if text.include?('\?')
      if answer.nil?
        hint = vars_expand(text).gsub('\?', U8[0x2026]).gsub(/\\[rn]/, ' / ').gsub('\p', ' ').gsub('\x', '').squeeze(' ').strip[0, 80]
        @macro_ask = { cmd: cmd, send: send, hint: hint }
        prompt_set('')
        return
      end
      text = text.gsub('\?') { answer }
    end
    ops = macro_gather(macro_ops(text, send))
    pause = ops.index { |op| op == :pause }
    sent = macro_exec(pause ? ops[0...pause] : ops, 0, threaded: false)
    return unless pause

    rest = ops[pause..]
    Thread.new do
      macro_exec(rest, sent, threaded: true)
    rescue StandardError => e
      Lich.log "error: lode macro: #{e.message}"
    end
  end

  # The macro as steps: [:text, s], :enter, :pause, :clear, then [:line, s]
  # (what is left for the command line) when it does not send.
  def self.macro_ops(text, send)
    ops = []
    buf = +''
    flush = -> { ops << [:text, buf.dup] unless buf.empty?; buf.clear }
    i = 0
    while i < text.size
      c = text[i]
      if c == '\\' && %w[r n p x].include?(text[i + 1])
        flush.()
        ops << { 'r' => :enter, 'n' => :enter, 'p' => :pause, 'x' => :clear }[text[i + 1]]
        i += 2
        next
      end
      if c == "\r" || c == "\n"
        flush.()
        ops << :enter
        i += 1 if c == "\r" && text[i + 1] == "\n"
      else
        buf << c
      end
      i += 1
    end
    flush.()
    ops << :enter if send && ops.last != :enter
    ops << :line unless send
    ops
  end

  # Those steps with the text gathered: [:send, s] for an Enter, :pause, :clear
  # and [:line, s]. The import warning reads a macro through this too.
  def self.macro_gather(ops)
    buf = +''
    ops.filter_map do |op|
      case op
      when :enter then [:send, buf.dup].tap { buf.clear }
      when :line then [:line, buf]
      when :clear then op.tap { buf.clear }
      when :pause then op
      else (buf << op[1]) && nil
      end
    end
  end

  # Runs gathered steps; sent is how many went out before.
  # @return [Integer] sent, after these
  def self.macro_exec(ops, sent, threaded:)
    line = lambda do |text, caret|
      threaded ? @macro_events&.push([:macro_line, text, caret]) : prompt_set(text, caret)
    end
    ops.each do |op, piece|
      case op
      when :pause then sleep 1
      when :clear then line.('', nil)
      when :send
        cmd = vars_expand(piece).strip
        next if cmd.empty? || sent >= MACRO_MAX_SENDS

        sent += 1
        macro_send(cmd)
      when :line
        text = vars_expand(piece).dup
        at = text.index('@')
        text.slice!(at) if at
        line.(text, at)
      end
    end
    sent
  end

  # The command line's Enter while a macro asks (\?): the answer runs it.
  def self.macro_answer(text)
    ask = @macro_ask
    @macro_ask = nil
    prompt_set('')
    macro_run(ask[:cmd], ask[:send], text.to_s.strip)
  end

  def self.macro_ask_hint = @macro_ask && @macro_ask[:hint]

  # The set menu, opened from the command line's set button.
  def self.macro_menu_state = @macro_menu

  def self.macro_menu_open(x, y)
    @macro_seq = (@macro_seq || 0) + 1
    @macro_menu = { rev: @macro_seq, pos: [x.to_i.clamp(0, 65_536), y.to_i.clamp(0, 65_536)] }
  end

  def self.macro_menu_event(kind, rev, index = nil)
    mm = @macro_menu
    return unless mm && mm[:rev] == rev

    @macro_menu = nil
    return unless kind == :macro_pick

    n = macro_sets.size
    case index
    when Integer then macro_use(index) if index < n
    when :toggle
      settings['macros-on'] = !macros_on?
      save_settings
      @macro_note = macros_on? ? 'Macros are on.' : 'Macros are off: the keys do what they usually do.'
    when :edit then do_client(";force #{Script.current.name} setup")
    end
  end

  def self.macro_menu(b, events, mm)
    rev = mm[:rev]
    pr = @macro_menu_procs
    unless pr && pr[:queue].equal?(events) && pr[:rev] == rev
      pr = @macro_menu_procs = { queue: events, rev: rev, dismiss: proc { events << [:macro_menu_closed, rev] },
                                 pick: Hash.new { |h, i| h[i] = proc { events << [:macro_pick, rev, i] } } }
    end
    sets = macro_sets
    at = macro_set_index
    on = macros_on?
    b.instance_exec do
      group(key: "macro_menu_#{rev}", menu: :context, open: true, popup_position: mm[:pos], on: { dismiss: pr[:dismiss] }) do
        sets.first(40).each_with_index do |(name, list), i|
          label = "#{i == at ? "#{U8[0x2713]} " : '   '}#{name} (#{list.size})#{i < 10 ? " - Alt+#{i}" : ''}"
          button(key: "s#{i}", label: label[0, 60], on: { activate: pr[:pick][i] })
        end
        divider(key: 'd0')
        button(key: 'toggle', label: on ? 'Turn macros off' : 'Turn macros on', on: { activate: pr[:pick][:toggle] })
        button(key: 'edit', label: 'Edit macros (setup, Macros tab)', on: { activate: pr[:pick][:edit] })
      end
    end
  end

  # Saga's macro sets as the Macros tab's text, from its export.
  # @return [Hash] text, the set in use, counts
  def self.saga_macros(c)
    sets = Array(c['macroSets']).select { |s| s.is_a?(Hash) }
    sets = [{ 'id' => 'default', 'name' => 'Default', 'macros' => Array(c['macros']) }] if sets.empty? && c['macros'].is_a?(Array)
    return nil if sets.empty?

    funcs = MACRO_FUNCS.invert.merge(MACRO_FUNC_ALSO)
    count = 0
    skipped = 0 # kept, turned off: they need Saga
    dropped = 0 # Saga's window functions (its own scrolling, panels...) and keys with no name here
    lines = []
    active = nil
    sets.each_with_index do |s, i|
      name = s['name'].to_s.gsub(/[\[\]\r\n]/, ' ').strip
      name = i.zero? ? 'Default' : "Set #{i}" if name.empty?
      active = name if s['id'] == c['activeMacroSetId']
      lines << '' unless lines.empty?
      lines << "[#{name[0, 40]}]"
      taken = {}
      Array(s['macros']).each do |mac|
        next unless mac.is_a?(Hash) && mac['sig'].to_s =~ /\A([C-])([A-])([S-])([M-]):(\w+)\z/

        state = ($1 == 'C' ? 4 : 0) | ($2 == 'A' ? 8 : 0) | ($3 == 'S' ? 1 : 0) | ($4 == 'M' ? 2 : 0)
        code = $5
        key = macro_key_name(code, state, mac['fireInText'] == true && !mac['func'])
        next dropped += 1 unless macro_key(key) # a key the Macros tab has no name for

        off = mac['enabled'] == false ? '# ' : ''
        # Saga uses a set's first macro for a key: a later one is shown, turned off.
        off = '# (Saga uses the one above) ' if off.empty? && taken[[code, state]]
        taken[[code, state]] = true if off.empty?
        if mac['func']
          f = funcs[mac['func'].to_s]
          next dropped += 1 unless f

          lines << "#{off}#{key} => {#{f}}"
        else
          cmd = mac['command'].to_s.gsub(/\r\n|\r|\n/) { '\r' }
          next if cmd.strip.empty?

          line = "#{key} #{mac['send'] == false ? '~>' : '=>'} #{cmd}"
          if cmd =~ MACRO_SAGA_ONLY
            skipped += 1
            off = '# (Saga only) '
          end
          lines << "#{off}#{line}"
        end
        count += 1
      end
    end
    { text: lines.join("\n") + "\n", active: active, sets: sets.size, macros: count, skipped: skipped, dropped: dropped }
  end
end
