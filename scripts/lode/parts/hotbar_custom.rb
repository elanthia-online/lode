# A hotbar button of your own making.

module Lode
  # --- a hotbar button of your own making --------------------------------------
  # Right-click a button: Customize (its name, icon and what it does: a
  # command, a ;script or a macro as the Macros tab writes them) or back to
  # its usual self. Kept by button, per bar; a field left empty stays as usual.
  HOT_OWN = { 'hotbar' => 'hot-own', 'hotmagic' => 'hot-magic-own' }.freeze
  HOT_OWN_RX = { 'hotbar' => /\Ahot_(?:kill|sacrifice|stance_[12]|skin|loot|room|n\d{1,2}|hide|ambush|waylay|p[csafwy]_\w{2,24})\z/, 'hotmagic' => /\Ahot_(?:s_\d{3,4}|m\d{1,2})\z/ }.freeze
  HOT_OWN_TEXT = 24
  HOT_OWN_COMMAND = 500

  def self.hot_bar_of(region) = HOT_OWN_RX.find { |_, rx| region.to_s.match?(rx) }&.first

  # { region => { text:, command:, icon: } }, only what is set.
  def self.hot_own(bar, saved = settings[HOT_OWN.fetch(bar)])
    return {} unless saved.is_a?(Hash)

    saved.each_with_object({}) do |(region, h), out|
      next unless h.is_a?(Hash) && region.to_s.match?(HOT_OWN_RX[bar])

      mine = { text: quick_clean(h['text'], HOT_OWN_TEXT), command: quick_clean(h['command'], HOT_OWN_COMMAND),
               icon: hot_icon_kept(h['icon']) }.reject { |_, v| v.empty? }
      out[region.to_s] = mine unless mine.empty?
    end
  end

  # Buttons you add yourself (right-click, Add a button...): hot_n1 and on
  # for the hotbar, hot_m1 and on for the magic bar, kept with the customized
  # ones. One is on its bar while it has a command. The magic bar lists them
  # under a heading of their own, whatever your profession.
  HOT_NEW = { 'hotbar' => 'hot_n', 'hotmagic' => 'hot_m' }.freeze
  HOT_NEW_RX = /\Ahot_[nm]\d{1,2}\z/.freeze
  HOT_NEW_MAX = { 'hotbar' => 40, 'hotmagic' => 10 }.freeze # a canvas holds 512 layers, six a button
  HOT_NEW_TITLE = 'YOUR BUTTONS'.freeze

  def self.hot_new?(region) = region.to_s.match?(HOT_NEW_RX)

  # The buttons you added, in order: no more than their bar holds, whatever the settings say.
  def self.hot_added(own)
    added = own.select { |region, h| hot_new?(region) && h[:command] }.keys.sort_by { |r| r[/\d+/].to_i }
    added.first(HOT_NEW_MAX[hot_bar_of(added.first)] || HOT_NEW_MAX['hotmagic'])
  end

  # What an added button is before your name, icon and command go on it.
  def self.hot_blank(region, own) = { key: region, top: own[:command].to_s, under: '', tip: '', kind: :help, art: :keys, drawn: HOT_PLAIN[:macro] }

  # Opens the customize box for a new button, which goes after the one clicked.
  def self.hot_add(bar, pos, after = nil)
    fav = bar == 'hotfav' # one of the hotbar's own, on FAVORITES
    bar = 'hotbar' if fav
    return unless HOT_BARS.include?(bar)

    have = hot_own(bar).keys
    return msg "The #{L6_NAMES[bar]} is full: #{HOT_NEW_MAX[bar]} buttons of your own. Delete one first." if hot_added(hot_own(bar)).size >= HOT_NEW_MAX[bar]

    region = (1..99).lazy.map { |i| "#{HOT_NEW[bar]}#{i}" }.find { |r| !have.include?(r) } or return
    @quick_rev = @quick_rev.to_i + 1
    @quick_box = { rev: @quick_rev, hot: region, pos: pos, usual: ['New button', 'a command is needed'], own: {}, new: true, after: after, fav: fav }
  end

  # The box saved. A new button without a command stays open and says so.
  def self.hot_save(region, text, command, icon)
    box = @quick_box
    if hot_new?(region) && quick_clean(command, HOT_OWN_COMMAND).empty?
      @quick_rev = @quick_rev.to_i + 1
      box ||= { hot: region, pos: [0, 0], usual: ['New button', 'a command is needed'] }
      @quick_box = box.merge(rev: @quick_rev, own: { text: text.to_s, icon: icon.to_s }, error: 'Say what the button does first: a command, a ;script or a macro.')
      return
    end
    hot_own_set(region, text, command, icon)
    if box && box[:new] && box[:fav] # on FAVORITES, after the button clicked, else at its end
      hot_list_save('hotbar', :favorites, hot_list('hotbar', :favorites) | [region])
      row = hot_fav_row - [region]
      at = row.index(box[:after])
      row.insert(at ? at + 1 : row.size, region)
      settings['hot-favorites-order'] = row + (hot_fav_order - row)
      save_settings
    elsif box && box[:new] # after the button clicked, else at the end
      bar = hot_bar_of(region)
      last = box[:after] || (hot_row(bar, region) - [region]).last
      hot_place_after(bar, region, last) if last
    end
    @quick_box = nil
  end

  def self.hot_place_after(bar, region, after)
    order = hot_list(bar, :order)
    groups = hot_groups(bar).map { |g| hot_sorted(g, order).dup }
    row = groups.find { |g| g.include?(region) && g.include?(after) } or return
    row.delete(region)
    row.insert(row.index(after) + 1, region)
    hot_list_save(bar, :order, groups.flatten + (order - groups.flatten))
  end

  # An added button removed is gone for good.
  def self.hot_delete(region)
    bar = hot_bar_of(region)
    return unless bar && hot_new?(region)

    name = hot_name(bar, region)
    @hot_moving = nil if @hot_moving && @hot_moving[:region] == region
    hot_own_set(region, '', '', '')
    hot_key_drop(region)
    HOT_LISTS[bar].each_key { |what| hot_list_save(bar, what, hot_list(bar, what) - [region]) }
    msg "#{name} is deleted."
  end

  # Add a button..., one for each bar in the part.
  def self.hot_add_menu(b, bars, pos, go)
    bars = Array(bars) & HOT_PARTS # on FAVORITES: one of the hotbar's, a favorite from the start
    bars.each do |bar|
      b.button(key: "add_#{bar}", label: bars.size > 1 ? "Add a button to the #{L6_NAMES[bar]}..." : 'Add a button...', on: { activate: go.([:hot_add, bar, pos, nil]) })
    end
  end

  # The button as you made it. With a command of your own that casts the same
  # spell it keeps its time, cooldown and mana; any other command is nothing to do with those.
  def self.hot_mine(button, own)
    use = button[:drawn].to_s.split('.').last
    return button.merge(use: use) unless own

    b = button.merge(use: use)
    if own[:command]
      num = button[:key][/\Ahot_(?:s|p[a-z])_(\w+)\z/, 1]
      same = num && own[:command].match?(/\b#{num}\b/)
      b.merge!(lit: false, dim: false, cooling: false, time: nil, end_ms: nil, flash: nil) unless same
      b.merge!(under: own[:command], tip: "Sends: #{own[:command]}")
      script = own[:command].start_with?(';')
      b.merge!(art: script ? :play : :keys, drawn: HOT_PLAIN[script ? :script : :macro], use: 'stun') unless same
    end
    if (pic = hot_pic(own[:icon]))
      b.merge!(art: nil, drawn: pic, use: pic.split('.').last, picked: true)
    elsif hot_icon_key(own[:icon])
      b.merge!(art: hot_icon_key(own[:icon]), drawn: nil, picked: true)
    end
    b.merge!(top: own[:text], cap: nil) if own[:text]
    b[:tip] = "#{own[:text]}. #{b[:tip]}" if own[:text]
    b
  end

  # A button as it usually is: [its name, what it sends].
  def self.hot_usual(region)
    case region
    when 'hot_kill' then %w[KILL kill]
    when 'hot_sacrifice' then ['SACRIFICE', 'sacrifice (your target)']
    when /\Ahot_stance_([12])\z/ then [hot_stance($1.to_i).upcase, "stance #{hot_stance($1.to_i)}"]
    when 'hot_skin' then ['SKIN', 'skin (the creature you killed)']
    when 'hot_loot' then ['LOOT', 'loot (the creature you killed)']
    when 'hot_room' then ['LOOT ROOM', 'loot room']
    when /\Ahot_s_(\d+)\z/ then [$1, hot_spell_sends($1)]
    when *HOT_SNEAKS.keys then [HOT_SNEAKS[region], hot_move_command(region, nil)]
    when HOT_MOVE_RX then [hot_technique(region)&.dig(:name) || $2, safely('technique', nil) { hot_move_command(region, nil) }.to_s]
    when HOT_NEW_RX then ['New button', 'a command is needed']
    end
  end

  def self.hot_own_set(region, text, command, icon)
    bar = hot_bar_of(region) or return
    own = hot_own(bar).transform_values { |h| h.transform_keys(&:to_s) }
    mine = { 'text' => quick_clean(text, HOT_OWN_TEXT), 'command' => quick_clean(command, HOT_OWN_COMMAND), 'icon' => icon.to_s }
           .reject { |k, v| v.empty? || (k == 'icon' && hot_icon_kept(v).empty?) }
    mine.empty? ? own.delete(region) : own[region] = mine
    settings[HOT_OWN[bar]] = own.empty? ? nil : own
    save_settings
  end

  def self.hot_menu_state = @hot_menu

  # Closed, it stays on the page unseen until the next one opens: the browser's word that it
  # closed (and the answer to a question it asked) comes after the pick, and needs it there.
  def self.hot_menu_shut = @hot_menu && (@hot_menu = @hot_menu.merge(shut: true))

  # A right-click on a bar: region, the button under it, or nil for the bar's own menu.
  def self.hot_menu_open(part, region, x, y)
    @hot_menu_rev = @hot_menu_rev.to_i + 1
    @hot_menu = { rev: @hot_menu_rev, **hot_menu_of(part, region, x, y) }
  end

  # What that menu shows, as things are now.
  def self.hot_menu_of(part, region, x, y)
    bar = hot_bar_of(region)
    menu = { part: part.to_s, pos: [x.to_i.clamp(0, 65_536), y.to_i.clamp(0, 65_536)],
             removed: hot_removed(hot_bars_in(part)), bars: hot_bars_in(part), shows: hot_shows(hot_bars_in(part)) }
    return menu unless bar

    stance = region[/\Ahot_stance_([12])\z/, 1]&.to_i
    own = hot_own(bar)[region]
    menu.merge(region: region, name: (own && (own[:text] || (own[:command] if hot_new?(region)))) || hot_usual(region)[0], own: own ? true : false,
               new: hot_new?(region), bar: hot_at(region), favorite: hot_list(bar, :favorites).include?(region), hotkey: hot_key_names[region],
               stance: stance, now: stance && hot_stance(stance), **hot_ends_of(hot_at(region), region))
  end

  # From the bars' menus and the customize box: [:quick, :hot_..., ...].
  def self.hot_handle(ev)
    case ev[1]
    when :hot_menu then hot_menu_open(*ev[2, 4])
    when :hot_closed then hot_menu_shut if @hot_menu && @hot_menu[:rev] == ev[2]
    when :hot_part
      from = @hot_menu&.except(:from)
      hot_menu_open(ev[2], nil, *ev[3])
      @hot_menu[:from] = from.merge(shut: true) if from && from[:region]
    when :hot_stance then hot_stance_set(ev[2], ev[3])
    when :hot_usual then hot_own_set(ev[2], '', '', '')
    when :hot_shift then hot_shift(ev[2], ev[3])
    when :hot_move then hot_move(ev[2])
    when :hot_remove then hot_remove(ev[2])
    when :hot_restore then hot_restore(ev[2])
    when :hot_edit
      bar = hot_bar_of(ev[2]) or return
      @quick_rev = @quick_rev.to_i + 1
      @quick_box = { rev: @quick_rev, hot: ev[2], pos: ev[3], usual: hot_usual(ev[2]), own: hot_own(bar)[ev[2]] || {} }
    when :hot_pic_open then @quick_box = @quick_box.merge(picking: !@quick_box[:picking]) if @quick_box && @quick_box[:hot]
    when :hot_pack then CustomArt.start
    when :hot_pic then @quick_box = @quick_box.merge(icon: ev[2].to_s, picking: false) if @quick_box && @quick_box[:hot]
    when :hot_save
      hot_save(*ev[2, 4])
    when :hot_add then hot_add(*ev[2, 3])
    when :hot_delete then hot_delete(ev[2])
    when :hot_favorite then hot_favorite(ev[2])
    when :hot_key then hot_key_open(ev[2], ev[3])
    when :hot_key_typed then hot_key_typed(ev[2])
    when :hot_key_drop
      hot_key_drop(ev[2])
      @quick_box = nil
    when :hot_look then hot_look_flip(*ev[2, 2])
    when :hot_use then hot_names_flip('hot-magic-uses-off', ev[2]) if HOT_USES.key?(ev[2])
    when :hot_fold_all then hot_fold_all(*ev[2, 2])
    end
    hot_menu_shut unless %i[hot_menu hot_closed hot_part].include?(ev[1])
  end

  # The right-click menu of one button, at the pointer.
  def self.hot_button_menu(b, events, hm)
    rev = hm[:rev]
    region = hm[:region]
    pr = @hot_menu_procs
    unless pr && pr[:queue].equal?(events) && pr[:rev] == rev
      pr = @hot_menu_procs = { queue: events, rev: rev, go: Hash.new { |h, what| h[what] = proc { events << [:quick, *what] } } }
    end
    b.instance_exec do
      group(key: "hot_menu_#{rev}", menu: :context, open: !hm[:shut], popup_position: hm[:pos], on: { dismiss: pr[:go][[:hot_closed, rev]] }) do
        button(key: 'edit', label: "Customize #{hm[:name]}...", on: { activate: pr[:go][[:hot_edit, region, hm[:pos]]] })
        button(key: 'usual', label: 'Back to its usual self', disabled: !hm[:own], on: { activate: pr[:go][[:hot_usual, region]] }) unless hm[:new]
        button(key: 'add', label: 'Add a button...', on: { activate: pr[:go][[:hot_add, hm[:bar], hm[:pos], region]] })
        button(key: 'favorite', label: hm[:favorite] ? 'Take out of favorites' : 'Add to favorites', on: { activate: pr[:go][[:hot_favorite, region]] })
        if Lode.macro_keys?
          button(key: 'key', label: hm[:hotkey] ? "Change its key (#{hm[:hotkey]})..." : 'Set a key...', on: { activate: pr[:go][[:hot_key, region, hm[:pos]]] })
        end
        if hm[:stance]
          divider(key: 'd_stance')
          HOT_STANCES.each do |s|
            button(key: "stance_#{s}", label: "Stance #{s}", indicator: :radio, checked: hm[:now] == s,
                   on: { activate: pr[:go][[:hot_stance, hm[:stance], s]] })
          end
        end
        divider(key: 'd_move')
        button(key: 'left', label: 'Move one place back', disabled: hm[:first], on: { activate: pr[:go][[:hot_shift, region, -1]] })
        button(key: 'right', label: 'Move one place on', disabled: hm[:last], on: { activate: pr[:go][[:hot_shift, region, 1]] })
        button(key: 'move', label: 'Move to... (then click the place)', disabled: hm[:first] && hm[:last], on: { activate: pr[:go][[:hot_move, region]] })
        if hm[:bar] == 'hotfav' then nil # Take out of favorites, above
        elsif hm[:new]
          button(key: 'delete', label: 'Delete this button', confirm: "Delete #{hm[:name][0, 60]}? It cannot be brought back.", on: { activate: pr[:go][[:hot_delete, region]] })
        else
          button(key: 'remove', label: 'Remove from the bar', on: { activate: pr[:go][[:hot_remove, region]] })
        end
        Lode.hot_removed_menu(self, hm[:removed], ->(what) { pr[:go][what] })
        divider(key: 'd_bar')
        button(key: 'bar', label: 'The whole bar (what it shows, icons, color)...', on: { activate: pr[:go][[:hot_part, hm[:part], hm[:pos]]] })
      end
    end
  end

  # The customize box. @return [String] the command box's cid
  # The picker's pictures under one heading: [layers, height]. Each is a region named p:<drawn>.
  HOT_PICK_CELL = 52
  HOT_PICK_ROOM = 520 # the least height the picture box has, if the window has it

  def self.hot_pick_layers(src, list, w, now)
    cols = [(w - 4) / HOT_PICK_CELL, 1].max
    l = []
    list = list.filter_map { |drawn, name| (url = hot_pic_url(src, drawn)) && [drawn, name, url] }
    list.each_with_index do |(drawn, name, url), i|
      x = 2 + HOT_PICK_CELL * (i % cols)
      y = 2 + HOT_PICK_CELL * (i / cols)
      l << { kind: :rectangle, mode: :fill, x: x, y: y, w: HOT_PICK_CELL - 4, h: HOT_PICK_CELL - 4, color: rgb(232, 190, 70, 0.35) } if now == drawn
      l << { kind: :image, src: url, x: x + 2, y: y + 2, w: HOT_PICK_CELL - 8, h: HOT_PICK_CELL - 8 }
      l << { kind: :region, key: "p:#{drawn}", x1: x, y1: y, x2: x + HOT_PICK_CELL - 4, y2: y + HOT_PICK_CELL - 4, label: name, activates: true }
    end
    [l, 4 + HOT_PICK_CELL * ((list.size + cols - 1) / cols)]
  end

  def self.hot_box(b, events, s, page_w, page_h, src = {})
    width = 440
    px = s[:pos][0].clamp(0, [page_w.floor - width, 0].max)
    py = s[:pos][1].clamp(0, [page_h.floor - 250, 0].max)
    name, sends = s[:usual]
    own = s[:own]
    icon = s.key?(:icon) ? s[:icon].to_s : own[:icon].to_s # the picture picked, else the saved one
    cid = nil
    b.instance_exec do
      group(key: 'hot_box', placement: { x: px, y: py }, width: width, padding: 8, border_width: 1, radius: 4,
            border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
        stack(key: 'hot_box_rows', gap: 6) do
          text(key: 'hot_box_title', tone: s[:error] ? :caution : :neutral,
               content: s[:error] || (Lode.hot_new?(s[:hot]) ? 'A button of your own: what it does, and a name and icon if you like.' : "Customize #{name}. Left empty, a box stays as usual."))
          nb = cb = nil
          go = proc { |ev| events << [:quick, :hot_save, s[:hot], *[nb, cb].map { |c| ev.submission[c.cid].to_s }, icon] }
          stack(key: 'hot_box_row', orientation: :horizontal, gap: 6) do
            nb = text_input(key: "hot_box_n#{s[:rev]}", a11y_label: 'Name of the button', value: own[:text].to_s, max_length: Lode::HOT_OWN_TEXT, width: 200,
                            placeholder: "name (#{name})", on: { submit: go })
            pic = Lode.hot_pic(icon)
            if pic && src[:prefix]
              composite(key: 'hot_box_pic', width: 28, height: 28, scale: 1,
                        layers: [{ kind: :image, src: Lode.hot_pic_url(src, pic), x: 0, y: 0, w: 28, h: 28 }])
            end
            button(key: 'hot_box_pick', label: pic ? Lode.hot_pic_name(pic)[0, 24] : 'Choose Art',
                   tooltip: 'Pick its picture from every hotbar picture', on: { activate: proc { events << [:quick, :hot_pic_open] } })
            button(key: 'hot_box_unpick', label: 'Usual', disabled: icon.empty?, tooltip: 'Its usual picture',
                   on: { activate: proc { events << [:quick, :hot_pic, ''] } })
          end
          cb = text_input(key: "hot_box_c#{s[:rev]}", a11y_label: 'What the button does', value: own[:command].to_s, max_length: Lode::HOT_OWN_COMMAND, width: 420,
                          placeholder: "what it does (#{sends})", on: { submit: go })
          submit(nb, [nb, cb])
          submit(cb, [nb, cb])
          text(key: 'hot_box_help', content: 'A game command, or a script with its ; (;go2 bank). Several in a row: put \r between them. ' \
                                             '\p waits a second, \a is your target, \? asks you first.')
          stack(key: 'hot_box_go', orientation: :horizontal, gap: 6) do
            button(key: 'hot_box_save', label: 'Save', variant: :primary, submit: [nb, cb], on: { activate: go })
            button(key: 'hot_box_cancel', label: 'Cancel', on: { activate: proc { events << [:quick, :cancel] } })
          end
          cid = cb.cid
        end
      end
      # The picker: every picture, under the headings the bars use.
      if s[:picking]
        pw = [[page_w.floor - 20, 360].max, 660].min
        qx = px.clamp(0, [page_w.floor - pw, 0].max)
        qy = [[py + 60, page_h.floor - Lode::HOT_PICK_ROOM].min, 0].max # up from the bottom, where the hotbars are
        pick = proc { |ev| events << [:quick, :hot_pic, ev.payload[:region].to_s] }
        group(key: 'hot_pick', placement: { x: qx, y: qy }, width: pw, padding: 8, border_width: 1, radius: 4,
              border_color: Lode::PANEL_EDGE, background: Lode::PANEL_BG) do
          stack(key: 'hot_pick_rows', gap: 4) do
            stack(key: 'hot_pick_top', orientation: :horizontal, gap: 6) do
              text(key: 'hot_pick_title', content: 'Pick a picture (point at one for its name)')
              button(key: 'hot_pick_close', label: 'Close', on: { activate: proc { events << [:quick, :hot_pic_open] } })
            end
            pack = Lode::CustomArt.view
            stack(key: 'hot_pick_pack', orientation: :horizontal, gap: 6) do
              button(key: 'hot_pick_get', disabled: pack[:busy] ? true : false, on: { activate: proc { events << [:quick, :hot_pack] } },
                     label: pack[:busy] ? "Downloading: #{pack[:busy]}" : (pack[:count].zero? ? 'Get the Custom Hotbars pictures' : 'Look for new ones'),
                     tooltip: "More pictures for buttons of your own, from LODE's page on GitHub")
              text(key: 'hot_pick_said', tone: :neutral, content: pack[:busy] ? '' : pack[:said] || (pack[:count].zero? ? 'A free download, and only when you ask.' : "Custom Hotbars: you have #{pack[:count]}."))
            end
            scroll(key: 'hot_pick_scroll', max_height: [page_h.floor - qy - 110, 160].max) do
              stack(key: 'hot_pick_groups', gap: 2) do
                Lode.hot_pic_groups.each_with_index do |(title, list), gi|
                  text(key: "hot_pick_h#{gi}", content: title, tone: :neutral)
                  layers, lh = Lode.hot_pick_layers(src, list, pw - 30, Lode.hot_pic(icon))
                  composite(key: "hot_pick_g#{gi}", width: pw - 30, height: lh, scale: 1, layers: layers, on: { region_activate: pick })
                end
              end
            end
          end
        end
      end
    end
    cid
  end

  def self.hot_tip(spell)
    notes = ["#{spell[:num]} #{spell[:name]}"]
    notes << "#{spell[:cost]} mana#{' (not enough)' if spell[:poor]}" if spell[:cost].positive?
    notes << (spell[:cooling] ? 'on cooldown' : nil) << (spell[:on] ? ['active', spell[:left] && "#{spell[:left]} left"].compact.join(', ') : nil)
    notes << 'goes at your target' if spell[:type].include?('attack')
    notes.compact.join(', ')
  end

  def self.hot_click(region)
    return hot_names_flip(HOT_FOLDS[$1 == 'b' ? 'hotbar' : 'hotmagic'], $2) if region =~ HOT_FOLD_RX

    at = hot_at(region)
    return hot_put(at, region) if at && hot_moving(at)

    hot_press(region)
  end

  # What a button does, clicked or by its key.
  def self.hot_press(region)
    bar = hot_bar_of(region)
    mine = bar && hot_own(bar).dig(region, :command)
    return macro_run(mine, true) if mine

    case region
    when 'hot_kill' then do_client(+'kill')
    when 'hot_sacrifice'
      target = hot_targets[0]
      target ? do_client(+"sacrifice ##{target.id}") : msg('You have no target to sacrifice.')
    when /\Ahot_stance_([12])\z/ then do_client(+"stance #{hot_stance(Regexp.last_match(1).to_i)}")
    when 'hot_room' then do_client(+'loot room')
    when 'hot_skin', 'hot_loot'
      corpse = hot_targets[1]
      what = region.delete_prefix('hot_')
      corpse ? do_client(+"#{what} ##{corpse.id}") : msg("Nothing dead here to #{what}.")
    when /\Ahot_s_(\d+)\z/ then hot_spell_press(Regexp.last_match(1))
    when *HOT_SNEAKS.keys, HOT_MOVE_RX then hot_move_send(region)
    end
  end

  # The bar's right-click menu: the stance a button changes to.
  def self.hot_stance_set(index, stance)
    return unless [1, 2].include?(index.to_i) && HOT_STANCES.include?(stance.to_s)

    settings["hot-stance-#{index.to_i}"] = stance.to_s
    save_settings
  end
end
