# Reading Wrayth's settings.

module UberSuiteWebUI
  # --- importing Wrayth's settings (1.43.0) ------------------------------------
  # Wrayth keeps each character's settings as XML: its Export Settings writes
  # one (Wrayth.xml), and its own copies are in %APPDATA%\Wrayth\<game>\<id>.xml.
  # Highlights, names, ignores, macro keys and the text presets mean something
  # here; its windows, scripts and variables stay in Wrayth.
  WRAYTH_HEAD = Regexp.new("\\A(?:#{Regexp.escape([0xEF, 0xBB, 0xBF].pack('C*'))})?" \
                           '\s*(?:<\?xml[^>]*>\s*)?<settings\b[^>]*\bclient=', Regexp::NOENCODING)
  # Wrayth's presets as UberSuite's (the fixed-width ones take the same).
  WRAYTH_PRESETS = { 'roomName' => %w[roomName], 'bold' => %w[creatures creaturesMono], 'speech' => %w[speech],
                     'whisper' => %w[whispers], 'thought' => %w[thoughts], 'watching' => %w[watching],
                     'link' => %w[links linksMono], 'selectedLink' => %w[selectedLinks selectedLinksMono],
                     'command' => %w[commands] }.freeze
  # Wrayth's macro functions that do the same here; its others work its own
  # windows (scrolling, copy, its dialogs), which the page does by itself.
  WRAYTH_FUNCS = { 'repeatlast' => 'repeat last', 'repeatsecondtolast' => 'repeat second',
                   'returnorrepeatlast' => 'return or repeat', 'togglelinks' => 'links' }.freeze
  WRAYTH_KEYS = { 'page up' => 'PgUp', 'page down' => 'PgDn', 'keypad enter' => 'NumEnter', 'escape' => 'Esc' }.freeze

  def self.wrayth_file?(head) = WRAYTH_HEAD.match?(head.to_s.b)

  def self.wrayth_on?(value) = %w[y t 1 true yes].include?(value.to_s.strip.downcase)

  # A Wrayth colour: #rrggbb, or @n from its palette; nil for its skin's own.
  def self.wrayth_color(value, palette)
    v = value.to_s.strip
    v = palette[v[1..].to_i].to_s if v =~ /\A@\d+\z/
    saga_color(v)
  end

  # "Ctrl-Keypad 0" => "Ctrl+Num0", as the Macros tab writes keys; nil when
  # it names no key here.
  def self.wrayth_key(text)
    mods = []
    rest = text.to_s.strip
    while (m = rest.match(/\A(alt|ctrl|control|shift)-(?=.)/i))
      mods << { 'alt' => 'Alt', 'ctrl' => 'Ctrl', 'control' => 'Ctrl', 'shift' => 'Shift' }[m[1].downcase]
      rest = m.post_match
    end
    low = rest.downcase.squeeze(' ')
    name = WRAYTH_KEYS[low] || (low =~ /\Akeypad (.)\z/ ? "Num#{$1}" : rest.delete(' '))
    k = macro_key((%w[Ctrl Alt Shift] & mods).push(name).join('+'))
    k && macro_key_name(k[0], k[1])
  end

  # Wrayth's macro sets as the Macros tab's text, numbered as Wrayth numbers
  # them (Alt+n picks set n in both). @return [Hash] as saga_macros
  def self.wrayth_macros(root)
    m = root.elements['macros'] or return nil
    sets = {}
    m.elements.each('keys') { |k| sets[k.attributes['id'].to_i] = k if k.attributes['id'].to_s =~ /\A\d\z/ }
    used = sets.select { |_, k| k.elements['k'] }.keys
    return nil if used.empty?

    count = dropped = 0
    lines = []
    names = []
    set_names = []
    (0..used.max).each do |i|
      k = sets[i]
      name = k ? k.attributes['name'].to_s.gsub(/[\[\]\r\n]/, ' ').strip : ''
      name = "Set #{i}" if name.empty? || name == '(no name)' || names.include?(name.downcase)
      names << name.downcase
      set_names << name[0, 40]
      lines << '' unless lines.empty?
      lines << "[#{name[0, 40]}]"
      next unless k

      k.elements.each('k') do |mac|
        key = wrayth_key(mac.attributes['key'])
        action = mac.attributes['action'].to_s.gsub(/\r\n|\r|\n/) { '\r' }
        next if action.strip.empty?
        next dropped += 1 unless key

        if (f = action.sub(/(?:\\r)+\z/, '').strip.match(/\A\{(\w+)\}(\d?)\z/))
          func = f[1].casecmp?('macroset') && f[2] != '' ? "set #{f[2]}" : (f[2].empty? ? WRAYTH_FUNCS[f[1].downcase] : nil)
          next dropped += 1 unless func

          lines << "#{key} => {#{func}}"
        else
          # Ending on an Enter sends it; else it waits in the command line, the caret at its @.
          lines << (action.end_with?('\r') ? "#{key} => #{action.sub(/(?:\\r)+\z/, '')}" : "#{key} ~> #{action}")
        end
        count += 1
      end
    end
    pick = m.attributes["set"].to_s =~ /\A\d\z/ ? m.attributes["set"].to_i : nil
    active = pick && used.include?(pick) ? set_names[pick] : nil
    { text: lines.join("\n") + "\n", active: active, sets: used.size, macros: count, skipped: 0, dropped: dropped }
  end

  # Reads Wrayth's settings: what the story uses, as UberSuite keeps it.
  # Changes nothing. @return [Hash]
  def self.wrayth_parse(path)
    require 'rexml/document'
    root = begin
      REXML::Document.new(File.read(path, mode: 'rb').force_encoding('UTF-8').scrub).root
    rescue REXML::ParseException
      nil
    end
    raise "#{File.basename(path)} is not a Wrayth settings file" unless root&.name == 'settings'

    palette = {}
    root.elements.each('palette/i') { |i| palette[i.attributes['id'].to_i] = i.attributes['color'] }
    skipped = []
    unseen = 0 # highlights with no colour, background or sound
    rule = lambda do |h, whole|
      text = h.attributes['text'].to_s
      return nil if text.strip.empty?

      pat = saga_pattern(text, whole: whole || wrayth_on?(h.attributes['word']), case_sensitive: wrayth_on?(h.attributes['case']))
      skipped << text unless pat
      pat
    end
    highlights = []
    [['strings', false], ['names', true]].each do |sec, whole|
      root.elements.each("#{sec}/h") do |h|
        pat = rule.(h, whole) or next
        sound = h.attributes['sound'].to_s.strip
        hl = { 'src' => pat[0], 'flags' => pat[1], 'scope' => wrayth_on?(h.attributes['line']) ? 'line' : 'match',
               'pattern' => h.attributes['text'].to_s, 'color' => wrayth_color(h.attributes['color'], palette),
               'background' => wrayth_color(h.attributes['bgcolor'], palette), 'sound' => sound.empty? ? nil : sound }.compact
        next unseen += 1 unless hl['color'] || hl['background'] || hl['sound']

        highlights << hl
      end
    end
    ignores = []
    root.elements.each('ignores/h') do |h|
      pat = rule.(h, false) or next
      ignores << { 'src' => pat[0], 'flags' => pat[1], 'pattern' => h.attributes['text'].to_s }
    end
    ig = root.elements['ignores']
    presets = {}
    root.elements.each('presets/p') do |p|
      keys = WRAYTH_PRESETS[p.attributes['id'].to_s] or next
      st = { 'color' => wrayth_color(p.attributes['color'], palette), 'background' => wrayth_color(p.attributes['bgcolor'], palette) }.compact
      keys.each { |k| presets[k] = st.dup } unless st.empty?
    end
    misc = {}
    root.elements.each('misc/m') { |e| misc[e.attributes['id'].to_s] = e.attributes['value'].to_s }
    { path: path, character: misc['logFile'].to_s[/\A[A-Za-z]+\z/].to_s, highlights: highlights, ignores: ignores,
      ignores_off: ig ? wrayth_on?(ig.attributes['disable']) : nil, presets: presets, macros: wrayth_macros(root),
      skipped: skipped, unseen: unseen,
      windows: root.elements.to_a('stream/w').size, scripts: root.elements.to_a('scripts/s').size,
      vars: root.elements.to_a('vars/*').size }
  end

  # Wrayth's settings as UberSuite's categories.
  def self.wrayth_transfer(p)
    cats = {}
    cats['highlights'] = { 'saga.highlights' => p[:highlights] } unless p[:highlights].empty?
    cats['ignores'] = { 'saga.ignores' => p[:ignores], 'ignores-off' => p[:ignores_off] }.compact if p[:ignores].any? || p[:ignores_off]
    cats['text'] = { 'saga.presets' => p[:presets], 'presets' => nil } unless p[:presets].empty?
    if (m = p[:macros])
      cats['macros'] = { 'macros' => m[:text], 'macro-set' => m[:active] }.compact
    end
    cats
  end

  # What a Wrayth file leaves out, for the dialog: [note, warnings].
  def self.wrayth_notes(p)
    many = ->(n, one) { "#{n} #{one}#{n == 1 ? '' : 's'}" }
    notes = []
    notes << "Skipped #{many.(p[:skipped].size, 'highlight')} Ruby cannot read." unless p[:skipped].empty?
    notes << "Left out #{many.(p[:unseen], 'highlight')} with no color or sound." if p[:unseen].positive?
    mac = p[:macros]
    notes << "Left out #{many.(mac[:dropped], 'macro key')} that work Wrayth's own windows (scrolling, copy, its dialogs)." if mac && mac[:dropped].positive?
    rest = [p[:windows].positive? ? 'windows' : nil, p[:scripts].positive? ? 'scripts' : nil, p[:vars].positive? ? 'variables' : nil].compact
    rest = %w[windows scripts] if rest.empty?
    ["Wrayth's #{rest.join(', ').sub(/, ([^,]*)\z/, ' and \1')} stay in Wrayth: they have no place here. " \
     'Its palette gives the highlights and text presets their colors.', notes]
  end

  # Wrayth's own copies of its settings, one for each character it played
  # (Windows only): [[path, label]], newest first.
  def self.wrayth_own_files
    base = ENV['APPDATA'].to_s
    return [] if OS_KIND != :windows || base.empty?

    Dir.glob(File.join(base.tr('\\', '/'), 'Wrayth', '*', '*.xml')).select { |f| File.basename(f) =~ /\A\d+\.xml\z/ }
       .first(200).sort_by { |f| -File.mtime(f).to_i }.first(40).map do |f|
      who = File.open(f, 'rb') { |io| io.read(65_536) }.to_s[/<m id="logFile" value="([A-Za-z]+)"/, 1]
      game = File.basename(File.dirname(f))
      [f, "Wrayth #{game}#{who ? " #{who}" : ''} (#{File.basename(f, '.xml')}, #{File.mtime(f).strftime('%Y-%m-%d %H:%M')})"]
    end
  rescue StandardError
    []
  end
end
