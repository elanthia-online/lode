# What a click in a dialog does.

module Lode
  # What the box over the dialog starts with: the picked item's, or a new one's.
  def self.dialog_prompt_item
    d = @dialog
    pr = d[:prompt]
    dr = d[:draft]
    add = pr[:mode] == :add
    case pr[:kind]
    when 'text', 'sound' then !add && (it = dialog_item) ? hl_fields(it) : {}
    when 'trigger'
      return { pattern: '', command: '', cooldown: TRIGGER_COOLDOWN, icase: true, regex: false, on: true } if add

      (row = trigger_rows(dr['lines'])[d[:sel].to_i]) ? row[1] : {}
    when 'macro'
      return { key: '', content: '', type: false } if add

      (row = macro_rows(dr['sets'][dr['view']])[d[:sel].to_i]) ? row[1] : {}
    when 'window'
      return { copy: false, sources: [] } if add

      kind, i, = window_rows(dr)[d[:sel].to_i]
      w = kind == :own ? dr['windows'][i] : nil
      return {} unless w

      { name: w['name'], phrases: Array(w['phrases']).join("\n"), regex: w['regex'] == true, case: w['case'] == true,
        copy: w['mode'] == 'copy', sources: Array(w['sources']) }
    when 'layout'
      if add
        cur = settings['design'].to_s
        choices = [%w[l6 Custom\ 1]] + layout_pick_list(cur) + BOARDS.map { |k, n, *| [k, n] }
        return { name: '', from: choices.any? { |k, _| k == cur } ? cur : 'l6', choices: choices }
      end

      r = dr['list'][d[:sel].to_i]
      r ? { name: r['name'] } : {}
    when 'panel'
      return { parts: [], across: false } if add

      p = dr['panels'][d[:sel].to_i]
      p ? { name: p['name'], parts: Array(p['parts']), across: p['across'] == true } : {}
    else {}
    end
  end

  def self.dialog_prompt_open(kind, mode)
    d = @dialog
    d[:pn] = d[:pn].to_i + 1
    d[:prompt] = { kind: kind, mode: mode, n: d[:pn] }
    d[:ed] += 1
    d[:focus_ed] = d[:ed]
  end

  # A click in a dialog's drawing: a list row, the text or background square, the palette.
  def self.dialog_region(key)
    d = @dialog
    case key
    when /\Arow_(\d+)\z/ then dialog_handle([:dialog, :select, Regexp.last_match(1).to_i])
    when /\Atgt_(color|background)/ then d[:target] = Regexp.last_match(1)
    when 'pal_none' then dialog_pick(nil)
    when 'pal_default' then dialog_pick(:default)
    when /\Apal_(\d+)_(\d+)\z/ then (hex = DIALOG_PALETTE.dig(Regexp.last_match(1).to_i, Regexp.last_match(2).to_i)) && dialog_pick(hex)
    when /\Apal_(\h{6})\z/ then dialog_pick("##{Regexp.last_match(1)}")
    end
  end

  # Select...'s file (or Clear's nil) for the highlight picked.
  def self.dialog_sound(path)
    d = @dialog
    item = d[:kind] == 'highlights' && [1, 2].include?(d[:tab].to_i) ? dialog_item : nil
    return unless item

    path = path.to_s.strip
    path.empty? ? item.delete('sound') : item['sound'] = path
    d[:prompt] = nil
    d[:ed] += 1
  end

  # Reset...: the list as it comes (no custom highlights, names or ignores;
  # a macro set as Saga ships it, or empty). Cancel still undoes it.
  def self.dialog_reset
    d = @dialog
    dr = d[:draft]
    case d[:kind]
    when 'highlights'
      case d[:tab].to_i
      when 1, 2
        idx = hl_indexes(dr, d[:tab])
        dr['highlights'] = dr['highlights'].reject.with_index { |_, i| idx.include?(i) }
      when 3 then dr['ignores'] = []
      else return
      end
    when 'macros'
      set = dr['sets'][dr['view']]
      base = macro_text_sets(MACRO_DEFAULTS).find { |st| st[:name] == set[:name] }
      set[:lines] = base ? base[:lines].dup : []
    else return
    end
    d[:sel] = d[:prompt] = nil
    d[:ed] += 1
    d[:tkey] += 1
  end

  def self.dialog_note(text, error: false)
    @dialog[:note] = text
    @dialog[:error] = error
  end

  # One event from a dialog: [:dialog, action, args...].
  def self.dialog_handle(ev)
    _, action, *args = ev
    return dialog_open(args[0].to_s) if action == :open
    return style_open(args[0]) if action == :style_open
    return style_clear(args[0]) if action == :style_clear
    return part_reset(args[0]) if action == :part_reset
    return part_hide(args[0]) if action == :part_hide
    return tab_menu_event(*args) if action == :tab && args[0].is_a?(Symbol) # (a dialog's own tabs are numbers)
    return doll_pick(args[0]) if action == :doll_pick
    return doll_looks_set(args[0]) if action == :doll_looks
    return doll_hurt_set(args[0]) if action == :doll_hurt
    return doll_set(*args) if action == :doll_set
    return doll_looks_again if action == :doll_looks_again
    return target_row_set(args[0]) if action == :target_row
    return creature_pictures_set(args[0]) if action == :creature_pictures
    return part_head_set(args[0], args[1]) if action == :part_head
    return inventory_hands_set(args[0]) if action == :inv_hands
    return esp_set(args[0], args[1]) if action == :esp_set
    return esp_module(args[0], args[1]) if action == :esp_module
    return creature_brief_set(args[0]) if action == :creature_brief
    return bar_show_set(args[0].to_s, args[1]) if action == :bar_show
    return creature_show_set(args[0].to_s, args[1]) if action == :creature_show
    return hazard_both_set(args[0]) if action == :hazard_both
    return hazard_test_set(args[0]) if action == :hazard_test
    return hazard_names_set(args[0]) if action == :hazard_names
    return battle_set(args[0].to_s, args[1]) if action == :battle_set
    return seen_event(args[0], args[1]) if action == :seen
    return battle_bars_step(args[0]) if action == :battle_bars_step
    return battle_map_step(args[0]) if action == :battle_map_step
    return battle_doll_step(args[0]) if action == :battle_doll_step
    return battle_fixed_step(args[0], args[1]) if action == :battle_fixed_step
    return battle_test_set(args[0]) if action == :battle_test
    return CreatureArt.start if action == :creature_art
    return MapPack.fetch if action == :map_pack
    return creature_hp_set(args[0].to_s, args[1]) if action == :creature_hp
    return fill_set(args[0], args[1]) if action == :fill_set
    return bottom_set(args[0], args[1]) if action == :bottom_set
    return rt_set(args[0], args[1]) if action == :rt_set
    return combat_set(args[0], args[1]) if action == :combat_set
    return timers_show(args[0], args[1]) if action == :timers_show
    return timer_action(args[0].to_s) if action == :timer_action
    return settings_at(args[0].to_s) if action == :settings_at
    return hot_stance_set(args[0], args[1]) if action == :hot_stance
    if (to = { tile_open: 'tile', bg_open: 'bg', clothes_open: 'clothes' }[action])
      style_open(args[0])
      @dialog[:target] = to if @dialog && @dialog[:kind] == 'style'
      return
    end
    return status_window_mode(args[0], args[1]) if action == :status_mode
    return status_window_ink(args[0], args[1]) if action == :status_ink
    return status_window_step(args[0], args[1]) if action == :status_step
    return window_edit(args[0]) if action == :window_edit
    return panel_edit(args[0]) if action == :panel_edit
    return inv_find_open(args[0]) if action == :inv_open
    return training_open(args[0].to_s) if action == :train_open

    d = @dialog
    return unless d

    d[:note] = d[:error] = nil unless %i[ok].include?(action)
    return transfer_event(*args) if action == :tx && d[:kind] == 'transfer'
    return training_event(*args) if action == :tr && d[:kind] == 'training'
    return inv_find_event(*args) if action == :inv && d[:kind] == 'inventory'

    case action
    when :stab then d[:stab] = args[0].to_s
    when :settings_order then settings_reorder(args[0].to_s, args[1] || {})
    when :cancel then dialog_close
    when :ok then dialog_ok(args[0] || {})
    when :tab
      return training_tab(args[0]) if d[:kind] == 'training'

      d[:tab] = args[0].to_i
      d[:sel] = d[:tab].zero? ? 0 : nil
      d[:prompt] = nil
      d[:ed] += 1
      d[:tkey] += 1
    when :select
      d[:sel] = args[0].to_i.negative? ? nil : args[0].to_i
      d[:naming] = false
      d[:prompt] = nil
      d[:ed] += 1
    when :into # picked from the keyboard: the list scrolls to it
      dialog_handle([:dialog, :select, args[0]])
      d[:into] = d[:into].to_i + 1
    when :add
      return if d[:kind] == 'highlights' && d[:tab].to_i.zero?

      d[:sel] = :new
      dialog_prompt_open(DIALOG_PROMPT_FOR.fetch(d[:kind], 'text'), :add)
    when :edit
      return window_saga_note if d[:kind] == 'windows' && window_saga?(d[:sel])

      dialog_prompt_open(DIALOG_PROMPT_FOR.fetch(d[:kind], 'text'), :edit) if d[:sel].is_a?(Integer)
    when :prompt
      kind = args[0].to_s
      dialog_prompt_open(kind, :edit) if kind == 'vars' || (kind == 'sound' && d[:sel].is_a?(Integer))
    when :prompt_cancel
      d[:prompt] = nil
      d[:naming] = false
      d[:sel] = nil if d[:sel] == :new
      d[:ed] += 1
    when :sound then dialog_sound(args[0])
    when :sort
      d[:sort] = %w[color content length].include?(args[0].to_s) ? args[0].to_s : nil
      d[:tkey] += 1
    when :reset then dialog_reset
    when :new_set
      d[:naming] = true
      dialog_prompt_open('set_name', :add)
    when :delete then dialog_delete
    when :target
      d[:target] = if d[:kind] == 'style' then %w[link tile bg clothes].include?(args[0].to_s) ? args[0].to_s : 'color'
                   else args[0] == 'background' ? 'background' : 'color'
                   end
    when :style_part then style_open(args[0])
    when :style_set then style_set(args[0].to_s, args[1])
    when :style_reset then style_reset
    when :style_all then style_all
    when :pick then dialog_pick(args[0])
    when :region then dialog_region(args[0].to_s)
    when :flag then dialog_flag(args[0].to_s, args[1] ? true : false)
    when :apply
      dialog_apply(args[0] || {})
      d[:prompt] = nil unless d[:error]
    when :preset_reset then dialog_preset_reset
    when :alert_play then alert_try(args[0].to_s, args[1])
    when :alert_browse then alert_browse(args[0].to_s)
    when :sound_failed then dialog_note("Windows cannot play #{args[0]}. It may be damaged, or not really an MP3.", error: true)
    when :alert_picked then alert_picked(args[0].to_s, args[1], args[2])
    when :listen
      file = args[0].to_s.strip
      return dialog_note(sound_missing_note, error: true) unless @sound_ready
      return dialog_note("There is no file #{file}.", error: true) unless File.file?(sound_file(file))

      @sound_at = nil
      story_sound(file)
    when :set_view, :set_name, :del_set then dialog_sets(action, args[0])
    when :use
      r = d[:kind] == 'layouts' && d[:sel].is_a?(Integer) ? d[:draft]['list'][d[:sel]] : nil
      d[:draft]['use'] = r['key'] if r
    end
  end

  # The item picked in the open list: [the draft's Hash, where it lives].
  def self.dialog_item
    d = @dialog
    dr = d[:draft]
    return nil unless d[:sel].is_a?(Integer)

    case d[:kind]
    when 'highlights'
      case d[:tab]
      when 0
        k = STORY_PRESET_TABLE.keys[d[:sel]]
        k && (dr['presets'][k] ||= {})
      when 1, 2 then (i = hl_indexes(dr, d[:tab])[d[:sel]]) && dr['highlights'][i]
      when 3 then dr['ignores'][d[:sel]]
      end
    end
  end

  def self.dialog_pick(hex)
    d = @dialog
    return style_pick(hex) if d && d[:kind] == 'style'

    item = dialog_item
    return unless item

    target = d[:target] == 'background' ? 'background' : 'color'
    # :default: Saga's own colour for a preset (none for the rest); nil: transparent.
    if hex == :default
      item[target] = d[:tab].to_i.zero? ? STORY_PRESETS.dig(STORY_PRESET_TABLE.keys[d[:sel].to_i], target) : nil
    else
      value = hex.nil? ? nil : saga_color(hex.to_s.strip.downcase.sub(/\A(?!#)/, '#'))
      return dialog_note('A color is #rrggbb, as #ffd75e.', error: true) if hex && !value

      item[target] = value
    end
    item.delete(target) if item[target].nil? && !d[:tab].zero?
  end

  def self.dialog_preset_reset
    d = @dialog
    key = STORY_PRESET_TABLE.keys[d[:sel].to_i]
    d[:draft]['presets'][key] = STORY_PRESETS[key].dup if key
    d[:ed] += 1
  end

  # A switch: the draft's own (room-brackets, triggers-on...), or the picked
  # item's (bold, entire line, ignore case...).
  def self.dialog_flag(name, on)
    d = @dialog
    dr = d[:draft]
    return dr[name] = on if dr.key?(name)
    return dialog_in_use(on) if name == 'in-use'

    item = dialog_item
    return unless item

    if %w[line partial icase regex].include?(name)
      f = hl_fields(item)
      f[{ 'line' => :line, 'partial' => :whole, 'icase' => :icase, 'regex' => :regex }[name]] = name == 'partial' ? !on : on
      built = hl_build(item, f, scope: @dialog[:tab] != 3)
      return dialog_note("Ruby cannot read #{f[:text].inspect} as a regular expression.", error: true) unless built

      item.replace(built)
    else
      item[name] = on
    end
  end

  def self.dialog_in_use(on)
    dr = @dialog[:draft]
    name = dr['sets'][dr['view']][:name]
    dr['active'] = on ? name : (dr['active'] == name ? dr['sets'].first[:name] : dr['active'])
  end

  def self.dialog_delete
    d = @dialog
    dr = d[:draft]
    i = d[:sel]
    return unless i.is_a?(Integer)

    case d[:kind]
    when 'highlights'
      case d[:tab]
      when 1, 2 then (j = hl_indexes(dr, d[:tab])[i]) && dr['highlights'].delete_at(j)
      when 3 then dr['ignores'].delete_at(i)
      else return
      end
    when 'triggers' then (row = trigger_rows(dr['lines'])[i]) && dr['lines'].delete_at(row[0])
    when 'windows'
      return window_saga_note if window_saga?(i)

      kind, j, = window_rows(dr)[i]
      dr['windows'].delete_at(j) if kind == :own
    when 'panels' then dr['panels'].delete_at(i)
    when 'layouts'
      r = dr['list'][i]
      return dialog_note('Custom 1 stays: it is always here to arrange.', error: true) if r.nil? || r['key'] == 'l6'

      dr['list'].delete_at(i)
      dr['use'] = 'l6' if dr['use'] == r['key']
    when 'macros'
      set = dr['sets'][dr['view']]
      (row = macro_rows(set)[i]) && set[:lines].delete_at(row[0])
    end
    d[:sel] = nil
    d[:ed] += 1
    d[:tkey] += 1
  end

  # Add's or Change's fields. A new row joins the list, picked.
  def self.dialog_apply(fields)
    d = @dialog
    case d[:kind]
    when 'highlights' then dialog_apply_hl(fields)
    when 'triggers' then dialog_apply_trigger(fields)
    when 'macros' then dialog_apply_macro(fields)
    when 'windows' then dialog_apply_window(fields)
    when 'panels' then dialog_apply_panel(fields)
    when 'layouts' then dialog_apply_layout(fields)
    end
  end

  def self.dialog_added(index)
    d = @dialog
    d[:sel] = index
    d[:ed] += 1
    d[:tkey] += 1
  end

  def self.dialog_apply_hl(fields)
    d = @dialog
    dr = d[:draft]
    text = fields['text'].to_s
    return dialog_note('Type the text first.', error: true) if text.strip.empty?

    if d[:sel] == :new
      ignore = d[:tab] == 3
      name = d[:tab] == 2
      f = { text: text.strip, regex: false, whole: name, icase: !name, line: false }
      base = ignore ? {} : { 'color' => HL_NEW_COLOR[name ? 'name' : nil], **(name ? { 'kind' => 'name' } : {}) }
      built = hl_build(base, f, scope: !ignore)
      return dialog_note("Ruby cannot read #{text.inspect}.", error: true) unless built

      if ignore
        dr['ignores'] << built.slice('src', 'flags', 'pattern', 'regex')
        return dialog_added(dr['ignores'].size - 1)
      end
      dr['highlights'] << built
      return dialog_added(hl_indexes(dr, d[:tab]).size - 1)
    end
    item = dialog_item
    return unless item

    f = hl_fields(item).merge(text: text)
    built = hl_build(item, f, scope: d[:tab] != 3)
    return dialog_note("Ruby cannot read #{text.inspect} as a regular expression.", error: true) unless built

    if fields.key?('sound')
      sound = fields['sound'].to_s.strip
      sound.empty? ? built.delete('sound') : built['sound'] = sound
    end
    item.replace(built)
    d[:ed] += 1
  end

  def self.dialog_apply_trigger(fields)
    d = @dialog
    dr = d[:draft]
    t = { pattern: fields['pattern'].to_s.strip, command: fields['command'].to_s.strip, cooldown: fields['cooldown'].to_f.clamp(0, 3600),
          regex: fields['regex'] == true, icase: fields['icase'] == true, on: fields['on'] == true }
    return dialog_note('A trigger needs what the game says and what to send.', error: true) if t[:pattern].empty? || t[:command].empty?

    line = trigger_line(t)
    unless trigger_parse(line.sub(/\A#\s*/, '')).is_a?(Hash)
      return dialog_note("Ruby cannot read #{t[:pattern].inspect} as a regular expression.", error: true)
    end

    rows = trigger_rows(dr['lines'])
    if d[:sel] == :new
      dr['lines'] << line
      dialog_added(rows.size)
    elsif (row = rows[d[:sel].to_i])
      dr['lines'][row[0]] = line
      d[:ed] += 1
    end
  end

  def self.dialog_apply_macro(fields)
    d = @dialog
    dr = d[:draft]
    set = dr['sets'][dr['view']]
    key = macro_key(fields['key'])
    return dialog_note("#{fields['key'].to_s.strip.inspect} is not a key: F2, Ctrl+Num8, Alt+A, Esc...", error: true) unless key

    content = fields['content'].to_s
    content = content.rstrip unless fields['type'] == true
    line = "#{macro_key_name(*key)} #{fields['type'] == true ? '~>' : '=>'} #{content}"
    r = macro_parse(line)
    return dialog_note("That macro cannot be read: #{r}.", error: true) unless r.is_a?(Hash)

    rows = macro_rows(set)
    taken = rows.find { |i, _| (m = macro_parse(set[:lines][i])).is_a?(Hash) && [m[:code], m[:state]] == [r[:code], r[:state]] }
    mine = d[:sel].is_a?(Integer) ? rows[d[:sel]] : nil
    if taken && (!mine || taken[0] != mine[0])
      return dialog_note("#{macro_key_name(*key)} already has a macro in #{set[:name]}: change that one.", error: true)
    end

    if d[:sel] == :new
      set[:lines] << line
      dialog_added(rows.size)
    elsif mine
      set[:lines][mine[0]] = line
      d[:ed] += 1
    end
  end

  def self.dialog_sets(action, arg)
    d = @dialog
    dr = d[:draft]
    case action
    when :set_view
      dr['view'] = arg.to_i.clamp(0, dr['sets'].size - 1)
      d[:sel] = nil
      d[:naming] = false
    when :set_name
      name = arg.to_s.gsub(/[\[\]\r\n]/, '').strip[0, 40]
      return dialog_note('Type a name for the set.', error: true) if name.empty?
      return dialog_note("There is a set #{name} already.", error: true) if dr['sets'].any? { |s| s[:name].casecmp?(name) }

      dr['sets'] << { name: name, lines: [] }
      dr['view'] = dr['sets'].size - 1
      d[:naming] = false
      d[:prompt] = d[:sel] = nil
    when :del_set
      return if dr['sets'].size < 2

      gone = dr['sets'].delete_at(dr['view'])
      dr['view'] = 0
      dr['active'] = dr['sets'].first[:name] if dr['active'] == gone[:name]
      d[:sel] = nil
    end
    d[:ed] += 1
    d[:tkey] += 1
  end

  # Okay: the draft kept, as the setup window kept it, and the dialog shut.
  def self.dialog_ok(values)
    d = @dialog
    dr = d[:draft]
    return transfer_ok(values) if d[:kind] == 'transfer'
    return training_start if d[:kind] == 'training'
    return dialog_close if d[:kind] == 'inventory' # it has nothing to save

    case d[:kind]
    when 'highlights'
      keep = ->(list) { list.reject { |h| h['src'].to_s.empty? } }
      settings['saga'] = saga.merge('highlights' => keep.(dr['highlights']), 'ignores' => keep.(dr['ignores']))
      settings['presets'] = dr['presets'].transform_values { |st| st.compact }
      %w[ignores-off room-brackets mono-presets bold-over-highlights].each { |k| settings[k] = dr[k] }
      @story_rules = @saga_slow = @hl_preview = nil
      story_repaint rescue nil
    when 'triggers'
      settings['triggers'] = dr['lines'].join("\n")
      settings['triggers-on'] = dr['triggers-on']
      settings['trigger-help'] = dr['trigger-help']
      @trigger_rules = nil
    when 'macros'
      text = macro_sets_text(dr['sets'])
      settings['macros'] = text.strip == macro_sets_text(macro_text_sets(MACRO_DEFAULTS)).strip ? nil : text
      settings['macro-set'] = dr['active']
      settings['macros-on'] = dr['macros-on']
      settings['macros-numlock'] = dr['macros-numlock']
      settings['tab-target'] = dr['tab-target']
      @macro_sets = @macro_bindings = nil
    when 'advanced'
      keys = advanced_fields.map { |f| f[:key] }
      result = values.to_h { |k, v| [k.to_s, v] }.slice(*keys)
      result.each { |k, v| settings[k] = k == 'story-buffer' ? v.to_i.clamp(*STORY_KEEP_RANGE.minmax) : v ? true : false }
      story_repaint rescue nil
    when 'style'
      kept = style_clean(dr['styles'])
      settings['styles'] = kept.empty? ? nil : kept
    when 'windows' then windows_save(dr['windows'])
    when 'panels' then panels_save(dr['panels'])
    when 'layouts' then layouts_save(dr)
    else
      result = values.to_h { |k, v| [k.to_s, v] }
      saga_import_message if result['saga-import-now']
      changed = settings_save(result, settings_section_fields(dr['sections']), dr['opened'] || {})
      reload_custom_doll
      story_repaint rescue nil
    end
    save_settings
    dialog_close
    return msg("#{DIALOG_TITLES[d[:kind]]} saved.") unless d[:kind] == 'settings'

    later = changed & SETTINGS_AT_START
    msg(later.empty? ? 'Settings saved.' : 'Settings saved. Changes to startup options take effect the next time LODE starts.')
  end

  # SETTINGS' options that wait for the suite to start again.
  SETTINGS_AT_START = %w[scale on-top onslaught messaging familiar-speech].freeze
end
