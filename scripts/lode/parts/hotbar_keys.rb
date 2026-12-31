# A hotbar button's key.

module Lode
  # --- a hotbar button's key --------------------------------------------------
  # settings['hot-keys']: { "Alt+Q" => region }. One key a button, one button a key.
  # A key works while a hotbar shows, macros on or off, and wins over a macro.
  HOT_KEY_PLAIN = /\A(?:F\d{1,2}|Numpad(?!Enter)\w+|Insert|Pause|ScrollLock)\z/.freeze # no Ctrl or Alt needed
  HOT_KEY_NEVER = /\A(?:Enter|NumpadEnter|Escape|Tab|Space|Backspace|Delete|Home|End|PageUp|PageDown|Arrow\w+)\z/.freeze
  HOT_KEY_CTRL = (%w[A C F N P R S T V W X Y Z].map { |c| "Key#{c}" } + %w[Minus Equal Digit0 NumpadAdd NumpadSubtract Numpad0 F4]).freeze
  HOT_KEY_CODES = ([*(1..12).map { |i| "F#{i}" }, *(0..9).map { |i| "Numpad#{i}" },
                    *%w[Decimal Add Subtract Multiply Divide].map { |k| "Numpad#{k}" }, *('A'..'Z').map { |c| "Key#{c}" }, *(0..9).map { |i| "Digit#{i}" }] +
                   %w[Insert Pause ScrollLock Backquote Minus Equal BracketLeft BracketRight Backslash Semicolon Quote Comma Period Slash]).freeze

  # { [code, state] => region }
  def self.hot_keys(saved = settings['hot-keys'])
    return {} unless saved.is_a?(Hash)

    saved.each_with_object({}) do |(name, region), out|
      key = macro_key(name)
      out[key[0, 2]] = region.to_s if key && hot_bar_of(region) && !hot_key_no(*key[0, 2])
    end
  end

  # { region => "Alt+Q" }, for the buttons.
  def self.hot_key_names = hot_keys.to_h { |(code, state), region| [region, macro_key_name(code, state)] }

  # Why a key cannot be a button's, or nil.
  def self.hot_key_no(code, state)
    shift, meta, ctrl, alt = [1, 2, 4, 8].map { |bit| state & bit != 0 }
    if meta then 'The Windows key belongs to the computer.'
    elsif code.match?(HOT_KEY_NEVER) then 'That key is needed for typing and moving about.'
    elsif !ctrl && !alt && !code.match?(HOT_KEY_PLAIN) then 'On its own that key types a letter. Hold Ctrl or Alt with it.'
    elsif alt && code == 'F4' then 'Alt+F4 closes the window.'
    elsif ctrl && !alt && (HOT_KEY_CTRL.include?(code) || (shift && code.start_with?('Key'))) then 'The window uses that one itself.'
    elsif alt && !ctrl && code == 'KeyL' then 'Alt+L turns the story links on and off.'
    end
  end

  def self.hot_keys_on?
    l6 = l6_view
    HOT_PARTS.any? { |bar| part_on_board?(l6, bar) }
  end

  # The keymap entries of the buttons' keys.
  def self.hot_keymap = hot_keys.keys.map { |code, state| { code: code, state: state, numlock: true, in_text: true } }

  # While Set a key... is open: every key it takes, so pressing one picks it, and Esc.
  def self.hot_key_capture
    @hot_key_capture ||= [['Escape', 0], *HOT_KEY_CODES.product([0, 1, 4, 8, 9, 12]).reject { |code, state| hot_key_no(code, state) }]
                         .map { |code, state| { code: code, state: state, numlock: true, in_text: true } }
  end

  def self.hot_key_open(region, pos)
    bar = hot_bar_of(region) or return
    @quick_rev = @quick_rev.to_i + 1
    @quick_box = { rev: @quick_rev, key_for: region, pos: pos, name: hot_name(bar, region), key: hot_key_names[region], error: nil }
  end

  # A key pressed, or typed by name, while the box is open.
  def self.hot_key_pick(code, state)
    box = @quick_box or return
    return @quick_box = nil if code == 'Escape'

    why = hot_key_no(code, state)
    return hot_key_error(why) if why

    region = box[:key_for]
    name = macro_key_name(code, state)
    had = hot_keys[[code, state]]
    hot_keys_save(hot_keys.reject { |k, r| k == [code, state] || r == region }.merge([code, state] => region))
    @quick_box = nil
    note = "#{name}: #{box[:name]}."
    note += " It was #{hot_name(hot_bar_of(had), had)}'s." if had && had != region
    note += ' The macro on that key waits while a hotbar shows.' if macros_on? && macro_bindings[[code, state]]
    @macro_note = note
  end

  def self.hot_key_typed(text)
    return unless @quick_box && @quick_box[:key_for]

    said = text.to_s.strip
    key = macro_key(said)
    return hot_key_pick(*key[0, 2]) if key

    hot_key_error(said.empty? ? 'Press a key, or type its name: F5, Alt+Q, Num7.' : "#{said[0, 20].inspect} is not a key. Try F5, Alt+Q or Num7.")
  end

  def self.hot_key_error(text)
    @quick_rev = @quick_rev.to_i + 1
    @quick_box = @quick_box.merge(rev: @quick_rev, error: text)
  end

  def self.hot_keys_save(keys)
    settings['hot-keys'] = keys.empty? ? nil : keys.to_h { |(code, state), region| [macro_key_name(code, state), region] }
    save_settings
  end

  def self.hot_key_drop(*regions)
    keys = hot_keys
    hot_keys_save(keys.reject { |_, r| regions.include?(r) }) if keys.values.intersect?(regions)
  end

  # The box Set a key... opens. @return [String] its text box's cid
  def self.hot_key_box(b, events, s, page_w, page_h)
    width = 400
    px = s[:pos][0].clamp(0, [page_w.floor - width, 0].max)
    py = s[:pos][1].clamp(0, [page_h.floor - 130, 0].max)
    cid = nil
    b.instance_exec do
      group(key: 'hk_box', placement: { x: px, y: py }, width: width, padding: 8, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        stack(key: 'hk_all', gap: 6) do
          text(key: 'hk_title', tone: s[:error] ? :caution : :neutral,
               content: s[:error] || "Press the key for #{s[:name]}: an F-key, a number pad key, or Ctrl or Alt with another.")
          stack(key: 'hk_row', orientation: :horizontal, gap: 6) do
            tb = nil
            go = proc { |ev| events << [:quick, :hot_key_typed, ev.submission[tb.cid].to_s] }
            tb = text_input(key: "hk_t#{s[:rev]}", a11y_label: 'Shortcut, typed', value: '', max_length: 24, width: 150, placeholder: s[:key] ? "now #{s[:key]}" : 'or type it: Alt+Q', on: { submit: go })
            submit(tb, [tb])
            button(key: 'hk_set', label: 'Set', submit: [tb], on: { activate: go })
            button(key: 'hk_none', label: 'No key', on: { activate: proc { events << [:quick, :hot_key_drop, s[:key_for]] } }) if s[:key]
            button(key: 'hk_cancel', label: 'Cancel', on: { activate: proc { events << [:quick, :cancel] } })
            cid = tb.cid
          end
        end
      end
    end
    cid
  end
end
