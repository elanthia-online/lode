# Import and export: files, backups and merging.

module Lode
  # A file to import: LODE's own (an export or a backup), Saga's or Wrayth's.
  # @return [Hash] { path:, kind:, character:, made:, cats:, counts:, notes: }
  def self.transfer_read(path)
    path = transfer_path(path)
    raise "There is no file at #{path}." unless File.file?(path)
    raise "#{File.basename(path)} is too big for a settings file." if File.size(path) > TRANSFER_MAX_BYTES

    if wrayth_file?(File.open(path, 'rb') { |io| io.read(4096) })
      p = wrayth_parse(path)
      note, notes = wrayth_notes(p)
      cats = wrayth_transfer(p)
      notes += transfer_warnings(cats)
      file = { path: path, kind: 'wrayth', note: note, character: p[:character], made: File.mtime(path).strftime('%Y-%m-%d %H:%M'), cats: cats }
      return file.merge(counts: file[:cats].to_h { |cat, data| [cat, transfer_count(cat, data)] }, notes: notes)
    end

    raw = finite_only(JSON.parse(File.read(path, encoding: 'BOM|UTF-8')))
    notes = []
    if raw.is_a?(Hash) && TRANSFER_FORMATS.include?(raw['format'])
      got = raw['categories'].is_a?(Hash) ? raw['categories'] : {}
      cats = TRANSFER_CATS.filter_map { |cat, _| [cat, transfer_clean(cat, got[cat])] if got[cat].is_a?(Hash) }.to_h
      kind = File.dirname(File.expand_path(path)) == File.expand_path(transfer_dir) ? 'backup' : 'lode'
      file = { path: path, kind: kind, character: raw['character'].to_s, made: raw['exported'].to_s, cats: cats }
    elsif raw.is_a?(Hash) && (raw['characterSettings'] || raw['customHighlights'] || raw['customStreams'])
      p = saga_parse(path)
      layouts = begin
        saga_layouts(raw, saga_shape)
      rescue StandardError => e
        notes << "Its layout could not be read (#{e.message[0, 120]}); the rest can come in."
        nil
      end
      file_note = 'Its layout comes in as a layout of your own and opens; yours stay. Saga\'s side drawers are layouts too: their keys switch to them and back.' if layouts
      notes.concat(saga_left_out(p[:own], layouts ? layouts[:missing] : []))
      notes << "Skipped #{p[:skipped].size} patterns Ruby cannot read." unless p[:skipped].empty?
      notes << "Only the main window feeds a stream here (#{p[:other_sources].join(', ')} use others too)." unless p[:other_sources].empty?
      mac = p[:macros]
      notes << "#{mac[:skipped]} macros stay off: they need Saga." if mac && mac[:skipped].to_i.positive?
      who, where = p[:character].split('|', 2)
      file = { path: path, kind: 'saga', note: file_note, character: where ? "#{who.to_s.capitalize} (#{where})" : who.to_s, made: File.mtime(path).strftime('%Y-%m-%d %H:%M'), cats: saga_transfer(p, layouts) }
    else
      raise "#{File.basename(path)} is not a LODE, Saga or Wrayth settings file."
    end
    notes.concat(transfer_warnings(file[:cats])) unless kind == 'backup'
    file.merge(counts: file[:cats].to_h { |cat, data| [cat, transfer_count(cat, data)] }, notes: notes)
  end

  # The settings files in the Lich folder (sniffed, not read whole; LODE's, then Saga's, then Wrayth's) and the
  # backups, newest first: [[path, kind, label]].
  def self.transfer_files
    sniff = lambda do |f|
      head = File.open(f, 'rb') { |io| io.read(65_536) }.to_s
      if TRANSFER_FORMATS.any? { |format| head.match?(/"format": ?"#{format}"/) } then 'lode'
      elsif head.match?(/"(?:characterSettings|customHighlights|customStreams)"/) then 'saga'
      end
    end
    found = Dir.glob(File.join(lich_folder, '*.json')).first(200).filter_map do |f|
      next if File.size(f) > TRANSFER_MAX_BYTES

      kind = (sniff.(f) rescue nil)
      kind && [f, kind, "#{File.basename(f)} (#{kind == 'saga' ? 'Saga' : 'LODE'}, #{File.mtime(f).strftime('%Y-%m-%d %H:%M')})"]
    end
    found += Dir.glob(File.join(lich_folder, '*.xml')).first(200).filter_map do |f|
      next if File.size(f) > TRANSFER_MAX_BYTES || !(wrayth_file?(File.open(f, 'rb') { |io| io.read(4096) }) rescue false)

      [f, 'wrayth', "#{File.basename(f)} (Wrayth, #{File.mtime(f).strftime('%Y-%m-%d %H:%M')})"]
    end
    found = found.sort_by { |f, kind, _| [%w[lode saga].index(kind) || 2, -File.mtime(f).to_i] } # LODE's own files lead the list
    found += wrayth_own_files.map { |f, label| [f, 'wrayth', label] }
    # Saga saves its export where the browser puts downloads.
    home = (Dir.home rescue nil)
    found += Dir.glob(File.join(home.to_s, 'Downloads', 'saga-settings*.json')).sort_by { |f| -File.mtime(f).to_i }.first(5).filter_map do |f|
      [f, 'saga', "#{File.basename(f)} (Saga, in Downloads, #{File.mtime(f).strftime('%Y-%m-%d %H:%M')})"] if File.size(f) <= TRANSFER_MAX_BYTES
    end
    backups = Dir.glob(File.join(transfer_dir, 'lode-backup-*.json')).sort.reverse.map do |f|
      at = File.basename(f)[/(\d{8})-(\d{6})\.json\z/] ? "#{$1[0, 4]}-#{$1[4, 2]}-#{$1[6, 2]} #{$2[0, 2]}:#{$2[2, 2]}" : File.basename(f)
      who = File.basename(f)[/\Alode-backup-(.+)-\d{8}-\d{6}\.json\z/, 1]
      [f, 'backup', "Backup#{who ? " of #{who}" : ''}, from before the import at #{at}"]
    end
    (found + backups).first(100)
  rescue StandardError
    []
  end

  def self.transfer_doc(cats)
    { 'format' => TRANSFER_FORMAT, 'version' => 1, 'script' => VERSION, 'character' => (Char.name.to_s rescue ''),
      'exported' => Time.now.strftime('%Y-%m-%d %H:%M'), 'categories' => transfer_collect(cats) }
  end

  # Everything here, before an import changes it, in lode-backups (the
  # newest TRANSFER_BACKUPS for each character kept). @return [String] its path
  def self.transfer_backup
    dir = transfer_dir
    Dir.mkdir(dir) unless Dir.exist?(dir)
    who = transfer_who
    who = 'character' if who.empty?
    path = File.join(dir, "lode-backup-#{who}-#{Time.now.strftime('%Y%m%d-%H%M%S')}.json")
    File.binwrite(path, JSON.pretty_generate(transfer_doc(TRANSFER_CATS.map(&:first))))
    old = Dir.glob(File.join(dir, "lode-backup-#{who}-*.json")).sort
    old.first([old.size - TRANSFER_BACKUPS, 0].max).each { |f| File.delete(f) rescue nil }
    path
  end

  # Writes the categories picked. @return [Array(Symbol, String)] :ok or :exists, and the path
  def self.transfer_export(name, cats, replace: false)
    name = name.to_s.strip
    raise 'The file needs a name.' if name.empty?

    name = "#{name}.json" unless name.downcase.end_with?('.json')
    path = transfer_path(name)
    raise "There is no folder #{File.dirname(path)}." unless Dir.exist?(File.dirname(path))
    return [:exists, path] if File.exist?(path) && !replace

    File.binwrite(path, JSON.pretty_generate(transfer_doc(cats)))
    [:ok, path]
  end

  # The file's list over yours: the same one (by what key: gives) is the
  # file's, in its place; the rest of the file's after yours.
  def self.transfer_merge(mine, got, &key)
    by = Array(got).to_h { |x| [key.(x), x] }
    out = Array(mine).map { |x| by.delete(key.(x)) || x }
    out + by.values
  end

  # Macro sets merged: a set the file has that is not here comes in whole;
  # in a set both have, the file's keys replace the same keys here.
  def self.transfer_macros(mine, got)
    base = macro_text_sets(mine.to_s.strip.empty? ? MACRO_DEFAULTS : mine)
    macro_text_sets(got.to_s.strip.empty? ? MACRO_DEFAULTS : got).each do |set|
      have = base.find { |st| st[:name] == set[:name] }
      next base << set unless have

      set[:lines].each do |line|
        r = macro_parse(line)
        next unless r.is_a?(Hash) && r.key?(:code)

        have[:lines].reject! { |l| (q = macro_parse(l)).is_a?(Hash) && q[:code] == r[:code] && q[:state] == r[:state] }
        have[:lines] << line
      end
    end
    text = macro_sets_text(base)
    text.strip == macro_sets_text(macro_text_sets(MACRO_DEFAULTS)).strip ? nil : text
  end

  def self.saga_set(key, value) = (settings['saga'] = saga.merge(key => value))

  # Keep and merge's layouts: each one in the file (Custom 1, its own, a
  # board it changed) a new layout of your own, named for where it came
  # from; one the same as a layout (or a changed board) here is left out.
  # Yours stay.
  # @return [Integer] how many came in
  def self.transfer_layouts_add(data, file)
    who = file[:character].to_s.split('|').first.to_s.strip
    who = File.basename(file[:path].to_s, '.json') if who.empty?
    names = Array(data['layouts']).to_h { |r| [r['key'], r['name']] }
    boards = settings.keys.filter_map { |k| (b = k.delete_prefix('board-')) != k && BOARD_KEYS.include?(b) ? b : nil }
    have = (['l6'] + layout_list.map(&:first) + boards).map { |k| layout_copy(k) }
    list = layout_list.map { |k, n| { 'key' => k, 'name' => n } }
    taken = ['custom 1'] + list.map { |r| r['name'].downcase } + BOARDS.map { |_, n, *| n.downcase }
    n = layout_top
    added = 0
    order = ->(k) { [k == 'l6' ? 0 : (CUSTOM_RX.match?(k) ? 1 : 2), k[/\d+/].to_i, k] } # Custom 1, its own, the boards
    data.sort_by { |k, _| order.(k) }.each do |k, raw|
      next unless transfer_slot?(k) && raw.is_a?(Hash) && !raw.empty?

      board = k.start_with?('board-') ? k.delete_prefix('board-') : nil
      next if board && !BOARD_KEYS.include?(board)

      copy = layout_copy(board || 'l6', raw)
      next if have.include?(copy)

      have << copy
      base = if board then board_name(board)
             elsif k == 'l6' then 'Custom 1'
             else names[k] || "Custom #{k[/\d+/]}"
             end
      name = "#{base} (#{who})"[0, 40]
      i = 1
      name = "#{base[0, 30]} (#{who})"[0, 36] + " #{i += 1}" while taken.include?(name.downcase)
      taken << name.downcase
      key = "custom#{n += 1}"
      settings[key] = copy
      list << { 'key' => key, 'name' => name }
      added += 1
    end
    settings['layouts'] = list unless list.empty?
    added
  end

  # The LODE window's height over its width, which an imported layout is shaped to.
  def self.saga_shape
    w = window_now || settings['window']
    w.is_a?(Hash) && w['width'].to_i.positive? && w['height'].to_i.positive? ? w['height'].to_f / w['width'] : nil
  end

  # Saga's layouts as new ones of your own, the one Saga had open in use.
  # One brought in before under the same name is replaced.
  def self.saga_layouts_add(data)
    list = layout_list.map { |k, n| { 'key' => k, 'name' => n } }
    n = layout_top
    into = data['layouts'].to_h do |r|
      have = list.find { |x| x['name'] == r['name'] }
      list << (have = { 'key' => "custom#{n += 1}", 'name' => r['name'] }) unless have
      # What Saga's layout does not have (your own modules, other streams) starts hidden in it.
      rest = (l6_ids - data[r['key']].keys).to_h { |id| [id, [0, 0, 300, 150, false]] }
      settings[have['key']] = rest.merge(data[r['key']].slice(*l6_ids))
      [r['key'], have['key']]
    end
    settings['layouts'] = list
    settings['design'] = into[data['design']]
    into.size
  end

  # One key from a file: nil puts it back as it comes.
  def self.transfer_put(key, value)
    return saga_set(key[5..], value) if key.start_with?('saga.')

    if value.nil?
      DEFAULT_SETTINGS[key].nil? ? settings.delete(key) : settings[key] = DEFAULT_SETTINGS[key]
    else
      settings[key] = value
    end
  end

  # The file's categories picked over these. merge: the lists merge (Keep
  # and merge); else each is the file's (Clear and overwrite). Window, layout,
  # text presets, fonts and preferences are the file's either way, but for the
  # hotbar buttons and quick links of your own, which merge.
  # @return [Array<String>] the categories brought in
  def self.transfer_apply(file, picks, merge:)
    done = []
    had = hot_keys
    TRANSFER_ORDER.each do |cat|
      data = file[:cats][cat]
      next unless data && picks.include?(cat)

      list = merge && TRANSFER_LISTS.include?(cat)
      id = ->(x) { x['id'] }
      case cat
      when 'streams'
        saga_set('streams', list ? transfer_merge(saga['streams'], data['saga.streams'], &id) : Array(data['saga.streams'])) if data.key?('saga.streams')
        windows_save(list ? transfer_merge(own_windows, data['windows'], &id) : Array(data['windows'])) if data.key?('windows')
      when 'modules'
        panels_save(list ? transfer_merge(own_panels, data['panels'], &id) : Array(data['panels'])) if data.key?('panels')
      when 'highlights', 'ignores'
        k = "saga.#{cat}"
        sig = cat == 'highlights' ? ->(h) { [h['src'], h['flags'], h['scope']] } : ->(h) { [h['src'], h['flags']] }
        saga_set(cat, list ? transfer_merge(saga[cat], data[k], &sig) : Array(data[k])) if data.key?(k)
        settings['ignores-off'] = data['ignores-off'] if !list && [true, false].include?(data['ignores-off'])
      when 'triggers'
        mine = settings['triggers'].to_s.lines.map(&:chomp)
        got = data['triggers'].to_s.lines.map(&:chomp)
        settings['triggers'] = (list ? mine + got.reject { |l| l.strip.empty? || mine.include?(l) } : got).join("\n")
        settings['triggers-on'] = data['triggers-on'] if !list && [true, false].include?(data['triggers-on'])
      when 'macros'
        if data.key?('macros')
          settings['macros'] = list ? transfer_macros(settings['macros'], data['macros']) : data['macros']
        end
        # Saga's set in use comes with it, or its keys would wait for a set to be picked.
        (list ? (file[:kind] == 'saga' ? %w[macro-set] : []) : %w[macro-set macros-on macros-numlock]).each { |k| transfer_put(k, data[k]) if data.key?(k) }
      when 'scripts'
        by = ->(s) { s['alias'].downcase }
        if data.key?('scripts')
          all = scripts_clean(list ? transfer_merge(saga_scripts, data['scripts'], &by) : data['scripts'])
          if JSON.generate(all).bytesize > SCRIPT_STORE_MAX
            raise "The scripts#{' here and the file\'s together' if list} are too big (over #{SCRIPT_STORE_MAX / 1_048_576} MB): " \
                  'a backup of them could not be read back. Untick Scripts to bring in the rest.'
          end
          scripts_save(all)
        end
        settings['variables'] = list ? script_vars.merge(data['variables'].to_h) : data['variables'] if data.key?('variables')
        settings['script-sign'] = data['script-sign'] if data.key?('script-sign')
      when 'layout'
        if file[:kind] == 'saga' then @layouts_added = saga_layouts_add(data)
        elsif merge
          @layouts_added = transfer_layouts_add(data, file)
        else
          settings.keys.select { |k| transfer_slot?(k) && !data.key?(k) }.each { |k| settings.delete(k) }
          data.each { |k, v| transfer_put(k, v) }
          settings['layouts'] = nil unless data.key?('layouts')
          settings['design'] = 'l6' unless l6_slot == settings['design'] || settings['design'] == 'l6' || BOARD_KEYS.include?(settings['design'].to_s)
        end
        if !merge || file[:kind] == 'saga'
          @l6_arrange = @l6_menu = @l6_options = false
          @l6_drag = @l6_size = @l6_frozen = nil
        end
      else
        buttons = cat == 'prefs' ? data.slice(*transfer_button_keys) : {}
        data.except(*buttons.keys).each { |k, v| transfer_put(k, v) }
        if !merge then buttons.each { |k, v| transfer_put(k, v) }
        elsif buttons.any? then transfer_buttons_add(buttons)
        end
        @hot_moving = nil
      end
      done << cat
    end
    if file[:kind] == 'saga'
      meta = { 'file' => file[:path], 'imported' => Time.now.to_i, 'character' => file[:character] }
      meta['macros'] = settings['macros'] if done.include?('macros')
      settings['saga'] = saga.merge(meta)
    end
    @story_rules = @saga_slow = @trigger_rules = @macro_sets = @macro_bindings = @l6_bonus_spot = nil
    save_settings
    story_repaint rescue nil
    waits = macros_on? ? (hot_keys.keys - had.keys).select { |k| macro_bindings[k] }.map { |code, state| macro_key_name(code, state) } : []
    if waits.any?
      keys = waits.first(5).join(', ') + (waits.size > 5 ? ' and more' : '')
      msg(waits.one? ? "The macro on #{keys} waits while a hotbar shows: a hotbar button from the file is on that key." :
                       "The macros on #{waits.size} keys (#{keys}) wait while a hotbar shows: hotbar buttons from the file are on those keys.")
    end
    done
  end

  # The dialog's file: read, and every category it has ticked.
  def self.transfer_load(dr, path)
    dr['k'] = dr['k'].to_i + 1
    dr['file'] = path
    dr['loaded'] = transfer_read(path)
    dr['picks'] = dr['loaded'][:counts].select { |_, (n, _)| n.positive? }.keys
    dr['error'] = nil
  rescue StandardError => e # JSON::ParserError included
    dr['loaded'] = nil
    dr['picks'] = []
    name = File.basename(path.to_s)
    dr['error'] = if !e.is_a?(JSON::ParserError) then e.message
                  elsif name.downcase.end_with?('.json') then "#{name} is not a JSON file."
                  else "#{name} is not a LODE, Saga or Wrayth settings file."
                  end
  end

  def self.transfer_here?(file) = File.dirname(File.expand_path(file)) == File.expand_path(lich_folder)

  def self.transfer_draft
    files = transfer_files
    who = transfer_who
    # The newest LODE file in the Lich folder once there is one; for someone new the newest of Saga's, else the copy
    # Wrayth keeps for this character, else the newest of Wrayth's.
    newest = lambda do |kind, &ok|
      files.select { |f, k, label| k == kind && (ok.nil? || ok.(f, label)) }.max_by { |f, _, _| File.mtime(f).to_i rescue 0 }
    end
    first = newest.('lode') { |f, _| transfer_here?(f) } || newest.('saga') ||
            (who.empty? ? nil : newest.('wrayth') { |f, label| !transfer_here?(f) && label.include?(" #{who} (") }) || newest.('wrayth')
    here = transfer_collect
    # Export: to the file you exported to last, and LODE's files in the Lich folder to pick another from.
    name = settings['export-name'].to_s.strip
    name = "lode-#{who.empty? ? 'settings' : who}.json" if name.empty?
    dr = { 'files' => files, 'file' => nil, 'loaded' => nil, 'error' => nil, 'picks' => [], 'merge' => true, 'k' => 0,
           'out' => TRANSFER_CATS.map(&:first), 'name' => name, 'replace' => nil,
           'outs' => files.select { |f, kind, _| kind == 'lode' && transfer_here?(f) },
           'here' => here.to_h { |cat, data| [cat, transfer_count(cat, data)] } }
    transfer_load(dr, first[0]) if first
    dr
  end

  def self.transfer_view(dr)
    file = dr['loaded']
    row = lambda do |(cat, name, about), counts, on|
      n, more = counts && counts[cat]
      says = if n.nil? then name
             elsif %w[layout window].include?(cat) then "#{name} (#{more})"
             elsif n.zero? then "#{name} (none)"
             else "#{name} (#{n}#{more ? "; #{more}" : ''})"
             end
      { key: cat, name: name, label: says, about: about, n: n, more: more, on: on.include?(cat), can: n.to_i.positive? }
    end
    { files: dr['files'].each_with_index.map { |(_, _, label), i| [i.to_s, label] }, file: dr['files'].index { |f, _, _| f == dr['file'] },
      path: dr['file'], error: dr['error'], kind: file && file[:kind], character: file && file[:character], made: file && file[:made],
      notes: file ? file[:notes] : [], note: file && file[:note], merge: dr['merge'], k: dr['k'],
      buttons: file && file[:cats]['prefs'].to_h.keys.intersect?(transfer_button_keys), # an older file has none and leaves yours
      cats: TRANSFER_CATS.map { |c| row.(c, file && file[:counts], dr['picks']) },
      out: TRANSFER_CATS.map { |c| row.(c, dr['here'], dr['out']).merge(can: true) }, name: dr['name'], who: (Char.name.to_s rescue ''),
      outs: Array(dr['outs']).each_with_index.map { |(_, _, label), i| [i.to_s, label] },
      out_file: Array(dr['outs']).index { |file, _, _| File.basename(file).casecmp?(dr['name'].to_s.strip.sub(/(?<!\.json)\z/i, '.json')) } }
  end

  # [:dialog, :tx, what, args...] from IMPORT/EXPORT.
  def self.transfer_event(what, *args)
    d = @dialog
    dr = d[:draft]
    case what
    when :file
      f = dr['files'][args[0].to_i]
      transfer_load(dr, f[0]) if f
    when :path
      path = args[0].to_s.strip
      path.empty? ? dialog_note('Type the file\'s path, then Open.', error: true) : transfer_load(dr, transfer_path(path))
    when :pick
      dr['picks'] = args[1] ? dr['picks'] | [args[0].to_s] : dr['picks'] - [args[0].to_s]
    when :pick_all
      have = dr['loaded'] ? dr['loaded'][:counts].select { |_, (n, _)| n.positive? }.keys : []
      dr['picks'] = args[0] ? have : []
      dr['k'] += 1
    when :merge then dr['merge'] = args[0] ? true : false
    when :out
      dr['out'] = args[1] ? dr['out'] | [args[0].to_s] : dr['out'] - [args[0].to_s]
    when :out_file # one of LODE's files to export over: picking it is the yes to replacing it
      file, = Array(dr['outs'])[args[0].to_i]
      if file
        dr['name'] = File.basename(file)
        dr['replace'] = transfer_path(dr['name'])
        dr['k'] += 1
      end
    when :out_all
      dr['out'] = args[0] ? TRANSFER_CATS.map(&:first) : []
      dr['k'] += 1
    end
    d[:ed] += 1
  end

  # Import (or Export) clicked: values carries the name typed for the export.
  def self.transfer_ok(values)
    d = @dialog
    dr = d[:draft]
    names = ->(cats) { TRANSFER_CATS.select { |c, _, _| cats.include?(c) }.map { |_, n, _| n.downcase }.join(', ') }
    if d[:tab].to_i.zero?
      file = dr['loaded']
      return dialog_note('Pick a settings file first.', error: true) unless file

      picks = TRANSFER_CATS.map(&:first) & dr['picks'] & file[:cats].keys
      return dialog_note('Tick what to bring in.', error: true) if picks.empty?

      backup = transfer_backup
      before = Marshal.load(Marshal.dump(settings))
      scripts = saga_scripts.map(&:dup) # in a file of their own
      begin
        done = transfer_apply(file, picks, merge: dr['merge'])
      rescue StandardError
        settings.replace(before) # nothing half done
        @story_rules = @saga_slow = @trigger_rules = @macro_sets = @macro_bindings = nil
        scripts_save(scripts) unless saga_scripts == scripts
        save_settings
        raise
      end
      moved = window_go(settings['window']) if done.include?('window')
      dialog_close
      text = "Imported from #{File.basename(file[:path])}: #{names.(done)}#{dr['merge'] ? ' (lists merged)' : ''}. " \
             "What was here before is in lode-backups\\#{File.basename(backup)}: IMPORT/EXPORT brings it back."
      text += ' The window goes to the file\'s size and place.' if moved == :now
      text += ' The window takes the file\'s size and place when LODE starts again.' if moved == :later
      text += ' On-top takes effect when LODE starts again.' if done.include?('prefs')
      text += ' Placed in CUSTOMIZE LAYOUT.' if (done & %w[streams modules]).any? && !done.include?('layout')
      if done.include?('layout') && file[:kind] == 'saga'
        text += " The layout now open is #{layout_name(settings['design'])}; the button beside BG has the others."
        text += ' Maximize the window, or size it as Saga\'s was: the layout fits whatever size it is.'
      elsif done.include?('layout') && dr['merge']
        got = @layouts_added.to_i
        text += got.zero? ? ' The file\'s layouts are here already.' : " #{got} new #{got == 1 ? 'layout' : 'layouts'} of your own: the button beside BG."
      end
      msg text
    else
      picks = TRANSFER_CATS.map(&:first) & dr['out']
      return dialog_note('Tick what to export.', error: true) if picks.empty?

      name = values['name'].nil? ? dr['name'] : values['name'].to_s
      dr['name'] = name
      path = transfer_path(name.to_s.strip.downcase.end_with?('.json') ? name.to_s.strip : "#{name.to_s.strip}.json")
      got, path = transfer_export(name, picks, replace: dr['replace'] == path)
      if got == :exists
        dr['replace'] = path
        d[:tkey] += 1
        return dialog_note("#{File.basename(path)} is there already: Export again to replace it, or change the name.", error: true)
      end
      settings['export-name'] = name.to_s.strip
      save_settings
      dialog_close
      msg "Exported #{names.(picks)} to #{path}. IMPORT/EXPORT on another character (or another computer's Lich folder) brings it in."
    end
  rescue StandardError => e
    dialog_note("#{d && d[:tab].to_i.zero? ? 'Import' : 'Export'} failed: #{e.message}", error: true) if @dialog
  end
end
